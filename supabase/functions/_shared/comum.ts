import { createClient, type SupabaseClient, type User } from "jsr:@supabase/supabase-js@2";

export const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export function resposta(corpo: unknown, status = 200): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

/** Erro previsto (dados inválidos, regra de negócio): vira uma resposta clara. */
export class ErroNegocio extends Error {
  status: number;
  codigo: string;

  constructor(status: number, mensagem: string, codigo = "erro") {
    super(mensagem);
    this.status = status;
    this.codigo = codigo;
  }
}

/** Cliente com permissão total. Use só dentro das Edge Functions. */
export function clienteAdmin(): SupabaseClient {
  return createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );
}

/** Descobre quem está chamando a função, a partir do token da sessão. */
export async function usuarioAutenticado(req: Request): Promise<User> {
  const authorization = req.headers.get("Authorization");

  if (!authorization) {
    throw new ErroNegocio(401, "Faça login para continuar.", "nao_autenticado");
  }

  const cliente = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
    {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false },
    },
  );

  const { data, error } = await cliente.auth.getUser();

  if (error || !data.user) {
    throw new ErroNegocio(401, "Sessão inválida. Entre novamente.", "sessao");
  }

  return data.user;
}

export function somenteDigitos(valor: unknown): string {
  return String(valor ?? "").replace(/\D/g, "");
}

export function arredondar(valor: number): number {
  return Math.round(valor * 100) / 100;
}

/** Data no formato AAAA-MM-DD no fuso de São Paulo. */
export function dataBrasil(data: Date = new Date()): string {
  return new Intl.DateTimeFormat("sv-SE", {
    timeZone: "America/Sao_Paulo",
  }).format(data);
}

/** Remove campos vazios (o Asaas recusa texto vazio em alguns campos). */
export function removerVazios<T extends Record<string, unknown>>(
  objeto: T,
): Partial<T> {
  const resultado: Record<string, unknown> = {};

  for (const [chave, valor] of Object.entries(objeto)) {
    if (valor === null || valor === undefined) continue;
    if (typeof valor === "string" && valor.trim() === "") continue;

    resultado[chave] = valor;
  }

  return resultado as Partial<T>;
}