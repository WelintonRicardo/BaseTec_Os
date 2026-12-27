-- BaseTec OS - Administração: nível ADMINISTRADOR, permissões, segurança e
-- histórico de atividades.
-- Pré-requisitos: 02, 06, 09, 10, 11 e 12 já executados.
-- Pode ser executado mais de uma vez.

-- =====================================================================
-- 1. Novo nível de acesso: ADMINISTRADOR
-- =====================================================================
-- Se a coluna perfis.acesso tiver uma regra (CHECK) limitando os valores,
-- ela é trocada por uma que também aceita ADMINISTRADOR.
do $$
declare r record;
begin
  for r in
    select c.conname
    from pg_constraint c
    where c.conrelid = 'public.perfis'::regclass
      and c.contype = 'c'
      and pg_get_constraintdef(c.oid) ilike '%acesso%'
  loop
    execute format('alter table public.perfis drop constraint %I', r.conname);
  end loop;

  alter table public.perfis
    add constraint perfis_acesso_valido
    check (acesso is null or upper(acesso) in
      ('GESTOR', 'ADMINISTRADOR', 'TECNICO', 'ADMIN', 'ADM'));
end $$;

-- Gestor = dono da empresa (acesso total). ADMIN/ADM antigos contam como gestor.
create or replace function public.sou_gestor()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.perfis p
     where (p.id = auth.uid() or to_jsonb(p)->>'user_id' = auth.uid()::text)
       and upper(coalesce(p.acesso, '')) in ('GESTOR', 'ADMIN', 'ADM')
  );
$$;

create or replace function public.sou_administrador()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.perfis p
     where (p.id = auth.uid() or to_jsonb(p)->>'user_id' = auth.uid()::text)
       and upper(coalesce(p.acesso, '')) = 'ADMINISTRADOR'
  );
$$;

revoke all on function public.sou_gestor() from public, anon;
revoke all on function public.sou_administrador() from public, anon;
grant execute on function public.sou_gestor() to authenticated;
grant execute on function public.sou_administrador() to authenticated;

-- =====================================================================
-- 2. Permissões do administrador (o gestor liga e desliga)
-- =====================================================================
create table if not exists public.empresa_permissoes_admin (
  empresa_id uuid primary key references public.empresas(id) on delete cascade,
  gerenciar_tecnicos boolean not null default true,
  gerenciar_os boolean not null default true,
  central_pdf boolean not null default true,
  ver_gastos_tecnicos boolean not null default true,
  editar_config_operacional boolean not null default false,
  atualizado_em timestamptz not null default now()
);

alter table public.empresa_permissoes_admin enable row level security;

drop policy if exists permissoes_admin_sel on public.empresa_permissoes_admin;
create policy permissoes_admin_sel on public.empresa_permissoes_admin
  for select to authenticated using (empresa_id = public.minha_empresa_id());

drop policy if exists permissoes_admin_ins on public.empresa_permissoes_admin;
create policy permissoes_admin_ins on public.empresa_permissoes_admin
  for insert to authenticated
  with check (empresa_id = public.minha_empresa_id() and public.sou_gestor());

drop policy if exists permissoes_admin_upd on public.empresa_permissoes_admin;
create policy permissoes_admin_upd on public.empresa_permissoes_admin
  for update to authenticated
  using (empresa_id = public.minha_empresa_id() and public.sou_gestor())
  with check (empresa_id = public.minha_empresa_id());

