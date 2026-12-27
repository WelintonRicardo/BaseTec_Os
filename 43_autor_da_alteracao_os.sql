-- 43_autor_da_alteracao_os.sql
-- Grava QUEM mexeu em cada OS (base ou técnico), para que:
--   * a base só seja avisada (som + caixa) quando o TÉCNICO mudar algo;
--   * o técnico seja avisado quando a BASE mudar algo nas OS dele.
-- Rode uma vez no SQL Editor (pode repetir sem problema).

alter table public.ordens_servico
  add column if not exists ultima_alteracao_por uuid,
  add column if not exists ultima_alteracao_papel text;

create or replace function public.os_registrar_autor()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_papel text;
begin
  if v_uid is null then
    v_papel := 'sistema';
  elsif exists (
    select 1 from public.perfis p
     where (p.id = v_uid or to_jsonb(p)->>'user_id' = v_uid::text)
       and upper(coalesce(p.acesso, '')) in ('GESTOR', 'ADMINISTRADOR', 'ADMIN', 'ADM')
  ) then
    v_papel := 'base';
  elsif exists (select 1 from public.tecnicos t where t.user_id = v_uid) then
    v_papel := 'tecnico';
  else
    v_papel := 'base';
  end if;

  new.ultima_alteracao_por := v_uid;
  new.ultima_alteracao_papel := v_papel;
  return new;
end;
$$;

drop trigger if exists trg_os_registrar_autor on public.ordens_servico;
create trigger trg_os_registrar_autor
  before insert or update on public.ordens_servico
  for each row execute function public.os_registrar_autor();
