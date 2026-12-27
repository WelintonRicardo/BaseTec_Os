-- =====================================================================
-- 62_nfse_seguradora.sql
-- NFS-e para seguradoras (várias OS por período), recebimento agendado no
-- fluxo de caixa e rascunho automático (salvamento em tempo real).
-- Rode DEPOIS do 61_nfse.sql. Pode rodar mais de uma vez.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Campos novos na nota
-- ---------------------------------------------------------------------
alter table public.nfse_notas add column if not exists tipo text not null default 'cliente';
alter table public.nfse_notas add column if not exists seguradora_nome text not null default '';
alter table public.nfse_notas add column if not exists periodo_inicio date;
alter table public.nfse_notas add column if not exists periodo_fim date;
alter table public.nfse_notas add column if not exists vencimento date;
alter table public.nfse_notas add column if not exists lancamento_id uuid;

alter table public.nfse_notas drop constraint if exists nfse_notas_tipo_check;
alter table public.nfse_notas add constraint nfse_notas_tipo_check
  check (tipo in ('cliente','seguradora'));

-- ---------------------------------------------------------------------
-- 2. Itens: quais OS e quais partes (mão de obra, deslocamento, peças)
--    entraram em cada nota de seguradora
-- ---------------------------------------------------------------------
create table if not exists public.nfse_notas_os (
  id                 uuid primary key default gen_random_uuid(),
  empresa_id         uuid not null,
  nota_id            uuid not null references public.nfse_notas(id) on delete cascade,
  os_id              bigint not null,
  numero_os          text not null default '',
  valor_mao_obra     numeric(12,2) not null default 0,
  valor_deslocamento numeric(12,2) not null default 0,
  valor_pecas        numeric(12,2) not null default 0,
  criado_em          timestamptz not null default now(),
  unique (nota_id, os_id)
);

create index if not exists nfse_notas_os_os_idx on public.nfse_notas_os (os_id);
create index if not exists nfse_notas_os_nota_idx on public.nfse_notas_os (nota_id);

alter table public.nfse_notas_os enable row level security;

drop policy if exists nfse_notas_os_gestor on public.nfse_notas_os;
create policy nfse_notas_os_gestor on public.nfse_notas_os
  for select to authenticated
  using (empresa_id = public.minha_empresa_id() and public.sou_gestor());

revoke all on public.nfse_notas_os from anon;
grant select on public.nfse_notas_os to authenticated;
-- (gravação só pelas funções abaixo)

-- ---------------------------------------------------------------------
-- 3. Rascunho automático (cada alteração na tela é guardada)
-- ---------------------------------------------------------------------
create table if not exists public.nfse_rascunhos (
  usuario_id    uuid not null,
  chave         text not null,
  empresa_id    uuid not null,
  dados         jsonb not null default '{}'::jsonb,
  atualizado_em timestamptz not null default now(),
  primary key (usuario_id, chave)
);

alter table public.nfse_rascunhos enable row level security;

drop policy if exists nfse_rascunhos_proprio on public.nfse_rascunhos;
create policy nfse_rascunhos_proprio on public.nfse_rascunhos
  for all to authenticated
  using (usuario_id = auth.uid() and empresa_id = public.minha_empresa_id())
  with check (usuario_id = auth.uid() and empresa_id = public.minha_empresa_id());

revoke all on public.nfse_rascunhos from anon;
grant select, insert, update, delete on public.nfse_rascunhos to authenticated;

-- ---------------------------------------------------------------------
-- 4. Financeiro: a receita da OS passa a descontar o que a nota já cobre
--    (evita contar o mesmo dinheiro duas vezes no fluxo de caixa)
-- ---------------------------------------------------------------------
alter table public.financeiro_lancamentos
  add column if not exists valor_faturado numeric(14,2) not null default 0;
alter table public.financeiro_lancamentos
  add column if not exists valor_bruto numeric(14,2);

