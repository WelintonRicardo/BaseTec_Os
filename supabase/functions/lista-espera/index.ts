// Lista de espera do pré-lançamento (site basetecos.com.br).
//
// Deploy (função pública, o site não tem login):
//   npx supabase functions deploy lista-espera --no-verify-jwt --project-ref keskfeosicebeewcowwg
//
// Cada novo cadastro avisa o atendimento (atendimento@basetecos.com.br).
// Secrets opcionais:
//   LISTA_ESPERA_AVISAR   outro e-mail que também recebe o aviso (ex.: o seu)
//   ATENDIMENTO_EMAIL     troca o destino padrão do atendimento
//   RESEND_API_KEY / EMAIL_REMETENTE   (já usados pelas outras funções)

import {
  clienteAdmin,
  corsHeaders,
  ErroNegocio,
  resposta,
  somenteDigitos,
} from "../_shared/comum.ts";
import { avisarAtendimento } from "../_shared/atendimento.ts";
import { escaparHtml } from "../_shared/email.ts";

const FAIXAS = ["1 a 2", "3 a 5", "6 a 10", "Mais de 10"];
const LIMITE_POR_MINUTO = 20;

async function hashIp(req: Request): Promise<string | null> {
  const ip = (req.headers.get("x-forwarded-for") ?? "").split(",")[0].trim();
  if (!ip) return null;

  const dados = new TextEncoder().encode(`basetec-lista:${ip}`);
  const hash = await crypto.subtle.digest("SHA-256", dados);

  return Array.from(new Uint8Array(hash))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("")
    .slice(0, 32);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    if (req.method !== "POST") {
      throw new ErroNegocio(405, "Método não permitido.");
    }

    const corpo = await req.json().catch(() => null);

    if (!corpo || typeof corpo !== "object") {
      throw new ErroNegocio(400, "Dados inválidos.");
    }

    // Campo-isca: robôs preenchem, pessoas não. Finge sucesso e não grava.
    if (String(corpo.site ?? "").trim() !== "") {
      return resposta({ ok: true });
    }

    const empresa = String(corpo.empresa ?? "").trim().slice(0, 120);
    const nome = String(corpo.nome ?? "").trim().slice(0, 120);
    let whatsapp = somenteDigitos(corpo.whatsapp);
    const tecnicos = FAIXAS.includes(String(corpo.tecnicos))
      ? String(corpo.tecnicos)
      : null;

    if (empresa.length < 2 || nome.length < 2) {
      throw new ErroNegocio(400, "Preencha o nome da empresa e o seu nome.");
    }

    // Aceita com ou sem o 55 do Brasil.
    if (whatsapp.startsWith("55") && whatsapp.length >= 12) {
      whatsapp = whatsapp.slice(2);
    }

    if (whatsapp.length < 10 || whatsapp.length > 11) {
      throw new ErroNegocio(400, "Confira o WhatsApp: use DDD e número.");
    }

    const admin = clienteAdmin();

    // Freio simples contra enxurrada de cadastros.
    const umMinutoAtras = new Date(Date.now() - 60_000).toISOString();
    const { count } = await admin
      .from("lista_espera")
      .select("id", { count: "exact", head: true })
      .gte("criado_em", umMinutoAtras);

    if ((count ?? 0) >= LIMITE_POR_MINUTO) {
      throw new ErroNegocio(429, "Muitos acessos agora. Tente em instantes.");
    }

    const { error } = await admin.from("lista_espera").insert({
      empresa,
      nome,
      whatsapp,
      tecnicos,
      ip_hash: await hashIp(req),
      origem: "site",
    });

    // 23505 = WhatsApp já está na lista: responde sucesso, sem expor nada.
    if (error && error.code !== "23505") {
      console.error("lista_espera insert:", error.message);
      throw new ErroNegocio(500, "Não foi possível salvar agora. Tente de novo.");
    }

    if (!error) {
      await avisarAtendimento(
        `Lista de espera: ${empresa}`,
        "Novo cadastro na lista de espera",
        [
          ["Empresa", empresa],
          ["Nome", nome],
          ["WhatsApp", whatsapp],
          ["Técnicos", tecnicos ?? "não informado"],
          ["Origem", "site"],
        ],
        {
          tambem: Deno.env.get("LISTA_ESPERA_AVISAR") ?? undefined,
          extraHtml:
            `<p><a href="https://wa.me/55${escaparHtml(whatsapp)}">Chamar no WhatsApp</a></p>`,
        },
      );
    }

    return resposta({ ok: true });
  } catch (e) {
    if (e instanceof ErroNegocio) {
      return resposta({ ok: false, erro: e.message, codigo: e.codigo }, e.status);
    }

    console.error("lista-espera:", (e as Error).message);
    return resposta({ ok: false, erro: "Erro inesperado. Tente de novo." }, 500);
  }
});