-- Consulta pura (usada pelo banco e pelas Edge Functions).
create or replace function public.permissao_admin(p_empresa uuid, p_chave text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select case p_chave
    when 'gerenciar_tecnicos' then coalesce(
      (select gerenciar_tecnicos from public.empresa_permissoes_admin where empresa_id = p_empresa), true)
    when 'gerenciar_os' then coalesce(
      (select gerenciar_os from public.empresa_permissoes_admin where empresa_id = p_empresa), true)
    when 'central_pdf' then coalesce(
      (select central_pdf from public.empresa_permissoes_admin where empresa_id = p_empresa), true)
    when 'ver_gastos_tecnicos' then coalesce(
      (select ver_gastos_tecnicos from public.empresa_permissoes_admin where empresa_id = p_empresa), true)
    when 'editar_config_operacional' then coalesce(
      (select editar_config_operacional from public.empresa_permissoes_admin where empresa_id = p_empresa), false)
    else false
  end;
$$;

revoke all on function public.permissao_admin(uuid, text) from public, anon;
grant execute on function public.permissao_admin(uuid, text) to authenticated, service_role;

-- =====================================================================
-- 3. Segurança da empresa
-- =====================================================================
create table if not exists public.empresa_config_seguranca (
  empresa_id uuid primary key references public.empresas(id) on delete cascade,
  senha_minima smallint not null default 8 check (senha_minima between 8 and 20),
  historico_ativo boolean not null default true,
  historico_retencao_dias smallint not null default 365
    check (historico_retencao_dias between 30 and 1095),
  atualizado_em timestamptz not null default now()
);

alter table public.empresa_config_seguranca enable row level security;

drop policy if exists seguranca_sel on public.empresa_config_seguranca;
create policy seguranca_sel on public.empresa_config_seguranca
  for select to authenticated
  using (empresa_id = public.minha_empresa_id() and public.sou_gestor());

drop policy if exists seguranca_ins on public.empresa_config_seguranca;
create policy seguranca_ins on public.empresa_config_seguranca
  for insert to authenticated
  with check (empresa_id = public.minha_empresa_id() and public.sou_gestor());

drop policy if exists seguranca_upd on public.empresa_config_seguranca;
create policy seguranca_upd on public.empresa_config_seguranca
  for update to authenticated
  using (empresa_id = public.minha_empresa_id() and public.sou_gestor())
  with check (empresa_id = public.minha_empresa_id());

-- =====================================================================
-- 4. O ADMINISTRADOR NÃO ENXERGA FINANCEIRO NEM ALTERA DADOS DA EMPRESA
--    (política restritiva: vale além de qualquer outra regra existente)
-- =====================================================================
do $$
declare t text;
begin
  for t in
    select tablename from pg_tables
    where schemaname = 'public'
      and (
        tablename in (
          'financeiro_lancamentos', 'metas_receitas',
          'empresa_categorias_financeiras', 'empresa_formas_pagamento',
          'empresa_regras_financeiras'
        )
        or tablename like 'contas_recorrentes%'
      )
  loop
    execute format('drop policy if exists bloquear_administrador on public.%I', t);
    execute format($f$create policy bloquear_administrador on public.%I
      as restrictive for all to authenticated
      using (not public.sou_administrador())
      with check (not public.sou_administrador())$f$, t);
  end loop;
end $$;

drop policy if exists bloquear_administrador_upd on public.empresas;
create policy bloquear_administrador_upd on public.empresas
  as restrictive for update to authenticated
  using (not public.sou_administrador())
  with check (not public.sou_administrador());

-- Cobranças da assinatura: o administrador não vê.
create or replace function public.obter_pagamento_pendente()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_empresa uuid;
  p public.pagamentos_assinatura%rowtype;
begin
  if public.sou_administrador() then
    return null;
  end if;

  select pf.empresa_id into v_empresa
  from public.perfis pf
  where pf.id = auth.uid() or pf.user_id = auth.uid()
  limit 1;

  if v_empresa is null then
    return null;
  end if;

  select * into p
  from public.pagamentos_assinatura x
  where x.empresa_id = v_empresa
    and x.status in ('pendente', 'vencido')
  order by x.vencimento desc nulls last, x.criado_em desc
  limit 1;

  if not found then
    return null;
  end if;

  return jsonb_build_object(
    'id', p.gateway_pagamento_id,
    'status', p.status,
    'metodo', p.metodo,
    'valor', p.valor,
    'vencimento', p.vencimento,
    'tipo', p.tipo,
    'fatura_url', p.fatura_url,
    'boleto_url', p.boleto_url,
    'linha_digitavel', p.linha_digitavel,
    'pix', case
      when p.pix_copia_cola is not null then jsonb_build_object(
        'copia_cola', p.pix_copia_cola,
        'qr_base64', p.pix_qr_base64,
        'expira_em', p.pix_expira_em
      )
    end
  );
end;
$$;

revoke all on function public.obter_pagamento_pendente() from public, anon;
grant execute on function public.obter_pagamento_pendente() to authenticated;

create or replace function public.listar_meus_pagamentos(p_limite integer default 12)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_empresa uuid;
begin
  if public.sou_administrador() then
    return '[]'::jsonb;
  end if;

  select pf.empresa_id into v_empresa
  from public.perfis pf
  where pf.id = auth.uid() or pf.user_id = auth.uid()
  limit 1;

  if v_empresa is null then
    return '[]'::jsonb;
  end if;

  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.vencimento desc nulls last)
    from (
      select
        p.gateway_pagamento_id as id,
        p.status,
        p.metodo,
        p.valor,
        p.vencimento,
        p.pago_em,
        p.fatura_url,
        p.tipo,
        p.tecnicos_incrementais
      from public.pagamentos_assinatura p
      where p.empresa_id = v_empresa
      order by p.vencimento desc nulls last, p.criado_em desc
      limit greatest(1, least(coalesce(p_limite, 12), 60))
    ) x
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.listar_meus_pagamentos(integer) from public, anon;
grant execute on function public.listar_meus_pagamentos(integer) to authenticated;

