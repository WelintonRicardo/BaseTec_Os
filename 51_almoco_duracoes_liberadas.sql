-- 51_almoco_duracoes_liberadas.sql
-- Almoço do técnico: 90 min e 2 h só valem se o gestor liberar em
-- Configurações > Horário de funcionamento. Até 60 min é sempre permitido.
-- Rode DEPOIS do 50_almoco_tecnico.sql.

create table if not exists public.empresa_config_almoco (
  empresa_id    uuid primary key,
  liberar_90    boolean not null default false,
  liberar_120   boolean not null default false,
  atualizado_em timestamptz not null default now()
);

alter table public.empresa_config_almoco enable row level security;

drop policy if exists almoco_cfg_select on public.empresa_config_almoco;
create policy almoco_cfg_select on public.empresa_config_almoco
  for select to authenticated
  using (empresa_id = public.minha_empresa_id());

drop policy if exists almoco_cfg_insert on public.empresa_config_almoco;
create policy almoco_cfg_insert on public.empresa_config_almoco
  for insert to authenticated
  with check (empresa_id = public.minha_empresa_id() and public.sou_gestor());

drop policy if exists almoco_cfg_update on public.empresa_config_almoco;
create policy almoco_cfg_update on public.empresa_config_almoco
  for update to authenticated
  using (empresa_id = public.minha_empresa_id() and public.sou_gestor())
  with check (empresa_id = public.minha_empresa_id() and public.sou_gestor());

-- Regra: até 60 min sempre; até 90 min precisa de liberar_90; acima, de liberar_120.
create or replace function public._almoco_duracao_liberada(p_empresa uuid, p_min integer)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  c public.empresa_config_almoco;
begin
  if p_min <= 60 then return true; end if;

  select * into c from public.empresa_config_almoco where empresa_id = p_empresa;
  if not found then return false; end if;

  if p_min <= 90 then return c.liberar_90; end if;
  return c.liberar_120;
end;
$$;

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

  if not public._almoco_duracao_liberada(v_tec.empresa_id, v_dur) then
    return jsonb_build_object('sucesso', false, 'motivo', 'duracao_nao_liberada',
      'mensagem', 'Almoço de ' || v_dur || ' minutos não está liberado pela base. Escolha até 60 minutos.');
  end if;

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

  if not public._almoco_duracao_liberada(
       v_tec.empresa_id, round(extract(epoch from (v_fim - v_ini)) / 60)::int) then
    return jsonb_build_object('sucesso', false, 'motivo', 'duracao_nao_liberada',
      'mensagem', 'Esse tempo de almoço não está liberado pela base. Escolha até 60 minutos.');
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

grant execute on function public.iniciar_almoco(integer) to authenticated;
grant execute on function public.agendar_almoco(date, time, time) to authenticated;

-- DESFAZER:
-- drop function if exists public._almoco_duracao_liberada(uuid, integer);
-- drop table if exists public.empresa_config_almoco;
-- (e rode de novo o 50_almoco_tecnico.sql para voltar as funções)
