-- 50 · Almoço do técnico (Etapa 1) - SOMENTE mudanças aditivas
-- Cria a tabela de almoços e 4 funções usadas pelo app do técnico.
-- Pode rodar mais de uma vez. No fim há o bloco DESFAZER (comentado).
--
-- Regras:
--  * Com OS EM EXECUÇÃO o técnico não inicia almoço.
--  * Se estiver EM DESLOCAMENTO, a OS volta para PENDENTE (o app encerra o GPS
--    e guarda o km) e o almoço guarda qual OS foi interrompida.
--  * A base enxerga os almoços da própria empresa (tempo real).

-- 0) Compara status sem se importar com maiúsculas, acento ou "_" ------------
create or replace function public._status_norm(p text)
returns text language sql immutable as $$
  select upper(translate(replace(coalesce(p, ''), '_', ' '),
    'ÇçÃãÕõÁáÉéÍíÓóÚúÂâÊêÔô', 'CcAaOoAaEeIiOoUuAaEeOo'))
$$;

-- 1) Tabela -----------------------------------------------------------------
create table if not exists public.almocos_tecnicos (
  id                  uuid primary key default gen_random_uuid(),
  empresa_id          uuid not null,
  tecnico_id          uuid not null,
  tecnico_nome        text,
  data                date not null,
  duracao_min         integer not null default 60 check (duracao_min between 5 and 240),
  inicio_previsto     timestamptz,
  fim_previsto        timestamptz,
  iniciado_em         timestamptz,
  finalizado_em       timestamptz,
  status              text not null default 'em_andamento'
                      check (status in ('agendado','em_andamento','concluido','cancelado')),
  os_interrompida_id  bigint,
  criado_em           timestamptz not null default now(),
  atualizado_em       timestamptz not null default now()
);

create index if not exists almocos_empresa_data_idx
  on public.almocos_tecnicos (empresa_id, data desc);
create index if not exists almocos_tecnico_status_idx
  on public.almocos_tecnicos (tecnico_id, status);

-- Um técnico só pode ter UM almoço em andamento.
create unique index if not exists ux_almoco_em_andamento_por_tecnico
  on public.almocos_tecnicos (tecnico_id) where status = 'em_andamento';

alter table public.almocos_tecnicos enable row level security;

drop policy if exists almocos_ler on public.almocos_tecnicos;
create policy almocos_ler on public.almocos_tecnicos
  for select to authenticated
  using (
    empresa_id = public.minha_empresa_id()
    or exists (select 1 from public.tecnicos t
                where t.user_id = auth.uid() and t.id = almocos_tecnicos.tecnico_id)
  );

-- Ninguém grava direto: só pelas funções abaixo.
revoke insert, update, delete on public.almocos_tecnicos from anon, authenticated;
grant select on public.almocos_tecnicos to authenticated;

-- Tempo real para a base.
do $$
begin
  if not exists (select 1 from pg_publication_tables
                  where pubname = 'supabase_realtime'
                    and schemaname = 'public' and tablename = 'almocos_tecnicos') then
    alter publication supabase_realtime add table public.almocos_tecnicos;
  end if;
end $$;

