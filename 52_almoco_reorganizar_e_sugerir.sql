-- 52_almoco_reorganizar_e_sugerir.sql
-- Etapa 2 do almoço: quando o técnico inicia o almoço,
--  1) as OS pendentes dele no dia têm a previsão de chegada empurrada se o almoço atrasar;
--  2) se a empresa tem 2+ técnicos ativos e alguma OS passar do fim da janela do cliente,
--     procura outro técnico com horário livre e cria uma SUGESTÃO para a base aprovar.
-- Nada é trocado sozinho: só a base aprova (decidir_sugestao_remanejamento).
-- Rode DEPOIS dos SQL 50 e 51. Pode rodar mais de uma vez.

-- 0) Auxiliares ----------------------------------------------------------------
create or replace function public._km_estrada_aprox(
  lat1 double precision, lng1 double precision,
  lat2 double precision, lng2 double precision)
returns double precision
language sql immutable
as $$
  select case when lat1 is null or lng1 is null or lat2 is null or lng2 is null then null
    else 1.25 * 2 * 6371 * asin(least(1, sqrt(
           power(sin(radians(lat2 - lat1) / 2), 2) +
           cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)))) end;
$$;

-- 1) Sugestões de remanejamento -------------------------------------------------
create table if not exists public.sugestoes_remanejamento (
  id                uuid primary key default gen_random_uuid(),
  empresa_id        uuid not null,
  almoco_id         uuid,
  os_id             bigint not null,
  numero_os         text,
  cliente           text,
  de_tecnico_id     uuid not null,
  de_tecnico_nome   text,
  para_tecnico_id   uuid not null,
  para_tecnico_nome text,
  chegada_atual     timestamptz,   -- chegada prevista do técnico que foi almoçar (já atrasada)
  janela_fim        timestamptz,
  nova_chegada      timestamptz,   -- chegada estimada com o outro técnico
  tempo_min         integer not null default 60,
  motivo            text,
  status            text not null default 'pendente'
                    check (status in ('pendente','aprovada','recusada','expirada')),
  criado_em         timestamptz not null default now(),
  decidido_em       timestamptz,
  decidido_por      uuid
);

create index if not exists ix_sugestoes_remanej_empresa on public.sugestoes_remanejamento (empresa_id, status);
create unique index if not exists ux_sugestoes_remanej_os_pendente
  on public.sugestoes_remanejamento (os_id) where status = 'pendente';

alter table public.sugestoes_remanejamento enable row level security;
drop policy if exists sugestoes_remanej_select on public.sugestoes_remanejamento;
create policy sugestoes_remanej_select on public.sugestoes_remanejamento
  for select to authenticated
  using (empresa_id = public.minha_empresa_id() and public.sou_gestor());
revoke insert, update, delete on public.sugestoes_remanejamento from anon, authenticated;
grant select on public.sugestoes_remanejamento to authenticated;

do $$
begin
  if not exists (select 1 from pg_publication_tables
                  where pubname = 'supabase_realtime' and schemaname = 'public'
                    and tablename = 'sugestoes_remanejamento') then
    alter publication supabase_realtime add table public.sugestoes_remanejamento;
  end if;
end $$;

-- 2) Esse técnico consegue atender a OS dentro da janela do cliente? -------------
-- Devolve {ok, chegada, deslocamento_min, qtd_os} (estimativa: reta x1,25 a 30 km/h,
-- igual ao cálculo de rota atual; não usa o provedor de rotas).
create or replace function public._tecnico_encaixa_os(p_tecnico uuid, p_os_id bigint)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  o        public.ordens_servico;
  v_dia    date;
  v_tempo  integer;
  v_tr     integer := 30;
  v_dist   double precision;
  v_qtd    integer;
  v_max    integer;
  v_ini    timestamptz;
  v_fim    timestamptz;
  v_s      timestamptz;
  v_livre  boolean;
