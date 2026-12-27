// Gestão de usuários da empresa (somente o GESTOR).
//   criar_administrador | redefinir_senha | remover_administrador |
//   desligar_funcionario | reativar_funcionario
// Publicar com:  npx supabase functions deploy gerenciar-usuario --project-ref keskfeosicebeewcowwg
// (EXIGE login: não use --no-verify-jwt)

import {
  clienteAdmin,
  corsHeaders,
  ErroNegocio,
  resposta,
  usuarioAutenticado,
} from "../_shared/comum.ts";

const t = (v: unknown, max = 200) => String(v ?? "").trim().slice(0, max);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return resposta({ erro: "Método não permitido." }, 405);

  try {
    const usuario = await usuarioAutenticado(req);
    const corpo = await req.json().catch(() => null);
    if (!corpo || typeof corpo !== "object") {
      throw new ErroNegocio(400, "Dados inválidos.", "invalido");
    }
    return resposta(await executar(usuario.id, corpo as Record<string, unknown>));
  } catch (e) {
    if (e instanceof ErroNegocio) {
      return resposta({ erro: e.message, codigo: e.codigo }, e.status);
    }
    console.error("gerenciar-usuario:", e);
    return resposta({ erro: "Erro inesperado.", codigo: "interno" }, 500);
  }
});

async function auditar(
  db: ReturnType<typeof clienteAdmin>,
  empresaId: string,
  usuarioId: string,
  resumo: string,
  detalhes: Record<string, unknown> = {},
) {
  try {
    const { data } = await db.auth.admin.getUserById(usuarioId);
    await db.from("historico_atividades").insert({
      empresa_id: empresaId,
      usuario_id: usuarioId,
      usuario_nome: data?.user?.user_metadata?.nome ?? data?.user?.email ?? null,
      acao: "usuario",
      entidade: "usuario",
      resumo,
      detalhes,
    });
  } catch (e) {
    console.error("auditoria:", e);
  }
}

