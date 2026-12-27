-- 40_margem_por_os.sql  (versão 2 — pode ser rodado de novo, mesmo que já tenha rodado a anterior)
--
-- Painel "Margem por OS" com custos individuais por técnico.
--
--   Receita  = mão de obra + deslocamento cobrado + peças cobradas
--   Custos   = km rodado        (valor por km do técnico; se não tiver, o da empresa)
--            + gastos lançados pelo técnico naquela OS (exceto recusados)
--            + horas trabalhadas x custo da hora do técnico
--            + comissão do técnico (% da receita da OS)
--   Lucro    = receita - custos
--
-- O custo da hora vem do cadastro de cada técnico (por hora ou salário
-- mensal). Técnico sem cadastro usa o custo padrão da hora da empresa.
-- Respeita o isolamento por empresa; técnicos não veem nada disto.

-- 1) Custo padrão da hora da empresa (para técnicos sem cadastro próprio)
alter table public.empresa_config_rotas
  add column if not exists custo_hora_tecnico numeric(12,2) not null default 0;

-- 2) Custos individuais de cada técnico
create table if not exists public.tecnico_custos (
  tecnico_id     uuid primary key,
  empresa_id     uuid not null,
  tipo_pagamento text not null default 'hora'
                 check (tipo_pagamento in ('hora', 'salario', 'nenhum')),
  valor_hora     numeric(12,2) not null default 0 check (valor_hora >= 0),
  salario_mensal numeric(12,2) not null default 0 check (salario_mensal >= 0),
  horas_mes      numeric(6,1)  not null default 176 check (horas_mes > 0),
  valor_km       numeric(12,2) check (valor_km is null or valor_km >= 0),
  comissao_pct   numeric(5,2)  not null default 0
                 check (comissao_pct >= 0 and comissao_pct <= 100),
  atualizado_em  timestamptz not null default now()
);

alter table public.tecnico_custos enable row level security;

drop policy if exists tecnico_custos_gestor on public.tecnico_custos;
create policy tecnico_custos_gestor on public.tecnico_custos
  for all to authenticated
  using (empresa_id = public.minha_empresa_id() and not public.sou_tecnico())
  with check (empresa_id = public.minha_empresa_id() and not public.sou_tecnico());

grant select, insert, update, delete on public.tecnico_custos to authenticated;

-- 3) Função do painel
drop function if exists public.margem_por_os(date, date);
drop function if exists public.margem_por_os(date, date, uuid);

