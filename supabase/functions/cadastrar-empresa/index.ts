// Cria a conta da empresa de uma vez só:
//   usuário (login) + empresa + perfil de gestor + 30 dias de teste.
// Se qualquer etapa falhar, o usuário criado é apagado (nada fica pela metade).
//
// Publicar com:  npx supabase functions deploy cadastrar-empresa --no-verify-jwt
// (a pessoa ainda não tem login quando chama esta função)

import {
  clienteAdmin,
  corsHeaders,
  ErroNegocio,
  resposta,
  somenteDigitos,
} from "../_shared/comum.ts";
import {
  avisarAtendimento,
  dataHoraBrasil,
  EMAIL_ATENDIMENTO,
} from "../_shared/atendimento.ts";
import { enviarEmail, escaparHtml, modeloEmail } from "../_shared/email.ts";

type Texto = string | undefined | null;

function texto(valor: unknown, max = 200): string {
  return String(valor ?? "").trim().slice(0, max);
}

/** Sem acento, minúsculas e espaços únicos (para comparar nomes). */
function normalizarNome(valor: string): string {
  return valor
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .replace(/\s+/g, " ")
    .trim();
}

async function sha256(textoBase: string): Promise<string> {
  const hash = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(textoBase),
  );

  return Array.from(new Uint8Array(hash))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return resposta({ erro: "Método não permitido." }, 405);
  }

  try {
    const corpo = await req.json().catch(() => null);

    if (!corpo || typeof corpo !== "object") {
      throw new ErroNegocio(400, "Dados inválidos.", "invalido");
    }

    return resposta(await cadastrar(corpo as Record<string, unknown>, req));
  } catch (e) {
    if (e instanceof ErroNegocio) {
      return resposta({ erro: e.message, codigo: e.codigo }, e.status);
    }

    console.error("cadastrar-empresa:", e);

    return resposta(
      { erro: "Erro inesperado ao criar a conta.", codigo: "interno" },
      500,
    );
  }
});

