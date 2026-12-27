-- 63_orcamentos.sql
-- Orçamentos: criação pela base, link para o cliente aprovar ou recusar,
-- acompanhamento e conversão em OS.
-- Somente mudanças aditivas. Pode rodar mais de uma vez sem erro.
-- Rode TUDO de uma vez no SQL Editor do Supabase.

-- ---------------------------------------------------------------------
-- 1. Quem pode usar: gestor, ou administrador com "Gerenciar OS"
-- ---------------------------------------------------------------------
create or replace function public.pode_orcamentos(p_empresa uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select p_empresa is not null
     and p_empresa = public.minha_empresa_id()
     and (public.sou_gestor()
          or (public.sou_administrador()
              and public.permissao_admin(p_empresa, 'gerenciar_os')));
$$;

revoke all on function public.pode_orcamentos(uuid) from public, anon;
grant execute on function public.pode_orcamentos(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 2. Tabela
-- ---------------------------------------------------------------------
create table if not exists public.orcamentos (
  id                  uuid primary key default gen_random_uuid(),
  empresa_id          uuid not null references public.empresas(id) on delete cascade,
  numero              integer not null default 0,
  status              text not null default 'rascunho',

  cliente_nome        text not null,
  cliente_telefone    text not null default '',
  cliente_email       text not null default '',
  cep                 text not null default '',
  rua                 text not null default '',
  numero_casa         text not null default '',
  complemento         text not null default '',
  bairro              text not null default '',
  cidade              text not null default '',
  estado              text not null default '',

  servico             text not null,
  descricao           text not null default '',
  equipamento         text not null default '',
  marca               text not null default '',
  modelo              text not null default '',
  tecnico_id          text,
  tecnico_nome        text not null default '',

  -- [{"tipo":"mao_obra|peca|deslocamento","descricao":"","quantidade":1,"valor":0}]
  itens               jsonb not null default '[]'::jsonb,
  desconto            numeric(12,2) not null default 0,
  subtotal            numeric(12,2) not null default 0,
  total               numeric(12,2) not null default 0,

  validade            date,
  garantia_dias       integer not null default 90,
  condicoes_pagamento text not null default '',
  observacoes         text not null default '',
  notas_internas      text not null default '',

  -- Link público (só quem tem o link abre; 64 caracteres aleatórios)
  token               text not null unique
                      default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
  enviado_em          timestamptz,
  visualizado_em      timestamptz,
  visualizacoes       integer not null default 0,
  respondido_em       timestamptz,
  respondido_por      text not null default '',
  resposta_origem     text not null default '',
  motivo_recusa       text not null default '',

  os_id               bigint,
  convertido_em       timestamptz,

  criado_por          uuid,
  criado_em           timestamptz not null default now(),
  atualizado_em       timestamptz not null default now()
);

alter table public.orcamentos drop constraint if exists orcamentos_status_check;
alter table public.orcamentos add constraint orcamentos_status_check
  check (status in ('rascunho','aguardando','aprovado','recusado'));

alter table public.orcamentos drop constraint if exists orcamentos_valores_check;
alter table public.orcamentos add constraint orcamentos_valores_check
  check (desconto >= 0 and total >= 0 and garantia_dias between 0 and 3650);

create unique index if not exists orcamentos_numero_uq
  on public.orcamentos (empresa_id, numero);
create index if not exists orcamentos_empresa_data_idx
  on public.orcamentos (empresa_id, criado_em desc);

-- ---------------------------------------------------------------------
-- 3. Regras: número, totais e proteção depois da resposta
-- ---------------------------------------------------------------------
create or replace function public.orcamentos_aplicar_regras()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  -- Ligado só pelas funções deste arquivo; o app não consegue ligar.
  v_interno boolean := coalesce(current_setting('basetec.orcamento_interno', true), '') = 'sim';
  v_item    jsonb;
  v_qtd     numeric;
  v_valor   numeric;
  v_mudou   boolean;
begin
  if tg_op = 'INSERT' then
    -- Numeração por empresa, sem repetir mesmo com dois cadastros juntos.
    perform pg_advisory_xact_lock(hashtext('orcamento:' || new.empresa_id::text));

    select coalesce(max(numero), 0) + 1 into new.numero
      from public.orcamentos where empresa_id = new.empresa_id;

    new.token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
    new.criado_por := coalesce(auth.uid(), new.criado_por);
    new.criado_em := now();
    new.os_id := null;
    new.convertido_em := null;
    new.visualizado_em := null;
    new.visualizacoes := 0;
    new.respondido_em := null;
    new.respondido_por := '';
    new.resposta_origem := '';
    new.motivo_recusa := '';

    if new.status not in ('rascunho','aguardando') then
      new.status := 'rascunho';
    end if;
  else
    -- Nunca mudam.
    new.empresa_id := old.empresa_id;
    new.numero := old.numero;
    new.token := old.token;
    new.criado_por := old.criado_por;
    new.criado_em := old.criado_em;

    v_mudou := (new.itens, new.desconto, new.servico, new.cliente_nome,
                new.descricao, new.garantia_dias, new.condicoes_pagamento)
               is distinct from
               (old.itens, old.desconto, old.servico, old.cliente_nome,
                old.descricao, old.garantia_dias, old.condicoes_pagamento);

    if not v_interno then
      -- Visualização e OS só mudam pelas funções próprias.
      new.visualizado_em := old.visualizado_em;
      new.visualizacoes := old.visualizacoes;
      new.os_id := old.os_id;
      new.convertido_em := old.convertido_em;

      if old.os_id is not null and (v_mudou or new.status is distinct from old.status) then
        raise exception 'Este orçamento já virou OS e não pode ser alterado.'
          using errcode = 'P0001';
      end if;

      if old.status in ('aprovado','recusado') and v_mudou
         and new.status = old.status then
        raise exception 'O cliente já respondeu. Reabra o orçamento para alterar.'
          using errcode = 'P0001';
      end if;

      if new.status is distinct from old.status
         and new.status in ('aprovado','recusado') then
        -- Resposta registrada pela base (cliente respondeu por telefone, etc.)
        new.respondido_em := now();
        new.resposta_origem := 'base';
        if btrim(coalesce(new.respondido_por, '')) = '' then
          new.respondido_por := new.cliente_nome;
        end if;
        if new.status = 'aprovado' then new.motivo_recusa := ''; end if;
      elsif new.status in ('rascunho','aguardando')
            and old.status in ('aprovado','recusado') then
        -- Reaberto: limpa a resposta anterior.
        new.respondido_em := null;
        new.respondido_por := '';
        new.resposta_origem := '';
        new.motivo_recusa := '';
      else
        new.respondido_em := old.respondido_em;
        new.respondido_por := old.respondido_por;
        new.resposta_origem := old.resposta_origem;
        new.motivo_recusa := old.motivo_recusa;
      end if;
    end if;
  end if;

  if btrim(coalesce(new.cliente_nome, '')) = '' then
    raise exception 'Informe o nome do cliente.' using errcode = 'P0001';
  end if;
  if btrim(coalesce(new.servico, '')) = '' then
    raise exception 'Informe o serviço do orçamento.' using errcode = 'P0001';
  end if;

  if jsonb_typeof(new.itens) is distinct from 'array' then
    raise exception 'Itens do orçamento inválidos.' using errcode = 'P0001';
  end if;
  if jsonb_array_length(new.itens) > 100 then
    raise exception 'Um orçamento aceita até 100 itens.' using errcode = 'P0001';
  end if;

  -- Os totais são sempre calculados aqui, nunca pelo app.
  new.subtotal := 0;
  for v_item in select * from jsonb_array_elements(new.itens) loop
    begin
      v_qtd := (v_item->>'quantidade')::numeric;
      v_valor := (v_item->>'valor')::numeric;
    exception when others then
      raise exception 'Confira a quantidade e o valor dos itens.' using errcode = 'P0001';
    end;

    if v_qtd is null or v_valor is null or v_qtd <= 0 or v_valor < 0 then
      raise exception 'Confira a quantidade e o valor dos itens.' using errcode = 'P0001';
    end if;

    new.subtotal := new.subtotal + round(v_qtd * v_valor, 2);
  end loop;

  new.desconto := coalesce(new.desconto, 0);
  if new.desconto > new.subtotal then
    raise exception 'O desconto não pode passar do valor do orçamento.' using errcode = 'P0001';
  end if;
  new.total := new.subtotal - new.desconto;

  if new.status in ('aguardando','aprovado') and new.total <= 0 then
    raise exception 'Coloque pelo menos um item com valor antes de enviar.' using errcode = 'P0001';
  end if;

  if new.status = 'aguardando' and new.enviado_em is null then
    new.enviado_em := now();
  end if;

  new.atualizado_em := now();
  return new;
end;
$$;

drop trigger if exists trg_orcamentos_regras on public.orcamentos;
create trigger trg_orcamentos_regras
  before insert or update on public.orcamentos
  for each row execute function public.orcamentos_aplicar_regras();

-- ---------------------------------------------------------------------
-- 4. Segurança por empresa
-- ---------------------------------------------------------------------
alter table public.orcamentos enable row level security;

drop policy if exists orcamentos_ler on public.orcamentos;
create policy orcamentos_ler on public.orcamentos
  for select to authenticated using (public.pode_orcamentos(empresa_id));

drop policy if exists orcamentos_criar on public.orcamentos;
create policy orcamentos_criar on public.orcamentos
  for insert to authenticated
  with check (public.pode_orcamentos(empresa_id) and public.empresa_liberada(empresa_id));

drop policy if exists orcamentos_alterar on public.orcamentos;
create policy orcamentos_alterar on public.orcamentos
  for update to authenticated
  using (public.pode_orcamentos(empresa_id))
  with check (public.pode_orcamentos(empresa_id));

-- Aprovado ou já convertido fica guardado como histórico.
drop policy if exists orcamentos_apagar on public.orcamentos;
create policy orcamentos_apagar on public.orcamentos
  for delete to authenticated
  using (public.pode_orcamentos(empresa_id) and os_id is null and status <> 'aprovado');

revoke all on public.orcamentos from anon, authenticated;
grant select, insert, update, delete on public.orcamentos to authenticated;
grant all on public.orcamentos to service_role;

-- ---------------------------------------------------------------------
-- 5. Página do cliente (sem login, só com o link)
-- ---------------------------------------------------------------------
create or replace function public.orcamento_publico(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  o        public.orcamentos%rowtype;
  e        jsonb;
  v_propria boolean;
begin
  if coalesce(p_token, '') !~ '^[0-9a-f]{64}$' then
    return jsonb_build_object('encontrado', false);
  end if;

  select * into o from public.orcamentos where token = p_token;

  -- Rascunho ainda não foi enviado: para quem está fora, não existe.
  if not found or o.status = 'rascunho' then
    return jsonb_build_object('encontrado', false);
  end if;

  -- A própria base abrindo o link não conta como visualização do cliente.
  v_propria := auth.uid() is not null
               and coalesce(public.minha_empresa_id() = o.empresa_id, false);

  if not v_propria then
    perform set_config('basetec.orcamento_interno', 'sim', true);
    update public.orcamentos
       set visualizacoes = visualizacoes + 1,
           visualizado_em = coalesce(visualizado_em, now())
     where id = o.id;
    perform set_config('basetec.orcamento_interno', '', true);
  end if;

  select to_jsonb(x) into e from public.empresas x where x.id = o.empresa_id;

  return jsonb_build_object(
    'encontrado', true,
    'numero', o.numero,
    'status', o.status,
    'vencido', (o.status = 'aguardando' and o.validade is not null
                and o.validade < (now() at time zone 'America/Sao_Paulo')::date),
    'cliente_nome', o.cliente_nome,
    'servico', o.servico,
    'descricao', o.descricao,
    'equipamento', o.equipamento,
    'marca', o.marca,
    'modelo', o.modelo,
    'itens', o.itens,
    'subtotal', o.subtotal,
    'desconto', o.desconto,
    'total', o.total,
    'validade', o.validade,
    'garantia_dias', o.garantia_dias,
    'condicoes_pagamento', o.condicoes_pagamento,
    'observacoes', o.observacoes,
    'criado_em', o.criado_em,
    'respondido_em', o.respondido_em,
    'respondido_por', o.respondido_por,
    'empresa', jsonb_build_object(
      'nome', coalesce(nullif(btrim(e->>'nome_fantasia'), ''), e->>'nome', ''),
      'documento', coalesce(e->>'documento', ''),
      'telefone', coalesce(e->>'telefone', ''),
      'whatsapp', coalesce(nullif(btrim(e->>'whatsapp'), ''), e->>'telefone', ''),
      'email', coalesce(e->>'email', ''),
      'cidade', coalesce(e->>'cidade', ''),
      'estado', coalesce(e->>'estado', ''),
      'logo_url', coalesce(e->>'logo_url', '')
    )
  );
end;
$$;

create or replace function public.orcamento_responder(
  p_token text, p_aprovar boolean, p_nome text, p_motivo text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  o public.orcamentos%rowtype;
begin
  if coalesce(p_token, '') !~ '^[0-9a-f]{64}$' then
    raise exception 'Link inválido.' using errcode = 'P0001';
  end if;
  if p_aprovar is null then
    raise exception 'Escolha aprovar ou recusar.' using errcode = 'P0001';
  end if;
  if length(btrim(coalesce(p_nome, ''))) < 3 then
    raise exception 'Informe seu nome completo.' using errcode = 'P0001';
  end if;

  select * into o from public.orcamentos where token = p_token for update;

  if not found or o.status = 'rascunho' then
    raise exception 'Orçamento não encontrado.' using errcode = 'P0001';
  end if;
  if o.status in ('aprovado','recusado') then
    raise exception 'Este orçamento já foi respondido.' using errcode = 'P0001';
  end if;
  if o.validade is not null
     and o.validade < (now() at time zone 'America/Sao_Paulo')::date then
    raise exception 'Este orçamento venceu. Peça um novo para a empresa.' using errcode = 'P0001';
  end if;

  -- A resposta pelo link é do cliente: a base registra a dela no painel.
  if auth.uid() is not null
     and coalesce(public.minha_empresa_id() = o.empresa_id, false) then
    raise exception 'Você está logado como a empresa. Registre a resposta pelo painel de orçamentos.'
      using errcode = 'P0001';
  end if;

  perform set_config('basetec.orcamento_interno', 'sim', true);
  update public.orcamentos
     set status = case when p_aprovar then 'aprovado' else 'recusado' end,
         respondido_em = now(),
         respondido_por = left(btrim(p_nome), 120),
         resposta_origem = 'cliente',
         motivo_recusa = case when p_aprovar then ''
                              else left(btrim(coalesce(p_motivo, '')), 500) end
   where id = o.id;
  perform set_config('basetec.orcamento_interno', '', true);

  return jsonb_build_object('ok', true);
end;
$$;

revoke all on function public.orcamento_publico(text) from public;
revoke all on function public.orcamento_responder(text, boolean, text, text) from public;
grant execute on function public.orcamento_publico(text) to anon, authenticated;
grant execute on function public.orcamento_responder(text, boolean, text, text) to anon, authenticated;

-- ---------------------------------------------------------------------
-- 6. Ligar o orçamento aprovado à OS criada
-- ---------------------------------------------------------------------
create or replace function public.orcamento_vincular_os(p_id uuid, p_os_id bigint)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  o public.orcamentos%rowtype;
begin
  select * into o from public.orcamentos where id = p_id for update;

  if not found or not public.pode_orcamentos(o.empresa_id) then
    raise exception 'Orçamento não encontrado.' using errcode = 'P0001';
  end if;
  if o.os_id is not null then
    raise exception 'Este orçamento já virou OS.' using errcode = 'P0001';
  end if;
  if o.status <> 'aprovado' then
    raise exception 'Só um orçamento aprovado pode virar OS.' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.ordens_servico s
                  where s.id = p_os_id and s.empresa_id = o.empresa_id) then
    raise exception 'OS não encontrada nesta empresa.' using errcode = 'P0001';
  end if;

  perform set_config('basetec.orcamento_interno', 'sim', true);
  update public.orcamentos
     set os_id = p_os_id, convertido_em = now()
   where id = p_id;
  perform set_config('basetec.orcamento_interno', '', true);
end;
$$;

revoke all on function public.orcamento_vincular_os(uuid, bigint) from public, anon;
grant execute on function public.orcamento_vincular_os(uuid, bigint) to authenticated;

-- ---------------------------------------------------------------------
-- 7. Tempo real: a base vê na hora quando o cliente responde
-- ---------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
        where pubname = 'supabase_realtime' and schemaname = 'public'
          and tablename = 'orcamentos') then
    alter publication supabase_realtime add table public.orcamentos;
  end if;
end $$;