create or replace function public.margem_por_os(
  p_inicio date,
  p_fim date,
  p_tecnico uuid default null
)
returns table (
  os_id                bigint,
  numero               text,
  cliente              text,
  servico              text,
  tecnico              text,
  data_os              date,
  receita_mao_obra     numeric,
  receita_deslocamento numeric,
  receita_pecas        numeric,
  receita_total        numeric,
  custo_km             numeric,
  custo_gastos         numeric,
  custo_hora           numeric,
  custo_comissao       numeric,
  custo_total          numeric,
  lucro                numeric,
  margem_pct           numeric,
  horas                numeric,
  lucro_por_hora       numeric
)
language sql
stable
security invoker
set search_path = public
as $$
  with cfg as (
    select coalesce(
      (select c.custo_hora_tecnico
         from public.empresa_config_rotas c
        where c.empresa_id = public.minha_empresa_id()
        limit 1), 0) as custo_hora
  ),
  exec as (
    select e.ordem_servico_id,
           max(e.fim_execucao) as fim,
           sum(coalesce(
                 e.duracao_segundos,
                 case when e.inicio_execucao is not null and e.fim_execucao is not null
                      then extract(epoch from (e.fim_execucao - e.inicio_execucao))::int
                 end, 0)) as seg
      from public.execucoes_os e
     group by e.ordem_servico_id
  ),
  gastos as (
    select g.ordem_servico_id, sum(g.valor) as total
      from public.gastos_tecnicos g
     where g.empresa_id = public.minha_empresa_id()
       and lower(coalesce(g.status, '')) not in
           ('rejeitado', 'recusado', 'reprovado', 'negado', 'cancelado')
     group by g.ordem_servico_id
  ),
  base as (
    select o.id,
           coalesce(o.numero_os, o.numero_assistencia, o.id::text) as numero,
           coalesce(o.nome_segurado, o.cliente, '') as cliente,
           coalesce(nullif(o.tipo_servico, ''), nullif(o.servico, ''), 'Sem tipo') as servico,
           coalesce(o.tecnico, '') as tecnico,
           (coalesce(x.fim, o.janela_inicio_agendada, o.criado_em::timestamptz)
              at time zone 'America/Sao_Paulo')::date as data_os,
           coalesce(o.valor_mao_obra, 0) as r_mao,
           coalesce(o.valor_deslocamento, 0) as r_desl,
           coalesce(o.valor_pecas, 0) as r_pecas,
           -- km: valor do técnico, se ele tiver um; senão o da empresa
           case when tc.valor_km is not null
                then round(coalesce(o.km_trecho, 0)::numeric * tc.valor_km, 2)
                else coalesce(o.custo_deslocamento, 0)
           end as c_km,
           coalesce(g.total, 0) as c_gastos,
           (coalesce(x.seg, 0) + coalesce(o.minutos_trecho, 0) * 60) / 3600.0 as horas,
           -- hora: cadastro do técnico; sem cadastro, o padrão da empresa
           case
             when tc.tecnico_id is null then cfg.custo_hora
             when tc.tipo_pagamento = 'hora' then tc.valor_hora
             when tc.tipo_pagamento = 'salario' then tc.salario_mensal / tc.horas_mes
             else 0
           end as custo_hora,
           coalesce(tc.comissao_pct, 0) as comissao_pct
      from public.ordens_servico o
      cross join cfg
      left join exec x on x.ordem_servico_id = o.id
      left join gastos g on g.ordem_servico_id = o.id
      left join public.tecnico_custos tc on tc.tecnico_id = o.tecnico_id
     where o.empresa_id = public.minha_empresa_id()
       and not public.sou_tecnico()
       and coalesce(o.deletado, false) = false
       and (p_tecnico is null or o.tecnico_id = p_tecnico)
       -- só OS realizadas: concluídas, recebidas ou com execução finalizada
       and (lower(coalesce(o.status, '')) like '%conclu%'
            or o.data_recebimento is not null
            or x.fim is not null)
  ),
  calc as (
    select b.*,
           (b.r_mao + b.r_desl + b.r_pecas) as receita,
           round(b.horas * b.custo_hora, 2) as c_hora,
           round((b.r_mao + b.r_desl + b.r_pecas) * b.comissao_pct / 100, 2) as c_comissao
      from base b
  )
  select c.id,
         c.numero,
         c.cliente,
         c.servico,
         c.tecnico,
         c.data_os,
         c.r_mao,
         c.r_desl,
         c.r_pecas,
         c.receita,
         c.c_km,
         c.c_gastos,
         c.c_hora,
         c.c_comissao,
         round(c.c_km + c.c_gastos + c.c_hora + c.c_comissao, 2) as custo_total,
         round(c.receita - (c.c_km + c.c_gastos + c.c_hora + c.c_comissao), 2) as lucro,
         case when c.receita > 0
              then round(((c.receita - (c.c_km + c.c_gastos + c.c_hora + c.c_comissao))
                          / c.receita) * 100, 1)
         end as margem_pct,
         round(c.horas, 2) as horas,
         case when c.horas > 0
              then round((c.receita - (c.c_km + c.c_gastos + c.c_hora + c.c_comissao)) / c.horas, 2)
         end as lucro_por_hora
    from calc c
   where c.data_os between p_inicio and p_fim
   order by c.data_os desc, c.id desc;
$$;

grant execute on function public.margem_por_os(date, date, uuid) to authenticated;
