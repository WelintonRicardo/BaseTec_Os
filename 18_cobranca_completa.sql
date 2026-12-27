-- =====================================================================
-- BaseTec OS | Cobrança completa (Passo 4)
-- Troca de plano, redução de técnicos, cancelamento, bloqueio de acesso,
-- aviso de falha de pagamento e recibo.
-- Pré-requisitos: 02, 04, 11 e 13. Pode ser executado mais de uma vez.
-- =====================================================================

do $$
begin
  if to_regclass('public.pagamentos_assinatura') is null
     or to_regprocedure('public.sou_gestor()') is null then
    raise exception 'Rode antes os arquivos 02, 04, 11 e 13.';
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 1. Campos novos
-- ---------------------------------------------------------------------
alter table public.assinaturas_empresa
  add column if not exists cancela_em timestamptz,      -- até quando o acesso vale após cancelar
  add column if not exists cancelada_em timestamptz;    -- quando a pessoa pediu o cancelamento

alter table public.pagamentos_assinatura
  add column if not exists recibo_url text,
  add column if not exists tecnicos_destino integer,    -- troca de plano: adicionais após a troca
  add column if not exists aviso_falha_em timestamptz,  -- e-mail de falha já enviado
  add column if not exists aviso_recibo_em timestamptz; -- e-mail de recibo já enviado

alter table public.pagamentos_assinatura
  drop constraint if exists pagamentos_assinatura_tipo_check;
alter table public.pagamentos_assinatura
  add constraint pagamentos_assinatura_tipo_check
  check (tipo in ('assinatura', 'tecnico_adicional', 'troca_plano'));

