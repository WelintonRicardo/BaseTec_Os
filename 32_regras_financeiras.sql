-- =====================================================================
-- BaseTec OS | Regras financeiras que valem de verdade
-- Pode ser executado mais de uma vez.
--
-- Até aqui as "Regras financeiras" eram só salvas. A partir deste script
-- o banco passa a APLICAR:
--   * técnicos podem (ou não) lançar despesas;
--   * gastos de técnico até um valor são aprovados automaticamente;
--   * prazo máximo (em dias) para lançar gastos/lançamentos antigos;
--   * categoria obrigatória em lançamentos manuais.
-- E guarda os parâmetros usados pelos Relatórios (meta e alertas).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Parâmetros novos (metas e alertas dos relatórios)
-- ---------------------------------------------------------------------
alter table public.empresa_regras_financeiras
  add column if not exists meta_lucro_mensal numeric(12,2) not null default 0
    check (meta_lucro_mensal between 0 and 100000000),
  add column if not exists alerta_queda_receita_pct smallint not null default 15
    check (alerta_queda_receita_pct between 1 and 100),
  add column if not exists alerta_alta_despesa_pct smallint not null default 15
    check (alerta_alta_despesa_pct between 1 and 300),
  add column if not exists alerta_custo_tecnico_pct smallint not null default 40
    check (alerta_custo_tecnico_pct between 5 and 500),
  add column if not exists alerta_perda_visitas_pct smallint not null default 10
    check (alerta_perda_visitas_pct between 1 and 100),
  add column if not exists alerta_margem_servico_pct smallint not null default 15
    check (alerta_margem_servico_pct between 0 and 90),
  add column if not exists alerta_dependencia_cliente_pct smallint not null default 50
    check (alerta_dependencia_cliente_pct between 10 and 100),
  add column if not exists alerta_dias_vencimento smallint not null default 7
    check (alerta_dias_vencimento between 1 and 60);

-- ---------------------------------------------------------------------
-- 2. Ler e salvar (só o gestor salva)
-- ---------------------------------------------------------------------
create or replace function public.obter_regras_financeiras()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_emp uuid := public.minha_empresa_id();
  v jsonb;
begin
  if auth.uid() is null or v_emp is null then
    raise exception 'Sessão inválida.';
  end if;

  select to_jsonb(r) into v
    from public.empresa_regras_financeiras r
   where r.empresa_id = v_emp;

  return coalesce(v, '{}'::jsonb);
end;
$$;

create or replace function public.salvar_regras_financeiras(p jsonb)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_emp uuid := public.minha_empresa_id();
  v_meta numeric := coalesce((p->>'meta_lucro_mensal')::numeric, 0);
  v_aprov numeric := coalesce((p->>'aprovacao_acima')::numeric, 0);
  v_retro int := coalesce((p->>'retroativo_dias')::int, 30);
  v_multa numeric := coalesce((p->>'multa_atraso_pct')::numeric, 2);
  v_juros numeric := coalesce((p->>'juros_mes_pct')::numeric, 1);
begin
  if auth.uid() is null or v_emp is null or not public.sou_gestor() then
    raise exception 'Somente o gestor pode alterar as regras financeiras.';
  end if;

  if v_meta < 0 or v_meta > 100000000 then
    raise exception 'Meta mensal inválida.';
  end if;

  if v_aprov < 0 or v_aprov > 1000000 then
    raise exception 'Valor de aprovação automática inválido.';
  end if;

  if v_retro < 0 or v_retro > 365 then
    raise exception 'O prazo de lançamento retroativo deve ficar entre 0 e 365 dias.';
  end if;

  if v_multa < 0 or v_multa > 20 or v_juros < 0 or v_juros > 20 then
    raise exception 'Multa e juros devem ficar entre 0%% e 20%%.';
  end if;

  insert into public.empresa_regras_financeiras (
    empresa_id, exigir_categoria, aprovacao_acima, retroativo_dias,
    multa_atraso_pct, juros_mes_pct, tecnico_lanca_despesa,
    meta_lucro_mensal, alerta_queda_receita_pct,
    alerta_alta_despesa_pct, alerta_custo_tecnico_pct,
    alerta_perda_visitas_pct, alerta_margem_servico_pct,
    alerta_dependencia_cliente_pct, alerta_dias_vencimento, atualizado_em
  ) values (
    v_emp,
    coalesce((p->>'exigir_categoria')::boolean, true),
    v_aprov, v_retro, v_multa, v_juros,
    coalesce((p->>'tecnico_lanca_despesa')::boolean, true),
    v_meta,
    coalesce((p->>'alerta_queda_receita_pct')::int, 15),
    coalesce((p->>'alerta_alta_despesa_pct')::int, 15),
    coalesce((p->>'alerta_custo_tecnico_pct')::int, 40),
    coalesce((p->>'alerta_perda_visitas_pct')::int, 10),
    coalesce((p->>'alerta_margem_servico_pct')::int, 15),
    coalesce((p->>'alerta_dependencia_cliente_pct')::int, 50),
    coalesce((p->>'alerta_dias_vencimento')::int, 7),
    now()
  )
  on conflict (empresa_id) do update set
    exigir_categoria = excluded.exigir_categoria,
    aprovacao_acima = excluded.aprovacao_acima,
    retroativo_dias = excluded.retroativo_dias,
    multa_atraso_pct = excluded.multa_atraso_pct,
    juros_mes_pct = excluded.juros_mes_pct,
    tecnico_lanca_despesa = excluded.tecnico_lanca_despesa,
    meta_lucro_mensal = excluded.meta_lucro_mensal,
    alerta_queda_receita_pct = excluded.alerta_queda_receita_pct,
    alerta_alta_despesa_pct = excluded.alerta_alta_despesa_pct,
    alerta_custo_tecnico_pct = excluded.alerta_custo_tecnico_pct,
    alerta_perda_visitas_pct = excluded.alerta_perda_visitas_pct,
    alerta_margem_servico_pct = excluded.alerta_margem_servico_pct,
    alerta_dependencia_cliente_pct = excluded.alerta_dependencia_cliente_pct,
    alerta_dias_vencimento = excluded.alerta_dias_vencimento,
    atualizado_em = now();
