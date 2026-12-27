// Adiciona técnicos a uma assinatura JÁ ATIVA.
//
// Entrada: { quantidade: 1..50, metodo?: "PIX" | "BOLETO", simular?: boolean }
//
// Como funciona:
//  - Hoje a empresa paga só o proporcional dos dias que faltam no ciclo
//    (cobrança avulsa por Pix ou boleto).
//  - Quando o pagamento é confirmado, o webhook libera os técnicos e passa a
//    assinatura mensal para o novo valor (veja asaas-webhook).
//  - "simular: true" só calcula e devolve os valores, sem cobrar nada.
// O preço é sempre calculado aqui, a partir de planos_assinatura.

import { asaas, ErroAsaas } from "../_shared/asaas.ts";
import {
  arredondar,
  clienteAdmin,
  corsHeaders,
  dataBrasil,
  ErroNegocio,
  resposta,
  usuarioAutenticado,
} from "../_shared/comum.ts";

const METODOS = ["PIX", "BOLETO"] as const;
type Metodo = (typeof METODOS)[number];

// Valor mínimo que o Asaas aceita numa cobrança.
const VALOR_MINIMO = 5;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return resposta({ erro: "Método não permitido." }, 405);
  }

  try {
    const usuario = await usuarioAutenticado(req);
    const entrada = (await req.json().catch(() => ({}))) as Record<
      string,
      unknown
    >;

    return resposta(await processar(usuario.id, entrada));
  } catch (e) {
    if (e instanceof ErroNegocio) {
      return resposta({ erro: e.message, codigo: e.codigo }, e.status);
    }

    if (e instanceof ErroAsaas) {
      console.error("ASAAS", e.status, JSON.stringify(e.detalhes));

      return resposta(
        {
          erro: `O gateway de pagamento recusou a operação: ${e.message}`,
          codigo: "gateway",
        },
        502,
      );
    }

    console.error("ERRO INESPERADO", e);

    return resposta(
      { erro: "Erro inesperado ao adicionar técnico.", codigo: "interno" },
      500,
    );
  }
});