begin
  select * into o from public.ordens_servico where id = p_os_id;
  if not found or o.janela_inicio_agendada is null or o.janela_fim_agendada is null then
    return jsonb_build_object('ok', false);
  end if;

  v_dia   := (o.janela_inicio_agendada at time zone 'America/Sao_Paulo')::date;
  v_tempo := coalesce(nullif(o.tempo_estimado_minutos, 0), 60);

  -- Limite de OS por dia do técnico (Configurações > Regras de OS).
  select r.max_os_dia_tecnico into v_max
    from public.empresa_regras_os r where r.empresa_id = o.empresa_id;

  select count(*) into v_qtd
    from public.ordens_servico x
   where x.tecnico_id = p_tecnico
     and coalesce(x.deletado, false) = false
     and x.janela_inicio_agendada is not null
     and (x.janela_inicio_agendada at time zone 'America/Sao_Paulo')::date = v_dia
     and public._status_norm(x.status) in
         ('PENDENTE','GARANTIA','RETORNO','RETORNO CONCLUSAO','EM DESLOCAMENTO','EM EXECUCAO');

  if v_max is not null and v_qtd >= v_max then
    return jsonb_build_object('ok', false, 'motivo', 'limite_dia');
  end if;

  -- Deslocamento estimado até a OS mais próxima dele no dia.
  select min(public._km_estrada_aprox(o.latitude_local, o.longitude_local, x.latitude_local, x.longitude_local))
    into v_dist
    from public.ordens_servico x
   where x.tecnico_id = p_tecnico
     and coalesce(x.deletado, false) = false
     and x.janela_inicio_agendada is not null
     and (x.janela_inicio_agendada at time zone 'America/Sao_Paulo')::date = v_dia;

  if v_dist is not null then
    v_tr := least(45, greatest(10, ceil(v_dist / 30.0 * 60)::int));
  end if;

  v_ini := greatest(o.janela_inicio_agendada, now() + interval '10 minutes');
  v_fim := o.janela_fim_agendada;

  for v_s in select g from generate_series(v_ini, v_fim, interval '10 minutes') g loop
    select not exists (
      select 1 from (
        select coalesce(x.previsao_chegada, x.janela_inicio_agendada) as ini,
               greatest(
                 coalesce(x.previsao_fim_atendimento,
                          coalesce(x.previsao_chegada, x.janela_inicio_agendada)
                          + make_interval(mins => coalesce(nullif(x.tempo_estimado_minutos, 0), 60) + 10)),
                 case when public._status_norm(x.status) in ('EM EXECUCAO','EM DESLOCAMENTO')
                      then now() else '-infinity'::timestamptz end) as fim
          from public.ordens_servico x
         where x.tecnico_id = p_tecnico and x.id <> p_os_id
           and coalesce(x.deletado, false) = false
           and x.janela_inicio_agendada is not null
           and (x.janela_inicio_agendada at time zone 'America/Sao_Paulo')::date = v_dia
           and public._status_norm(x.status) in
               ('PENDENTE','GARANTIA','RETORNO','RETORNO CONCLUSAO','EM DESLOCAMENTO','EM EXECUCAO')
        union all
        select coalesce(a.iniciado_em, a.inicio_previsto), a.fim_previsto
          from public.almocos_tecnicos a
         where a.tecnico_id = p_tecnico and a.status in ('agendado','em_andamento') and a.data = v_dia
        union all
        select s.nova_chegada, s.nova_chegada + make_interval(mins => s.tempo_min + 10)
          from public.sugestoes_remanejamento s
         where s.para_tecnico_id = p_tecnico and s.status = 'pendente' and s.os_id <> p_os_id
      ) b
      where b.ini is not null and b.fim is not null
        and b.ini - make_interval(mins => v_tr) < v_s + make_interval(mins => v_tempo + 10)
        and b.fim + make_interval(mins => v_tr) > v_s
    ) into v_livre;

    if v_livre then
      return jsonb_build_object('ok', true, 'chegada', v_s, 'deslocamento_min', v_tr, 'qtd_os', v_qtd);
    end if;
  end loop;

  return jsonb_build_object('ok', false, 'motivo', 'sem_horario');
end;
$$;

