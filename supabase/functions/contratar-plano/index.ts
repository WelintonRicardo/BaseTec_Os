// Inicia a contratação de um plano pelo Asaas.
//
// O app envia: plano_codigo, tecnicos, metodo (e, no cartão, os dados do
// cartão, que vão direto ao Asaas e NUNCA são gravados nem registrados em log).
// O PREÇO é sempre calculado aqui, a partir da tabela planos_assinatura.
//
//   metodo = PIX | BOLETO     -> cria uma assinatura e devolve QR Code / boleto
//   metodo = CREDIT_CARD      -> com "cartao": assinatura com cobrança imediata
//                                no cartão informado no próprio app;
//                                sem "cartao": Asaas Checkout (página do Asaas)

import { asaas, ErroAsaas } from "../_shared/asaas.ts";
import { avisarAtendimento } from "../_shared/atendimento.ts";
import {
  arredondar,
  clienteAdmin,
  corsHeaders,
  dataBrasil,
  ErroNegocio,
  removerVazios,
  resposta,
  somenteDigitos,
  usuarioAutenticado,
} from "../_shared/comum.ts";

const METODOS = ["PIX", "BOLETO", "CREDIT_CARD"] as const;
type Metodo = (typeof METODOS)[number];

interface Entrada {
  plano_codigo?: unknown;
  tecnicos?: unknown;
  metodo?: unknown;
  periodicidade?: unknown;
  cartao?: unknown;
}

function ipDoCliente(req: Request): string {
  const xff = req.headers.get("x-forwarded-for") ?? "";
  const ip = xff.split(",")[0]?.trim() ||
    req.headers.get("cf-connecting-ip")?.trim() || "";

  return ip || "127.0.0.1";
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return resposta({ erro: "Método não permitido." }, 405);
  }

  try {
    const usuario = await usuarioAutenticado(req);
    const entrada = (await req.json().catch(() => ({}))) as Entrada;

    return resposta(await contratar(usuario.id, entrada, ipDoCliente(req)));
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

    // Erros de configuração do Asaas (chave/ambiente): mostra o motivo.
    if (e instanceof Error && e.message.includes("ASAAS_")) {
      return resposta({ erro: e.message, codigo: "config" }, 500);
    }

    return resposta(
      { erro: "Erro inesperado ao iniciar a contratação.", codigo: "interno" },
      500,
    );
  }
});