create or replace function public.fin_lanc_descontar_faturado()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  v_bruto numeric;
begin
  if new.origem is distinct from 'os' then
    return new;
  end if;

  if tg_op = 'INSERT' then
    new.valor_bruto := new.valor;
    new.valor := greatest(new.valor - coalesce(new.valor_faturado, 0), 0);
    return new;
  end if;

  if new.valor_faturado is distinct from old.valor_faturado then
    -- Mudança feita pela NFS-e: recalcula a partir do valor bruto da OS.
    v_bruto := coalesce(old.valor_bruto, old.valor + coalesce(old.valor_faturado, 0));
    new.valor_bruto := v_bruto;
    new.valor := greatest(v_bruto - coalesce(new.valor_faturado, 0), 0);
  elsif new.valor is distinct from old.valor then
    -- A OS atualizou o valor total: guarda o bruto e mantém o desconto.
    new.valor_bruto := new.valor;
    new.valor := greatest(new.valor - coalesce(new.valor_faturado, 0), 0);
  end if;

  return new;
end;
$$;

drop trigger if exists trg_fin_lanc_descontar_faturado on public.financeiro_lancamentos;
create trigger trg_fin_lanc_descontar_faturado
  before insert or update on public.financeiro_lancamentos
  for each row execute function public.fin_lanc_descontar_faturado();