async function executar(gestorId: string, d: Record<string, unknown>) {
  const db = clienteAdmin();

  const { data: perfil } = await db
    .from("perfis")
    .select("empresa_id, acesso")
    .or(`id.eq.${gestorId},user_id.eq.${gestorId}`)
    .limit(1)
    .maybeSingle();

  const empresaId = perfil?.empresa_id as string | undefined;
  const acesso = String(perfil?.acesso ?? "").toUpperCase();

  if (!empresaId || !["GESTOR", "ADMIN", "ADM"].includes(acesso)) {
    throw new ErroNegocio(403, "Somente o gestor pode gerenciar usuários.", "sem_permissao");
  }

  const { data: seg } = await db
    .from("empresa_config_seguranca")
    .select("senha_minima")
    .eq("empresa_id", empresaId)
    .maybeSingle();
  const minima = Number(seg?.senha_minima ?? 8);

  const validarSenha = (s: string) => {
    if (s.length < minima || s.length > 72) {
      throw new ErroNegocio(
        400,
        `A senha precisa ter entre ${minima} e 72 caracteres.`,
        "senha_fraca",
      );
    }
  };

  const acao = t(d.acao, 40);

  if (acao === "criar_administrador") {
    const nome = t(d.nome);
    const email = t(d.email).toLowerCase();
    const senha = String(d.senha ?? "");

    if (!nome) throw new ErroNegocio(400, "Nome obrigatório.", "nome");
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      throw new ErroNegocio(400, "E-mail inválido.", "email_invalido");
    }
    validarSenha(senha);

    const { data: criado, error } = await db.auth.admin.createUser({
      email,
      password: senha,
      email_confirm: true,
      user_metadata: { nome },
    });

    if (error || !criado?.user) {
      const msg = String(error?.message ?? "").toLowerCase();
      const code = String((error as { code?: string })?.code ?? "");
      if (code === "email_exists" || code === "user_already_exists" || msg.includes("already")) {
        throw new ErroNegocio(409, "Este e-mail já está cadastrado no sistema.", "email_existente");
      }
      console.error("createUser:", error);
      throw new ErroNegocio(500, "Não foi possível criar o login.", "usuario");
    }

    const { error: erroPerfil } = await db.rpc("criar_perfil_empresa", {
      p_user_id: criado.user.id,
      p_empresa_id: empresaId,
      p_acesso: "ADMINISTRADOR",
      p_nome: nome,
      p_email: email,
    });

    if (erroPerfil) {
      console.error("criar_perfil_empresa:", erroPerfil);
      await db.auth.admin.deleteUser(criado.user.id);
      throw new ErroNegocio(500, "Não foi possível criar o perfil do administrador.", "perfil");
    }

    await auditar(db, empresaId, gestorId, `Criou o administrador ${nome}`, { email });
    return { ok: true, user_id: criado.user.id };
  }

  // As demais ações exigem um alvo da mesma empresa.
  const alvoId = t(d.user_id, 60);
  if (!alvoId) throw new ErroNegocio(400, "Usuário não informado.", "invalido");

  const { data: pAlvo } = await db
    .from("perfis")
    .select("empresa_id, acesso")
    .or(`id.eq.${alvoId},user_id.eq.${alvoId}`)
    .limit(1)
    .maybeSingle();

  const { data: tAlvo } = await db
    .from("tecnicos")
    .select("empresa_id, nome")
    .eq("user_id", alvoId)
    .maybeSingle();

  const ehAdministrador = pAlvo?.empresa_id === empresaId &&
    String(pAlvo?.acesso ?? "").toUpperCase() === "ADMINISTRADOR";
  const ehTecnico = tAlvo?.empresa_id === empresaId;

  if (acao === "redefinir_senha") {
    if (!ehAdministrador && !ehTecnico) {
      throw new ErroNegocio(403, "Usuário não encontrado na sua empresa.", "sem_permissao");
    }
    const senha = String(d.senha ?? "");
    validarSenha(senha);

    const { error } = await db.auth.admin.updateUserById(alvoId, { password: senha });
    if (error) {
      console.error("updateUser:", error);
      throw new ErroNegocio(500, "Não foi possível redefinir a senha.", "senha");
    }
    await auditar(db, empresaId, gestorId, "Redefiniu a senha de um usuário", { alvo: alvoId });
    return { ok: true };
  }

  if (acao === "remover_administrador") {
    if (!ehAdministrador) {
      throw new ErroNegocio(403, "Administrador não encontrado na sua empresa.", "sem_permissao");
    }
    await db.from("perfis").delete().or(`id.eq.${alvoId},user_id.eq.${alvoId}`);
    await db.auth.admin.deleteUser(alvoId);
    await auditar(db, empresaId, gestorId, "Removeu um administrador", { alvo: alvoId });
    return { ok: true };
  }

  if (acao === "desligar_funcionario") {
    if (!ehAdministrador && !ehTecnico) {
      throw new ErroNegocio(403, "Funcionário não encontrado na sua empresa.", "sem_permissao");
    }
    if (alvoId === gestorId) {
      throw new ErroNegocio(400, "Você não pode desligar a si mesmo.", "invalido");
    }

    const motivo = t(d.motivo, 300) || null;
    const nome = String(tAlvo?.nome ?? "") || null;

    // Impede novos logins (o histórico de OS e de jornada continua).
    const { error } = await db.auth.admin.updateUserById(alvoId, {
      ban_duration: "876000h",
    });
    if (error) {
      console.error("ban:", error);
      throw new ErroNegocio(500, "Não foi possível bloquear o acesso.", "usuario");
    }

    await db.from("funcionarios_desligados").upsert({
      user_id: alvoId,
      empresa_id: empresaId,
      nome,
      papel: ehTecnico ? "tecnico" : "administrador",
      desligado_em: new Date().toISOString(),
      motivo,
      desligado_por: gestorId,
    });

    await auditar(db, empresaId, gestorId, `Desligou o funcionário ${nome ?? ""}`.trim(), {
      alvo: alvoId,
      motivo,
    });
    return { ok: true };
  }

  if (acao === "reativar_funcionario") {
    const { data: lig } = await db
      .from("funcionarios_desligados")
      .select("empresa_id")
      .eq("user_id", alvoId)
      .maybeSingle();

    if (!lig || lig.empresa_id !== empresaId) {
      throw new ErroNegocio(403, "Funcionário não encontrado na sua empresa.", "sem_permissao");
    }

    const { error } = await db.auth.admin.updateUserById(alvoId, {
      ban_duration: "none",
    });
    if (error) {
      console.error("unban:", error);
      throw new ErroNegocio(500, "Não foi possível liberar o acesso.", "usuario");
    }

    await db.from("funcionarios_desligados").delete().eq("user_id", alvoId);
    await auditar(db, empresaId, gestorId, "Reativou um funcionário", { alvo: alvoId });
    return { ok: true };
  }

  throw new ErroNegocio(400, "Ação desconhecida.", "invalido");
}
