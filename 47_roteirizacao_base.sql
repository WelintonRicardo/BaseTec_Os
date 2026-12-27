-- 47 · Roteirização inteligente - base (SOMENTE mudanças aditivas)
-- Nada é apagado nem alterado: só colunas/tabelas/funções novas.
-- Pode rodar mais de uma vez sem erro. No fim há o bloco DESFAZER (comentado).

-- 1) Configuração por empresa ------------------------------------------------
alter table public.empresa_config_rotas
  add column if not exists modo_rota        text not null default 'equilibrio',
  add column if not exists provedor_rotas   text not null default 'automatico',
  add column if not exists politica_pedagio text not null default 'permitir',
  add column if not exists politica_terra   text not null default 'penalizar';

alter table public.empresa_config_rotas drop constraint if exists empresa_config_rotas_modo_rota_check;
alter table public.empresa_config_rotas add constraint empresa_config_rotas_modo_rota_check
  check (modo_rota in ('equilibrio','pontualidade','produtividade','economia'));

alter table public.empresa_config_rotas drop constraint if exists empresa_config_rotas_provedor_rotas_check;
alter table public.empresa_config_rotas add constraint empresa_config_rotas_provedor_rotas_check
  check (provedor_rotas in ('automatico','google','ors'));

alter table public.empresa_config_rotas drop constraint if exists empresa_config_rotas_politica_pedagio_check;
alter table public.empresa_config_rotas add constraint empresa_config_rotas_politica_pedagio_check
  check (politica_pedagio in ('permitir','evitar','penalizar'));

alter table public.empresa_config_rotas drop constraint if exists empresa_config_rotas_politica_terra_check;
alter table public.empresa_config_rotas add constraint empresa_config_rotas_politica_terra_check
  check (politica_terra in ('permitir','penalizar'));

-- 2) Contador mensal de uso dos provedores (da plataforma, não por empresa) ----
create table if not exists public.uso_provedor_rotas (
  provedor  text not null,            -- 'google' | 'ors'
  mes       date not null,            -- primeiro dia do mês (America/Sao_Paulo)
  elementos integer not null default 0,
  primary key (provedor, mes)
);

alter table public.uso_provedor_rotas enable row level security;
revoke all on public.uso_provedor_rotas from anon, authenticated;

-- Reserva p_qtd elementos no mês. Devolve false se passaria do limite.
-- É atômica: duas chamadas ao mesmo tempo nunca ultrapassam o teto.
create or replace function public.reservar_elementos_rota(
  p_provedor text, p_qtd integer, p_limite integer)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_mes date := date_trunc('month', now() at time zone 'America/Sao_Paulo')::date;
  v integer;
begin
  if p_qtd is null or p_qtd <= 0 or p_limite is null or p_qtd > p_limite then
    return false;
  end if;

  insert into public.uso_provedor_rotas as u (provedor, mes, elementos)
  values (p_provedor, v_mes, p_qtd)
  on conflict (provedor, mes) do update
    set elementos = u.elementos + p_qtd
    where u.elementos + p_qtd <= p_limite
  returning u.elementos into v;

  return v is not null;
end;
$$;

-- Devolve elementos reservados quando a chamada ao provedor falhou.
create or replace function public.devolver_elementos_rota(
  p_provedor text, p_qtd integer)
returns void
language sql
security definer
set search_path = public
as $$
  update public.uso_provedor_rotas
     set elementos = greatest(elementos - greatest(p_qtd, 0), 0)
   where provedor = p_provedor
     and mes = date_trunc('month', now() at time zone 'America/Sao_Paulo')::date;
$$;

-- Consumo do mês corrente (para painel/diagnóstico).
create or replace function public.consumo_provedor_rotas(p_provedor text)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select elementos from public.uso_provedor_rotas
      where provedor = p_provedor
        and mes = date_trunc('month', now() at time zone 'America/Sao_Paulo')::date), 0);
$$;

