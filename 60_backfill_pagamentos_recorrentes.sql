-- 60_backfill_pagamentos_recorrentes.sql
-- Rode DEPOIS do 59. Cria a despesa dos pagamentos que já foram registrados
-- antes desta correção (e que por isso não apareciam nos painéis).
-- Seguro para rodar mais de uma vez (só pega pagamentos sem despesa).

do $$
declare
  m record;
  v_lanc uuid;
  v_qtd int := 0;
begin
  for m in
    select mv.id, mv.empresa_id, mv.valor, mv.data_pagamento,
           mv.forma_pagamento, mv.observacoes,
           c.nome, c.categoria, p.data_vencimento
    from public.contas_recorrentes_movimentacoes mv
    join public.contas_recorrentes_pagamentos p on p.id = mv.pagamento_id
    join public.contas_recorrentes c on c.id = p.conta_recorrente_id
    where mv.lancamento_id is null
      and mv.estornado = false
  loop
    insert into public.financeiro_lancamentos (
      empresa_id, titulo, descricao, categoria, valor, tipo, status,
      forma_pagamento, recorrente, observacoes, origem, origem_id,
      data_lancamento
    )
    values (
      m.empresa_id, m.nome,
      'Conta recorrente - vencimento '
        || to_char(m.data_vencimento, 'DD/MM/YYYY'),
      coalesce(nullif(btrim(m.categoria), ''), 'Contas fixas'),
      m.valor, 'despesa', 'pago', m.forma_pagamento, true,
      m.observacoes, 'conta_recorrente', m.id,
      coalesce(m.data_pagamento, now())
    )
    returning id into v_lanc;

    update public.contas_recorrentes_movimentacoes
       set lancamento_id = v_lanc
     where id = m.id;

    v_qtd := v_qtd + 1;
  end loop;

  raise notice 'Despesas criadas: %', v_qtd;
end $$;
