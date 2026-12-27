// Gerencia uma assinatura JÁ ATIVA.
//
// Entrada: { acao, ... }
//   simular_troca    { plano_codigo, tecnicos }                  só calcula
//   trocar_plano     { plano_codigo, tecnicos, metodo? }         upgrade: cobra a diferença
//                                                                proporcional (Pix/boleto);
//                                                                downgrade: vale na renovação
//   reduzir_tecnicos { quantidade }                              menos técnicos adicionais,
//                                                                vale na renovação
//   cancelar         {}                                          para as cobranças; o acesso
//                                                                continua até o fim do ciclo
//
// Somente o gestor. O preço é sempre calculado aqui (planos_assinatura).
// Publicar com login obrigatório (sem --no-verify-jwt).

import { asaas, ErroAsaas } from "../_shared/asaas.ts";
import { avisarAtendimento } from "../_shared/atendimento.ts";
import {
  arredondar,
  clienteAdmin,
  corsHeaders,
  dataBrasil,
  ErroNegocio,
  resposta,
  usuarioAutenticado,
} from "../_shared/comum.ts";

const VALOR_MINIMO = 5; // mínimo aceito pelo Asaas numa cobrança
const METODOS = ["PIX", "BOLETO"];

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return resposta({ erro: "Método não permitido." }, 405);
  }

  try {
    const usuario = await usuarioAutenticado(req);
    const entrada = (await req.json().catch(() => ({}))) as Record<string, unknown>;

    return resposta(await processar(usuario.id, entrada));
  } catch (e) {
    if (e instanceof ErroNegocio) {
      return resposta({ erro: e.message, codigo: e.codigo }, e.status);
    }

    if (e instanceof ErroAsaas) {
      console.error("ASAAS", e.status, JSON.stringify(e.detalhes));

      return resposta(
        { erro: `O gateway de pagamento recusou a operação: ${e.message}`, codigo: "gateway" },
        502,
      );
    }

    console.error("ERRO INESPERADO", e);

    return resposta({ erro: "Erro inesperado ao alterar a assinatura.", codigo: "interno" }, 500);
  }
});

// deno-lint-ignore no-explicit-any
type Linha = any;

async function processar(userId: string, entrada: Record<string, unknown>) {
  const acao = String(entrada.acao ?? "");
  const db = clienteAdmin();

  // ------------------------------------------------------------ usuário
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
    throw new ErroNegocio(403, "Somente o gestor da empresa pode alterar a assinatura.");
  }

  // --------------------------------------------------------- assinatura
  const { data: a } = await db
    .from("assinaturas_empresa")
    .select("*")
    .eq("empresa_id", empresaId)
    .maybeSingle();

  if (!a) throw new ErroNegocio(409, "Assinatura da empresa não encontrada.");

  if (a.acesso_ilimitado) {
    throw new ErroNegocio(409, "Esta empresa tem acesso ilimitado e não tem cobrança.", "ilimitado");
  }

  if (!["ativa", "inadimplente"].includes(a.status) || !a.gateway_assinatura_id) {
    throw new ErroNegocio(
      409,
      "Não há uma assinatura ativa para alterar. Contrate um plano primeiro.",
      "sem_assinatura_ativa",
    );
  }

  if (acao === "cancelar") return await cancelar(db, empresaId, a);

  if (a.status !== "ativa") {
    throw new ErroNegocio(
      409,
      "Regularize o pagamento em atraso antes de alterar o plano.",
      "inadimplente",
    );
  }

  if (a.cancela_em) {
    throw new ErroNegocio(
      409,
      "A assinatura está cancelada. Contrate um plano novamente para alterar.",
      "cancelada",
    );
  }

  const { data: planoAtual } = await db
    .from("planos_assinatura").select("*").eq("codigo", a.plano_codigo).maybeSingle();

  if (!planoAtual) throw new ErroNegocio(404, "Plano atual não encontrado.");

  // Desligados não contam no limite do plano.
  const { data: ativosRpc } = await db.rpc("contar_tecnicos_ativos", {
    p_empresa: empresaId,
  });
  const cadastrados = Number(ativosRpc ?? 0);

  const extrasAtuais = Number(a.tecnicos_adicionais ?? 0);
  const mensalAtual = arredondar(
    Number(planoAtual.preco_mensal) + extrasAtuais * Number(planoAtual.preco_tecnico_adicional),
  );

  // --------------------------------------------------- reduzir técnicos
  if (acao === "reduzir_tecnicos") {
    const qtd = Number(entrada.quantidade);

    if (!Number.isInteger(qtd) || qtd < 1) {
      throw new ErroNegocio(400, "Informe quantos técnicos adicionais deseja remover.", "entrada");
    }

    if (qtd > extrasAtuais) {
      throw new ErroNegocio(
        422,
        `Sua empresa tem ${extrasAtuais} técnico(s) adicional(is) contratado(s).`,
        "tecnicos",
      );
    }

    return await mudar(db, {
      empresaId, a, planoDestino: planoAtual, extrasDestino: extrasAtuais - qtd,
      cadastrados: cadastrados ?? 0, mensalAtual, metodo: null, simular: false,
    });
  }

  // ------------------------------------------------------ trocar plano
  if (acao !== "simular_troca" && acao !== "trocar_plano") {
    throw new ErroNegocio(400, "Ação inválida.", "entrada");
  }

  const codigo = String(entrada.plano_codigo ?? "").trim();
  const tecnicos = Number(entrada.tecnicos);

  if (!codigo) throw new ErroNegocio(400, "Escolha um plano.", "entrada");

  if (!Number.isInteger(tecnicos) || tecnicos < 1 || tecnicos > 200) {
    throw new ErroNegocio(400, "Quantidade de técnicos inválida.", "entrada");
  }

  const { data: destino } = await db
    .from("planos_assinatura").select("*").eq("codigo", codigo).eq("ativo", true).maybeSingle();

  if (!destino) throw new ErroNegocio(404, "Plano não encontrado ou indisponível.");

  const incluidos = Number(destino.tecnicos_incluidos);

  if (!destino.permite_tecnico_adicional && tecnicos > incluidos) {
    throw new ErroNegocio(
      422,
      `O plano ${destino.nome} comporta no máximo ${incluidos} técnico(s).`,
      "tecnicos",
    );
  }

  const extrasDestino = destino.permite_tecnico_adicional ? Math.max(0, tecnicos - incluidos) : 0;
  const metodo = String(entrada.metodo ?? "PIX");

  if (acao === "trocar_plano" && !METODOS.includes(metodo)) {
    // O método só é usado no upgrade; validamos depois, quando for necessário.
  }

  return await mudar(db, {
    empresaId, a, planoDestino: destino, extrasDestino,
    cadastrados: cadastrados ?? 0, mensalAtual, metodo,
    simular: acao === "simular_troca",
  });
}