async function contratar(userId: string, entrada: Entrada, ip: string) {
  // -------------------------------------------------------------
  // 1. Entrada
  // -------------------------------------------------------------
  const planoCodigo = String(entrada.plano_codigo ?? "").trim();
  const tecnicos = Number(entrada.tecnicos);
  const metodo = String(entrada.metodo ?? "") as Metodo;
  const anual = String(entrada.periodicidade ?? "mensal") === "anual";
  // Plano anual: paga 10 meses de uma vez e usa 12.
  const MESES_COBRADOS_NO_ANO = 10;

  if (!planoCodigo) {
    throw new ErroNegocio(400, "Escolha um plano.", "entrada");
  }

  if (!Number.isInteger(tecnicos) || tecnicos < 1 || tecnicos > 200) {
    throw new ErroNegocio(400, "Quantidade de técnicos inválida.", "entrada");
  }

  if (!METODOS.includes(metodo)) {
    throw new ErroNegocio(400, "Forma de pagamento inválida.", "entrada");
  }

  const db = clienteAdmin();

  // -------------------------------------------------------------
  // 2. Quem é o usuário e qual é a empresa dele
  // -------------------------------------------------------------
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
      "Somente o administrador da empresa pode contratar um plano.",
    );
  }

  const { data: empresa, error: erroEmpresa } = await db
    .from("empresas")
    .select("*")
    .eq("id", empresaId)
    .single();

  if (erroEmpresa || !empresa) {
    throw new ErroNegocio(404, "Empresa não encontrada.");
  }

  const documento = somenteDigitos(empresa.documento);

  if (documento.length !== 11 && documento.length !== 14) {
    throw new ErroNegocio(
      422,
      "Complete os dados da empresa (CNPJ ou CPF) antes de contratar.",
      "dados_empresa",
    );
  }

  if (!String(empresa.email ?? "").includes("@")) {
    throw new ErroNegocio(
      422,
      "Informe o e-mail da empresa antes de contratar.",
      "dados_empresa",
    );
  }

  // -------------------------------------------------------------
  // 3. Plano e preço (calculados aqui, nunca vindos do app)
  // -------------------------------------------------------------
  const { data: plano } = await db
    .from("planos_assinatura")
    .select("*")
    .eq("codigo", planoCodigo)
    .eq("ativo", true)
    .maybeSingle();

  if (!plano) {
    throw new ErroNegocio(404, "Plano não encontrado ou indisponível.");
  }

  const incluidos = Number(plano.tecnicos_incluidos);

  if (!plano.permite_tecnico_adicional && tecnicos > incluidos) {
    throw new ErroNegocio(
      422,
      `O plano ${plano.nome} comporta no máximo ${incluidos} técnico(s).`,
      "tecnicos",
    );
  }

  const extras = plano.permite_tecnico_adicional
    ? Math.max(0, tecnicos - incluidos)
    : 0;

  const valorMensal = arredondar(
    Number(plano.preco_mensal) + extras * Number(plano.preco_tecnico_adicional),
  );

  // Valor de cada cobrança (mensal ou anual).
  const valor = anual ? arredondar(valorMensal * MESES_COBRADOS_NO_ANO) : valorMensal;
  const ciclo = anual ? "YEARLY" : "MONTHLY";

  if (!(valor > 0)) {
    throw new ErroNegocio(500, "Valor do plano inválido.", "config");
  }

  // -------------------------------------------------------------
  // 4. Situação atual da assinatura
  // -------------------------------------------------------------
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
      "Esta empresa tem acesso ilimitado e não precisa de pagamento.",
      "ilimitado",
    );
  }

  if (
    ["ativa", "inadimplente"].includes(assinatura.status) &&
    assinatura.gateway_assinatura_id &&
    !assinatura.cancela_em
  ) {
    throw new ErroNegocio(
      409,
      "Sua empresa já tem uma assinatura ativa. Para trocar de plano, use " +
        "Financeiro > Planos e assinatura > Trocar de plano.",
      "ja_ativa",
    );
  }

  // Remove uma tentativa anterior que ficou sem pagamento (evita cobranças
  // duplicadas quando a pessoa troca de forma de pagamento ou de plano).
  if (assinatura.gateway_assinatura_id) {
    await asaas.excluirAssinatura(assinatura.gateway_assinatura_id).catch((e) =>
      console.warn("Não foi possível excluir a assinatura anterior:", e.message)
    );

    // A cobrança antiga não existe mais: tira do histórico como "substituída"
    // (senão ela fica "Pendente" e duplica a lista).
    await db
      .from("pagamentos_assinatura")
      .update({
        status: "cancelado",
        motivo_cancelamento: "Cobrança substituída",
        cancelado_em: new Date().toISOString(),
        gateway_excluido_em: new Date().toISOString(),
      })
      .eq("empresa_id", empresaId)
      .eq("gateway_assinatura_id", assinatura.gateway_assinatura_id)
      .in("status", ["pendente", "vencido"])
      .is("aplicado_em", null);
  }

  if (assinatura.gateway_checkout_id) {
    await asaas.cancelarCheckout(assinatura.gateway_checkout_id).catch((e) =>
      console.warn("Não foi possível cancelar o checkout anterior:", e.message)
    );
  }

  // -------------------------------------------------------------
  // 5. Cliente no Asaas (criado uma vez e reaproveitado)
  // -------------------------------------------------------------
  const telefone = somenteDigitos(empresa.whatsapp || empresa.telefone);

  const dadosCliente = removerVazios({
    name: empresa.nome,
    cpfCnpj: documento,
    email: String(empresa.email).trim(),
    mobilePhone: telefone.length === 11 ? telefone : undefined,
    phone: telefone.length === 10 ? telefone : undefined,
    postalCode: somenteDigitos(empresa.cep).length === 8
      ? somenteDigitos(empresa.cep)
      : undefined,
    address: empresa.rua,
    addressNumber: empresa.numero,
    complement: empresa.complemento,
    province: empresa.bairro,
    externalReference: empresaId,
  });

  let clienteId: string = assinatura.gateway_cliente_id ?? "";

  if (clienteId) {
    // Melhor esforço: mantém os dados do cliente atualizados.
    await asaas.atualizarCliente(clienteId, dadosCliente).catch((e) =>
      console.warn("Não foi possível atualizar o cliente:", e.message)
    );
  } else {
    const criado = await asaas.criarCliente(dadosCliente);

    clienteId = criado.id;

    // Grava já: os avisos do webhook precisam achar a empresa por este id.
    await db
      .from("assinaturas_empresa")
      .update({ gateway: "asaas", gateway_cliente_id: clienteId })
      .eq("empresa_id", empresaId);
  }

  // -------------------------------------------------------------
  // 6. Quando começa a cobrança
  //    Durante o teste grátis, a primeira cobrança vence no último dia do
  //    teste (a pessoa não perde os dias que restam). Fora do teste, vence
  //    hoje.
  // -------------------------------------------------------------
  // Grava o que está sendo contratado ANTES de criar a cobrança: no cartão o
  // aviso de pagamento pode chegar antes da resposta do Asaas.
  await db
    .from("assinaturas_empresa")
    .update({
      plano_pendente_codigo: plano.codigo,
      tecnicos_adicionais_pendentes: extras,
      periodicidade_pendente: anual ? "anual" : "mensal",
    })
    .eq("empresa_id", empresaId);

  const hoje = dataBrasil();
  let vencimento = hoje;

  if (assinatura.status === "em_teste" && assinatura.teste_fim) {
    const fimDoTeste = dataBrasil(new Date(assinatura.teste_fim));

    if (fimDoTeste > hoje) vencimento = fimDoTeste;
  }

  // Assinatura cancelada que ainda tem dias pagos: a nova cobrança só vence
  // quando o acesso atual acaba (a pessoa não paga duas vezes pelo mesmo período).
  if (assinatura.cancela_em) {
    const fimDoAcesso = dataBrasil(new Date(assinatura.cancela_em));

    if (fimDoAcesso > hoje) vencimento = fimDoAcesso;
  }

  const descricao = `BaseTec OS - Plano ${plano.nome}` +
    (anual ? " (anual)" : "") +
    (extras > 0 ? ` + ${extras} técnico(s) adicional(is)` : "");

  let assinaturaId: string | null = null;
  let checkoutId: string | null = null;
  let checkoutUrl: string | null = null;
  let pagamento: Record<string, unknown> | null = null;

  // -------------------------------------------------------------
  // 7A. CARTÃO: checkout recorrente hospedado pelo Asaas
  // -------------------------------------------------------------
  const cartaoEntrada =
    entrada.cartao && typeof entrada.cartao === "object"
      ? (entrada.cartao as Record<string, unknown>)
      : null;

  if (metodo === "CREDIT_CARD" && cartaoEntrada) {
    // Cartão digitado no BaseTec OS: vai direto ao Asaas (não é gravado,
    // nem registrado em log). A cobrança é imediata.
    const numero = somenteDigitos(cartaoEntrada.numero);
    const titular = String(cartaoEntrada.nome ?? "").trim().slice(0, 80);
    const mes = somenteDigitos(cartaoEntrada.mes).padStart(2, "0");
    let ano = somenteDigitos(cartaoEntrada.ano);
    if (ano.length === 2) ano = `20${ano}`;
    const ccv = somenteDigitos(cartaoEntrada.cvv);
    const docTitular = somenteDigitos(cartaoEntrada.documento_titular) ||
      documento;
    const cep = somenteDigitos(cartaoEntrada.cep);
    const numeroEndereco = String(cartaoEntrada.numero_endereco ?? "")
      .trim().slice(0, 20);
    const fone = somenteDigitos(cartaoEntrada.telefone);

    if (
      numero.length < 13 || numero.length > 19 || titular.length < 3 ||
      !/^(0[1-9]|1[0-2])$/.test(mes) || ano.length !== 4 ||
      ccv.length < 3 || ccv.length > 4 ||
      (docTitular.length !== 11 && docTitular.length !== 14) ||
      cep.length !== 8 || !numeroEndereco ||
      (fone.length !== 10 && fone.length !== 11)
    ) {
      throw new ErroNegocio(
        400,
        "Confira os dados do cartão e do titular.",
        "cartao",
      );
    }

    vencimento = hoje;

    const assinaturaCriada = await asaas.criarAssinatura({
      customer: clienteId,
      billingType: "CREDIT_CARD",
      value: valor,
      nextDueDate: hoje,
      cycle: ciclo,
      description: descricao,
      externalReference: empresaId,
      creditCard: {
        holderName: titular,
        number: numero,
        expiryMonth: mes,
        expiryYear: ano,
        ccv,
      },
      creditCardHolderInfo: removerVazios({
        name: titular,
        email: String(empresa.email).trim(),
        cpfCnpj: docTitular,
        postalCode: cep,
        addressNumber: numeroEndereco,
        mobilePhone: fone.length === 11 ? fone : undefined,
        phone: fone.length === 10 ? fone : undefined,
      }),
      remoteIp: ip,
    });

    assinaturaId = assinaturaCriada.id;
  } else if (metodo === "CREDIT_CARD") {
    const appUrl = (Deno.env.get("APP_URL") ?? "").replace(/\/+$/, "");

    if (!appUrl) {
      throw new ErroNegocio(500, "APP_URL não configurada no servidor.", "config");
    }

    const checkout = await asaas.criarCheckout({
      billingTypes: ["CREDIT_CARD"],
      chargeTypes: ["RECURRENT"],
      minutesToExpire: 120,
      externalReference: empresaId,
      callback: {
        successUrl: `${appUrl}/?pagamento=sucesso`,
        cancelUrl: `${appUrl}/?pagamento=cancelado`,
        expiredUrl: `${appUrl}/?pagamento=expirado`,
      },
      items: [
        {
          name: `BaseTec OS - Plano ${plano.nome}`,
          description: descricao,
          quantity: 1,
          value: valor,
        },
      ],
      customer: clienteId,
      subscription: {
        cycle: ciclo,
        nextDueDate: `${vencimento} 23:59:59`,
      },
    });

    checkoutId = checkout.id;
    checkoutUrl = checkout.link ??
      `https://${
        Deno.env.get("ASAAS_ENV") === "production" ? "www" : "sandbox"
      }.asaas.com/checkoutSession/show?id=${checkout.id}`;
  } // -------------------------------------------------------------
  // 7B. PIX ou BOLETO: assinatura pela API
  // -------------------------------------------------------------
  else {
    const assinaturaCriada = await asaas.criarAssinatura({
      customer: clienteId,
      billingType: metodo,
      value: valor,
      nextDueDate: vencimento,
      cycle: ciclo,
      description: descricao,
      externalReference: empresaId,
    });

    assinaturaId = assinaturaCriada.id;
  }

  // Grava o que foi criado antes de buscar os detalhes: se algo falhar
  // depois, a próxima tentativa sabe o que limpar.
  await db
    .from("assinaturas_empresa")
    .update({
      gateway: "asaas",
      gateway_cliente_id: clienteId,
      gateway_assinatura_id: assinaturaId,
      gateway_checkout_id: checkoutId,
      plano_pendente_codigo: plano.codigo,
      tecnicos_adicionais_pendentes: extras,
      metodo_pagamento: metodo,
      // valor_mensal guarda sempre o valor de UM mês (no anual, a cobrança é 10x)
      valor_mensal: valorMensal,
      periodicidade_pendente: anual ? "anual" : "mensal",
    })
    .eq("empresa_id", empresaId);

  // -------------------------------------------------------------
  // 8. Detalhes da primeira cobrança (Pix e boleto)
  // -------------------------------------------------------------
  if (assinaturaId) {
    const lista = await asaas.listarCobrancasDaAssinatura(assinaturaId);
    const primeira = lista.data?.[0];

    if (primeira) {
      let pix: Record<string, unknown> | null = null;
      let linhaDigitavel: string | null = null;

      if (metodo === "PIX") {
        try {
          const qr = await asaas.qrCodePix(primeira.id);

          pix = {
            copia_cola: qr.payload,
            qr_base64: qr.encodedImage,
            expira_em: qr.expirationDate ?? null,
          };
        } catch (e) {
          console.warn("QR Code Pix indisponível:", (e as Error).message);
        }
      } else if (metodo === "BOLETO") {
        try {
          const linha = await asaas.linhaDigitavel(primeira.id);

          linhaDigitavel = linha.identificationField;
        } catch (e) {
          console.warn("Linha digitável indisponível:", (e as Error).message);
        }
      }

      await db.from("pagamentos_assinatura").upsert(
        {
          empresa_id: empresaId,
          gateway: "asaas",
          gateway_pagamento_id: primeira.id,
          gateway_assinatura_id: assinaturaId,
          status: "pendente",
          metodo,
          valor,
          vencimento: primeira.dueDate ?? vencimento,
          plano_codigo: plano.codigo,
          tecnicos_adicionais: extras,
          fatura_url: primeira.invoiceUrl ?? null,
          boleto_url: primeira.bankSlipUrl ?? null,
          linha_digitavel: linhaDigitavel,
          pix_copia_cola: pix ? (pix.copia_cola as string) : null,
          pix_qr_base64: pix ? (pix.qr_base64 as string) : null,
          pix_expira_em: pix ? (pix.expira_em as string | null) : null,
        },
        { onConflict: "gateway,gateway_pagamento_id" },
      );

      pagamento = {
        id: primeira.id,
        status: "pendente",
        fatura_url: primeira.invoiceUrl ?? null,
        boleto_url: primeira.bankSlipUrl ?? null,
        linha_digitavel: linhaDigitavel,
        pix,
      };
    }
  }

  await avisarAtendimento(
    `Plano contratado: ${empresa.nome_fantasia || empresa.nome}`,
    "Nova contratação de plano",
    [
      ["Empresa", empresa.nome_fantasia || empresa.nome],
      ["E-mail da empresa", empresa.email],
      ["Plano", plano.nome],
      ["Técnicos", tecnicos],
      ["Periodicidade", anual ? "anual" : "mensal"],
      ["Forma de pagamento", metodo],
      ["Valor da cobrança", valor],
    ],
  );

  return {
    ok: true,
    metodo,
    plano: plano.nome,
    valor,
    periodicidade: anual ? "anual" : "mensal",
    vencimento,
    pagamento,
    checkout_url: checkoutUrl,
  };
}