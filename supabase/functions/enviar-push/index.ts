// Envia notificação push (funciona com o app fechado) quando uma OS muda.
//  - Mudou pela BASE  -> avisa o técnico dono da OS.
//  - Mudou pelo TÉCNICO (ou sistema) -> avisa a base da empresa.
//
// Quem chama é o banco (gatilho da tabela ordens_servico), com o cabeçalho
// "x-cron-secret" igual ao secret CRON_SECRET. Publicar com --no-verify-jwt.
//
// Dois caminhos de envio:
//  - Navegador (PWA): Web Push com chaves VAPID.
//  - APK Android: Firebase Cloud Messaging (FCM v1).
//
// Secrets: CRON_SECRET, VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY,
//          VAPID_CONTATO (opcional, ex.: mailto:atendimento@basetecos.com.br),
//          FIREBASE_SERVICE_ACCOUNT_B64 (conta de serviço do Firebase em
//          base64: só para o push do APK; fica apenas nos secrets do Supabase).

import webpush from "npm:web-push@3.6.7";
import { importPKCS8, SignJWT } from "npm:jose@5.9.6";
import { clienteAdmin } from "../_shared/comum.ts";

// deno-lint-ignore no-explicit-any
type Linha = any;

function tokensIguais(a: string, b: string): boolean {
  const c = new TextEncoder();
  const x = c.encode(a);
  const y = c.encode(b);

  if (x.length !== y.length) return false;

  let d = 0;

  for (let i = 0; i < x.length; i++) d |= x[i] ^ y[i];

  return d === 0;
}

// ---------------------------------------------------------------------
// FCM (APK Android)
// ---------------------------------------------------------------------

// deno-lint-ignore no-explicit-any
type ContaServico = any;

let cacheGoogle: { valor: string; expira: number } | null = null;

function contaServico(): ContaServico | null {
  const b64 = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_B64");

  if (!b64) return null;

  try {
    const bin = atob(b64.trim());
    const texto = new TextDecoder().decode(
      Uint8Array.from(bin, (c) => c.charCodeAt(0)),
    );
    const conta = JSON.parse(texto);

    if (!conta.private_key || !conta.client_email || !conta.project_id) {
      return null;
    }

    return conta;
  } catch {
    return null;
  }
}

async function tokenGoogle(conta: ContaServico): Promise<string> {
  const agora = Math.floor(Date.now() / 1000);

  if (cacheGoogle && cacheGoogle.expira - 60 > agora) return cacheGoogle.valor;

  const chave = await importPKCS8(conta.private_key, "RS256");

  const jwt = await new SignJWT({
    scope: "https://www.googleapis.com/auth/firebase.messaging",
  })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(conta.client_email)
    .setSubject(conta.client_email)
    .setAudience("https://oauth2.googleapis.com/token")
    .setIssuedAt(agora)
    .setExpirationTime(agora + 3600)
    .sign(chave);

  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });

  const j = await r.json();

  if (!r.ok || !j.access_token) {
    throw new Error(`Google recusou o acesso (${r.status}).`);
  }

  cacheGoogle = {
    valor: String(j.access_token),
    expira: agora + Number(j.expires_in ?? 3600),
  };

  return cacheGoogle.valor;
}