-- 3) Análise completa quando o almoço começa --------------------------------------
create or replace function public._analisar_almoco(p_almoco_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  a        public.almocos_tecnicos;
  r        record;
  c        record;
  v_dia    date;
  v_livre  timestamptz;
  v_nova   timestamptz;
  v_tempo  integer;
  v_ativos integer;
  v_estouram bigint[] := '{}';
  v_reorg  integer := 0;
  v_sug    integer := 0;
  v_os     bigint;
  v_melhor jsonb;
  v_cand   jsonb;
  v_melhor_id uuid;
  v_melhor_nome text;
  v_melhor_tr integer;
  v_melhor_qtd integer;
begin
  select * into a from public.almocos_tecnicos where id = p_almoco_id;
  if not found or a.status <> 'em_andamento' or a.fim_previsto is null then
    return jsonb_build_object('feito', false);
  end if;

  v_dia   := (a.fim_previsto at time zone 'America/Sao_Paulo')::date;
  v_livre := a.fim_previsto;

  -- Passo 1: reorganiza a previsão das OS restantes do técnico no dia.
  for r in
    select o.*
      from public.ordens_servico o
     where o.tecnico_id = a.tecnico_id
       and coalesce(o.deletado, false) = false
       and o.janela_inicio_agendada is not null
       and (o.janela_inicio_agendada at time zone 'America/Sao_Paulo')::date = v_dia
       and public._status_norm(o.status) in ('PENDENTE','GARANTIA','RETORNO','RETORNO CONCLUSAO')
     order by o.ordem_rota nulls last, o.previsao_chegada nulls last, o.janela_inicio_agendada, o.id
  loop
    v_tempo := coalesce(nullif(r.tempo_estimado_minutos, 0), 60);

    v_nova := greatest(
      coalesce(r.previsao_chegada, r.janela_inicio_agendada),
      greatest(v_livre + make_interval(mins => coalesce(nullif(r.minutos_trecho, 0), 15)),
               r.janela_inicio_agendada));

    if v_nova > coalesce(r.previsao_chegada, r.janela_inicio_agendada) + interval '1 minute' then
      update public.ordens_servico
         set previsao_chegada = v_nova,
             inicio_cronometro = v_nova + interval '10 minutes',
             previsao_fim_atendimento = v_nova + make_interval(mins => v_tempo + 10)
       where id = r.id;
      v_reorg := v_reorg + 1;
    end if;

    if r.janela_fim_agendada is not null and v_nova > r.janela_fim_agendada then
      v_estouram := array_append(v_estouram, r.id);
    end if;

    v_livre := v_nova + make_interval(mins => v_tempo + 10);
  end loop;

  -- Passo 2: precisa de pelo menos 2 técnicos ativos; senão, para aqui.
  select count(*) into v_ativos
    from public.tecnicos t
   where t.empresa_id = a.empresa_id
     and not exists (select 1 from public.funcionarios_desligados d where d.user_id = t.user_id);

  if v_ativos < 2 then
    return jsonb_build_object('feito', true, 'reorganizadas', v_reorg, 'parou', 'um_tecnico_ativo');
  end if;

  if coalesce(array_length(v_estouram, 1), 0) = 0 then
    return jsonb_build_object('feito', true, 'reorganizadas', v_reorg, 'parou', 'ninguem_atrasa');
  end if;

  -- Passo 3: para cada OS que passaria da janela, procura outro técnico livre.
  foreach v_os in array v_estouram loop
    v_melhor := null; v_melhor_id := null;

    for c in
      select t.id, t.nome
        from public.tecnicos t
       where t.empresa_id = a.empresa_id and t.id <> a.tecnico_id
         and not exists (select 1 from public.funcionarios_desligados d where d.user_id = t.user_id)
         and not exists (select 1 from public.almocos_tecnicos x
                          where x.tecnico_id = t.id and x.status = 'em_andamento')
    loop
      v_cand := public._tecnico_encaixa_os(c.id, v_os);

      if coalesce((v_cand->>'ok')::boolean, false) then
        if v_melhor_id is null
           or (v_cand->>'deslocamento_min')::int < v_melhor_tr
           or ((v_cand->>'deslocamento_min')::int = v_melhor_tr
               and (v_cand->>'qtd_os')::int < v_melhor_qtd) then
          v_melhor := v_cand; v_melhor_id := c.id; v_melhor_nome := c.nome;
          v_melhor_tr := (v_cand->>'deslocamento_min')::int;
          v_melhor_qtd := (v_cand->>'qtd_os')::int;
        end if;
      end if;
    end loop;

    if v_melhor_id is not null then
      insert into public.sugestoes_remanejamento
        (empresa_id, almoco_id, os_id, numero_os, cliente, de_tecnico_id, de_tecnico_nome,
         para_tecnico_id, para_tecnico_nome, chegada_atual, janela_fim, nova_chegada,
         tempo_min, motivo)
      select o.empresa_id, a.id, o.id, o.numero_os, coalesce(o.nome_segurado, o.cliente, ''),
             a.tecnico_id, a.tecnico_nome, v_melhor_id, v_melhor_nome,
             o.previsao_chegada, o.janela_fim_agendada, (v_melhor->>'chegada')::timestamptz,
             coalesce(nullif(o.tempo_estimado_minutos, 0), 60),
             'O almoço de ' || coalesce(a.tecnico_nome, 'técnico') ||
             ' atrasa a chegada além da janela do cliente.'
        from public.ordens_servico o
       where o.id = v_os
      on conflict (os_id) where status = 'pendente' do nothing;

      v_sug := v_sug + 1;
    end if;
  end loop;

  return jsonb_build_object('feito', true, 'reorganizadas', v_reorg,
                            'em_risco', array_length(v_estouram, 1), 'sugestoes', v_sug);
end;
$$;

-- 4) Dispara sozinho quando o almoço entra em andamento -----------------------------
create or replace function public._trg_almoco_analisar()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  begin
    perform public._analisar_almoco(new.id);
  exception when others then
    -- A análise nunca pode impedir o técnico de almoçar.
    raise warning 'analise do almoco falhou: %', sqlerrm;
  end;
  return new;
