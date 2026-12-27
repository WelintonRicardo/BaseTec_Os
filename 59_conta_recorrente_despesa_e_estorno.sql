-- 59_conta_recorrente_despesa_e_estorno.sql
-- 1) Todo pagamento de conta recorrente passa a gerar uma DESPESA em
--    financeiro_lancamentos (origem 'conta_recorrente'), que aparece nos
--    painéis, no fluxo de caixa e nos relatórios.
-- 2) Novo estorno: desfaz um pagamento registrado por engano, remove a
--    despesa dos painéis e mantém o histórico marcado como "estornado".
-- Seguro para rodar mais de uma vez. Rode TUDO de uma vez no SQL Editor.

-- ---------------------------------------------------------------------
-- 1. Colunas novas no histórico de pagamentos
-- ---------------------------------------------------------------------
alter table public.contas_recorrentes_movimentacoes
  add column if not exists lancamento_id uuid,
  add column if not exists estornado boolean not null default false,
  add column if not exists estornado_em timestamptz,
  add column if not exists estornado_por uuid;

-- ---------------------------------------------------------------------
-- 2. Registrar pagamento: grava histórico + despesa nos painéis
-- ---------------------------------------------------------------------
create or replace function public.registrar_pagamento_conta_recorrente(
  p_pagamento_id uuid,
  p_valor numeric,
  p_forma_pagamento text default null,
  p_observacoes text default null
)
returns void
language plpgsql
set search_path to 'public'
as $function$
declare
  v_empresa_id uuid;
  v_pagamento public.contas_recorrentes_pagamentos%rowtype;
  v_conta public.contas_recorrentes%rowtype;
  v_valor numeric(12,2);
  v_restante numeric(12,2);
  v_total_pago numeric(12,2);
  v_mov_id uuid;
  v_lanc_id uuid;
begin
  select empresa_id into v_empresa_id
  from public.perfis where id = auth.uid();

  if v_empresa_id is null then
    raise exception 'Empresa não encontrada para o usuário autenticado.';
  end if;

  if p_valor is null or p_valor <= 0 then
    raise exception 'Informe um valor de pagamento maior que zero.';
  end if;

  v_valor := round(p_valor, 2);

  select p.* into v_pagamento
  from public.contas_recorrentes_pagamentos p
  where p.id = p_pagamento_id
    and p.empresa_id = v_empresa_id
    and exists (
      select 1 from public.contas_recorrentes c
      where c.id = p.conta_recorrente_id
        and c.empresa_id = v_empresa_id
    )
  for update;

  if not found then
    raise exception 'Vencimento não encontrado ou sem permissão.';
  end if;

  if v_pagamento.status = 'cancelado' then
    raise exception 'Não é possível pagar um vencimento cancelado.';
  end if;

  if v_pagamento.status = 'pago' then
    raise exception 'Este vencimento já está totalmente pago.';
  end if;

  v_restante := round(v_pagamento.valor_previsto - v_pagamento.valor_pago, 2);

  if v_valor > v_restante then
    raise exception 'O pagamento excede o saldo restante de R$ %.', v_restante;
  end if;

  v_total_pago := round(v_pagamento.valor_pago + v_valor, 2);

  select * into v_conta
  from public.contas_recorrentes
  where id = v_pagamento.conta_recorrente_id;

  -- Histórico
  insert into public.contas_recorrentes_movimentacoes (
    empresa_id, pagamento_id, valor, data_pagamento,
    forma_pagamento, observacoes
  )
  values (
    v_empresa_id, p_pagamento_id, v_valor, now(),
    p_forma_pagamento, p_observacoes
  )
  returning id into v_mov_id;

  -- Despesa que aparece nos painéis, fluxo de caixa e relatórios
  insert into public.financeiro_lancamentos (
    empresa_id, titulo, descricao, categoria, valor, tipo, status,
    forma_pagamento, recorrente, observacoes, origem, origem_id,
    data_lancamento
  )
  values (
    v_empresa_id,
    v_conta.nome,
    'Conta recorrente - vencimento '
      || to_char(v_pagamento.data_vencimento, 'DD/MM/YYYY'),
    coalesce(nullif(btrim(v_conta.categoria), ''), 'Contas fixas'),
    v_valor,
    'despesa',
    'pago',
    coalesce(p_forma_pagamento, v_conta.forma_pagamento),
    true,
    p_observacoes,
    'conta_recorrente',
    v_mov_id,
    now()
  )
  returning id into v_lanc_id;

  update public.contas_recorrentes_movimentacoes
     set lancamento_id = v_lanc_id
   where id = v_mov_id;

  update public.contas_recorrentes_pagamentos
  set
    valor_pago = v_total_pago,
    status = case when v_total_pago >= valor_previsto then 'pago' else 'pendente' end,
    data_pagamento = now(),
    forma_pagamento = coalesce(p_forma_pagamento, forma_pagamento),
    atualizado_em = now()
  where id = p_pagamento_id
    and empresa_id = v_empresa_id;

  -- O "próximo vencimento" da conta passa para o próximo em aberto
  update public.contas_recorrentes c
  set proximo_vencimento = coalesce(
        (select min(p.data_vencimento)
           from public.contas_recorrentes_pagamentos p
          where p.conta_recorrente_id = c.id
            and p.status = 'pendente'),
        c.proximo_vencimento),
      atualizado_em = now()
  where c.id = v_pagamento.conta_recorrente_id
    and c.empresa_id = v_empresa_id;
