-- 33_lista_espera.sql
-- Lista de espera do pré-lançamento (site basetecos.com.br).
-- Quem grava é a Edge Function "lista-espera" (service role). Ninguém acessa
-- a tabela direto pelo app ou pelo site: RLS ligado e sem nenhuma policy.
-- Para consultar, use o SQL Editor do Supabase (ou a função abaixo, só gestor).

create table if not exists public.lista_espera (
  id          uuid primary key default gen_random_uuid(),
  criado_em   timestamptz not null default now(),
  empresa     text not null check (char_length(empresa) between 2 and 120),
  nome        text not null check (char_length(nome) between 2 and 120),
  whatsapp    text not null check (char_length(whatsapp) between 10 and 13),
  tecnicos    text,
  ip_hash     text,
  origem      text not null default 'site',
  contatado   boolean not null default false,
  observacao  text
);

-- Um mesmo WhatsApp entra uma vez só.
create unique index if not exists lista_espera_whatsapp_uk
  on public.lista_espera (whatsapp);

create index if not exists lista_espera_criado_em_idx
  on public.lista_espera (criado_em desc);

alter table public.lista_espera enable row level security;

revoke all on public.lista_espera from anon, authenticated;
grant all on public.lista_espera to service_role;

-- Consulta para o gestor da BaseTec (acesso GESTOR/ADMIN/ADM da própria empresa).
create or replace function public.listar_lista_espera()
returns setof public.lista_espera
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or not public.sou_gestor() then
    raise exception 'Sem permissão.';
  end if;

  return query select * from public.lista_espera order by criado_em desc;
end;
$$;

revoke all on function public.listar_lista_espera() from public, anon;
grant execute on function public.listar_lista_espera() to authenticated;
