-- =====================================================================
-- BaseTec OS | Pagamentos em aberto expiram em 24 horas
--
-- 1) Cobrança de contratação (assinatura nova, troca de plano, técnico
--    adicional) que fica 24 h sem pagar vira "Cancelado", com o motivo
--    "Pagamento não confirmado". Para pagar, a pessoa gera uma nova.
-- 2) Se o preço do plano mudar (ou o lançamento terminar) enquanto havia
--    uma cobrança em aberto, ela é cancelada com o motivo
--    "Planos atualizados".
-- 3) Mensalidades de quem já paga (renovação) NÃO são afetadas.
-- 4) A cobrança também é excluída no Asaas (função expirar-pagamentos).
--
-- Pré-requisitos: 13, 18 e 25. Pode ser executado mais de uma vez.
-- =====================================================================

do $$
begin
  if to_regclass('public.pagamentos_assinatura') is null
     or to_regclass('public.planos_assinatura') is null then
    raise exception 'Rode antes os arquivos de assinatura (13, 18, 25).';
  end if;
end $$;

alter table public.pagamentos_assinatura
  add column if not exists motivo_cancelamento text,
  add column if not exists cancelado_em timestamptz,
  add column if not exists gateway_excluido_em timestamptz;

-- ---------------------------------------------------------------------
-- Cobrança de contratação? (renovação de quem já paga não é)
-- ---------------------------------------------------------------------
create or replace function public.cobranca_de_contratacao(p_empresa uuid, p_tipo text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select
    p_tipo in ('troca_plano', 'tecnico_adicional')
    or (
      p_tipo = 'assinatura'
      and not exists (
        select 1 from public.pagamentos_assinatura x
        where x.empresa_id = p_empresa
          and x.status in ('confirmado', 'recebido')
      )
    );
$$;

revoke all on function public.cobranca_de_contratacao(uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Expira o que passou de 24 horas (null = todas as empresas)
-- ---------------------------------------------------------------------
create or replace function public.expirar_pagamentos_abertos(p_empresa uuid default null)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_n integer;
begin
  with u as (
    update public.pagamentos_assinatura p
       set status = 'cancelado',
           motivo_cancelamento = 'Pagamento não confirmado',
           cancelado_em = now()
     where p.status in ('pendente', 'vencido')
       and p.aplicado_em is null
       and p.pago_em is null
       and p.criado_em < now() - interval '24 hours'
       and (p_empresa is null or p.empresa_id = p_empresa)
       and public.cobranca_de_contratacao(p.empresa_id, p.tipo)
    returning 1
  )
  select count(*) into v_n from u;

  return v_n;
end;
$$;

revoke all on function public.expirar_pagamentos_abertos(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Reajuste: cancela cobranças em aberto (de um plano ou de todos)
-- ---------------------------------------------------------------------
create or replace function public.cancelar_pagamentos_por_reajuste(p_plano text default null)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_n integer;
begin
  with u as (
    update public.pagamentos_assinatura p
       set status = 'cancelado',
           motivo_cancelamento = 'Planos atualizados',
           cancelado_em = now()
     where p.status in ('pendente', 'vencido')
       and p.aplicado_em is null
       and p.pago_em is null
       and (p_plano is null or p.plano_codigo = p_plano)
       and public.cobranca_de_contratacao(p.empresa_id, p.tipo)
    returning 1
  )
  select count(*) into v_n from u;

  return v_n;
end;
$$;

revoke all on function public.cancelar_pagamentos_por_reajuste(text) from public, anon, authenticated;

-- Preço do plano mudou -> cobranças em aberto desse plano caem.
create or replace function public.trg_plano_reajustado()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (
    select 1
    from jsonb_each(to_jsonb(old)) o
    join jsonb_each(to_jsonb(new)) n using (key)
    where (o.key like 'preco%' or o.key like 'valor%')
      and o.value is distinct from n.value
  ) then
    perform public.cancelar_pagamentos_por_reajuste(new.codigo);
  end if;

  return new;
end;
$$;

drop trigger if exists plano_reajustado on public.planos_assinatura;
create trigger plano_reajustado
  after update on public.planos_assinatura
  for each row execute function public.trg_plano_reajustado();

-- Lançamento começou/terminou ou o fator mudou -> preços mudam.
create or replace function public.trg_lancamento_alterado()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.ativo is distinct from old.ativo
     or new.fator is distinct from old.fator
     or (old.encerrado_em is null and new.encerrado_em is not null) then
    perform public.cancelar_pagamentos_por_reajuste(null);
  end if;

  return new;
end;
$$;

drop trigger if exists lancamento_alterado on public.config_lancamento;
create trigger lancamento_alterado
  after update on public.config_lancamento
  for each row execute function public.trg_lancamento_alterado();

-- Uma cobrança cancelada por expiração/reajuste não volta a "pendente"
-- por causa de um aviso atrasado do gateway. (Pagamento confirmado passa.)
create or replace function public.trg_proteger_pagamento_cancelado()
returns trigger
language plpgsql
as $$
begin
  if old.status = 'cancelado'
     and old.motivo_cancelamento is not null
     and new.status in ('pendente', 'vencido') then
    new.status := 'cancelado';
    new.motivo_cancelamento := old.motivo_cancelamento;
  end if;

  return new;
end;
$$;

drop trigger if exists proteger_pagamento_cancelado on public.pagamentos_assinatura;
create trigger proteger_pagamento_cancelado
  before update on public.pagamentos_assinatura
  for each row execute function public.trg_proteger_pagamento_cancelado();

-- ---------------------------------------------------------------------
-- Telas do app: expiram na hora em que a pessoa abre
-- ---------------------------------------------------------------------
create or replace function public.obter_pagamento_pendente()
returns jsonb
language plpgsql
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

  perform public.expirar_pagamentos_abertos(v_empresa);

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

  perform public.expirar_pagamentos_abertos(v_empresa);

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
        p.plano_codigo,
        p.criado_em,
        p.motivo_cancelamento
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

-- Conferência:
-- select status, motivo_cancelamento, tipo, criado_em from public.pagamentos_assinatura order by criado_em desc limit 10;