end;
$function$;

-- ---------------------------------------------------------------------
-- 3. Estornar (desfazer) um pagamento registrado por engano
-- ---------------------------------------------------------------------
create or replace function public.estornar_pagamento_conta_recorrente(
  p_movimentacao_id uuid
)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_empresa_id uuid;
  v_mov public.contas_recorrentes_movimentacoes%rowtype;
  v_pagamento public.contas_recorrentes_pagamentos%rowtype;
  v_total numeric(12,2);
  v_ultima timestamptz;
begin
  select empresa_id into v_empresa_id
  from public.perfis where id = auth.uid();

  if v_empresa_id is null then
    raise exception 'Empresa não encontrada para o usuário autenticado.';
  end if;

  if not public.sou_gestor() then
    raise exception 'Somente o gestor pode desfazer um pagamento.';
  end if;

  select * into v_mov
  from public.contas_recorrentes_movimentacoes
  where id = p_movimentacao_id
    and empresa_id = v_empresa_id
  for update;

  if not found then
    raise exception 'Pagamento não encontrado ou sem permissão.';
  end if;

  if v_mov.estornado then
    raise exception 'Este pagamento já foi estornado.';
  end if;

  select * into v_pagamento
  from public.contas_recorrentes_pagamentos
  where id = v_mov.pagamento_id
    and empresa_id = v_empresa_id
  for update;

  if not found then
    raise exception 'Vencimento não encontrado.';
  end if;

  -- Remove a despesa dos painéis
  delete from public.financeiro_lancamentos
  where empresa_id = v_empresa_id
    and origem = 'conta_recorrente'
    and (
      id = v_mov.lancamento_id
      or origem_id::text = v_mov.id::text
    );

  update public.contas_recorrentes_movimentacoes
     set estornado = true,
         estornado_em = now(),
         estornado_por = auth.uid()
   where id = v_mov.id;

  -- Recalcula o vencimento só com os pagamentos válidos
  select coalesce(sum(valor), 0), max(data_pagamento)
    into v_total, v_ultima
  from public.contas_recorrentes_movimentacoes
  where pagamento_id = v_pagamento.id
    and empresa_id = v_empresa_id
    and estornado = false;

  update public.contas_recorrentes_pagamentos
  set valor_pago = round(v_total, 2),
      status = case
        when v_total >= valor_previsto and v_total > 0 then 'pago'
        else 'pendente'
      end,
      data_pagamento = v_ultima,
      atualizado_em = now()
  where id = v_pagamento.id
    and empresa_id = v_empresa_id;

  -- Próximo vencimento volta a considerar este
  update public.contas_recorrentes c
  set proximo_vencimento = coalesce(
        (select min(p.data_vencimento)
           from public.contas_recorrentes_pagamentos p
          where p.conta_recorrente_id = c.id
            and p.status = 'pendente'),
        c.proximo_vencimento),
      atualizado_em = now()
  where c.id = v_pagamento.conta_recorrente_id
    and c.empresa_id = v_empresa_id;
end;
$function$;

grant execute on function public.estornar_pagamento_conta_recorrente(uuid)
  to authenticated;

-- ---------------------------------------------------------------------
-- 4. Conserto único: contas que já tiveram vencimento pago e ficaram com
--    "próximo vencimento" antigo (ex.: Contador mostrando 24/12/2026).
-- ---------------------------------------------------------------------
update public.contas_recorrentes c
set proximo_vencimento = x.prox
from (
  select p.conta_recorrente_id as id, min(p.data_vencimento) as prox
  from public.contas_recorrentes_pagamentos p
  where p.status = 'pendente'
  group by p.conta_recorrente_id
) x
where x.id = c.id
  and c.ativo = true
  and c.proximo_vencimento is distinct from x.prox;