-- =====================================================================
-- 5. Configurações operacionais: gestor, ou administrador com permissão
-- =====================================================================
do $$
declare t text;
begin
  foreach t in array array[
    'empresa_horarios', 'empresa_regras_os', 'empresa_servicos',
    'empresa_status_os', 'empresa_config_rotas', 'empresa_config_notificacoes'
  ] loop
    execute format('drop policy if exists %I on public.%I', t||'_ins', t);
    execute format($f$create policy %I on public.%I for insert to authenticated
      with check (empresa_id = public.minha_empresa_id()
        and (public.sou_gestor()
          or (public.sou_administrador()
              and public.permissao_admin(empresa_id, 'editar_config_operacional'))))$f$,
      t||'_ins', t);

    execute format('drop policy if exists %I on public.%I', t||'_upd', t);
    execute format($f$create policy %I on public.%I for update to authenticated
      using (empresa_id = public.minha_empresa_id()
        and (public.sou_gestor()
          or (public.sou_administrador()
              and public.permissao_admin(empresa_id, 'editar_config_operacional'))))
      with check (empresa_id = public.minha_empresa_id())$f$, t||'_upd', t);
  end loop;

  foreach t in array array[
    'empresa_horarios', 'empresa_regras_os', 'empresa_servicos', 'empresa_status_os'
  ] loop
    execute format('drop policy if exists %I on public.%I', t||'_del', t);
    execute format($f$create policy %I on public.%I for delete to authenticated
      using (empresa_id = public.minha_empresa_id()
        and (public.sou_gestor()
          or (public.sou_administrador()
              and public.permissao_admin(empresa_id, 'editar_config_operacional'))))$f$,
      t||'_del', t);
  end loop;
end $$;

-- =====================================================================
-- 6. Histórico de atividades
-- =====================================================================
create table if not exists public.historico_atividades (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas(id) on delete cascade,
  usuario_id uuid,
  usuario_nome text,
  acao text not null,           -- criou | alterou | removeu | usuario
  entidade text not null,       -- os, tecnico, empresa, config, usuario...
  entidade_id text,
  resumo text not null,
  detalhes jsonb,
  criado_em timestamptz not null default now()
);

create index if not exists idx_historico_empresa_data
  on public.historico_atividades (empresa_id, criado_em desc);

alter table public.historico_atividades enable row level security;
revoke insert, update, delete on public.historico_atividades from anon, authenticated;

drop policy if exists historico_sel on public.historico_atividades;
create policy historico_sel on public.historico_atividades
  for select to authenticated
  using (empresa_id = public.minha_empresa_id() and public.sou_gestor());

-- Gatilho genérico. Nunca bloqueia a operação: qualquer erro é ignorado.
create or replace function public.registrar_atividade()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_novo jsonb;
  v_velho jsonb;
  v_base jsonb;
  v_emp uuid;
  v_uid uuid := auth.uid();
  v_nome text;
  v_ativo boolean;
  v_label text;
  v_acao text;
  v_resumo text;
  v_campos text[];
  v_ref text;
