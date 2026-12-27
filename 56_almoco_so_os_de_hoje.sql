-- 56: o almoço só é bloqueado por OS "em execução" DE HOJE.
-- Antes, uma OS antiga que ficou presa em "em execução" (de outro dia)
-- impedia o técnico de almoçar mesmo sem atendimento em andamento.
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
     -- Só vale a OS de hoje: uma OS antiga que ficou "em execução" por engano
     -- não pode impedir o almoço (a base corrige o status dela).
     and o.janela_inicio_agendada >= ((v_hoje::timestamp) at time zone 'America/Sao_Paulo')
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
