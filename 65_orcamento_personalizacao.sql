-- 65_orcamento_personalizacao.sql
-- Personalização do orçamento que o cliente recebe: cor da empresa, modelo
-- da mensagem do WhatsApp, mensagem de aprovação e os 4 destaques.
-- Só soma colunas e atualiza a função pública. Pode rodar de novo.

alter table public.empresa_config_comercial
  add column if not exists orcamento_cor          text,
  add column if not exists orcamento_msg_whatsapp text,
  add column if not exists orcamento_msg_aprovado text,
  add column if not exists orcamento_destaques    text;

alter table public.empresa_config_comercial
  drop constraint if exists empresa_config_orcamento_cor_check;
alter table public.empresa_config_comercial
  add constraint empresa_config_orcamento_cor_check
  check (orcamento_cor is null or orcamento_cor ~ '^#[0-9A-Fa-f]{6}$');

-- A página do cliente passa a receber também a personalização da empresa
-- (só cor, mensagem de aprovação e destaques; nada mais da configuração).
create or replace function public.orcamento_publico(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  o        public.orcamentos%rowtype;
  e        jsonb;
  c        jsonb;
  v_propria boolean;
begin
  if coalesce(p_token, '') !~ '^[0-9a-f]{64}$' then
    return jsonb_build_object('encontrado', false);
  end if;

  select * into o from public.orcamentos where token = p_token;

  if not found or o.status = 'rascunho' then
    return jsonb_build_object('encontrado', false);
  end if;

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
  select to_jsonb(k) into c
    from public.empresa_config_comercial k where k.empresa_id = o.empresa_id;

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
    ),
    'config', jsonb_build_object(
      'cor', coalesce(c->>'orcamento_cor', ''),
      'msg_aprovado', coalesce(c->>'orcamento_msg_aprovado', ''),
      'destaques', coalesce(c->>'orcamento_destaques', '')
    )
  );
end;
$$;

revoke all on function public.orcamento_publico(text) from public;
grant execute on function public.orcamento_publico(text) to anon, authenticated;