-- ---------------------------------------------------------------------
-- 2. Situação de acesso da empresa (UMA regra para o app e para o banco)
--    Retorna: liberado, motivo, mensagem, carencia_ate, dias_carencia
-- ---------------------------------------------------------------------
create or replace function public.situacao_acesso(p_empresa uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  a public.assinaturas_empresa%rowtype;
  v_carencia constant integer := 5;   -- dias de tolerância após o vencimento
  v_venc date;
  v_limite date;
begin
  select * into a from public.assinaturas_empresa where empresa_id = p_empresa;

  -- Sem assinatura cadastrada: não bloqueia (evita travar contas antigas).
  if not found then
    return jsonb_build_object('liberado', true, 'motivo', 'sem_assinatura');
  end if;

  if a.acesso_ilimitado or a.status = 'ilimitada' then
    return jsonb_build_object('liberado', true, 'motivo', 'ilimitada');
  end if;

  -- Cancelamento pedido: o acesso vale até a data combinada, mesmo que o
  -- aviso do gateway chegue atrasado.
  if a.cancela_em is not null and a.status in ('ativa', 'inadimplente', 'cancelada') then
    if a.cancela_em > now() then
      return jsonb_build_object('liberado', true, 'motivo', 'cancelada_com_acesso',
        'cancela_em', a.cancela_em);
    end if;

    return jsonb_build_object(
      'liberado', false, 'motivo', 'cancelada',
      'mensagem', 'A assinatura foi cancelada. Contrate um plano para voltar a usar o BaseTec OS.');
  end if;

  if a.status = 'ativa' then
    return jsonb_build_object('liberado', true, 'motivo', 'ativa');
  end if;

  if a.status = 'em_teste' then
    if a.teste_fim is null or a.teste_fim > now() then
      return jsonb_build_object('liberado', true, 'motivo', 'em_teste');
    end if;

    return jsonb_build_object(
      'liberado', false, 'motivo', 'teste_expirado',
      'mensagem', 'Seu teste grátis terminou. Contrate um plano para continuar usando o BaseTec OS.');
  end if;

  if a.status = 'inadimplente' then
    select min(p.vencimento) into v_venc
      from public.pagamentos_assinatura p
     where p.empresa_id = p_empresa
       and p.tipo = 'assinatura'
       and p.status in ('vencido', 'recusado');

    if v_venc is null then
      return jsonb_build_object('liberado', true, 'motivo', 'inadimplente_sem_data');
    end if;

    v_limite := v_venc + v_carencia;

    if current_date <= v_limite then
      return jsonb_build_object(
        'liberado', true, 'motivo', 'carencia',
        'carencia_ate', v_limite,
        'mensagem', 'Pagamento em atraso. Regularize até o dia '
          || to_char(v_limite, 'DD/MM') || ' para evitar o bloqueio.');
    end if;

    return jsonb_build_object(
      'liberado', false, 'motivo', 'inadimplente',
      'mensagem', 'Há um pagamento em atraso. Regularize para voltar a usar o BaseTec OS.');
  end if;

  if a.status = 'cancelada' then
    if a.cancela_em is not null and a.cancela_em > now() then
      return jsonb_build_object('liberado', true, 'motivo', 'cancelada_com_acesso',
        'cancela_em', a.cancela_em);
    end if;

    return jsonb_build_object(
      'liberado', false, 'motivo', 'cancelada',
      'mensagem', 'A assinatura foi cancelada. Contrate um plano para voltar a usar o BaseTec OS.');
  end if;

  return jsonb_build_object(
    'liberado', false, 'motivo', coalesce(a.status, 'expirada'),
    'mensagem', 'O acesso da sua empresa está suspenso. Regularize a assinatura para continuar.');
end;
$$;

revoke all on function public.situacao_acesso(uuid) from public, anon, authenticated;
grant execute on function public.situacao_acesso(uuid) to service_role;

create or replace function public.empresa_liberada(p_empresa uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((public.situacao_acesso(p_empresa) ->> 'liberado')::boolean, true)
         or public.eh_admin_plataforma();
$$;

revoke all on function public.empresa_liberada(uuid) from public, anon;
grant execute on function public.empresa_liberada(uuid) to authenticated, service_role;

-- Usada pelo app ao entrar (gestor, administrador e técnico).
create or replace function public.meu_acesso()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_empresa uuid := public.minha_empresa_id();
  v jsonb;
begin
  if v_empresa is null then
    return jsonb_build_object('liberado', true, 'motivo', 'sem_empresa');
  end if;

  v := public.situacao_acesso(v_empresa);

  if public.eh_admin_plataforma() then
    v := v || jsonb_build_object('liberado', true);
  end if;

  return v || jsonb_build_object('pode_pagar', public.sou_gestor());
end;
$$;

revoke all on function public.meu_acesso() from public, anon;
grant execute on function public.meu_acesso() to authenticated;

-- Quando um novo pagamento reativa a assinatura, o cancelamento antigo é esquecido.
create or replace function public.limpar_cancelamento_ao_ativar()
returns trigger
language plpgsql
as $$
begin
  if new.status = 'ativa' and old.status is distinct from 'ativa' then
    new.cancela_em := null;
    new.cancelada_em := null;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_limpar_cancelamento on public.assinaturas_empresa;
create trigger trg_limpar_cancelamento
  before update on public.assinaturas_empresa
  for each row execute function public.limpar_cancelamento_ao_ativar();

-- Empresa sem acesso não cria novas OS (trava de segurança no banco).
do $$
begin
  if to_regclass('public.ordens_servico') is not null then
    execute 'drop policy if exists bloquear_sem_acesso_ins on public.ordens_servico';
    execute $p$
      create policy bloquear_sem_acesso_ins on public.ordens_servico
        as restrictive for insert to authenticated
        with check (public.empresa_liberada(empresa_id))
    $p$;
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 3. Assinatura da empresa: mesmos campos de antes + cancelamento/mudança
-- ---------------------------------------------------------------------
create or replace function public.obter_minha_assinatura()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_empresa uuid;
  v_a public.assinaturas_empresa%rowtype;
  v_plano public.planos_assinatura%rowtype;
  v_pend public.planos_assinatura%rowtype;
  v_dias integer;
  v_tecnicos integer;
begin
  select p.empresa_id into v_empresa
  from public.perfis p
  where p.id = auth.uid() or p.user_id = auth.uid()
  limit 1;

  if v_empresa is null then return null; end if;

  select * into v_a from public.assinaturas_empresa a where a.empresa_id = v_empresa;
  if not found then return null; end if;

  select * into v_plano from public.planos_assinatura pl where pl.codigo = v_a.plano_codigo;

  if v_a.plano_pendente_codigo is not null then
    select * into v_pend from public.planos_assinatura pl
     where pl.codigo = v_a.plano_pendente_codigo;
  end if;

  if v_a.status = 'em_teste' and v_a.teste_fim is not null then
    v_dias := greatest(0, ceil(extract(epoch from (v_a.teste_fim - now())) / 86400.0))::integer;
  end if;

  select count(*) into v_tecnicos from public.tecnicos t where t.empresa_id = v_empresa;

  return jsonb_build_object(
    'empresa_id', v_empresa,
    'plano_codigo', v_a.plano_codigo,
    'plano_nome', v_plano.nome,
    'status', v_a.status,
    'acesso_ilimitado', v_a.acesso_ilimitado,
    'teste_inicio', v_a.teste_inicio,
    'teste_fim', v_a.teste_fim,
    'dias_restantes_teste', v_dias,
    'teste_expirado', (v_a.status = 'em_teste' and v_a.teste_fim is not null and v_a.teste_fim < now()),
    'ciclo_inicio', v_a.ciclo_inicio,
    'ciclo_fim', v_a.ciclo_fim,
    'limite_os', v_plano.limite_os,
    'tecnicos_incluidos', v_plano.tecnicos_incluidos,
    'tecnicos_adicionais', v_a.tecnicos_adicionais,
    'tecnicos_cadastrados', v_tecnicos,
    -- novos
    'cancela_em', v_a.cancela_em,
    'mudanca_agendada',
      case when v_a.status = 'ativa' and v_a.plano_pendente_codigo is not null
                and v_a.gateway_assinatura_id is not null
                and (v_a.plano_pendente_codigo is distinct from v_a.plano_codigo
                     or v_a.tecnicos_adicionais_pendentes is distinct from v_a.tecnicos_adicionais)
           then jsonb_build_object(
             'plano_codigo', v_a.plano_pendente_codigo,
             'plano_nome', v_pend.nome,
             'tecnicos_adicionais', v_a.tecnicos_adicionais_pendentes)
      end,
    'acesso', public.situacao_acesso(v_empresa)
  );
end;
$$;

revoke all on function public.obter_minha_assinatura() from public, anon;
grant execute on function public.obter_minha_assinatura() to authenticated;

-- ---------------------------------------------------------------------
-- 4. Histórico de pagamentos com recibo (mantém o bloqueio do administrador)
-- ---------------------------------------------------------------------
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

  if v_empresa is null then return '[]'::jsonb; end if;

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
        p.recibo_url,
        p.tipo,
        p.tecnicos_incrementais,
        p.plano_codigo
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

-- ---------------------------------------------------------------------
-- 5. Troca de plano (upgrade pago na hora): libera quando a cobrança é paga
-- ---------------------------------------------------------------------
create or replace function public.aplicar_troca_plano(p_gateway_pagamento_id text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  p public.pagamentos_assinatura%rowtype;
  a public.assinaturas_empresa%rowtype;
  pl public.planos_assinatura%rowtype;
  v_extras integer;
begin
  select * into p
  from public.pagamentos_assinatura x
  where x.gateway = 'asaas'
    and x.gateway_pagamento_id = p_gateway_pagamento_id
    and x.tipo = 'troca_plano'
  for update;

  if not found then return null; end if;

  if p.status not in ('confirmado', 'recebido') then
    return jsonb_build_object('aplicado', false, 'motivo', 'nao_pago');
  end if;

  select * into pl from public.planos_assinatura where codigo = p.plano_codigo;
  v_extras := coalesce(p.tecnicos_destino, 0);

  if p.aplicado_em is null then
    update public.assinaturas_empresa
       set plano_codigo = p.plano_codigo,
           tecnicos_adicionais = v_extras,
           valor_mensal = pl.preco_mensal + v_extras * pl.preco_tecnico_adicional,
           plano_pendente_codigo = null,
           tecnicos_adicionais_pendentes = 0
     where empresa_id = p.empresa_id;

    update public.pagamentos_assinatura set aplicado_em = now() where id = p.id;
  end if;

  select * into a from public.assinaturas_empresa where empresa_id = p.empresa_id;

  return jsonb_build_object(
    'aplicado', true,
    'empresa_id', p.empresa_id,
    'gateway_assinatura_id', a.gateway_assinatura_id,
    'novo_valor_mensal', pl.preco_mensal + v_extras * pl.preco_tecnico_adicional,
    'sincronizar', not p.gateway_sincronizado
  );
end;
$$;

revoke all on function public.aplicar_troca_plano(text) from public, anon, authenticated;
grant execute on function public.aplicar_troca_plano(text) to service_role;

-- Conferência:
-- select public.situacao_acesso(id) from public.empresas;
-- select empresa_id, status, teste_fim, cancela_em from public.assinaturas_empresa;