-- 2) Iniciar almoço -----------------------------------------------------------
create or replace function public.iniciar_almoco(p_duracao_min integer default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid   uuid := auth.uid();
  v_tec   record;
  v_alm   public.almocos_tecnicos;
  v_exec  record;
  v_desl  record;
  v_agora timestamptz := now();
  v_hoje  date := (now() at time zone 'America/Sao_Paulo')::date;
  v_dur   integer;
begin
  if v_uid is null then
    raise exception 'Faça login para iniciar o almoço.';
  end if;

  select t.id, t.empresa_id, t.nome into v_tec
    from public.tecnicos t where t.user_id = v_uid limit 1;

  if not found then
    return jsonb_build_object('sucesso', false, 'motivo', 'nao_e_tecnico',
      'mensagem', 'Somente técnicos podem iniciar o almoço.');
  end if;

  -- Já está em almoço: devolve o mesmo (não duplica).
  select * into v_alm from public.almocos_tecnicos
   where tecnico_id = v_tec.id and status = 'em_andamento' limit 1;
  if found then
    return jsonb_build_object('sucesso', true, 'ja_em_andamento', true,
      'almoco', to_jsonb(v_alm));
  end if;

  -- OS em execução: não pode.
  select o.id, o.numero_os into v_exec
    from public.ordens_servico o
   where o.tecnico_id = v_tec.id
     and coalesce(o.deletado, false) = false
     and public._status_norm(o.status) = 'EM EXECUCAO'
   limit 1;
  if found then
    return jsonb_build_object('sucesso', false, 'motivo', 'os_em_execucao',
      'numero_os', v_exec.numero_os,
      'mensagem', 'Você está com a OS ' || coalesce(v_exec.numero_os, '') ||
                  ' em atendimento. Conclua ou pause o atendimento para almoçar.');
  end if;

  -- Almoço agendado de hoje: usa a duração dele, se o app não mandou outra.
  select * into v_alm from public.almocos_tecnicos
   where tecnico_id = v_tec.id and status = 'agendado' and data = v_hoje
   order by criado_em desc limit 1;

  v_dur := greatest(5, least(240, coalesce(p_duracao_min, v_alm.duracao_min, 60)));

  -- Em deslocamento: a OS volta para PENDENTE (o app encerra o GPS e guarda o km).
  select o.id, o.numero_os into v_desl
    from public.ordens_servico o
   where o.tecnico_id = v_tec.id
     and coalesce(o.deletado, false) = false
     and public._status_norm(o.status) = 'EM DESLOCAMENTO'
   order by o.id desc limit 1;

  if found then
    update public.ordens_servico set status = 'PENDENTE' where id = v_desl.id;
  end if;

  if v_alm.id is not null then
    update public.almocos_tecnicos
       set status = 'em_andamento', duracao_min = v_dur,
           iniciado_em = v_agora,
           fim_previsto = v_agora + make_interval(mins => v_dur),
           os_interrompida_id = v_desl.id,
           tecnico_nome = v_tec.nome,
           atualizado_em = v_agora
     where id = v_alm.id
     returning * into v_alm;
  else
    insert into public.almocos_tecnicos
      (empresa_id, tecnico_id, tecnico_nome, data, duracao_min, inicio_previsto,
       fim_previsto, iniciado_em, status, os_interrompida_id)
    values
      (v_tec.empresa_id, v_tec.id, v_tec.nome, v_hoje, v_dur, v_agora,
       v_agora + make_interval(mins => v_dur), v_agora, 'em_andamento', v_desl.id)
    returning * into v_alm;
  end if;

  return jsonb_build_object(
    'sucesso', true,
    'almoco', to_jsonb(v_alm),
    'os_interrompida', case when v_desl.id is null then null
      else jsonb_build_object('id', v_desl.id, 'numero_os', v_desl.numero_os) end
  );
end;
$$;

-- 3) Finalizar almoço ---------------------------------------------------------
create or replace function public.finalizar_almoco()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_tec record;
  v_alm public.almocos_tecnicos;
  v_os_id  bigint;
  v_os_num text;
begin
  if v_uid is null then
    raise exception 'Faça login.';
  end if;

  select t.id into v_tec from public.tecnicos t where t.user_id = v_uid limit 1;
  if not found then
    return jsonb_build_object('sucesso', false, 'motivo', 'nao_e_tecnico');
  end if;

  update public.almocos_tecnicos
     set status = 'concluido', finalizado_em = now(), atualizado_em = now()
   where tecnico_id = v_tec.id and status = 'em_andamento'
   returning * into v_alm;

  if v_alm.id is null then
    return jsonb_build_object('sucesso', true, 'sem_almoco_em_andamento', true);
  end if;

  -- A OS interrompida só é oferecida de volta se continua pendente e é dele.
  if v_alm.os_interrompida_id is not null then
    select o.id, o.numero_os into v_os_id, v_os_num
      from public.ordens_servico o
     where o.id = v_alm.os_interrompida_id
       and o.tecnico_id = v_tec.id
       and coalesce(o.deletado, false) = false
       and public._status_norm(o.status) = 'PENDENTE';
  end if;

  return jsonb_build_object(
    'sucesso', true,
    'almoco', to_jsonb(v_alm),
    'os_para_retomar', case when v_os_id is null then null
      else jsonb_build_object('id', v_os_id, 'numero_os', v_os_num) end
  );