/** Devolve "ok", "morto" (token inválido: apagar) ou "falha". */
async function enviarFcm(
  conta: ContaServico,
  acesso: string,
  token: string,
  titulo: string,
  corpo: string,
  osId: string,
  critico: boolean,
): Promise<"ok" | "morto" | "falha"> {
  const r = await fetch(
    `https://fcm.googleapis.com/v1/projects/${conta.project_id}/messages:send`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${acesso}`,
      },
      body: JSON.stringify({
        message: {
          token,
          notification: { title: titulo, body: corpo },
          data: { os_id: osId, url: "/" },
          android: {
            priority: "HIGH",
            ttl: "3600s",
            notification: {
              channel_id: critico ? "avisos_os_critico" : "avisos_os",
              tag: `os-${osId}`,
            },
          },
        },
      }),
    },
  );

  if (r.ok) return "ok";

  const texto = await r.text();

  if (r.status === 404 || texto.includes("UNREGISTERED")) return "morto";

  if (r.status === 400 && texto.includes("INVALID_ARGUMENT")) return "morto";

  console.error("Falha no FCM:", r.status, texto.slice(0, 300));

  return "falha";
}

function bonito(s: unknown): string {
  return String(s ?? "").replaceAll("_", " ").trim().toLowerCase();
}

function quando(iso: unknown): string {
  if (!iso) return "sem horário";

  const d = new Date(String(iso));

  if (isNaN(d.getTime())) return "sem horário";

  return new Intl.DateTimeFormat("pt-BR", {
    timeZone: "America/Sao_Paulo",
    day: "2-digit",
    month: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
  }).format(d);
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return new Response("Método não permitido.", { status: 405 });
  }

  // Aceita o CRON_SECRET (agendamentos) ou o PUSH_SECRET (gatilho da OS).
  const permitidos = [
    Deno.env.get("CRON_SECRET"),
    Deno.env.get("PUSH_SECRET"),
  ].filter((v): v is string => Boolean(v));

  if (permitidos.length === 0) {
    console.error("Nenhum segredo configurado (CRON_SECRET / PUSH_SECRET).");
    return new Response("Configuração ausente.", { status: 500 });
  }

  const enviado = req.headers.get("x-cron-secret") ?? "";

  if (!permitidos.some((p) => tokensIguais(enviado, p))) {
    return new Response("Não autorizado.", { status: 401 });
  }

  const publica = Deno.env.get("VAPID_PUBLIC_KEY");
  const privada = Deno.env.get("VAPID_PRIVATE_KEY");
  const temWeb = Boolean(publica && privada);
  const conta = contaServico();

  if (!temWeb && !conta) {
    return Response.json({ ok: true, ignorado: "nenhum_envio_configurado" });
  }

  if (temWeb) {
    webpush.setVapidDetails(
      Deno.env.get("VAPID_CONTATO") ?? "mailto:atendimento@basetecos.com.br",
      publica!,
      privada!,
    );
  }

  // deno-lint-ignore no-explicit-any
  let corpo: any;

  try {
    corpo = await req.json();
  } catch {
    return new Response("Corpo inválido.", { status: 400 });
  }

  const db = clienteAdmin();

  const { data: os } = await db
    .from("ordens_servico")
    .select("*")
    .eq("id", corpo.os_id)
    .maybeSingle();

  if (!os) return Response.json({ ok: true, ignorado: "os_nao_encontrada" });

  const papel: string = String(os.ultima_alteracao_papel ?? "");
  const pelaBase = papel === "base";

  const numero = os.numero_assistencia ?? os.numero_os ?? os.id;
  const cliente = String(os.nome_segurado ?? os.cliente ?? "").trim();

  const statusNovo = bonito(os.status);
  const statusAntes = bonito(corpo.status_antes);

  // ---- Quem recebe ----------------------------------------------------
  const tecnicosIds = new Set<string>();

  if (os.tecnico_id) tecnicosIds.add(String(os.tecnico_id));
  if (corpo.tecnico_antes) tecnicosIds.add(String(corpo.tecnico_antes));

  let inscricoes: Linha[] = [];
  let aparelhos: Linha[] = [];

  if (pelaBase) {
    if (tecnicosIds.size === 0) {
      return Response.json({ ok: true, ignorado: "sem_tecnico" });
    }

    const { data: tecnicos } = await db
      .from("tecnicos")
      .select("id, user_id")
      .in("id", [...tecnicosIds]);

    const userIds = (tecnicos ?? [])
      .map((t: Linha) => t.user_id)
      .filter(Boolean);

    if (userIds.length > 0) {
      const { data } = await db
        .from("push_inscricoes")
        .select("*")
        .eq("papel", "tecnico")
        .in("user_id", userIds);

      inscricoes = data ?? [];

      if (conta) {
        const { data: fcm } = await db
          .from("push_fcm")
          .select("token")
          .eq("papel", "tecnico")
          .in("user_id", userIds);

        aparelhos = fcm ?? [];
      }
    }
  } else {
    const { data } = await db
      .from("push_inscricoes")
      .select("*")
      .eq("papel", "base")
      .eq("empresa_id", os.empresa_id);

    inscricoes = data ?? [];

    if (conta) {
      const { data: fcm } = await db
        .from("push_fcm")
        .select("token")
        .eq("papel", "base")
        .eq("empresa_id", os.empresa_id);

      aparelhos = fcm ?? [];
    }
  }

  if (!temWeb) inscricoes = [];

  if (inscricoes.length === 0 && aparelhos.length === 0) {
    return Response.json({ ok: true, enviados: 0 });
  }

  // ---- Texto ------------------------------------------------------------
  const autor = pelaBase ? "pela base" : "pelo técnico";
  const partes: string[] = [];
  let titulo = `OS #${numero} atualizada ${autor}`;

  if (os.deletado === true) {
    titulo = `OS #${numero} excluída`;
    partes.push(pelaBase ? "A base excluiu esta OS." : "Esta OS foi excluída.");
  } else if (statusNovo === "cancelada" || statusNovo === "cancelado") {
    titulo = `OS #${numero} cancelada`;
    partes.push(pelaBase ? "A base cancelou esta OS." : "Esta OS foi cancelada.");
  } else if (corpo.evento === "INSERT") {
    titulo = `Nova OS #${numero}`;
    partes.push(`Agendada para ${quando(os.janela_inicio_agendada)}`);
  } else {
    if (statusAntes !== statusNovo) {
      partes.push(`Status: ${statusAntes || "sem status"} → ${statusNovo || "sem status"}`);
    }

    if (
      corpo.janela_antes &&
      String(corpo.janela_antes) !== String(os.janela_inicio_agendada ?? "")
    ) {
      partes.push(
        `Reagendada: ${quando(corpo.janela_antes)} → ${quando(os.janela_inicio_agendada)}`,
      );
    }

    if (
      corpo.tecnico_antes &&
      String(corpo.tecnico_antes) !== String(os.tecnico_id ?? "")
    ) {
      partes.push("O técnico responsável mudou.");
    }
  }

  if (partes.length === 0) return Response.json({ ok: true, ignorado: "sem_mudanca" });

  const corpoTexto = [cliente, ...partes].filter(Boolean).join("\n");

  const carga = JSON.stringify({
    titulo,
    corpo: corpoTexto,
    tag: `os-${os.id}`,
    url: "/",
  });

  // ---- Envio --------------------------------------------------------------
  let enviados = 0;
  const mortos: string[] = [];

  await Promise.all(
    inscricoes.map(async (i: Linha) => {
      try {
        await webpush.sendNotification(
          { endpoint: i.endpoint, keys: { p256dh: i.p256dh, auth: i.auth } },
          carga,
          { TTL: 3600, urgency: "high" },
        );
        enviados++;
      } catch (e) {
        // deno-lint-ignore no-explicit-any
        const codigo = (e as any)?.statusCode;

        if (codigo === 404 || codigo === 410) {
          mortos.push(i.endpoint);
        } else {
          console.error("Falha no push:", codigo, (e as Error).message);
        }
      }
    }),
  );

  if (mortos.length > 0) {
    await db.from("push_inscricoes").delete().in("endpoint", mortos);
  }

  // ---- Envio para o APK (FCM) ------------------------------------------------
  let enviadosApk = 0;
  const tokensMortos: string[] = [];

  if (conta && aparelhos.length > 0) {
    const critico = os.deletado === true ||
      statusNovo === "cancelada" || statusNovo === "cancelado";

    try {
      const acesso = await tokenGoogle(conta);

      await Promise.all(
        aparelhos.map(async (a: Linha) => {
          const r = await enviarFcm(
            conta,
            acesso,
            String(a.token),
            titulo,
            corpoTexto,
            String(os.id),
            critico,
          );

          if (r === "ok") enviadosApk++;
          if (r === "morto") tokensMortos.push(String(a.token));
        }),
      );
    } catch (e) {
      console.error("Falha ao falar com o Google:", (e as Error).message);
    }

    if (tokensMortos.length > 0) {
      await db.from("push_fcm").delete().in("token", tokensMortos);
    }
  }

  return Response.json({
    ok: true,
    enviados,
    removidos: mortos.length,
    enviados_apk: enviadosApk,
    removidos_apk: tokensMortos.length,
  });
});
