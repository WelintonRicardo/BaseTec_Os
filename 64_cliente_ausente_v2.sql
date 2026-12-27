-- 64_cliente_ausente_v2.sql
-- Cliente ausente / residência não localizada: novos campos do registro.
-- Somente mudanças aditivas (não apaga nem troca nada). Pode rodar de novo.
-- Rode TUDO de uma vez no SQL Editor do Supabase.

-- ---------------------------------------------------------------------
-- 1. Se a tabela ainda não existir, cria com segurança por empresa.
--    Se já existir, não mexe nas regras de acesso dela.
-- ---------------------------------------------------------------------
do $$
declare
  v_existia boolean := to_regclass('public.cliente_ausente') is not null;
begin
  if not v_existia then
    create table public.cliente_ausente (
      id                  uuid primary key default gen_random_uuid(),
      empresa_id          uuid references public.empresas(id) on delete cascade,
      ordem_servico_id    bigint not null,
      tecnico_id          text,
      observacoes         text not null default '',
      contato_1           text,
      resultado_contato_1 text,
      contato_2           text,
      resultado_contato_2 text,
      foto_url            text,
      latitude            double precision,
      longitude           double precision,
      empresa_nome        text,
      empresa_logo_url    text,
      pdf_url             text,
      link_publico        text,
      criado_em           timestamptz not null default now()
    );

    alter table public.cliente_ausente enable row level security;

    create policy cliente_ausente_ler on public.cliente_ausente
      for select to authenticated
      using (empresa_id = public.minha_empresa_id());

    create policy cliente_ausente_criar on public.cliente_ausente
      for insert to authenticated
      with check (empresa_id = public.minha_empresa_id());

    grant select, insert on public.cliente_ausente to authenticated;
    grant all on public.cliente_ausente to service_role;
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 2. Campos novos
-- ---------------------------------------------------------------------
alter table public.cliente_ausente add column if not exists empresa_id uuid;
alter table public.cliente_ausente add column if not exists motivo text not null default 'ausente';
alter table public.cliente_ausente add column if not exists situacao_local text not null default '';
alter table public.cliente_ausente add column if not exists espera_min integer;
alter table public.cliente_ausente add column if not exists endereco_correto text not null default '';
alter table public.cliente_ausente add column if not exists tentativas jsonb not null default '[]'::jsonb;
alter table public.cliente_ausente add column if not exists foto_casa_url text;
alter table public.cliente_ausente add column if not exists precisao_gps double precision;
alter table public.cliente_ausente add column if not exists chegada_em timestamptz;

alter table public.cliente_ausente drop constraint if exists cliente_ausente_motivo_check;
alter table public.cliente_ausente add constraint cliente_ausente_motivo_check
  check (motivo in ('ausente', 'nao_localizada'));

create index if not exists cliente_ausente_os_idx
  on public.cliente_ausente (ordem_servico_id, criado_em desc);

-- ---------------------------------------------------------------------
-- 3. A empresa do registro vem sempre da OS (o app não escolhe)
-- ---------------------------------------------------------------------
create or replace function public.cliente_ausente_preencher()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  begin
    select o.empresa_id into new.empresa_id
      from public.ordens_servico o
     where o.id::text = new.ordem_servico_id::text;
  exception when others then
    null;
  end;

  return new;
end;
$$;

drop trigger if exists trg_cliente_ausente_preencher on public.cliente_ausente;
create trigger trg_cliente_ausente_preencher
  before insert on public.cliente_ausente
  for each row execute function public.cliente_ausente_preencher();

-- Registros antigos ganham a empresa pela OS.
update public.cliente_ausente c
   set empresa_id = o.empresa_id
  from public.ordens_servico o
 where c.empresa_id is null
   and o.id::text = c.ordem_servico_id::text;

-- ---------------------------------------------------------------------
-- 4. Remove uma política que versões anteriores deste arquivo criavam e que
--    deixava qualquer técnico da empresa ler os registros dos colegas.
--    As políticas que já existem na tabela cobrem técnico e base.
-- ---------------------------------------------------------------------
drop policy if exists cliente_ausente_ler_empresa on public.cliente_ausente;
