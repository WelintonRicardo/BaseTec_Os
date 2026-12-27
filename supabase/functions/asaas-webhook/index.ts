// Recebe os avisos (webhooks) do Asaas.
//
// Esta função NÃO usa o login do Supabase: quem chama é o Asaas. A proteção
// é o token enviado no cabeçalho "asaas-access-token", que precisa ser igual
// ao secret ASAAS_WEBHOOK_TOKEN. Por isso ela é publicada com --no-verify-jwt.
//
// A regra principal (idempotência, ativar plano, inadimplência) fica no banco,
// em processar_evento_asaas. Aqui só entra o passo extra do TÉCNICO ADICIONAL:
// quando a cobrança avulsa é paga, libera os técnicos e passa a assinatura
// mensal para o novo valor.

import { asaas } from "../_shared/asaas.ts";
import { clienteAdmin } from "../_shared/comum.ts";
import { enviarEmail, escaparHtml, modeloEmail } from "../_shared/email.ts";
import { avisarAtendimento } from "../_shared/atendimento.ts";

// Comparação em tempo constante (evita descobrir o token por tempo de resposta).
function tokensIguais(a: string, b: string): boolean {
  const codificador = new TextEncoder();
  const x = codificador.encode(a);
  const y = codificador.encode(b);

  if (x.length !== y.length) return false;

  let diferenca = 0;

  for (let i = 0; i < x.length; i++) diferenca |= x[i] ^ y[i];

  return diferenca === 0;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return new Response("Método não permitido.", { status: 405 });
  }

  const esperado = Deno.env.get("ASAAS_WEBHOOK_TOKEN");

  if (!esperado) {
    console.error("ASAAS_WEBHOOK_TOKEN não configurado.");

    return new Response("Configuração ausente.", { status: 500 });
  }

  const recebido = req.headers.get("asaas-access-token") ?? "";

  if (!tokensIguais(recebido, esperado)) {
    return new Response("Não autorizado.", { status: 401 });
  }

  let evento: Record<string, unknown>;

  try {
    evento = await req.json();
  } catch {
    return new Response("JSON inválido.", { status: 400 });
  }

  const db = clienteAdmin();

  const { data, error } = await db.rpc("processar_evento_asaas", {
    p_evento: evento,
  });

  if (error) {
    // Falha de infraestrutura: devolve erro para o Asaas tentar de novo.
    console.error("Erro ao processar evento:", error.message);

    return new Response("Erro ao processar.", { status: 500 });
  }

  console.log("EVENTO", evento.event, JSON.stringify(data));

  // ---------------------------------------------------------------
  // Técnico adicional pago
  // ---------------------------------------------------------------
  const tipo = String(evento.event ?? "");
  const pagamento = (evento.payment ?? {}) as Record<string, unknown>;
  const referencia = String(pagamento.externalReference ?? "");

  if (
    (tipo === "PAYMENT_CONFIRMED" || tipo === "PAYMENT_RECEIVED") &&
    referencia.startsWith("tecnico_adicional:") &&
    typeof pagamento.id === "string"
  ) {
    try {
      await liberarTecnicoAdicional(db, pagamento.id);
    } catch (e) {
      // Erro de verdade: o Asaas tenta de novo e o passo é refeito
      // (a liberação é idempotente).
      console.error("Erro ao liberar técnico adicional:", (e as Error).message);

      return new Response("Erro ao processar.", { status: 500 });
    }
  }

  // ---------------------------------------------------------------
  // Troca de plano paga (upgrade)
  // ---------------------------------------------------------------
  if (
    (tipo === "PAYMENT_CONFIRMED" || tipo === "PAYMENT_RECEIVED") &&
    referencia.startsWith("troca_plano:") &&
    typeof pagamento.id === "string"
  ) {
    try {
      await liberarTrocaPlano(db, pagamento.id);
    } catch (e) {
      console.error("Erro ao aplicar troca de plano:", (e as Error).message);

      return new Response("Erro ao processar.", { status: 500 });
    }
  }

  // ---------------------------------------------------------------
  // Recibo e avisos por e-mail (nunca derrubam o webhook)
  // ---------------------------------------------------------------
  try {
    await recibosEAvisos(db, tipo, pagamento);
  } catch (e) {
    console.error("Aviso/recibo falhou:", (e as Error).message);
  }

  // O Asaas espera HTTP 200 e só isso.
  return new Response(JSON.stringify({ received: true }), {
    status: 200,
    headers: { "Content-Type": "application/json" },
  });
});

// deno-lint-ignore no-explicit-any
async function liberarTecnicoAdicional(db: any, idPagamento: string) {
  const { data, error } = await db.rpc("aplicar_tecnico_adicional", {
    p_gateway_pagamento_id: idPagamento,
  });

  if (error) throw new Error(error.message);

  console.log("TECNICO_ADICIONAL", JSON.stringify(data));

  // Já estava tudo sincronizado com o Asaas, ou não é desta cobrança.
  if (!data || data.sincronizar !== true) return;

  await asaas.atualizarAssinatura(String(data.gateway_assinatura_id), {
    value: Number(data.novo_valor_mensal),
    updatePendingPayments: true,
  });

  const { error: erroMarcar } = await db.rpc("marcar_tecnico_sincronizado", {
    p_gateway_pagamento_id: idPagamento,
  });

  if (erroMarcar) throw new Error(erroMarcar.message);
}