end;
$$;

drop trigger if exists trg_almoco_analisar_ins on public.almocos_tecnicos;
drop trigger if exists trg_almoco_analisar_upd on public.almocos_tecnicos;
drop trigger if exists trg_almoco_analisar on public.almocos_tecnicos;

create trigger trg_almoco_analisar_ins
  after insert on public.almocos_tecnicos
  for each row
  when (new.status = 'em_andamento')
  execute function public._trg_almoco_analisar();

create trigger trg_almoco_analisar_upd
  after update of status on public.almocos_tecnicos
  for each row
  when (new.status = 'em_andamento' and old.status is distinct from new.status)
  execute function public._trg_almoco_analisar();

-- 5) A base aprova ou recusa --------------------------------------------------------
create or replace function public.decidir_sugestao_remanejamento(p_id uuid, p_aprovar boolean)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  s public.sugestoes_remanejamento;
  o public.ordens_servico;
begin
  if auth.uid() is null or not public.sou_gestor() then
    raise exception 'Somente o gestor pode decidir.';
  end if;

  select * into s from public.sugestoes_remanejamento
   where id = p_id and empresa_id = public.minha_empresa_id() for update;

  if not found then
    return jsonb_build_object('sucesso', false, 'mensagem', 'Sugestão não encontrada.');
  end if;
  if s.status <> 'pendente' then
    return jsonb_build_object('sucesso', false, 'mensagem', 'Esta sugestão já foi decidida.');
  end if;

  if not p_aprovar then
    update public.sugestoes_remanejamento
       set status = 'recusada', decidido_em = now(), decidido_por = auth.uid() where id = s.id;
    return jsonb_build_object('sucesso', true, 'aprovada', false);
  end if;

  select * into o from public.ordens_servico where id = s.os_id;

  if not found or coalesce(o.deletado, false)
     or o.tecnico_id is distinct from s.de_tecnico_id
     or public._status_norm(o.status) not in ('PENDENTE','GARANTIA','RETORNO','RETORNO CONCLUSAO') then
    update public.sugestoes_remanejamento
       set status = 'expirada', decidido_em = now(), decidido_por = auth.uid() where id = s.id;
    return jsonb_build_object('sucesso', false,
      'mensagem', 'A OS mudou desde a sugestão (outro técnico, status ou exclusão). Sugestão encerrada.');
  end if;

  -- Passa a OS para o outro técnico (os gatilhos atuais avisam o novo técnico).
  update public.ordens_servico
     set tecnico_id = s.para_tecnico_id,
         previsao_chegada = s.nova_chegada,
         inicio_cronometro = s.nova_chegada + interval '10 minutes',
         previsao_fim_atendimento = s.nova_chegada + make_interval(mins => s.tempo_min + 10),
         ordem_rota = null
   where id = s.os_id;

  update public.sugestoes_remanejamento
     set status = 'aprovada', decidido_em = now(), decidido_por = auth.uid() where id = s.id;

  return jsonb_build_object('sucesso', true, 'aprovada', true);
end;
$$;

revoke all on function public.decidir_sugestao_remanejamento(uuid, boolean) from public, anon;
grant execute on function public.decidir_sugestao_remanejamento(uuid, boolean) to authenticated;
revoke all on function public._analisar_almoco(uuid) from public, anon, authenticated;
revoke all on function public._tecnico_encaixa_os(uuid, bigint) from public, anon, authenticated;

-- DESFAZER:
-- drop trigger if exists trg_almoco_analisar_ins on public.almocos_tecnicos;
-- drop trigger if exists trg_almoco_analisar_upd on public.almocos_tecnicos;
-- drop function if exists public._trg_almoco_analisar();
-- drop function if exists public.decidir_sugestao_remanejamento(uuid, boolean);
-- drop function if exists public._analisar_almoco(uuid);
-- drop function if exists public._tecnico_encaixa_os(uuid, bigint);
-- drop table if exists public.sugestoes_remanejamento;
-- drop function if exists public._km_estrada_aprox(double precision, double precision, double precision, double precision);
