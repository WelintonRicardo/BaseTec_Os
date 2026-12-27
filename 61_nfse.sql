-- 61_nfse.sql
-- NFS-e (Nota Fiscal de Serviços): configuração fiscal por empresa e notas.
-- Somente mudanças aditivas. Pode rodar mais de uma vez sem erro.
-- NENHUMA chave de emissor (Focus NFe, eNotas etc.) fica nestas tabelas:
-- quando o emissor for conectado, as chaves ficam só nos secrets do Supabase.

-- ---------------------------------------------------------------------
-- 1. Configuração fiscal (uma linha por empresa)
-- ---------------------------------------------------------------------
create table if not exists public.nfse_config (
  empresa_id                  uuid primary key
                              references public.empresas(id) on delete cascade,
  razao_social                text not null default '',
  nome_fantasia               text not null default '',
  cnpj                        text not null default '',
  inscricao_municipal         text not null default '',
  regime_tributario           text not null default 'simples_nacional',
  municipio                   text not null default '',
  uf                          text not null default '',
  codigo_municipio_ibge       text not null default '',
  codigo_servico              text not null default '14.01',
  codigo_tributacao_municipal text not null default '',
  cnae                        text not null default '',
  descricao_padrao            text not null default '',
  aliquota_iss                numeric(5,2) not null default 2.00,
  iss_retido_padrao           boolean not null default false,
  serie                       text not null default '1',
  ambiente                    text not null default 'homologacao',
  emissor                     text not null default 'nenhum',
  email_copia                 text not null default '',
  atualizado_em               timestamptz not null default now()
);

alter table public.nfse_config drop constraint if exists nfse_config_regime_check;
alter table public.nfse_config add constraint nfse_config_regime_check
  check (regime_tributario in ('mei','simples_nacional','lucro_presumido','lucro_real'));

alter table public.nfse_config drop constraint if exists nfse_config_ambiente_check;
alter table public.nfse_config add constraint nfse_config_ambiente_check
  check (ambiente in ('homologacao','producao'));

alter table public.nfse_config drop constraint if exists nfse_config_emissor_check;
alter table public.nfse_config add constraint nfse_config_emissor_check
  check (emissor in ('nenhum','focusnfe','enotas','plugnotas','outro'));

alter table public.nfse_config drop constraint if exists nfse_config_aliquota_check;
alter table public.nfse_config add constraint nfse_config_aliquota_check
  check (aliquota_iss >= 0 and aliquota_iss <= 5);

-- ---------------------------------------------------------------------
-- 2. Notas
-- ---------------------------------------------------------------------
create table if not exists public.nfse_notas (
  id                    uuid primary key default gen_random_uuid(),
  empresa_id            uuid not null
                        references public.empresas(id) on delete cascade,
  numero_interno        integer not null default 0,
  status                text not null default 'rascunho',

  ordem_servico_id      bigint,
  numero_os             text,

  tomador_nome          text not null,
  tomador_tipo          text not null default 'pf',
  tomador_documento     text not null default '',
  tomador_email         text not null default '',
  tomador_telefone      text not null default '',
  tomador_cep           text not null default '',
  tomador_logradouro    text not null default '',
  tomador_numero        text not null default '',
  tomador_complemento   text not null default '',
  tomador_bairro        text not null default '',
  tomador_cidade        text not null default '',
  tomador_uf            text not null default '',

  descricao_servico     text not null,
  codigo_servico        text not null default '',

  valor_servicos        numeric(12,2) not null,
  valor_desconto        numeric(12,2) not null default 0,
  valor_deducoes        numeric(12,2) not null default 0,
  aliquota_iss          numeric(5,2) not null default 0,
  iss_retido            boolean not null default false,
  valor_iss             numeric(12,2) not null default 0,
  valor_liquido         numeric(12,2) not null default 0,

  competencia           date not null default current_date,
  data_emissao          date,

  numero_nfse           text not null default '',
  codigo_verificacao    text not null default '',
  link_nota             text not null default '',
  motivo_rejeicao       text not null default '',
  motivo_cancelamento   text not null default '',
  observacoes           text not null default '',

  criado_por            uuid,
  criado_em             timestamptz not null default now(),
  atualizado_em         timestamptz not null default now()
);

alter table public.nfse_notas drop constraint if exists nfse_notas_status_check;
alter table public.nfse_notas add constraint nfse_notas_status_check
  check (status in ('rascunho','pronta','enviando','emitida','rejeitada','cancelada'));

alter table public.nfse_notas drop constraint if exists nfse_notas_tomador_tipo_check;
alter table public.nfse_notas add constraint nfse_notas_tomador_tipo_check
  check (tomador_tipo in ('pf','pj'));

alter table public.nfse_notas drop constraint if exists nfse_notas_valores_check;
alter table public.nfse_notas add constraint nfse_notas_valores_check
  check (valor_servicos > 0 and valor_desconto >= 0 and valor_deducoes >= 0
         and aliquota_iss >= 0 and aliquota_iss <= 5);