begin
  begin
    if TG_OP = 'DELETE' then
      v_velho := to_jsonb(OLD);
    else
      v_novo := to_jsonb(NEW);
      if TG_OP = 'UPDATE' then v_velho := to_jsonb(OLD); end if;
    end if;

    v_base := coalesce(v_novo, v_velho);

    v_emp := case when TG_TABLE_NAME = 'empresas'
                  then (v_base->>'id')::uuid
                  else (v_base->>'empresa_id')::uuid end;

    if v_emp is null then
      return coalesce(NEW, OLD);
    end if;

    select s.historico_ativo into v_ativo
      from public.empresa_config_seguranca s where s.empresa_id = v_emp;
    if v_ativo is false then
      return coalesce(NEW, OLD);
    end if;

    v_label := case TG_TABLE_NAME
      when 'ordens_servico' then 'a OS'
      when 'tecnicos' then 'o técnico'
      when 'empresas' then 'os dados da empresa'
      when 'empresa_horarios' then 'o horário de funcionamento'
      when 'empresa_regras_os' then 'as regras das OS'
      when 'empresa_servicos' then 'um serviço'
      when 'empresa_status_os' then 'um status de OS'
      when 'empresa_config_rotas' then 'as configurações de rotas'
      when 'empresa_config_notificacoes' then 'as notificações'
      when 'empresa_config_comercial' then 'as informações comerciais'
      when 'empresa_categorias_financeiras' then 'uma categoria financeira'
      when 'empresa_formas_pagamento' then 'uma forma de pagamento'
      when 'empresa_regras_financeiras' then 'as regras financeiras'
      when 'empresa_permissoes_admin' then 'as permissões do administrador'
      when 'empresa_config_seguranca' then 'as configurações de segurança'
      when 'financeiro_lancamentos' then 'um lançamento financeiro'
      else TG_TABLE_NAME
    end;

    v_ref := coalesce(
      v_base->>'numero', v_base->>'numero_os', v_base->>'nome',
      v_base->>'rotulo', left(coalesce(v_base->>'id', ''), 8)
    );

    if TG_OP = 'UPDATE' then
      select array_agg(k order by k) into v_campos
      from jsonb_object_keys(v_novo) k
      where v_novo->k is distinct from v_velho->k
        and k !~ '^(atualizado|updated|ultima|last_|criado)';

      if v_campos is null then
        return NEW;
      end if;

      -- OS: só interessa mudança de status
      if TG_TABLE_NAME = 'ordens_servico' then
        if v_novo->>'status' is not distinct from v_velho->>'status' then
          return NEW;
        end if;
        v_resumo := format('Alterou o status da OS %s: %s → %s',
          v_ref, coalesce(v_velho->>'status', '-'), coalesce(v_novo->>'status', '-'));
      else
        v_resumo := format('Alterou %s%s', v_label,
          case when v_ref <> '' and TG_TABLE_NAME in ('tecnicos','empresa_servicos','empresa_status_os','empresa_categorias_financeiras','empresa_formas_pagamento')
               then ' ' || v_ref else '' end);
      end if;
      v_acao := 'alterou';
    elsif TG_OP = 'INSERT' then
      v_acao := 'criou';
      v_resumo := format('Criou %s%s', v_label,
        case when v_ref <> '' then ' ' || v_ref else '' end);
    else
      v_acao := 'removeu';
      v_resumo := format('Removeu %s%s', v_label,
        case when v_ref <> '' then ' ' || v_ref else '' end);
    end if;

    select coalesce(u.raw_user_meta_data->>'nome', u.email) into v_nome
      from auth.users u where u.id = v_uid;

    insert into public.historico_atividades
      (empresa_id, usuario_id, usuario_nome, acao, entidade, entidade_id,
       resumo, detalhes)
    values (
      v_emp, v_uid, v_nome, v_acao, TG_TABLE_NAME,
      coalesce(v_base->>'id', v_base->>'empresa_id'),
      v_resumo,
      case when v_campos is not null
           then jsonb_build_object('campos', to_jsonb(v_campos)) end
    );
  exception when others then
    null;
  end;

  return coalesce(NEW, OLD);
end;
$$;

