-- 44_push_notificacoes.sql
-- Notificações push (funcionam com o app fechado e o celular bloqueado).
--  * A base recebe push quando o TÉCNICO muda uma OS.
--  * O técnico recebe push quando a BASE muda uma OS dele.
--
-- ANTES DE RODAR:
--  1. Rode o 43_autor_da_alteracao_os.sql (grava quem mexeu na OS).
--  2. Publique a função:  npx supabase functions deploy enviar-push --no-verify-jwt --project-ref keskfeosicebeewcowwg
--  3. No painel do Supabase (Edge Functions > Secrets) cadastre
--     VAPID_PUBLIC_KEY e VAPID_PRIVATE_KEY (veja gerar_vapid.ps1) e confirme que
--     CRON_SECRET já existe.
--  4. Troque COLE_AQUI_A_MESMA_SENHA abaixo pela MESMA senha do CRON_SECRET e
--     rode este arquivo no SQL Editor. NÃO cole a senha no chat.
--
-- Para parar o envio:  drop trigger if exists trg_os_enviar_push on public.ordens_servico;

create extension if not exists pg_net;

-- ---------------------------------------------------------------------
-- Segredo usado pelo banco para chamar a função (ninguém do app lê isto)
-- ---------------------------------------------------------------------
create table if not exists public.app_segredos (
  nome  text primary key,
  valor text not null
);
alter table public.app_segredos enable row level security;
revoke all on table public.app_segredos from anon, authenticated;

insert into public.app_segredos (nome, valor)
values ('cron_secret', 'COLE_AQUI_A_MESMA_SENHA')
on conflict (nome) do update set valor = excluded.valor;

-- ---------------------------------------------------------------------
-- Aparelhos inscritos para receber push
-- ---------------------------------------------------------------------
create table if not exists public.push_inscricoes (
  endpoint      text primary key,
  user_id       uuid not null,
  empresa_id    uuid,
  papel         text not null default 'base',
  p256dh        text not null,
  auth          text not null,
  criado_em     timestamptz not null default now(),
  atualizado_em timestamptz not null default now()
);

create index if not exists push_inscricoes_empresa_papel_idx
  on public.push_inscricoes (empresa_id, papel);
create index if not exists push_inscricoes_user_idx
  on public.push_inscricoes (user_id);

alter table public.push_inscricoes enable row level security;
revoke all on table public.push_inscricoes from anon, authenticated;

-- O app cadastra o aparelho só por esta função.
create or replace function public.registrar_push(
  p_endpoint text,
  p_p256dh   text,
  p_auth     text
)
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

  if coalesce(p_endpoint, '') = '' or coalesce(p_p256dh, '') = ''
     or coalesce(p_auth, '') = '' then
    raise exception 'Dados da inscrição incompletos.';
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

  insert into public.push_inscricoes
    (endpoint, user_id, empresa_id, papel, p256dh, auth)
  values
    (p_endpoint, v_uid, v_emp, v_papel, p_p256dh, p_auth)
  on conflict (endpoint) do update
    set user_id = excluded.user_id,
        empresa_id = excluded.empresa_id,
        papel = excluded.papel,
        p256dh = excluded.p256dh,
        auth = excluded.auth,
        atualizado_em = now();
end;
$$;

create or replace function public.remover_push(p_endpoint text)
returns void
language sql
security definer
set search_path = public
as $$
  delete from public.push_inscricoes
   where endpoint = p_endpoint and user_id = auth.uid();
$$;

revoke all on function public.registrar_push(text, text, text) from public, anon;
revoke all on function public.remover_push(text) from public, anon;
grant execute on function public.registrar_push(text, text, text) to authenticated;
grant execute on function public.remover_push(text) to authenticated;

-- ---------------------------------------------------------------------
-- Dispara o envio quando uma OS muda de verdade
-- ---------------------------------------------------------------------
create or replace function public.os_enviar_push()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_seg   text;
  v_mudou boolean := false;
begin
  if tg_op = 'INSERT' then
    v_mudou := true;
  else
    v_mudou :=
         new.status is distinct from old.status
      or new.tecnico_id is distinct from old.tecnico_id
      or new.janela_inicio_agendada is distinct from old.janela_inicio_agendada
      or coalesce(new.deletado, false) is distinct from coalesce(old.deletado, false);
  end if;

  if not v_mudou then
    return new;
  end if;

  select valor into v_seg from public.app_segredos where nome = 'cron_secret';

  if v_seg is null or v_seg like 'COLE_AQUI%' then
    return new;
  end if;

  -- Falha no envio nunca pode impedir a alteração da OS.
  begin
    perform net.http_post(
      url := 'https://keskfeosicebeewcowwg.supabase.co/functions/v1/enviar-push',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-cron-secret', v_seg
      ),
      body := jsonb_build_object(
        'os_id', new.id,
        'evento', tg_op,
        'status_antes', case when tg_op = 'UPDATE' then old.status end,
        'janela_antes', case when tg_op = 'UPDATE' then old.janela_inicio_agendada end,
        'tecnico_antes', case when tg_op = 'UPDATE' then old.tecnico_id end
      ),
      timeout_milliseconds := 8000
    );
  exception when others then
    null;
  end;

  return new;
end;
$$;

drop trigger if exists trg_os_enviar_push on public.ordens_servico;
create trigger trg_os_enviar_push
  after insert or update on public.ordens_servico
  for each row execute function public.os_enviar_push();

-- Conferência (depois de testar):
-- select id, status_code, content from net._http_response order by created desc limit 5;
-- select endpoint, papel, empresa_id, atualizado_em from public.push_inscricoes;