end;
$$;

revoke all on function public.obter_regras_financeiras() from public, anon;
revoke all on function public.salvar_regras_financeiras(jsonb) from public, anon;
grant execute on function public.obter_regras_financeiras() to authenticated;
grant execute on function public.salvar_regras_financeiras(jsonb) to authenticated;

-- ---------------------------------------------------------------------
-- 3. Aplicação das regras: gastos dos técnicos
-- ---------------------------------------------------------------------
create or replace function public.aplicar_regras_gasto_tecnico()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.empresa_regras_financeiras%rowtype;
  v_pode boolean := true;
  v_retro int := 30;
  v_aprov numeric := 0;
begin
  -- Rotinas internas (sem usuário logado) não passam por estas regras.
  if auth.uid() is null then
    return new;
  end if;

  select * into r
    from public.empresa_regras_financeiras
   where empresa_id = new.empresa_id;

  if found then
    v_pode := r.tecnico_lanca_despesa;
    v_retro := r.retroativo_dias;
    v_aprov := r.aprovacao_acima;
  end if;

  if public.sou_tecnico() then
    if not v_pode then
      raise exception 'Sua empresa não permite que técnicos lancem despesas.';
    end if;

    if new.data_gasto is not null
       and new.data_gasto::date < current_date - v_retro then
      raise exception 'Só é possível lançar gastos dos últimos % dia(s).', v_retro;
    end if;
  end if;

  -- Gasto pequeno: aprovado automaticamente.
  if v_aprov > 0
     and coalesce(new.valor, 0) <= v_aprov
     and coalesce(new.status, 'pendente') = 'pendente' then
    new.status := 'aprovado';
    new.revisado_em := now();
    new.observacao_revisao :=
      'Aprovado automaticamente (gasto até R$ '
      || to_char(v_aprov, 'FM999G999G990D00') || ').';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_regras_gasto_tecnico on public.gastos_tecnicos;
create trigger trg_regras_gasto_tecnico
  before insert on public.gastos_tecnicos
  for each row execute function public.aplicar_regras_gasto_tecnico();

-- ---------------------------------------------------------------------
-- 4. Aplicação das regras: lançamentos feitos à mão
-- ---------------------------------------------------------------------
create or replace function public.aplicar_regras_lancamento()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.empresa_regras_financeiras%rowtype;
  v_exigir boolean := true;
  v_retro int := 30;
begin
  if auth.uid() is null then
    return new;
  end if;

  -- Só lançamentos manuais (os automáticos de OS seguem outro caminho).
  if coalesce(new.origem, 'manual') not in ('manual', 'financeiro') then
    return new;
  end if;

  select * into r
    from public.empresa_regras_financeiras
   where empresa_id = new.empresa_id;

  if found then
    v_exigir := r.exigir_categoria;
    v_retro := r.retroativo_dias;
  end if;

  if v_exigir
     and btrim(coalesce(new.categoria, '')) = ''
     and (tg_op = 'INSERT' or new.categoria is distinct from old.categoria) then
    raise exception 'Informe a categoria do lançamento.';
  end if;

  -- O gestor pode lançar em qualquer data; os demais respeitam o prazo.
  if tg_op = 'INSERT'
     and not public.sou_gestor()
     and new.data_lancamento is not null
     and new.data_lancamento::date < current_date - v_retro then
    raise exception 'Só é possível lançar movimentos dos últimos % dia(s).', v_retro;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_regras_lancamento on public.financeiro_lancamentos;
create trigger trg_regras_lancamento
  before insert or update on public.financeiro_lancamentos
  for each row execute function public.aplicar_regras_lancamento();