do $$
declare t text;
begin
  foreach t in array array[
    'ordens_servico', 'tecnicos', 'empresas', 'empresa_horarios',
    'empresa_regras_os', 'empresa_servicos', 'empresa_status_os',
    'empresa_config_rotas', 'empresa_config_notificacoes',
    'empresa_config_comercial', 'empresa_categorias_financeiras',
    'empresa_formas_pagamento', 'empresa_regras_financeiras',
    'empresa_permissoes_admin', 'empresa_config_seguranca',
    'financeiro_lancamentos'
  ] loop
    if to_regclass('public.' || t) is not null then
      execute format('drop trigger if exists trg_historico on public.%I', t);
      execute format(
        'create trigger trg_historico after insert or update or delete on public.%I
           for each row execute function public.registrar_atividade()', t);
    end if;
  end loop;
end $$;

-- Apaga registros mais antigos que o prazo definido em Segurança.
create or replace function public.limpar_historico_atividades()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_emp uuid := public.minha_empresa_id();
  v_dias integer;
  v_qtd integer;
begin
  if not public.sou_gestor() or v_emp is null then
    raise exception 'Somente o gestor pode limpar o histórico.';
  end if;

  select coalesce(
    (select historico_retencao_dias from public.empresa_config_seguranca where empresa_id = v_emp),
    365) into v_dias;

  delete from public.historico_atividades
   where empresa_id = v_emp
     and criado_em < now() - make_interval(days => v_dias);

  get diagnostics v_qtd = row_count;
  return v_qtd;
end;
$$;

revoke all on function public.limpar_historico_atividades() from public, anon;
grant execute on function public.limpar_historico_atividades() to authenticated;

-- =====================================================================
-- 7. Usuários da empresa (somente o gestor consulta)
-- =====================================================================
create or replace function public.listar_usuarios_empresa()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_emp uuid := public.minha_empresa_id();
begin
  if not public.sou_gestor() or v_emp is null then
    raise exception 'Somente o gestor pode ver os usuários.';
  end if;

  return coalesce((
    select jsonb_agg(x order by x->>'tipo', lower(x->>'nome'))
    from (
      select jsonb_build_object(
        'user_id', coalesce(to_jsonb(p)->>'user_id', p.id::text),
        'tipo', case when upper(coalesce(p.acesso,'')) = 'ADMINISTRADOR'
                     then 'administrador' else 'gestor' end,
        'nome', coalesce(to_jsonb(p)->>'nome', u.raw_user_meta_data->>'nome', u.email),
        'email', u.email,
        'ultimo_acesso', u.last_sign_in_at,
        'criado_em', u.created_at
      ) as x
      from public.perfis p
      left join auth.users u
        on u.id = coalesce((to_jsonb(p)->>'user_id')::uuid, p.id)
      where p.empresa_id = v_emp
        and upper(coalesce(p.acesso,'')) <> 'TECNICO'

      union all

      select jsonb_build_object(
        'user_id', t.user_id,
        'tipo', 'tecnico',
        'nome', t.nome,
        'email', coalesce(t.email, u.email),
        'ultimo_acesso', u.last_sign_in_at,
        'criado_em', u.created_at
      )
      from public.tecnicos t
      left join auth.users u on u.id = t.user_id
      where t.empresa_id = v_emp
    ) s
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.listar_usuarios_empresa() from public, anon;
grant execute on function public.listar_usuarios_empresa() to authenticated;

-- Cria a linha em perfis usando só as colunas que existem na sua tabela.
create or replace function public.criar_perfil_empresa(
  p_user_id uuid, p_empresa_id uuid, p_acesso text, p_nome text, p_email text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  cols text[] := '{}';
  vals text[] := '{}';
  r record;
begin
  for r in
    select column_name from information_schema.columns
    where table_schema = 'public' and table_name = 'perfis'
  loop
    if r.column_name = 'id' then
      cols := cols || 'id'; vals := vals || format('%L::uuid', p_user_id);
    elsif r.column_name = 'user_id' then
      cols := cols || 'user_id'; vals := vals || format('%L::uuid', p_user_id);
    elsif r.column_name = 'empresa_id' then
      cols := cols || 'empresa_id'; vals := vals || format('%L::uuid', p_empresa_id);
    elsif r.column_name = 'acesso' then
      cols := cols || 'acesso'; vals := vals || format('%L', p_acesso);
    elsif r.column_name = 'nome' then
      cols := cols || 'nome'; vals := vals || format('%L', p_nome);
    elsif r.column_name = 'email' then
      cols := cols || 'email'; vals := vals || format('%L', p_email);
    end if;
  end loop;

  execute format('insert into public.perfis (%s) values (%s)',
    array_to_string(cols, ','), array_to_string(vals, ','));
end;
$$;

revoke all on function public.criar_perfil_empresa(uuid, uuid, text, text, text)
  from public, anon, authenticated;
grant execute on function public.criar_perfil_empresa(uuid, uuid, text, text, text)
  to service_role;