// deno-lint-ignore no-explicit-any
async function liberarTrocaPlano(db: any, idPagamento: string) {
  const { data, error } = await db.rpc("aplicar_troca_plano", {
    p_gateway_pagamento_id: idPagamento,
  });

  if (error) throw new Error(error.message);

  console.log("TROCA_PLANO", JSON.stringify(data));

  if (!data || data.sincronizar !== true) return;

  await asaas.atualizarAssinatura(String(data.gateway_assinatura_id), {
    value: Number(data.novo_valor_mensal),
    updatePendingPayments: true,
  });

  const { error: erroMarcar } = await db.rpc("marcar_tecnico_sincronizado", {
    p_gateway_pagamento_id: idPagamento,
  });

  if (erroMarcar) throw new Error(erroMarcar.message);
}

const BRL = (v: unknown) =>
  Number(v ?? 0).toLocaleString("pt-BR", { style: "currency", currency: "BRL" });

// deno-lint-ignore no-explicit-any
async function recibosEAvisos(db: any, tipo: string, pagamento: Record<string, any>) {
  const idPag = typeof pagamento.id === "string" ? pagamento.id : "";

  if (!idPag) return;

  const pago = tipo === "PAYMENT_CONFIRMED" || tipo === "PAYMENT_RECEIVED";
  const falhou = tipo === "PAYMENT_OVERDUE" ||
    tipo === "PAYMENT_CREDIT_CARD_CAPTURE_REFUSED";

  if (!pago && !falhou) return;

  const { data: linha } = await db
    .from("pagamentos_assinatura")
    .select("id, empresa_id, valor, vencimento, fatura_url, aviso_falha_em, aviso_recibo_em")
    .eq("gateway", "asaas")
    .eq("gateway_pagamento_id", idPag)
    .maybeSingle();

  if (!linha) return;

  const { data: empresa } = await db
    .from("empresas")
    .select("nome, nome_fantasia, email")
    .eq("id", linha.empresa_id)
    .maybeSingle();

  const nome = escaparHtml(empresa?.nome_fantasia || empresa?.nome || "sua empresa");
  const destino = String(empresa?.email ?? "");

  // ---- Recibo
  if (pago) {
    const recibo = typeof pagamento.transactionReceiptUrl === "string"
      ? pagamento.transactionReceiptUrl
      : null;

    if (recibo) {
      await db.from("pagamentos_assinatura").update({ recibo_url: recibo }).eq("id", linha.id);
    }

    if (!linha.aviso_recibo_em && destino) {
      // Marca antes de enviar: se o Asaas repetir o aviso, não duplica o e-mail.
      const { data: marcou } = await db
        .from("pagamentos_assinatura")
        .update({ aviso_recibo_em: new Date().toISOString() })
        .eq("id", linha.id)
        .is("aviso_recibo_em", null)
        .select("id");

      if (marcou && marcou.length > 0) {
        const link = recibo ?? linha.fatura_url;
        const ok = await enviarEmail({
          para: destino,
          assunto: "Pagamento confirmado - BaseTec OS",
          html: modeloEmail(
            "Pagamento confirmado",
            `<p>Olá, ${nome}!</p><p>Recebemos o pagamento de <b>${BRL(linha.valor)}</b> da sua assinatura do BaseTec OS. Obrigado!</p>` +
              (link ? `<p><a href="${escaparHtml(link)}">Ver recibo</a></p>` : ""),
          ),
        });

        if (!ok) {
          await db.from("pagamentos_assinatura").update({ aviso_recibo_em: null }).eq("id", linha.id);
        }

        await avisarAtendimento(
          `Pagamento confirmado: ${empresa?.nome_fantasia || empresa?.nome || ""}`,
          "Pagamento confirmado",
          [
            ["Empresa", empresa?.nome_fantasia || empresa?.nome],
            ["Valor", BRL(linha.valor)],
            ["E-mail da empresa", destino],
          ],
        );
      }
    }

    return;
  }

  // ---- Falha de pagamento
  if (falhou && !linha.aviso_falha_em && destino) {
    const { data: marcou } = await db
      .from("pagamentos_assinatura")
      .update({ aviso_falha_em: new Date().toISOString() })
      .eq("id", linha.id)
      .is("aviso_falha_em", null)
      .select("id");

    if (marcou && marcou.length > 0) {
      const recusado = tipo === "PAYMENT_CREDIT_CARD_CAPTURE_REFUSED";
      const link = linha.fatura_url;
      const ok = await enviarEmail({
        para: destino,
        assunto: recusado
          ? "Não conseguimos cobrar seu cartão - BaseTec OS"
          : "Pagamento em atraso - BaseTec OS",
        html: modeloEmail(
          recusado ? "Cartão recusado" : "Pagamento em atraso",
          `<p>Olá, ${nome}!</p><p>${
            recusado
              ? "Não foi possível cobrar o cartão da sua assinatura do BaseTec OS."
              : `A cobrança de <b>${BRL(linha.valor)}</b> da sua assinatura do BaseTec OS está em atraso.`
          }</p><p>Regularize em poucos dias para evitar o bloqueio do acesso.</p>` +
            (link ? `<p><a href="${escaparHtml(link)}">Pagar agora</a></p>` : "") +
            `<p>Você também pode pagar em <b>Financeiro &gt; Planos e assinatura</b> dentro do app.</p>`,
        ),
      });

      if (!ok) {
        await db.from("pagamentos_assinatura").update({ aviso_falha_em: null }).eq("id", linha.id);
      }

      await avisarAtendimento(
        `${recusado ? "Cartão recusado" : "Pagamento em atraso"}: ${
          empresa?.nome_fantasia || empresa?.nome || ""
        }`,
        recusado ? "Cartão recusado" : "Pagamento em atraso",
        [
          ["Empresa", empresa?.nome_fantasia || empresa?.nome],
          ["Valor", BRL(linha.valor)],
          ["E-mail da empresa", destino],
        ],
      );
    }
  }
}
