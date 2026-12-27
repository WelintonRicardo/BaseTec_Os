-- 69_um_aparelho_por_perfil.sql
-- Cada perfil (login) fica aberto em um aparelho por vez. Seguro para rodar
-- mais de uma vez. Rode ANTES de publicar a versão nova.

create table if not exists public.sessoes_perfil (
  user_id      uuid primary key references auth.users(id) on delete cascade,
  sessao       text,                          -- login em uso agora (null = saiu)
  aparelho_id  text,
  aparelho     text,                          -- "Navegador no Windows"
  iniciado_em  timestamptz not null default now(),
  visto_em     timestamptz not null default now(),
  encerradas   text[] not null default '{}'   -- logins que já foram desconectados
);

-- Ninguém lê nem grava direto: só pelas funções abaixo.
alter table public.sessoes_perfil enable row level security;
revoke all on public.sessoes_perfil from public, anon, authenticated;

-- Entrar. Devolve {"situacao": "ok" | "em_uso" | "encerrada", ...}
create or replace function public.sessao_entrar(
  p_aparelho_id text,
  p_aparelho    text,
  p_forcar      boolean default false
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_sid text := auth.jwt() ->> 'session_id';
  s public.sessoes_perfil%rowtype;
begin
  if v_uid is null then
    raise exception 'Faça login primeiro.' using errcode = '42501';
  end if;
  if coalesce(v_sid, '') = '' then
    return jsonb_build_object('situacao', 'ok', 'novo', false);
  end if;

  insert into public.sessoes_perfil (user_id) values (v_uid)
  on conflict (user_id) do nothing;

  -- Trava a linha: dois logins no mesmo instante são tratados um por vez.
  select * into s from public.sessoes_perfil where user_id = v_uid for update;

  if v_sid = any (s.encerradas) then
    return jsonb_build_object('situacao', 'encerrada', 'aparelho', s.aparelho);
  end if;

  if s.sessao = v_sid then
    update public.sessoes_perfil set visto_em = now() where user_id = v_uid;
    return jsonb_build_object('situacao', 'ok', 'novo', false);
  end if;

  -- Outro login aberto. Não pergunta se é o mesmo aparelho ou se o outro
  -- está sumido há mais de 12 horas.
  if s.sessao is not null
     and not coalesce(p_forcar, false)
     and s.aparelho_id is distinct from p_aparelho_id
     and s.visto_em > now() - interval '12 hours' then
    return jsonb_build_object(
      'situacao', 'em_uso',
      'aparelho', s.aparelho,
      'segundos', greatest(0, extract(epoch from now() - s.visto_em))::int
    );
  end if;

  update public.sessoes_perfil
     set sessao      = v_sid,
         aparelho_id = left(p_aparelho_id, 80),
         aparelho    = left(p_aparelho, 80),
         iniciado_em = now(),
         visto_em    = now(),
         encerradas  = case when s.sessao is null then s.encerradas
                            else (array_prepend(s.sessao, s.encerradas))[1:50] end
   where user_id = v_uid;

  return jsonb_build_object('situacao', 'ok', 'novo', true);
end $$;

-- Sinal a cada 30 segundos. false = este login foi desconectado.
create or replace function public.sessao_sinal() returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_sid text := auth.jwt() ->> 'session_id';
begin
  if v_uid is null or coalesce(v_sid, '') = '' then return true; end if;

  update public.sessoes_perfil set visto_em = now()
   where user_id = v_uid and sessao = v_sid;
  if found then return true; end if;

  return not exists (
    select 1 from public.sessoes_perfil
     where user_id = v_uid and v_sid = any (encerradas)
  );
end $$;

-- Botão Sair: libera o perfil para outro aparelho entrar sem aviso.
create or replace function public.sessao_sair() returns void
language sql
security definer
set search_path = ''
as $$
  update public.sessoes_perfil
     set sessao = null, visto_em = now()
   where user_id = auth.uid()
     and sessao = auth.jwt() ->> 'session_id';
$$;

revoke all on function public.sessao_entrar(text, text, boolean) from public, anon;
revoke all on function public.sessao_sinal() from public, anon;
revoke all on function public.sessao_sair()  from public, anon;
grant execute on function public.sessao_entrar(text, text, boolean) to authenticated;
grant execute on function public.sessao_sinal() to authenticated;
grant execute on function public.sessao_sair()  to authenticated;

-- DESFAZER (se algum dia precisar; o sistema volta a aceitar vários aparelhos):
-- drop function if exists public.sessao_entrar(text, text, boolean);
-- drop function if exists public.sessao_sinal();
-- drop function if exists public.sessao_sair();
-- drop table if exists public.sessoes_perfil;
