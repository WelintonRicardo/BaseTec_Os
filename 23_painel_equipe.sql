-- 23_painel_equipe.sql  —  Painel da equipe (somente o gestor vê)
-- * sessoes_trabalho: quando e de onde cada funcionário entrou e saiu.
--   Guardadas por 90 dias e apagadas automaticamente.
-- * funcionarios_desligados: quem foi desligado (login bloqueado pela
--   função gerenciar-usuario; o histórico de OS é mantido).
-- Seguro para rodar mais de uma vez.

create table if not exists public.sessoes_trabalho (
  id               uuid primary key default gen_random_uuid(),
  empresa_id       uuid not null,
  user_id          uuid not null,
  nome             text,
  papel            text not null check (papel in ('tecnico', 'administrador')),
  dispositivo      text,
  login_em         timestamptz not null default now(),
  login_lat        double precision,
  login_lng        double precision,
  login_precisao_m double precision,
  ultimo_sinal_em  timestamptz not null default now(),
  ultimo_lat       double precision,
  ultimo_lng       double precision,
  logout_em        timestamptz,
  logout_lat       double precision,
  logout_lng       double precision,
  motivo_fim       text check (motivo_fim in ('logout', 'inatividade'))
);

create index if not exists sessoes_trabalho_empresa_idx
  on public.sessoes_trabalho (empresa_id, login_em desc);
create index if not exists sessoes_trabalho_usuario_idx
  on public.sessoes_trabalho (user_id, login_em desc);

alter table public.sessoes_trabalho enable row level security;

drop policy if exists sessoes_gestor_le on public.sessoes_trabalho;
create policy sessoes_gestor_le on public.sessoes_trabalho
  for select to authenticated
  using (empresa_id = public.minha_empresa_id() and public.sou_gestor());

drop policy if exists sessoes_proprias_le on public.sessoes_trabalho;
create policy sessoes_proprias_le on public.sessoes_trabalho
  for select to authenticated
  using (user_id = auth.uid());

-- Ninguém grava direto: só pelas funções abaixo.
revoke all on public.sessoes_trabalho from anon, authenticated;
grant select on public.sessoes_trabalho to authenticated;

create table if not exists public.funcionarios_desligados (
  user_id       uuid primary key,
  empresa_id    uuid not null,
  nome          text,
  papel         text,
  desligado_em  timestamptz not null default now(),
  motivo        text,
  desligado_por uuid
);

alter table public.funcionarios_desligados enable row level security;

drop policy if exists desligados_gestor_le on public.funcionarios_desligados;
create policy desligados_gestor_le on public.funcionarios_desligados
  for select to authenticated
  using (empresa_id = public.minha_empresa_id() and public.sou_gestor());

revoke all on public.funcionarios_desligados from anon, authenticated;
grant select on public.funcionarios_desligados to authenticated;

-- ---------------------------------------------------------------------
-- Entrada
-- ---------------------------------------------------------------------
create or replace function public.iniciar_sessao_trabalho(
  p_lat double precision default null,
  p_lng double precision default null,
  p_precisao double precision default null,
  p_dispositivo text default null
) returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid   uuid := auth.uid();
  v_emp   uuid;
  v_papel text;
  v_nome  text;
  v_acesso text;
  v_id    uuid;
begin
  if v_uid is null then
    raise exception 'Não autenticado.';
  end if;

  if exists (select 1 from public.funcionarios_desligados where user_id = v_uid) then
    return null;
  end if;

  select t.empresa_id, t.nome into v_emp, v_nome
    from public.tecnicos t
   where t.user_id = v_uid
   limit 1;

  if found then
    v_papel := 'tecnico';
  else
    select p.empresa_id, upper(coalesce(p.acesso, '')) into v_emp, v_acesso
      from public.perfis p
     where p.id = v_uid or p.user_id = v_uid
     limit 1;

    if v_emp is null or v_acesso <> 'ADMINISTRADOR' then
      return null; -- o gestor (dono) não é monitorado
    end if;

    v_papel := 'administrador';

    select coalesce(u.raw_user_meta_data ->> 'nome', u.email) into v_nome
      from auth.users u where u.id = v_uid;
  end if;

  -- Sessões anteriores que ficaram abertas terminam no último sinal.
  update public.sessoes_trabalho
     set logout_em = ultimo_sinal_em,
         motivo_fim = 'inatividade'
   where user_id = v_uid and logout_em is null;

  -- Retenção: 90 dias.
  delete from public.sessoes_trabalho
   where empresa_id = v_emp and login_em < now() - interval '90 days';

  insert into public.sessoes_trabalho
    (empresa_id, user_id, nome, papel, dispositivo,
     login_lat, login_lng, login_precisao_m, ultimo_lat, ultimo_lng)
  values
    (v_emp, v_uid, v_nome, v_papel, left(p_dispositivo, 40),
     p_lat, p_lng, p_precisao, p_lat, p_lng)
  returning id into v_id;

  return v_id;
end;
$$;

-- ---------------------------------------------------------------------
-- Sinal de vida (a cada poucos minutos com o app aberto)
-- ---------------------------------------------------------------------
create or replace function public.sinal_sessao_trabalho(
  p_id uuid,
  p_lat double precision default null,
  p_lng double precision default null
) returns void
language sql
security definer
set search_path = public
as $$
  update public.sessoes_trabalho
     set ultimo_sinal_em = now(),
         ultimo_lat = coalesce(p_lat, ultimo_lat),
         ultimo_lng = coalesce(p_lng, ultimo_lng)
   where id = p_id and user_id = auth.uid() and logout_em is null;
$$;

-- ---------------------------------------------------------------------
-- Saída
-- ---------------------------------------------------------------------
create or replace function public.encerrar_sessao_trabalho(
  p_id uuid,
  p_lat double precision default null,
  p_lng double precision default null
) returns void
language sql
security definer
set search_path = public
as $$
  update public.sessoes_trabalho
     set logout_em = now(),
         ultimo_sinal_em = now(),
         logout_lat = p_lat,
         logout_lng = p_lng,
         motivo_fim = 'logout'
   where id = p_id and user_id = auth.uid() and logout_em is null;
$$;

revoke all on function public.iniciar_sessao_trabalho(double precision, double precision, double precision, text) from public, anon;
revoke all on function public.sinal_sessao_trabalho(uuid, double precision, double precision) from public, anon;
revoke all on function public.encerrar_sessao_trabalho(uuid, double precision, double precision) from public, anon;
grant execute on function public.iniciar_sessao_trabalho(double precision, double precision, double precision, text) to authenticated;
grant execute on function public.sinal_sessao_trabalho(uuid, double precision, double precision) to authenticated;
grant execute on function public.encerrar_sessao_trabalho(uuid, double precision, double precision) to authenticated;

-- ---------------------------------------------------------------------
-- Não permite atribuir OS a técnico desligado
-- ---------------------------------------------------------------------
create or replace function public.bloquear_os_tecnico_desligado()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.tecnico_id is null then
    return new;
  end if;

  if tg_op = 'UPDATE' and new.tecnico_id is not distinct from old.tecnico_id then
    return new;
  end if;

  if exists (
    select 1
      from public.tecnicos t
      join public.funcionarios_desligados d on d.user_id = t.user_id
     where t.id::text = new.tecnico_id::text
  ) then
    raise exception 'Este técnico foi desligado e não pode receber novas OS.'
      using errcode = 'P0001';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_os_tecnico_desligado on public.ordens_servico;
create trigger trg_os_tecnico_desligado
  before insert or update of tecnico_id on public.ordens_servico
  for each row execute function public.bloquear_os_tecnico_desligado();