-- ---------------------------------------------------------------------
-- 5. Quando a nota de seguradora é EMITIDA: agenda o recebimento
--    Quando é CANCELADA: desfaz tudo
-- ---------------------------------------------------------------------
create or replace function public.nfse_aplicar_financeiro(p_nota uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  n   public.nfse_notas;
  it  record;
  v_l uuid;
begin
  select * into n from public.nfse_notas where id = p_nota;

  if not found or n.tipo <> 'seguradora' or n.vencimento is null
     or n.lancamento_id is not null then
    return;
  end if;

  insert into public.financeiro_lancamentos (
    empresa_id, titulo, descricao, categoria, valor, tipo, status,
    forma_pagamento, recorrente, observacoes, origem, origem_id,
    data_lancamento
  )
  values (
    n.empresa_id,
    'NFS-e ' || coalesce(nullif(n.numero_nfse, ''), '#' || n.numero_interno)
      || ' · ' || n.seguradora_nome,
    left(n.descricao_servico, 500),
    'Serviços',
    n.valor_liquido,
    'receita',
    'pendente',
    'Transferência',
    false,
    'Recebimento agendado pela NFS-e (vence em '
      || to_char(n.vencimento, 'DD/MM/YYYY') || ')',
    'nfse',
    n.id::text,
    (n.vencimento::timestamp + time '12:00') at time zone 'America/Sao_Paulo'
  )
  returning id into v_l;

  update public.nfse_notas set lancamento_id = v_l where id = n.id;

  for it in
    select os_id, valor_mao_obra + valor_deslocamento + valor_pecas as total
      from public.nfse_notas_os where nota_id = n.id
  loop
    update public.financeiro_lancamentos
       set valor_faturado = coalesce(valor_faturado, 0) + it.total
     where empresa_id = n.empresa_id
       and origem = 'os'
       and origem_id = it.os_id::text;
  end loop;
end;
$$;

create or replace function public.nfse_desfazer_financeiro(p_nota uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  n   public.nfse_notas;
  it  record;
  v_s text;
begin
  select * into n from public.nfse_notas where id = p_nota;

  if not found or n.tipo <> 'seguradora' or n.lancamento_id is null then
    return;
  end if;

  select status into v_s from public.financeiro_lancamentos where id = n.lancamento_id;

  if v_s in ('pago', 'recebido') then
    raise exception 'O recebimento desta nota já foi dado como pago. Estorne o recebimento antes de cancelar a nota.';
  end if;

  delete from public.financeiro_lancamentos where id = n.lancamento_id;

  for it in
    select os_id, valor_mao_obra + valor_deslocamento + valor_pecas as total
      from public.nfse_notas_os where nota_id = n.id
  loop
    update public.financeiro_lancamentos
       set valor_faturado = greatest(coalesce(valor_faturado, 0) - it.total, 0)
     where empresa_id = n.empresa_id
       and origem = 'os'
       and origem_id = it.os_id::text;
  end loop;
end;
$$;

create or replace function public.nfse_trg_financeiro()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'emitida' and old.status is distinct from 'emitida' then
    perform public.nfse_aplicar_financeiro(new.id);
  elsif new.status = 'cancelada' and old.status = 'emitida' then
    perform public.nfse_desfazer_financeiro(new.id);
  end if;

  return new;
end;
$$;

drop trigger if exists trg_nfse_financeiro on public.nfse_notas;
create trigger trg_nfse_financeiro
  after update of status on public.nfse_notas
  for each row execute function public.nfse_trg_financeiro();

revoke all on function public.nfse_aplicar_financeiro(uuid) from public, anon, authenticated;
revoke all on function public.nfse_desfazer_financeiro(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 6. OS disponíveis para faturar (com o que já foi cobrado em outras notas)
-- ---------------------------------------------------------------------
drop function if exists public.nfse_os_para_faturar(date, date, text, text[], uuid);

create or replace function public.nfse_os_para_faturar(
  p_inicio      date,
  p_fim         date,
  p_seguradoras text[] default null,
  p_numeros    text[] default null,
  p_nota       uuid default null
)
returns table (
  os_id bigint,
  numero_os text,
  numero_assistencia text,
  nome_segurado text,
  seguradora text,
  status text,
  data_agendada timestamptz,
  valor_mao_obra numeric,
  valor_deslocamento numeric,
  valor_pecas numeric,
  faturado_mao_obra numeric,
  faturado_deslocamento numeric,
  faturado_pecas numeric
)
language sql
stable
set search_path = public
as $$
  select o.id, o.numero_os, o.numero_assistencia, o.nome_segurado,
         o.seguradora, o.status, o.janela_inicio_agendada,
         coalesce(o.valor_mao_obra, 0),
         coalesce(o.valor_deslocamento, 0),
         coalesce(o.valor_pecas, 0),
         coalesce(f.mao, 0), coalesce(f.desl, 0), coalesce(f.pecas, 0)
    from public.ordens_servico o
    left join lateral (
      select sum(i.valor_mao_obra) as mao,
             sum(i.valor_deslocamento) as desl,
             sum(i.valor_pecas) as pecas
        from public.nfse_notas_os i
        join public.nfse_notas n on n.id = i.nota_id
       where i.os_id = o.id
         and n.status <> 'cancelada'
         and (p_nota is null or n.id <> p_nota)
    ) f on true
   where o.empresa_id = public.minha_empresa_id()
     and public.sou_gestor()
     and coalesce(o.deletado, false) = false
     and (
       (
         p_inicio is not null and p_fim is not null
         and (o.janela_inicio_agendada at time zone 'America/Sao_Paulo')::date
               between p_inicio and p_fim
         and (p_seguradoras is null or cardinality(p_seguradoras) = 0
              or lower(btrim(coalesce(o.seguradora, ''))) in (
                   select lower(btrim(x)) from unnest(p_seguradoras) x))
       )
       or (
         p_numeros is not null
         and (o.numero_os = any (p_numeros)
              or o.numero_assistencia = any (p_numeros))
       )
     )
   order by o.janela_inicio_agendada nulls last, o.id
   limit 500;
$$;

grant execute on function public.nfse_os_para_faturar(date, date, text[], text[], uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 7. Salvar nota de seguradora (nota + itens de uma vez, com conferência)
--    p_itens: [{"os_id":1,"mao_obra":true,"deslocamento":false,"pecas":true}]
--    Os valores vêm da própria OS (o app não manda dinheiro).
-- ---------------------------------------------------------------------
create or replace function public.nfse_salvar_seguradora(
  p_id    uuid,
  p_nota  jsonb,
  p_itens jsonb
)
returns jsonb
language plpgsql
set search_path = public
as $$
declare
  v_emp    uuid := public.minha_empresa_id();
  v_old    public.nfse_notas;
  v_id     uuid;
  v_status text := coalesce(p_nota ->> 'status', 'rascunho');
  v_it     jsonb;
  o        public.ordens_servico;
  v_mao    numeric;
  v_des    numeric;
  v_pec    numeric;
  v_fm     numeric;
  v_fd     numeric;
  v_fp     numeric;
  v_total  numeric := 0;
  v_rows   jsonb := '[]'::jsonb;
  v_res    public.nfse_notas;
begin
  if v_emp is null or not public.sou_gestor() then
    raise exception 'Sem permissão para emitir notas.';
  end if;

  if v_status not in ('rascunho', 'pronta') then
    raise exception 'Status inválido.';
  end if;

  if p_itens is null or jsonb_typeof(p_itens) <> 'array'
     or jsonb_array_length(p_itens) = 0 then
    raise exception 'Escolha ao menos uma OS.';
  end if;

  if p_id is not null then
    select * into v_old from public.nfse_notas
     where id = p_id and empresa_id = v_emp for update;

    if not found then
      raise exception 'Nota não encontrada.';
    end if;

    if v_old.status not in ('rascunho', 'pronta', 'rejeitada') then
      raise exception 'Esta nota não pode mais ser alterada.';
    end if;
  end if;

  for v_it in select * from jsonb_array_elements(p_itens) loop
    select * into o from public.ordens_servico
     where id = (v_it ->> 'os_id')::bigint
       and empresa_id = v_emp
       and coalesce(deletado, false) = false;

    if not found then
      raise exception 'OS % não encontrada.', v_it ->> 'os_id';
    end if;

    v_mao := case when coalesce((v_it ->> 'mao_obra')::boolean, false)
                  then coalesce(o.valor_mao_obra, 0) else 0 end;
    v_des := case when coalesce((v_it ->> 'deslocamento')::boolean, false)
                  then coalesce(o.valor_deslocamento, 0) else 0 end;
    v_pec := case when coalesce((v_it ->> 'pecas')::boolean, false)
                  then coalesce(o.valor_pecas, 0) else 0 end;

    if v_mao + v_des + v_pec <= 0 then
      continue;
    end if;

    select coalesce(sum(i.valor_mao_obra), 0),
           coalesce(sum(i.valor_deslocamento), 0),
           coalesce(sum(i.valor_pecas), 0)
      into v_fm, v_fd, v_fp
      from public.nfse_notas_os i
      join public.nfse_notas n on n.id = i.nota_id
     where i.os_id = o.id
       and n.status <> 'cancelada'
       and n.id is distinct from p_id;

    if v_mao > 0 and v_fm > 0 then
      raise exception 'OS %: a mão de obra já está em outra nota.', o.numero_os;
    end if;
    if v_des > 0 and v_fd > 0 then
      raise exception 'OS %: o deslocamento já está em outra nota.', o.numero_os;
    end if;
    if v_pec > 0 and v_fp > 0 then
      raise exception 'OS %: as peças já estão em outra nota.', o.numero_os;
    end if;

    v_total := v_total + v_mao + v_des + v_pec;

    v_rows := v_rows || jsonb_build_object(
      'os_id', o.id, 'numero_os', coalesce(o.numero_os, ''),
      'mao', v_mao, 'des', v_des, 'pec', v_pec);
  end loop;

  if v_total <= 0 then
    raise exception 'As OS escolhidas não têm valor para faturar.';
  end if;

  if v_status = 'pronta' then
    if btrim(coalesce(p_nota ->> 'tomador_nome', '')) = ''
       or btrim(coalesce(p_nota ->> 'descricao_servico', '')) = '' then
      raise exception 'Preencha o cliente (seguradora) e a descrição do serviço.';
    end if;

    if nullif(p_nota ->> 'vencimento', '') is null then
      raise exception 'Informe a data de vencimento do pagamento.';
    end if;
  end if;

  if p_id is null then
    insert into public.nfse_notas (
      empresa_id, status, tipo, seguradora_nome, periodo_inicio, periodo_fim,
      vencimento, tomador_nome, tomador_tipo, tomador_documento, tomador_email,
      tomador_telefone, tomador_cep, tomador_logradouro, tomador_numero,
      tomador_complemento, tomador_bairro, tomador_cidade, tomador_uf,
      descricao_servico, codigo_servico, valor_servicos, valor_desconto,
      valor_deducoes, aliquota_iss, iss_retido, competencia, observacoes
    )
    values (
      v_emp, v_status, 'seguradora',
      coalesce(p_nota ->> 'seguradora_nome', ''),
      nullif(p_nota ->> 'periodo_inicio', '')::date,
      nullif(p_nota ->> 'periodo_fim', '')::date,
      nullif(p_nota ->> 'vencimento', '')::date,
      coalesce(p_nota ->> 'tomador_nome', ''),
      coalesce(nullif(p_nota ->> 'tomador_tipo', ''), 'pj'),
      coalesce(p_nota ->> 'tomador_documento', ''),
      coalesce(p_nota ->> 'tomador_email', ''),
      coalesce(p_nota ->> 'tomador_telefone', ''),
      coalesce(p_nota ->> 'tomador_cep', ''),
      coalesce(p_nota ->> 'tomador_logradouro', ''),
      coalesce(p_nota ->> 'tomador_numero', ''),
      coalesce(p_nota ->> 'tomador_complemento', ''),
      coalesce(p_nota ->> 'tomador_bairro', ''),
      coalesce(p_nota ->> 'tomador_cidade', ''),
      coalesce(p_nota ->> 'tomador_uf', ''),
      coalesce(p_nota ->> 'descricao_servico', ''),
      coalesce(p_nota ->> 'codigo_servico', ''),
      v_total,
      coalesce((p_nota ->> 'valor_desconto')::numeric, 0),
      coalesce((p_nota ->> 'valor_deducoes')::numeric, 0),
      coalesce((p_nota ->> 'aliquota_iss')::numeric, 0),
      coalesce((p_nota ->> 'iss_retido')::boolean, false),
      coalesce(nullif(p_nota ->> 'competencia', '')::date, current_date),
      coalesce(p_nota ->> 'observacoes', '')
    )
    returning id into v_id;
  else
    v_id := p_id;

    update public.nfse_notas set
      status = v_status,
      seguradora_nome = coalesce(p_nota ->> 'seguradora_nome', ''),
      periodo_inicio = nullif(p_nota ->> 'periodo_inicio', '')::date,
      periodo_fim = nullif(p_nota ->> 'periodo_fim', '')::date,
      vencimento = nullif(p_nota ->> 'vencimento', '')::date,
      tomador_nome = coalesce(p_nota ->> 'tomador_nome', ''),
      tomador_tipo = coalesce(nullif(p_nota ->> 'tomador_tipo', ''), 'pj'),
      tomador_documento = coalesce(p_nota ->> 'tomador_documento', ''),
      tomador_email = coalesce(p_nota ->> 'tomador_email', ''),
      tomador_telefone = coalesce(p_nota ->> 'tomador_telefone', ''),
      tomador_cep = coalesce(p_nota ->> 'tomador_cep', ''),
      tomador_logradouro = coalesce(p_nota ->> 'tomador_logradouro', ''),
      tomador_numero = coalesce(p_nota ->> 'tomador_numero', ''),
      tomador_complemento = coalesce(p_nota ->> 'tomador_complemento', ''),
      tomador_bairro = coalesce(p_nota ->> 'tomador_bairro', ''),
      tomador_cidade = coalesce(p_nota ->> 'tomador_cidade', ''),
      tomador_uf = coalesce(p_nota ->> 'tomador_uf', ''),
      descricao_servico = coalesce(p_nota ->> 'descricao_servico', ''),
      codigo_servico = coalesce(p_nota ->> 'codigo_servico', ''),
      valor_servicos = v_total,
      valor_desconto = coalesce((p_nota ->> 'valor_desconto')::numeric, 0),
      valor_deducoes = coalesce((p_nota ->> 'valor_deducoes')::numeric, 0),
      aliquota_iss = coalesce((p_nota ->> 'aliquota_iss')::numeric, 0),
      iss_retido = coalesce((p_nota ->> 'iss_retido')::boolean, false),
      competencia = coalesce(nullif(p_nota ->> 'competencia', '')::date, current_date),
      observacoes = coalesce(p_nota ->> 'observacoes', '')
    where id = v_id and empresa_id = v_emp;

    delete from public.nfse_notas_os where nota_id = v_id;
  end if;

  -- Itens gravados com a mesma permissão da função (RLS só deixa ler).
  perform public.nfse_gravar_itens(v_id, v_emp, v_rows);

  select * into v_res from public.nfse_notas where id = v_id;

  return to_jsonb(v_res);
end;
$$;

create or replace function public.nfse_gravar_itens(
  p_nota uuid, p_empresa uuid, p_rows jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  r jsonb;
begin
  if p_empresa is distinct from public.minha_empresa_id()
     or not public.sou_gestor() then
    raise exception 'Sem permissão.';
  end if;

  for r in select * from jsonb_array_elements(p_rows) loop
    insert into public.nfse_notas_os (
      empresa_id, nota_id, os_id, numero_os,
      valor_mao_obra, valor_deslocamento, valor_pecas
    )
    values (
      p_empresa, p_nota, (r ->> 'os_id')::bigint, r ->> 'numero_os',
      (r ->> 'mao')::numeric, (r ->> 'des')::numeric, (r ->> 'pec')::numeric
    );
  end loop;
end;
$$;

grant execute on function public.nfse_salvar_seguradora(uuid, jsonb, jsonb) to authenticated;
grant execute on function public.nfse_gravar_itens(uuid, uuid, jsonb) to authenticated;
