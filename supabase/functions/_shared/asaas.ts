// Cliente da API do Asaas.
// Documentação: https://docs.asaas.com
//
// Variáveis (Supabase secrets):
//   ASAAS_API_KEY  chave da API ($aact_hmlg_... no sandbox, $aact_prod_... em produção)
//   ASAAS_ENV      "sandbox" (padrão) ou "production"

const URLS = {
  sandbox: "https://api-sandbox.asaas.com/v3",
  production: "https://api.asaas.com/v3",
} as const;

export class ErroAsaas extends Error {
  status: number;
  detalhes: unknown;

  constructor(status: number, detalhes: unknown, mensagem: string) {
    super(mensagem);
    this.status = status;
    this.detalhes = detalhes;
  }
}

function configuracao() {
  const chave = Deno.env.get("ASAAS_API_KEY");

  if (!chave) {
    throw new Error("A variável ASAAS_API_KEY não está configurada.");
  }

  const ambiente = Deno.env.get("ASAAS_ENV") === "production"
    ? "production"
    : "sandbox";

  // Evita usar a chave de um ambiente no outro por engano.
  if (ambiente === "sandbox" && !chave.startsWith("$aact_hmlg_")) {
    throw new Error(
      "ASAAS_ENV está em sandbox, mas a chave não é de sandbox ($aact_hmlg_...). " +
        "Confira também se o $ da chave não foi apagado ao gravar o secret.",
    );
  }

  if (ambiente === "production" && !chave.startsWith("$aact_prod_")) {
    throw new Error(
      "ASAAS_ENV está em production, mas a chave não é de produção ($aact_prod_...).",
    );
  }

  return { chave, base: URLS[ambiente], ambiente };
}

function extrairMensagem(corpo: unknown): string {
  if (corpo && typeof corpo === "object") {
    const erros = (corpo as { errors?: Array<{ description?: string }> }).errors;

    if (Array.isArray(erros) && erros.length > 0) {
      return erros.map((e) => e.description ?? "Erro").join(" | ");
    }
  }

  return "Erro desconhecido no gateway de pagamento.";
}

async function chamar<T>(
  metodo: "GET" | "POST" | "DELETE",
  caminho: string,
  corpo?: unknown,
): Promise<T> {
  const { chave, base, ambiente } = configuracao();

  const headers: Record<string, string> = {
    access_token: chave,
    // O Asaas exige o User-Agent nas chamadas da API.
    "User-Agent": `BaseTecOS/1.0 (${ambiente})`,
  };

  // GET precisa ir sem corpo, senão o Asaas responde 403.
  if (corpo !== undefined) headers["Content-Type"] = "application/json";

  const resposta = await fetch(`${base}${caminho}`, {
    method: metodo,
    headers,
    body: corpo !== undefined ? JSON.stringify(corpo) : undefined,
    signal: AbortSignal.timeout(60_000),
  });

  const texto = await resposta.text();

  let json: unknown = null;

  try {
    json = texto ? JSON.parse(texto) : null;
  } catch {
    json = texto;
  }

  if (!resposta.ok) {
    throw new ErroAsaas(resposta.status, json, extrairMensagem(json));
  }

  return json as T;
}

// ---------------------------------------------------------------------
// Tipos mínimos do que usamos
// ---------------------------------------------------------------------

export interface ClienteAsaas {
  id: string;
}

export interface AssinaturaAsaas {
  id: string;
  status?: string;
}

export interface CobrancaAsaas {
  id: string;
  status?: string;
  value?: number;
  dueDate?: string;
  invoiceUrl?: string;
  bankSlipUrl?: string;
}

export interface CheckoutAsaas {
  id: string;
  link?: string;
}

// ---------------------------------------------------------------------
// Chamadas
// ---------------------------------------------------------------------

export const asaas = {
  criarCliente: (dados: Record<string, unknown>) =>
    chamar<ClienteAsaas>("POST", "/customers", dados),

  atualizarCliente: (id: string, dados: Record<string, unknown>) =>
    chamar<ClienteAsaas>("POST", `/customers/${id}`, dados),

  criarAssinatura: (dados: Record<string, unknown>) =>
    chamar<AssinaturaAsaas>("POST", "/subscriptions", dados),

  excluirAssinatura: (id: string) =>
    chamar<{ deleted?: boolean }>("DELETE", `/subscriptions/${id}`),

  listarCobrancasDaAssinatura: (id: string) =>
    chamar<{ data: CobrancaAsaas[] }>(
      "GET",
      `/subscriptions/${id}/payments?limit=10`,
    ),

  qrCodePix: (idCobranca: string) =>
    chamar<{ encodedImage: string; payload: string; expirationDate?: string }>(
      "GET",
      `/payments/${idCobranca}/pixQrCode`,
    ),

  linhaDigitavel: (idCobranca: string) =>
    chamar<{ identificationField: string }>(
      "GET",
      `/payments/${idCobranca}/identificationField`,
    ),

  criarCheckout: (dados: Record<string, unknown>) =>
    chamar<CheckoutAsaas>("POST", "/checkouts", dados),

  cancelarCheckout: (id: string) =>
    chamar<unknown>("POST", `/checkouts/${id}/cancel`),

  // Cobrança avulsa (não recorrente): usada no técnico adicional.
  criarCobranca: (dados: Record<string, unknown>) =>
    chamar<CobrancaAsaas>("POST", "/payments", dados),

  excluirCobranca: (id: string) =>
    chamar<{ deleted?: boolean }>("DELETE", `/payments/${id}`),

  // Altera o valor da assinatura. updatePendingPayments também corrige a
  // próxima cobrança, que o Asaas já gera com antecedência.
  atualizarAssinatura: (id: string, dados: Record<string, unknown>) =>
    chamar<AssinaturaAsaas>("POST", `/subscriptions/${id}`, dados),
};