revoke all on function public.reservar_elementos_rota(text, integer, integer) from public, anon, authenticated;
revoke all on function public.devolver_elementos_rota(text, integer)          from public, anon, authenticated;
revoke all on function public.consumo_provedor_rotas(text)                    from public, anon, authenticated;
grant execute on function public.reservar_elementos_rota(text, integer, integer) to service_role;
grant execute on function public.devolver_elementos_rota(text, integer)          to service_role;
grant execute on function public.consumo_provedor_rotas(text)                    to service_role;

-- 3) Cache de rotas: provedor e faixa de horário ------------------------------
alter table public.cache_rotas
  add column if not exists provedor      text not null default 'ors',
  add column if not exists faixa_horario text not null default 'sem_transito',
  add column if not exists expira_em     timestamptz;

-- 4) Qualidade da localização --------------------------------------------------
alter table public.enderecos_geocodificados
  add column if not exists precisao text,   -- exato | rua | aproximado (nulo = desconhecida)
  add column if not exists fonte    text;   -- google | cep | manual ...

-- 5) Deslocamento: chegada detectada pelo GPS (separada do toque do técnico) ----
alter table public.deslocamentos_os
  add column if not exists chegada_gps_em timestamptz;

-- 6) Cálculos do motor em modo sombra (comparação com o plano atual) -----------
create table if not exists public.rota_calculos_sombra (
  id            uuid primary key default gen_random_uuid(),
  empresa_id    uuid not null,
  tecnico_id    uuid,
  data_rota     date not null,
  modo          text,
  provedor      text,
  com_transito  boolean not null default false,
  qtd_os        integer,
  entrada       jsonb,
  resultado_novo  jsonb,
  resultado_atual jsonb,
  diferenca     jsonb,
  criado_em     timestamptz not null default now()
);

create index if not exists rota_calculos_sombra_empresa_data
  on public.rota_calculos_sombra (empresa_id, data_rota desc);

alter table public.rota_calculos_sombra enable row level security;

drop policy if exists rota_sombra_gestor_le on public.rota_calculos_sombra;
create policy rota_sombra_gestor_le on public.rota_calculos_sombra
  for select to authenticated
  using (empresa_id = public.minha_empresa_id() and public.sou_gestor());

-- Ninguém grava direto: só a Edge Function (service_role).
revoke all on public.rota_calculos_sombra from anon, authenticated;
grant select on public.rota_calculos_sombra to authenticated;

-- Limpeza (retenção padrão de 90 dias). O agendamento fica para depois.
create or replace function public.limpar_rota_calculos_sombra(p_dias integer default 90)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare n integer;
begin
  delete from public.rota_calculos_sombra
   where criado_em < now() - make_interval(days => greatest(p_dias, 1));
  get diagnostics n = row_count;
  return n;
end;
$$;
revoke all on function public.limpar_rota_calculos_sombra(integer) from public, anon, authenticated;
grant execute on function public.limpar_rota_calculos_sombra(integer) to service_role;

-- ============================================================================
-- CONFERÊNCIA (rode depois, uma por vez):
-- select column_name, data_type, column_default from information_schema.columns
--  where table_schema='public' and table_name='empresa_config_rotas'
--    and column_name in ('modo_rota','provedor_rotas','politica_pedagio','politica_terra');
-- select provedor, faixa_horario, expira_em from public.cache_rotas;
-- select count(*) from public.rota_calculos_sombra;
-- ============================================================================
-- DESFAZER (só se precisar; descomente e rode):
-- drop table if exists public.rota_calculos_sombra;
-- drop function if exists public.limpar_rota_calculos_sombra(integer);
-- drop function if exists public.consumo_provedor_rotas(text);
-- drop function if exists public.devolver_elementos_rota(text, integer);
-- drop function if exists public.reservar_elementos_rota(text, integer, integer);
-- drop table if exists public.uso_provedor_rotas;
-- alter table public.deslocamentos_os drop column if exists chegada_gps_em;
-- alter table public.enderecos_geocodificados drop column if exists precisao, drop column if exists fonte;
-- alter table public.cache_rotas drop column if exists provedor, drop column if exists faixa_horario, drop column if exists expira_em;
-- alter table public.empresa_config_rotas drop column if exists modo_rota, drop column if exists provedor_rotas, drop column if exists politica_pedagio, drop column if exists politica_terra;