end;
$$;

-- 4) Agendar almoço (um por dia; agendar de novo troca o anterior) -------------
create or replace function public.agendar_almoco(p_data date, p_inicio time, p_fim time)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_tec record;
  v_alm public.almocos_tecnicos;
  v_ini timestamptz;
  v_fim timestamptz;
begin
  if v_uid is null then raise exception 'Faça login.'; end if;

  select t.id, t.empresa_id, t.nome into v_tec
    from public.tecnicos t where t.user_id = v_uid limit 1;
  if not found then
    return jsonb_build_object('sucesso', false, 'mensagem', 'Somente técnicos agendam almoço.');
  end if;

  if p_data is null or p_inicio is null or p_fim is null or p_fim <= p_inicio then
    return jsonb_build_object('sucesso', false,
      'mensagem', 'Confira a data e os horários: o término precisa ser depois do início.');
  end if;

  v_ini := (p_data + p_inicio) at time zone 'America/Sao_Paulo';
  v_fim := (p_data + p_fim)    at time zone 'America/Sao_Paulo';

  if extract(epoch from (v_fim - v_ini)) / 60 > 240 then
    return jsonb_build_object('sucesso', false, 'mensagem', 'O almoço pode ter no máximo 4 horas.');
  end if;

  delete from public.almocos_tecnicos
   where tecnico_id = v_tec.id and status = 'agendado' and data = p_data;

  insert into public.almocos_tecnicos
    (empresa_id, tecnico_id, tecnico_nome, data, duracao_min, inicio_previsto, fim_previsto, status)
  values
    (v_tec.empresa_id, v_tec.id, v_tec.nome, p_data,
     greatest(5, round(extract(epoch from (v_fim - v_ini)) / 60)::int),
     v_ini, v_fim, 'agendado')
  returning * into v_alm;

  return jsonb_build_object('sucesso', true, 'almoco', to_jsonb(v_alm));
end;
$$;

-- 5) Cancelar almoço agendado ---------------------------------------------------
create or replace function public.cancelar_almoco_agendado(p_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.almocos_tecnicos a
     set status = 'cancelado', atualizado_em = now()
   where a.id = p_id and a.status = 'agendado'
     and exists (select 1 from public.tecnicos t
                  where t.user_id = auth.uid() and t.id = a.tecnico_id);
  return jsonb_build_object('sucesso', true);
end;
$$;

revoke all on function public.iniciar_almoco(integer) from public, anon;
revoke all on function public.finalizar_almoco() from public, anon;
revoke all on function public.agendar_almoco(date, time, time) from public, anon;
revoke all on function public.cancelar_almoco_agendado(uuid) from public, anon;
grant execute on function public.iniciar_almoco(integer) to authenticated;
grant execute on function public.finalizar_almoco() to authenticated;
grant execute on function public.agendar_almoco(date, time, time) to authenticated;
grant execute on function public.cancelar_almoco_agendado(uuid) to authenticated;

-- DESFAZER (se precisar):
-- drop function if exists public.cancelar_almoco_agendado(uuid);
-- drop function if exists public.agendar_almoco(date, time, time);
-- drop function if exists public.finalizar_almoco();
-- drop function if exists public.iniciar_almoco(integer);
-- drop table if exists public.almocos_tecnicos;
-- drop function if exists public._status_norm(text);