async function cadastrar(d: Record<string, unknown>, req: Request) {
  const email = texto(d.email, 200).toLowerCase();
  const senha = String(d.senha ?? "");
  const documento = texto(d.documento, 30);
  const digitos = somenteDigitos(documento);
  const nome = texto(d.nome);
  const responsavel = texto(d.responsavel);

  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    throw new ErroNegocio(400, "Informe um e-mail válido.", "email_invalido");
  }

  if (senha.length < 8 || senha.length > 72) {
    throw new ErroNegocio(
      400,
      "A senha precisa ter entre 8 e 72 caracteres.",
      "senha_fraca",
    );
  }

  if (digitos.length !== 11 && digitos.length !== 14) {
    throw new ErroNegocio(400, "CNPJ ou CPF inválido.", "documento_invalido");
  }

  if (!nome || !responsavel) {
    throw new ErroNegocio(
      400,
      "Informe a razão social e o responsável.",
      "dados_incompletos",
    );
  }

  const db = clienteAdmin();

  // ---- Contrato: precisa estar aceito e assinado (nome do responsável) ----
  const { data: contrato } = await db
    .from("contratos_versoes")
    .select("versao, titulo, texto")
    .eq("vigente", true)
    .maybeSingle();

  if (!contrato) {
    throw new ErroNegocio(
      503,
      "O contrato ainda não está disponível. Tente novamente em instantes.",
      "contrato_indisponivel",
    );
  }

  if (d.aceite !== true) {
    throw new ErroNegocio(
      400,
      "É preciso ler e aceitar o contrato para criar a conta.",
      "contrato_nao_aceito",
    );
  }

  if (texto(d.contrato_versao, 40) !== contrato.versao) {
    throw new ErroNegocio(
      409,
      "O contrato foi atualizado. Recarregue a página e leia a versão nova.",
      "contrato_desatualizado",
    );
  }

  const assinatura = texto(d.assinatura, 160);

  if (normalizarNome(assinatura) !== normalizarNome(responsavel)) {
    throw new ErroNegocio(
      400,
      "Na assinatura, digite o nome completo igual ao do responsável.",
      "assinatura_invalida",
    );
  }

  // E-mail confirmado de imediato: a pessoa já entra no sistema depois do cadastro.
  const { data: criado, error: erroUsuario } = await db.auth.admin.createUser({
    email,
    password: senha,
    email_confirm: true,
    user_metadata: { nome: responsavel },
  });

  if (erroUsuario || !criado?.user) {
    const msg = String(erroUsuario?.message ?? "").toLowerCase();
    const code = String((erroUsuario as { code?: string })?.code ?? "");

    if (
      code === "email_exists" ||
      code === "user_already_exists" ||
      msg.includes("already")
    ) {
      throw new ErroNegocio(
        409,
        "Este e-mail já tem cadastro. Volte para o login e entre com ele, ou use outro e-mail.",
        "email_existente",
      );
    }

    if (code === "weak_password" || msg.includes("password")) {
      throw new ErroNegocio(
        400,
        "A senha é muito fraca. Use letras e números.",
        "senha_fraca",
      );
    }

    console.error("createUser:", erroUsuario);

    throw new ErroNegocio(
      500,
      "Não foi possível criar o usuário.",
      "usuario",
    );
  }

  const userId = criado.user.id;

  const { error: erroEmpresa } = await db.rpc("cadastrar_empresa_completa", {
    p_user_id: userId,
    p: {
      nome,
      nome_fantasia: texto(d.nome_fantasia),
      documento,
      responsavel,
      telefone: texto(d.telefone, 30),
      telefone_responsavel: texto(d.telefone_responsavel, 30),
      whatsapp: texto(d.whatsapp, 30),
      email,
      cep: texto(d.cep, 12),
      estado: texto(d.estado, 40),
      cidade: texto(d.cidade, 100),
      bairro: texto(d.bairro, 100),
      rua: texto(d.rua, 150),
      numero: texto(d.numero, 20),
      complemento: texto(d.complemento, 100),
      plano: "premium",
    },
  });

  if (erroEmpresa) {
    // Desfaz: não deixa usuário sem empresa.
    await db.auth.admin.deleteUser(userId);

    const msg = String(erroEmpresa.message ?? "");

    if (msg.includes("cnpj_duplicado")) {
      throw new ErroNegocio(
        409,
        "Já existe uma empresa cadastrada com este CNPJ/CPF.",
        "cnpj_duplicado",
      );
    }

    if (msg.includes("documento_invalido")) {
      throw new ErroNegocio(400, "CNPJ ou CPF inválido.", "documento_invalido");
    }

    console.error("cadastrar_empresa_completa:", erroEmpresa);

    throw new ErroNegocio(
      500,
      "Não foi possível cadastrar a empresa. Tente novamente.",
      "empresa",
    );
  }

  // ---- Registra o aceite do contrato (prova: versão, hash, data, IP) ----
  const ip = (req.headers.get("x-forwarded-for") ?? "").split(",")[0].trim();
  const agente = (req.headers.get("user-agent") ?? "").slice(0, 300);
  const hash = await sha256(String(contrato.texto));

  const { error: erroAceite } = await db.rpc("registrar_aceite_contrato", {
    p_user_id: userId,
    p_versao: contrato.versao,
    p_hash: hash,
    p_assinatura: assinatura,
    p_documento: documento,
    p_email: email,
    p_ip: ip || null,
    p_agente: agente || null,
  });

  if (erroAceite) {
    console.error("registrar_aceite_contrato:", erroAceite.message);
  }

  // ---- Avisos (não atrasam nem derrubam o cadastro) ----
  const nomeEmpresa = texto(d.nome_fantasia) || nome;

  const avisos = Promise.allSettled([
    avisarAtendimento(
      `Nova empresa cadastrada: ${nomeEmpresa}`,
      "Nova empresa cadastrada no BaseTec OS",
      [
        ["Razão social", nome],
        ["Nome fantasia", texto(d.nome_fantasia)],
        ["CNPJ/CPF", documento],
        ["Responsável", responsavel],
        ["E-mail de acesso", email],
        ["Telefone", texto(d.telefone, 30)],
        ["WhatsApp", texto(d.whatsapp, 30)],
        ["Tel. do responsável", texto(d.telefone_responsavel, 30)],
        ["Cidade", `${texto(d.cidade, 100)} - ${texto(d.estado, 40)}`],
        ["Plano", "Premium (teste grátis de 30 dias)"],
        [
          "Contrato",
          erroAceite
            ? "ATENÇÃO: o aceite NÃO foi gravado (veja o log da função)"
            : `versão ${contrato.versao}, assinado por ${assinatura}`,
        ],
        ["IP", ip],
      ],
    ),
    enviarEmail({
      para: email,
      assunto: "Bem-vindo ao BaseTec OS — cópia do seu contrato",
      nomeRemetente: "BaseTec OS",
      responderPara: EMAIL_ATENDIMENTO,
      html: modeloEmail(
        "Bem-vindo ao BaseTec OS!",
        `<p>Olá, ${escaparHtml(responsavel)}!</p>
<p>A conta de <b>${escaparHtml(nomeEmpresa)}</b> foi criada e o seu <b>teste grátis de 30 dias</b> do plano Premium já está valendo.</p>
<p>Dúvidas? É só responder este e-mail ou escrever para <a href="mailto:${EMAIL_ATENDIMENTO}">${EMAIL_ATENDIMENTO}</a>.</p>
<p style="margin-top:20px"><b>Comprovante de aceite do contrato</b><br>
Versão: ${escaparHtml(contrato.versao)}<br>
Assinado por: ${escaparHtml(assinatura)}<br>
Data e hora: ${escaparHtml(dataHoraBrasil())}<br>
Código de verificação (SHA-256): <span style="font-size:11px">${escaparHtml(hash)}</span></p>
<hr style="margin:20px 0;border:none;border-top:1px solid #e5e7eb">
<p><b>${escaparHtml(contrato.titulo)}</b></p>
<div style="white-space:pre-wrap;font-size:12.5px;line-height:1.5">${escaparHtml(contrato.texto)}</div>`,
      ),
    }),
  ]);

  // Mantém a função viva até os e-mails saírem, sem fazer a pessoa esperar.
  // deno-lint-ignore no-explicit-any
  const rt = (globalThis as any).EdgeRuntime;

  if (rt && typeof rt.waitUntil === "function") {
    rt.waitUntil(avisos);
  } else {
    await avisos;
  }

  return { ok: true };
}