async function processar(userId: string, entrada: Record<string, unknown>) {
  const quantidade = Number(entrada.quantidade);
  const simular = entrada.simular === true;
  const metodo = String(entrada.metodo ?? "PIX") as Metodo;

  if (!Number.isInteger(quantidade) || quantidade < 1 || quantidade > 50) {
    throw new ErroNegocio(400, "Informe de 1 a 50 técnicos.", "entrada");
  }

  if (!simular && !METODOS.includes(metodo)) {
    throw new ErroNegocio(400, "Forma de pagamento inválida.", "entrada");
  }

  const db = clienteAdmin();

  // ---------------------------------------------------------- usuário
  const { data: perfil } = await db
    .from("perfis")
    .select("empresa_id, acesso")
    .or(`id.eq.${userId},user_id.eq.${userId}`)
    .limit(1)
    .maybeSingle();

  const empresaId: string | undefined = perfil?.empresa_id;

  if (!empresaId) {
    throw new ErroNegocio(403, "Nenhuma empresa vinculada a este usuário.");
  }

  if (["tecnico", "administrador"].includes(String(perfil?.acesso ?? "").toLowerCase())) {
    throw new ErroNegocio(
      403,
      "Somente o administrador da empresa pode contratar técnicos.",
    );
  }

  // ------------------------------------------------------- assinatura
  const { data: assinatura } = await db
    .from("assinaturas_empresa")
    .select("*")
    .eq("empresa_id", empresaId)
    .maybeSingle();

  if (!assinatura) {
    throw new ErroNegocio(409, "Assinatura da empresa não encontrada.");
  }

  if (assinatura.acesso_ilimitado) {
    throw new ErroNegocio(
      409,
      "Esta empresa tem acesso ilimitado e não precisa contratar técnicos.",
      "ilimitado",
    );
  }

  if (assinatura.status !== "ativa" || !assinatura.gateway_assinatura_id) {
    throw new ErroNegocio(
      409,
      assinatura.status === "inadimplente"
        ? "Regularize o pagamento pendente antes de adicionar técnicos."
        : "Para adicionar técnicos, primeiro contrate um plano.",
      "sem_assinatura_ativa",
    );
  }

  if (assinatura.cancela_em) {
    throw new ErroNegocio(
      409,
      "A assinatura está cancelada. Contrate um plano novamente para adicionar técnicos.",
      "cancelada",
    );
  }

  if (assinatura.periodicidade === "anual") {
    throw new ErroNegocio(
      409,
      "Seu plano é anual e não permite adicionar técnicos por aqui. " +
        "Fale com o suporte para ajustar.",
      "plano_anual",
    );
  }

  if (
    assinatura.plano_pendente_codigo &&
    (assinatura.plano_pendente_codigo !== assinatura.plano_codigo ||
      Number(assinatura.tecnicos_adicionais_pendentes ?? 0) !==
        Number(assinatura.tecnicos_adicionais ?? 0))
  ) {
    throw new ErroNegocio(
      409,
      "Há uma mudança de plano agendada para a próxima renovação. " +
        "Aguarde a renovação para adicionar técnicos.",
      "mudanca_agendada",
    );
  }

  const { data: plano } = await db
    .from("planos_assinatura")
    .select("*")
    .eq("codigo", assinatura.plano_codigo)
    .maybeSingle();

  if (!plano) {
    throw new ErroNegocio(404, "Plano da empresa não encontrado.");
  }

  if (!plano.permite_tecnico_adicional) {
    throw new ErroNegocio(
      422,
      `O plano ${plano.nome} não permite técnicos adicionais. ` +
        "Faça upgrade para um plano maior.",
      "plano_sem_adicional",
    );
  }

  // --------------------------------------------------------- valores
  const precoTecnico = Number(plano.preco_tecnico_adicional);
  const extrasAtuais = Number(assinatura.tecnicos_adicionais ?? 0);
  const novosExtras = extrasAtuais + quantidade;

  const novoValorMensal = arredondar(
    Number(plano.preco_mensal) + novosExtras * precoTecnico,
  );

  const mensalDosNovos = arredondar(quantidade * precoTecnico);

  // Proporcional aos dias que faltam no ciclo atual.
  const agora = Date.now();
  const inicio = assinatura.ciclo_inicio
    ? new Date(assinatura.ciclo_inicio).getTime()
    : NaN;
  const fim = assinatura.ciclo_fim
    ? new Date(assinatura.ciclo_fim).getTime()
    : NaN;

  let fator = 1;
  let diasRestantes = 30;
  let diasCiclo = 30;

  if (Number.isFinite(inicio) && Number.isFinite(fim) && fim > inicio) {
    diasCiclo = Math.max(1, Math.round((fim - inicio) / 86_400_000));
    diasRestantes = Math.min(
      diasCiclo,
      Math.max(1, Math.ceil((fim - agora) / 86_400_000)),
    );
    fator = diasRestantes / diasCiclo;
  }

  const proporcional = arredondar(mensalDosNovos * fator);
  const valorAgora = Math.max(VALOR_MINIMO, proporcional);

  const calculo = {
    quantidade,
    plano: plano.nome,
    preco_tecnico: precoTecnico,
    mensal_dos_novos: mensalDosNovos,
    valor_agora: valorAgora,
    dias_restantes: diasRestantes,
    dias_ciclo: diasCiclo,
    novo_valor_mensal: novoValorMensal,
    tecnicos_adicionais_depois: novosExtras,
    tecnicos_total_depois: Number(plano.tecnicos_incluidos) + novosExtras,
    proximo_vencimento: assinatura.ciclo_fim
      ? dataBrasil(new Date(assinatura.ciclo_fim))
      : null,
  };

  if (simular) {
    return { ok: true, simulacao: true, ...calculo };
  }

  // -------------------------------------------------- cobrança avulsa
  // Se sobrou uma tentativa anterior sem pagar, remove (evita duplicidade).
  const { data: antigas } = await db
    .from("pagamentos_assinatura")
    .select("id, gateway_pagamento_id")
    .eq("empresa_id", empresaId)
    .eq("tipo", "tecnico_adicional")
    .is("aplicado_em", null)
    .in("status", ["pendente", "vencido"]);

  for (const a of antigas ?? []) {
    await asaas.excluirCobranca(a.gateway_pagamento_id).catch((e) =>
      console.warn("Não foi possível excluir cobrança antiga:", e.message)
    );

    await db
      .from("pagamentos_assinatura")
      .update({ status: "cancelado" })
      .eq("id", a.id);
  }

  if (!assinatura.gateway_cliente_id) {
    throw new ErroNegocio(409, "Cliente de pagamento não encontrado.");
  }

  const hoje = dataBrasil();
  const vencimento = metodo === "BOLETO"
    ? dataBrasil(new Date(Date.now() + 3 * 86_400_000))
    : hoje;

  const cobranca = await asaas.criarCobranca({
    customer: assinatura.gateway_cliente_id,
    billingType: metodo,
    value: valorAgora,
    dueDate: vencimento,
    description: `BaseTec OS - ${quantidade} técnico(s) adicional(is) ` +
      `(proporcional a ${diasRestantes} dia(s))`,
    externalReference: `tecnico_adicional:${empresaId}`,
  });

  let pix: Record<string, unknown> | null = null;
  let linhaDigitavel: string | null = null;

  if (metodo === "PIX") {
    try {
      const qr = await asaas.qrCodePix(cobranca.id);

      pix = {
        copia_cola: qr.payload,
        qr_base64: qr.encodedImage,
        expira_em: qr.expirationDate ?? null,
      };
    } catch (e) {
      console.warn("QR Code Pix indisponível:", (e as Error).message);
    }
  } else {
    try {
      const linha = await asaas.linhaDigitavel(cobranca.id);

      linhaDigitavel = linha.identificationField;
    } catch (e) {
      console.warn("Linha digitável indisponível:", (e as Error).message);
    }
  }

  const { error: erroGravar } = await db.from("pagamentos_assinatura").upsert(
    {
      empresa_id: empresaId,
      gateway: "asaas",
      gateway_pagamento_id: cobranca.id,
      gateway_assinatura_id: null,
      status: "pendente",
      metodo,
      valor: valorAgora,
      vencimento: cobranca.dueDate ?? vencimento,
      plano_codigo: plano.codigo,
      tipo: "tecnico_adicional",
      tecnicos_incrementais: quantidade,
      fatura_url: cobranca.invoiceUrl ?? null,
      boleto_url: cobranca.bankSlipUrl ?? null,
      linha_digitavel: linhaDigitavel,
      pix_copia_cola: pix ? (pix.copia_cola as string) : null,
      pix_qr_base64: pix ? (pix.qr_base64 as string) : null,
      pix_expira_em: pix ? (pix.expira_em as string | null) : null,
    },
    { onConflict: "gateway,gateway_pagamento_id" },
  );

  if (erroGravar) {
    console.error("Erro ao gravar cobrança:", erroGravar.message);
    throw new ErroNegocio(
      500,
      "A cobrança foi criada, mas não foi possível registrá-la. Tente novamente.",
      "interno",
    );
  }

  return {
    ok: true,
    metodo,
    plano: plano.nome,
    valor: valorAgora,
    vencimento: cobranca.dueDate ?? vencimento,
    pagamento: {
      id: cobranca.id,
      status: "pendente",
      fatura_url: cobranca.invoiceUrl ?? null,
      boleto_url: cobranca.bankSlipUrl ?? null,
      linha_digitavel: linhaDigitavel,
      pix,
    },
    checkout_url: null,
    tipo: "tecnico_adicional",
    ...calculo,
  };
}