create unique index if not exists nfse_notas_numero_interno_uq
  on public.nfse_notas (empresa_id, numero_interno);

create index if not exists nfse_notas_empresa_status_idx
  on public.nfse_notas (empresa_id, status, criado_em desc);

-- ---------------------------------------------------------------------
-- 3. Regras no banco: número interno, ISS, líquido e proteção da nota
-- ---------------------------------------------------------------------
create or replace function public.nfse_aplicar_regras()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  v_base numeric(12,2);
begin
  if tg_op = 'INSERT' then
    -- Numeração sequencial por empresa (sem repetir, mesmo com 2 cliques).
    perform pg_advisory_xact_lock(hashtext('nfse:' || new.empresa_id::text));

    select coalesce(max(numero_interno), 0) + 1
      into new.numero_interno
      from public.nfse_notas
     where empresa_id = new.empresa_id;

    if new.criado_por is null then
      new.criado_por := auth.uid();
    end if;
  else
    if old.status = 'cancelada' then
      raise exception 'Nota cancelada não pode ser alterada.';
    end if;

    if old.status = 'emitida' and new.status not in ('emitida','cancelada') then
      raise exception 'Nota emitida só pode ser cancelada.';
    end if;

    if old.status = 'emitida' and new.status = 'emitida'
       and (new.valor_servicos is distinct from old.valor_servicos
         or new.tomador_nome is distinct from old.tomador_nome
         or new.descricao_servico is distinct from old.descricao_servico) then
      raise exception 'Nota emitida não pode ter valores ou dados alterados.';
    end if;

    -- O número interno nunca muda.
    new.numero_interno := old.numero_interno;
  end if;

  if new.status = 'emitida' and btrim(coalesce(new.numero_nfse, '')) = '' then
    raise exception 'Informe o número da NFS-e para marcar como emitida.';
  end if;

  if new.status = 'cancelada' and btrim(coalesce(new.motivo_cancelamento, '')) = '' then
    raise exception 'Informe o motivo do cancelamento.';
  end if;

  if (coalesce(new.valor_desconto, 0) + coalesce(new.valor_deducoes, 0))
       > new.valor_servicos then
    raise exception 'Desconto e deduções não podem passar do valor do serviço.';
  end if;

  v_base := round(greatest(
    new.valor_servicos - coalesce(new.valor_desconto, 0)
      - coalesce(new.valor_deducoes, 0), 0), 2);

  new.valor_iss := round(v_base * coalesce(new.aliquota_iss, 0) / 100, 2);

  new.valor_liquido := case when new.iss_retido
                         then v_base - new.valor_iss
                         else v_base end;

  new.atualizado_em := now();

  return new;
end;
$$;

drop trigger if exists trg_nfse_regras on public.nfse_notas;
create trigger trg_nfse_regras
  before insert or update on public.nfse_notas
  for each row execute function public.nfse_aplicar_regras();

create or replace function public.nfse_config_atualizado()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.atualizado_em := now();
  return new;
end;
$$;

drop trigger if exists trg_nfse_config_atualizado on public.nfse_config;
create trigger trg_nfse_config_atualizado
  before update on public.nfse_config
  for each row execute function public.nfse_config_atualizado();

-- ---------------------------------------------------------------------
-- 4. Segurança: só o gestor da própria empresa
-- ---------------------------------------------------------------------
alter table public.nfse_config enable row level security;
alter table public.nfse_notas enable row level security;

drop policy if exists nfse_config_gestor on public.nfse_config;
create policy nfse_config_gestor on public.nfse_config
  for all to authenticated
  using (empresa_id = public.minha_empresa_id() and public.sou_gestor())
  with check (empresa_id = public.minha_empresa_id() and public.sou_gestor());

drop policy if exists nfse_notas_ler on public.nfse_notas;
create policy nfse_notas_ler on public.nfse_notas
  for select to authenticated
  using (empresa_id = public.minha_empresa_id() and public.sou_gestor());

drop policy if exists nfse_notas_criar on public.nfse_notas;
create policy nfse_notas_criar on public.nfse_notas
  for insert to authenticated
  with check (empresa_id = public.minha_empresa_id() and public.sou_gestor());

drop policy if exists nfse_notas_alterar on public.nfse_notas;
create policy nfse_notas_alterar on public.nfse_notas
  for update to authenticated
  using (empresa_id = public.minha_empresa_id() and public.sou_gestor())
  with check (empresa_id = public.minha_empresa_id() and public.sou_gestor());

-- Só rascunho pode ser apagado; o resto se cancela (fica o registro fiscal).
drop policy if exists nfse_notas_apagar_rascunho on public.nfse_notas;
create policy nfse_notas_apagar_rascunho on public.nfse_notas
  for delete to authenticated
  using (empresa_id = public.minha_empresa_id()
         and public.sou_gestor()
         and status = 'rascunho');

revoke all on public.nfse_config from anon;
revoke all on public.nfse_notas from anon;
grant select, insert, update on public.nfse_config to authenticated;
grant select, insert, update, delete on public.nfse_notas to authenticated;
