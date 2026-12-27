-- 46 · Geocodificação (endereço -> coordenada) com cache e limite diário.
-- Protege contra custo inesperado: cada endereço é consultado UMA vez no
-- Google (depois vem do cache) e há um teto de consultas por dia.

create table if not exists public.cache_geocodificacao (
  chave         text primary key,
  latitude      double precision not null,
  longitude     double precision not null,
  precisao      text not null default 'aproximado',  -- exato | rua | aproximado
  fonte         text not null default 'google',
  atualizado_em timestamptz not null default now()
);

create table if not exists public.uso_geocodificacao (
  dia date primary key,
  qtd integer not null default 0
);

alter table public.cache_geocodificacao enable row level security;
alter table public.uso_geocodificacao  enable row level security;

revoke all on public.cache_geocodificacao from anon, authenticated;
revoke all on public.uso_geocodificacao  from anon, authenticated;

-- Reserva uma consulta do dia. Devolve false quando o limite já foi atingido.
create or replace function public.reservar_geocodificacao(p_limite integer)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v integer;
begin
  insert into public.uso_geocodificacao (dia, qtd)
  values ((now() at time zone 'America/Sao_Paulo')::date, 1)
  on conflict (dia) do update
    set qtd = public.uso_geocodificacao.qtd + 1
    where public.uso_geocodificacao.qtd < p_limite
  returning qtd into v;

  return v is not null;
end;
$$;

revoke all on function public.reservar_geocodificacao(integer) from public, anon, authenticated;
grant execute on function public.reservar_geocodificacao(integer) to service_role;
