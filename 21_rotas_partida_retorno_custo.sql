-- 21_rotas_partida_retorno_custo.sql
-- 1) Ponto de retorno escolhido pelo gestor (igual à partida, casa do técnico ou base).
-- 2) Coordenadas da base (endereço da empresa), guardadas após a 1ª busca.
-- 3) Custo do deslocamento por OS = km rodado x "Valor por km" das configurações.
-- Seguro para rodar mais de uma vez.

alter table public.empresa_config_rotas
  add column if not exists ponto_retorno text not null default 'mesmo_da_partida';

alter table public.empresa_config_rotas
  drop constraint if exists empresa_config_rotas_ponto_retorno_check;
alter table public.empresa_config_rotas
  add constraint empresa_config_rotas_ponto_retorno_check
  check (ponto_retorno in ('mesmo_da_partida','residencia_tecnico','base_empresa'));

alter table public.empresas add column if not exists latitude_base double precision;
alter table public.empresas add column if not exists longitude_base double precision;
alter table public.empresas add column if not exists endereco_base_geocodificado text;

alter table public.ordens_servico
  add column if not exists custo_deslocamento numeric(12,2);

create or replace function public.calcular_custo_deslocamento()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v numeric;
begin
  if new.km_trecho is null then
    return new;
  end if;

  if tg_op = 'UPDATE' and new.km_trecho is not distinct from old.km_trecho then
    return new;
  end if;

  select valor_km into v
    from public.empresa_config_rotas
   where empresa_id = new.empresa_id
   limit 1;

  if v is null or v <= 0 then
    return new;
  end if;

  new.custo_deslocamento := round(new.km_trecho::numeric * v, 2);
  return new;
end;
$$;

drop trigger if exists trg_custo_deslocamento on public.ordens_servico;
create trigger trg_custo_deslocamento
  before insert or update of km_trecho on public.ordens_servico
  for each row execute function public.calcular_custo_deslocamento();
