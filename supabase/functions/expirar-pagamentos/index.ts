// Expira cobranças de contratação em aberto há mais de 24 horas e exclui
// essas cobranças no Asaas (para ninguém conseguir pagar uma cobrança
// cancelada). Roda a cada 15 minutos (agendador do banco).
//
// Segurança: NÃO usa o login do Supabase. Quem chama é o agendador, com o
// cabeçalho "x-cron-secret" igual ao secret CRON_SECRET.
// Publicar com --no-verify-jwt.

import { clienteAdmin } from "../_shared/comum.ts";
import { asaas, ErroAsaas } from "../_shared/asaas.ts";

function tokensIguais(a: string, b: string): boolean {
  const c = new TextEncoder();
  const x = c.encode(a);
  const y = c.encode(b);

  if (x.length !== y.length) return false;

  let d = 0;

  for (let i = 0; i < x.length; i++) d |= x[i] ^ y[i];

  return d === 0;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return new Response("Método não permitido.", { status: 405 });
  }

  const esperado = Deno.env.get("CRON_SECRET");

  if (!esperado) {
    console.error("CRON_SECRET não configurado.");
    return new Response("Configuração ausente.", { status: 500 });
  }

  if (!tokensIguais(req.headers.get("x-cron-secret") ?? "", esperado)) {
    return new Response("Não autorizado.", { status: 401 });
  }

  const db = clienteAdmin();

  // 1. Marca como canceladas as que passaram de 24 horas.
  const { data: expiradas, error: erroExpirar } = await db.rpc(
    "expirar_pagamentos_abertos",
    { p_empresa: null },
  );

  if (erroExpirar) {
    console.error("Erro ao expirar pagamentos:", erroExpirar.message);
    return new Response("Erro ao processar.", { status: 500 });
  }

  // 2. Exclui no Asaas o que foi cancelado (por prazo ou por reajuste).
  const { data: linhas, error: erroLer } = await db
    .from("pagamentos_assinatura")
    .select("id, empresa_id, tipo, gateway_pagamento_id, gateway_assinatura_id")
    .eq("gateway", "asaas")
    .eq("status", "cancelado")
    .not("motivo_cancelamento", "is", null)
    .is("gateway_excluido_em", null)
    .limit(50);

  if (erroLer) {
    console.error("Erro ao listar cancelados:", erroLer.message);
    return new Response("Erro ao processar.", { status: 500 });
  }

  let excluidas = 0;

  for (const l of linhas ?? []) {
    try {
      if (l.tipo === "assinatura" && l.gateway_assinatura_id) {
        await asaas.excluirAssinatura(l.gateway_assinatura_id);

        // A tentativa de contratação acabou: limpa o que ficou pendente.
        await db
          .from("assinaturas_empresa")
          .update({
            gateway_assinatura_id: null,
            plano_pendente_codigo: null,
          })
          .eq("empresa_id", l.empresa_id)
          .eq("gateway_assinatura_id", l.gateway_assinatura_id);
      } else if (l.gateway_pagamento_id) {
        await asaas.excluirCobranca(l.gateway_pagamento_id);
      }
    } catch (e) {
      // 404 = já não existe no Asaas: serve como excluída.
      if (!(e instanceof ErroAsaas) || e.status !== 404) {
        console.warn("Não foi possível excluir no Asaas:", (e as Error).message);
        continue;
      }
    }

    await db
      .from("pagamentos_assinatura")
      .update({ gateway_excluido_em: new Date().toISOString() })
      .eq("id", l.id);

    excluidas++;
  }

  return Response.json({ ok: true, expiradas, excluidas_no_gateway: excluidas });
});