// ---------------------------------------------------------------------
// Aplica ou simula uma mudança de plano/técnicos
// ---------------------------------------------------------------------
async function mudar(
  db: Linha,
  p: {
    empresaId: string; a: Linha; planoDestino: Linha; extrasDestino: number;
    cadastrados: number; mensalAtual: number; metodo: string | null; simular: boolean;
  },
) {
  const { empresaId, a, planoDestino, extrasDestino, cadastrados, mensalAtual } = p;

  const limiteDestino = Number(planoDestino.tecnicos_incluidos) + extrasDestino;

  if (cadastrados > limiteDestino) {
    throw new ErroNegocio(
      422,
      `Você tem ${cadastrados} técnico(s) cadastrado(s) e essa opção comporta ${limiteDestino}. ` +
        "Remova os técnicos que não vai mais usar e tente de novo.",
      "tecnicos_cadastrados",
    );
  }

  const novoMensal = arredondar(
    Number(planoDestino.preco_mensal) + extrasDestino * Number(planoDestino.preco_tecnico_adicional),
  );

  if (planoDestino.codigo === a.plano_codigo && extrasDestino === Number(a.tecnicos_adicionais ?? 0)) {
    throw new ErroNegocio(409, "Essa já é a configuração atual da sua assinatura.", "sem_mudanca");
  }

  // Proporcional ao que falta do ciclo atual.
  const agora = Date.now();
  const inicio = a.ciclo_inicio ? new Date(a.ciclo_inicio).getTime() : NaN;
  const fim = a.ciclo_fim ? new Date(a.ciclo_fim).getTime() : NaN;
  let diasCiclo = 30;
  let diasRestantes = 30;

  if (Number.isFinite(inicio) && Number.isFinite(fim) && fim > inicio) {
    diasCiclo = Math.max(1, Math.round((fim - inicio) / 86_400_000));
    diasRestantes = Math.min(diasCiclo, Math.max(1, Math.ceil((fim - agora) / 86_400_000)));
  }

  const upgrade = novoMensal > mensalAtual;
  const diferenca = arredondar(novoMensal - mensalAtual);
  const agoraValor = upgrade
    ? Math.max(VALOR_MINIMO, arredondar(diferenca * (diasRestantes / diasCiclo)))
    : 0;

  const proximoVencimento = a.ciclo_fim ? dataBrasil(new Date(a.ciclo_fim)) : null;

  const resumo = {
    plano: planoDestino.nome,
    plano_codigo: planoDestino.codigo,
    tecnicos_adicionais_depois: extrasDestino,
    tecnicos_total_depois: limiteDestino,
    mensal_atual: mensalAtual,
    novo_valor_mensal: novoMensal,
    tipo_mudanca: upgrade ? "upgrade" : "na_renovacao",
    valor_agora: agoraValor,
    dias_restantes: diasRestantes,
    dias_ciclo: diasCiclo,
    proximo_vencimento: proximoVencimento,
  };

  if (p.simular) return { ok: true, simulacao: true, ...resumo };

  // ------------------------------------------------------------ downgrade
  if (!upgrade) {
    await asaas.atualizarAssinatura(String(a.gateway_assinatura_id), {
      value: novoMensal,
      updatePendingPayments: true,
    });

    await db
      .from("assinaturas_empresa")
      .update({
        plano_pendente_codigo: planoDestino.codigo,
        tecnicos_adicionais_pendentes: extrasDestino,
        valor_mensal: novoMensal,
      })
      .eq("empresa_id", empresaId);

    return {
      ok: true,
      agendado: true,
      mensagem: `A mudança vale a partir da próxima renovação${
        proximoVencimento ? ` (${proximoVencimento})` : ""
      }. Até lá você continua com o plano atual.`,
      ...resumo,
    };
  }

  // -------------------------------------------------------------- upgrade
  const metodo = p.metodo ?? "PIX";

  if (!METODOS.includes(metodo)) {
    throw new ErroNegocio(400, "Escolha Pix ou boleto para pagar a diferença.", "entrada");
  }

  if (!a.gateway_cliente_id) {
    throw new ErroNegocio(409, "Cliente de pagamento não encontrado.");
  }

  // Remove tentativa anterior de troca que ficou sem pagar.
  const { data: antigas } = await db
    .from("pagamentos_assinatura")
    .select("id, gateway_pagamento_id")
    .eq("empresa_id", empresaId)
    .eq("tipo", "troca_plano")
    .is("aplicado_em", null)
    .in("status", ["pendente", "vencido"]);

  for (const x of antigas ?? []) {
    await asaas.excluirCobranca(x.gateway_pagamento_id).catch((e: Error) =>
      console.warn("Não foi possível excluir cobrança antiga:", e.message)
    );

    await db.from("pagamentos_assinatura").update({ status: "cancelado" }).eq("id", x.id);
  }

  const hoje = dataBrasil();
  const vencimento = metodo === "BOLETO"
    ? dataBrasil(new Date(Date.now() + 3 * 86_400_000))
    : hoje;

  const cobranca = await asaas.criarCobranca({
    customer: a.gateway_cliente_id,
    billingType: metodo,
    value: agoraValor,
    dueDate: vencimento,
    description: `BaseTec OS - troca para o plano ${planoDestino.nome} ` +
      `(diferença proporcional a ${diasRestantes} dia(s))`,
    externalReference: `troca_plano:${empresaId}`,
  });

  let pix: Record<string, unknown> | null = null;
  let linhaDigitavel: string | null = null;

  if (metodo === "PIX") {
    try {
      const qr = await asaas.qrCodePix(cobranca.id);

      pix = { copia_cola: qr.payload, qr_base64: qr.encodedImage, expira_em: qr.expirationDate ?? null };
    } catch (e) {
      console.warn("QR Code Pix indisponível:", (e as Error).message);
    }
  } else {
    try {
      linhaDigitavel = (await asaas.linhaDigitavel(cobranca.id)).identificationField;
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
      valor: agoraValor,
      vencimento: cobranca.dueDate ?? vencimento,
      plano_codigo: planoDestino.codigo,
      tipo: "troca_plano",
      tecnicos_destino: extrasDestino,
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
    valor: agoraValor,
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
    tipo: "troca_plano",
    ...resumo,
  };
}

// ---------------------------------------------------------------------
// Cancelamento: para as próximas cobranças; o acesso vai até o fim do ciclo
// ---------------------------------------------------------------------
async function cancelar(db: Linha, empresaId: string, a: Linha) {
  try {
    await asaas.excluirAssinatura(String(a.gateway_assinatura_id));
  } catch (e) {
    // 404 = já não existe no Asaas; qualquer outro erro interrompe.
    if (!(e instanceof ErroAsaas) || e.status !== 404) throw e;
  }

  const fimCiclo = a.ciclo_fim ? new Date(a.ciclo_fim) : null;
  const temAcessoPago = a.status === "ativa" && fimCiclo && fimCiclo.getTime() > Date.now();
  const acessoAte = temAcessoPago ? fimCiclo!.toISOString() : new Date().toISOString();

  await db
    .from("assinaturas_empresa")
    .update({
      cancela_em: acessoAte,
      cancelada_em: new Date().toISOString(),
      plano_pendente_codigo: null,
      tecnicos_adicionais_pendentes: 0,
    })
    .eq("empresa_id", empresaId);

  // Cobranças em aberto deixam de valer.
  await db
    .from("pagamentos_assinatura")
    .update({ status: "cancelado" })
    .eq("empresa_id", empresaId)
    .in("status", ["pendente", "vencido"]);

  const { data: emp } = await db
    .from("empresas")
    .select("nome, nome_fantasia, email")
    .eq("id", empresaId)
    .maybeSingle();

  await avisarAtendimento(
    `Assinatura cancelada: ${emp?.nome_fantasia || emp?.nome || ""}`,
    "Assinatura cancelada",
    [
      ["Empresa", emp?.nome_fantasia || emp?.nome],
      ["E-mail da empresa", emp?.email],
      ["Acesso até", dataBrasil(new Date(acessoAte))],
    ],
  );

  return {
    ok: true,
    cancelado: true,
    acesso_ate: acessoAte,
    mensagem: temAcessoPago
      ? `Assinatura cancelada. Você continua com acesso até ${dataBrasil(new Date(acessoAte))}.`
      : "Assinatura cancelada.",
  };
}
