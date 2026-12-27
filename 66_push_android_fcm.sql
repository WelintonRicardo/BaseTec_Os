-- 66_push_android_fcm.sql
-- Push no APK (Android) com o app fechado, via Firebase Cloud Messaging.
-- Rode DEPOIS do 44_push_notificacoes.sql (que já cria o gatilho da OS).
-- O envio continua sendo feito pela função enviar-push (ela passa a mandar
-- também para os aparelhos Android guardados aqui).

create table if not exists public.push_fcm (
  token         text primary key,
  user_id       uuid not null,
  empresa_id    uuid,
  papel         text not null default 'base',
  plataforma    text not null default 'android',
  criado_em     timestamptz not null default now(),
  atualizado_em timestamptz not null default now()
);

create index if not exists push_fcm_empresa_papel_idx
  on public.push_fcm (empresa_id, papel);
create index if not exists push_fcm_user_idx
  on public.push_fcm (user_id);

alter table public.push_fcm enable row level security;
revoke all on table public.push_fcm from anon, authenticated;

-- O app cadastra o aparelho só por esta função.
create or replace function public.registrar_push_fcm(p_token text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid   uuid := auth.uid();
  v_emp   uuid;
  v_papel text;
begin
  if v_uid is null then
    raise exception 'Faça login para ativar as notificações.';
  end if;

  if coalesce(length(trim(p_token)), 0) < 20 then
    raise exception 'Código do aparelho inválido.';
  end if;

  v_emp := coalesce(
    public.minha_empresa_id(),
    (select t.empresa_id from public.tecnicos t where t.user_id = v_uid limit 1)
  );

  if exists (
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

  insert into public.push_fcm (token, user_id, empresa_id, papel)
  values (trim(p_token), v_uid, v_emp, v_papel)
  on conflict (token) do update
    set user_id = excluded.user_id,
        empresa_id = excluded.empresa_id,
        papel = excluded.papel,
        atualizado_em = now();
end;
$$;

create or replace function public.remover_push_fcm(p_token text)
returns void
language sql
security definer
set search_path = public
as $$
  delete from public.push_fcm
   where token = trim(p_token) and user_id = auth.uid();
$$;

revoke all on function public.registrar_push_fcm(text) from public, anon;
revoke all on function public.remover_push_fcm(text) from public, anon;
grant execute on function public.registrar_push_fcm(text) to authenticated;
grant execute on function public.remover_push_fcm(text) to authenticated;

-- Conferência (depois de testar):
-- select papel, empresa_id, atualizado_em from public.push_fcm;
