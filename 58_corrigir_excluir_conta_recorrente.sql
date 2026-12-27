-- 58_corrigir_excluir_conta_recorrente.sql
-- Erro: null value in column "proximo_vencimento" violates not-null constraint
-- A função tentava gravar proximo_vencimento = NULL ao excluir a conta, mas a
-- coluna é NOT NULL. Agora a conta só é desativada e mantém a data antiga
-- (contas inativas não aparecem na lista nem geram novos vencimentos).
-- Seguro para rodar mais de uma vez.

CREATE OR REPLACE FUNCTION public.excluir_conta_recorrente(p_conta_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
DECLARE
    v_empresa_id uuid;
    v_conta public.contas_recorrentes%ROWTYPE;
BEGIN
    -- Identificar a empresa do usuário autenticado.
    SELECT empresa_id
    INTO v_empresa_id
    FROM public.perfis
    WHERE id = auth.uid();

    IF v_empresa_id IS NULL THEN
        RAISE EXCEPTION
            'Empresa não encontrada para o usuário autenticado.';
    END IF;

    -- Bloquear a conta durante a operação.
    SELECT *
    INTO v_conta
    FROM public.contas_recorrentes
    WHERE id = p_conta_id
      AND empresa_id = v_empresa_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Conta recorrente não encontrada ou sem permissão.';
    END IF;

    -- Excluir somente vencimentos futuros sem nenhum
    -- pagamento realizado.
    DELETE FROM public.contas_recorrentes_pagamentos
    WHERE conta_recorrente_id = p_conta_id
      AND empresa_id = v_empresa_id
      AND data_vencimento > CURRENT_DATE
      AND COALESCE(valor_pago, 0) = 0
      AND status <> 'pago'
      AND status <> 'cancelado'
      AND financeiro_lancamento_id IS NULL;

    -- Desativar a conta para impedir novas gerações.
    -- (proximo_vencimento é NOT NULL: mantém o valor atual.)
    UPDATE public.contas_recorrentes
    SET
        ativo = false,
        atualizado_em = NOW()
    WHERE id = p_conta_id
      AND empresa_id = v_empresa_id;

END;
$function$;
