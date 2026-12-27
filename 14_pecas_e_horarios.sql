-- BaseTec OS - Peças/serviços cobrados na OS + diagnóstico de horários.
-- Pode ser executado mais de uma vez.

-- =====================================================================
-- 1. Peças e serviços cobrados do cliente em cada OS
-- =====================================================================
create table if not exists public.os_pecas (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas(id) on delete cascade,
  ordem_servico_id bigint not null,
  tecnico_id text,
  tipo text not null default 'peca' check (tipo in ('peca', 'servico')),
  nome text not null check (char_length(nome) between 1 and 120),
  valor numeric(12,2) not null check (valor >= 0),
  forma_pagamento text,
  criado_em timestamptz not null default now()
);

create index if not exists idx_os_pecas_os
  on public.os_pecas (empresa_id, ordem_servico_id);

alter table public.os_pecas enable row level security;

drop policy if exists os_pecas_sel on public.os_pecas;
create policy os_pecas_sel on public.os_pecas
  for select to authenticated
  using (empresa_id = public.minha_empresa_id());

-- Técnico só mexe nas peças dos próprios atendimentos.
drop policy if exists os_pecas_ins on public.os_pecas;
create policy os_pecas_ins on public.os_pecas
  for insert to authenticated
  with check (
    empresa_id = public.minha_empresa_id()
    and (
      not public.sou_tecnico()
      or tecnico_id = (select t.id::text from public.tecnicos t
                        where t.user_id = auth.uid() limit 1)
    )
  );

drop policy if exists os_pecas_upd on public.os_pecas;
create policy os_pecas_upd on public.os_pecas
  for update to authenticated
  using (
    empresa_id = public.minha_empresa_id()
    and (
      not public.sou_tecnico()
      or tecnico_id = (select t.id::text from public.tecnicos t
                        where t.user_id = auth.uid() limit 1)
    )
  )
  with check (empresa_id = public.minha_empresa_id());

drop policy if exists os_pecas_del on public.os_pecas;
create policy os_pecas_del on public.os_pecas
  for delete to authenticated
  using (
    empresa_id = public.minha_empresa_id()
    and (
      not public.sou_tecnico()
      or tecnico_id = (select t.id::text from public.tecnicos t
                        where t.user_id = auth.uid() limit 1)
    )
  );

-- O total das PEÇAS passa a alimentar ordens_servico.valor_pecas
-- (usado no financeiro). Só enquanto a OS ainda não foi recebida, para
-- nunca alterar um valor já fechado. Serviços ficam apenas registrados.
create or replace function public.sincronizar_valor_pecas()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_os bigint := coalesce(NEW.ordem_servico_id, OLD.ordem_servico_id);
  v_emp uuid := coalesce(NEW.empresa_id, OLD.empresa_id);
  v_total numeric;
  v_qtd integer;
begin
  begin
    select coalesce(sum(valor), 0), count(*) into v_total, v_qtd
      from public.os_pecas
     where ordem_servico_id = v_os and empresa_id = v_emp and tipo = 'peca';

    if v_qtd > 0 then
      update public.ordens_servico
         set valor_pecas = v_total
       where id = v_os and empresa_id = v_emp and data_recebimento is null;
    end if;
  exception when others then
    null; -- nunca bloqueia o registro da peça
  end;
  return coalesce(NEW, OLD);
end;
$$;

drop trigger if exists trg_sincronizar_valor_pecas on public.os_pecas;
create trigger trg_sincronizar_valor_pecas
  after insert or update or delete on public.os_pecas
  for each row execute function public.sincronizar_valor_pecas();

-- =====================================================================
-- 2. DIAGNÓSTICO: OS com horário de madrugada (efeito do reagendamento
--    que gravava a hora sem fuso). Somente leitura.
-- =====================================================================
-- Rode e confira a lista:
--
-- select id, numero_os,
--        janela_inicio_agendada at time zone 'America/Sao_Paulo' as inicio_local,
--        janela_fim_agendada    at time zone 'America/Sao_Paulo' as fim_local
--   from public.ordens_servico
--  where extract(hour from janela_inicio_agendada at time zone 'America/Sao_Paulo') < 6
--  order by janela_inicio_agendada desc;
--
-- Se TODAS as OS dessa lista deveriam estar 3 horas mais tarde (ex.: 05:00
-- que era 08:00), corrija com o comando abaixo (remova os "--" para rodar).
-- Confira a lista antes: OS que realmente são de madrugada também seriam alteradas.
--
-- update public.ordens_servico
--    set janela_inicio_agendada = janela_inicio_agendada + interval '3 hours',
--        janela_fim_agendada    = janela_fim_agendada    + interval '3 hours'
--  where extract(hour from janela_inicio_agendada at time zone 'America/Sao_Paulo') < 6;
