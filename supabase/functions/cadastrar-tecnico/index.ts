// Cadastra um técnico para a empresa de QUEM ESTÁ LOGADO (gestor).
//   - a empresa vem do servidor, nunca do app
//   - respeita o limite de técnicos do plano
//   - cria o login do técnico sem trocar a sessão do gestor
//   - se algo falhar, desfaz tudo
//
// Publicar com:  npx supabase functions deploy cadastrar-tecnico
// (esta função EXIGE login: não use --no-verify-jwt)

import {
  clienteAdmin,
  corsHeaders,
  ErroNegocio,
  resposta,
  usuarioAutenticado,
} from "../_shared/comum.ts";

function texto(valor: unknown, max = 200): string {
  return String(valor ?? "").trim().slice(0, max);
}

function numeroOuNulo(valor: unknown): number | null {
  if (valor === null || valor === undefined || valor === "") return null;
  const n = Number(valor);
  return Number.isFinite(n) ? n : null;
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
    const corpo = await req.json().catch(() => null);

    if (!corpo || typeof corpo !== "object") {
      throw new ErroNegocio(400, "Dados inválidos.", "invalido");
    }

    return resposta(
      await cadastrar(usuario.id, corpo as Record<string, unknown>),
    );
  } catch (e) {
    if (e instanceof ErroNegocio) {
      return resposta({ erro: e.message, codigo: e.codigo }, e.status);
    }

    console.error("cadastrar-tecnico:", e);

    return resposta(
      { erro: "Erro inesperado ao cadastrar o técnico.", codigo: "interno" },
      500,
    );
  }
});

async function cadastrar(gestorId: string, d: Record<string, unknown>) {
  const db = clienteAdmin();

  // 1. Quem está chamando precisa ser gestor de uma empresa (não técnico).
  const { data: perfil } = await db
    .from("perfis")
    .select("empresa_id, acesso")
    .or(`id.eq.${gestorId},user_id.eq.${gestorId}`)
    .limit(1)
    .maybeSingle();

  const empresaId = perfil?.empresa_id as string | undefined;

  if (!empresaId) {
    throw new ErroNegocio(403, "Perfil do gestor não encontrado.", "sem_perfil");
  }

  if (String(perfil?.acesso ?? "").toUpperCase() === "TECNICO") {
    throw new ErroNegocio(
      403,
      "Somente o gestor pode cadastrar técnicos.",
      "sem_permissao",
    );
  }

  // 2. Dados informados.
  const nome = texto(d.nome);
  const email = texto(d.email).toLowerCase();
  const senha = String(d.senha ?? "");
  const cpfRg = texto(d.cpf_rg, 30);

  if (!nome) throw new ErroNegocio(400, "Nome obrigatório.", "nome");

  if (!cpfRg) throw new ErroNegocio(400, "CPF/RG obrigatório.", "cpf_rg");

  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    throw new ErroNegocio(400, "E-mail inválido.", "email_invalido");
  }

  if (senha.length < 8 || senha.length > 72) {
    throw new ErroNegocio(
      400,
      "A senha precisa ter entre 8 e 72 caracteres.",
      "senha_fraca",
    );
  }

  // 3. Limite de técnicos do plano.
  const { data: assinatura } = await db
    .from("assinaturas_empresa")
    .select("plano_codigo, acesso_ilimitado, tecnicos_adicionais")
    .eq("empresa_id", empresaId)
    .maybeSingle();

  if (assinatura && !assinatura.acesso_ilimitado) {
    const { data: plano } = await db
      .from("planos_assinatura")
      .select("nome, tecnicos_incluidos, permite_tecnico_adicional")
      .eq("codigo", assinatura.plano_codigo)
      .maybeSingle();

    if (plano) {
      const incluidos = Number(plano.tecnicos_incluidos ?? 0);
      const extras = plano.permite_tecnico_adicional
        ? Number(assinatura.tecnicos_adicionais ?? 0)
        : 0;
      const limite = incluidos + extras;

      // Desligados não contam no limite do plano.
      const { data: ativos } = await db.rpc("contar_tecnicos_ativos", {
        p_empresa: empresaId,
      });
      const count = Number(ativos ?? 0);

      if ((count ?? 0) >= limite) {
        throw new ErroNegocio(
          403,
          `Seu plano ${plano.nome} permite ${limite} técnico(s) e você já ` +
            `tem ${count}. ${
              plano.permite_tecnico_adicional
                ? "Contrate um técnico adicional"
                : "Faça upgrade do plano"
            } para cadastrar mais.`,
          "limite_tecnicos",
        );
      }
    }
  }

  // 4. Login do técnico (sem mexer na sessão do gestor).
  const { data: criado, error: erroUsuario } = await db.auth.admin.createUser({
    email,
    password: senha,
    email_confirm: true,
    user_metadata: { nome },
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
        "Este e-mail já está cadastrado no sistema.",
        "email_existente",
      );
    }

    console.error("createUser:", erroUsuario);

    throw new ErroNegocio(500, "Não foi possível criar o login.", "usuario");
  }

  const tecnicoUserId = criado.user.id;

  // 5. Registro do técnico NA EMPRESA DO GESTOR.
  const { error: erroTecnico } = await db.from("tecnicos").insert({
    user_id: tecnicoUserId,
    empresa_id: empresaId,
    nome,
    email,
    cpf_rg: cpfRg,
    telefone: texto(d.telefone, 30) || null,
    cidade: texto(d.cidade, 100) || null,
    rua: texto(d.rua, 150) || null,
    numero: texto(d.numero, 20) || null,
    complemento: texto(d.complemento, 100) || null,
    latitude_residencia: numeroOuNulo(d.latitude_residencia),
    longitude_residencia: numeroOuNulo(d.longitude_residencia),
    acesso: "TECNICO",
  });

  if (erroTecnico) {
    await db.auth.admin.deleteUser(tecnicoUserId);

    console.error("insert tecnicos:", erroTecnico);

    throw new ErroNegocio(
      500,
      "Não foi possível cadastrar o técnico. Tente novamente.",
      "tecnico",
    );
  }

  return { ok: true, tecnico_user_id: tecnicoUserId };
}