// Envio de e-mail pelo Resend (https://resend.com).
//
// Secrets do Supabase (nunca no app, nunca no banco):
//   RESEND_API_KEY    chave da API do Resend
//   EMAIL_REMETENTE   ex.: BaseTec OS <avisos@seudominio.com.br>
//                     (o domínio precisa estar verificado no Resend)
//
// Para trocar de provedor no futuro, só este arquivo muda.
// Falha de e-mail NUNCA derruba a operação principal: devolve false.

export interface EmailEntrada {
  para: string | string[];
  assunto: string;
  html: string;
  /** Endereço que recebe a resposta do cliente (ex.: e-mail da empresa). */
  responderPara?: string;
  /** Nome exibido no remetente (ex.: nome da empresa). */
  nomeRemetente?: string;
}

export function emailConfigurado(): boolean {
  return !!Deno.env.get("RESEND_API_KEY") && !!Deno.env.get("EMAIL_REMETENTE");
}

export function escaparHtml(texto: unknown): string {
  return String(texto ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

export async function enviarEmail(e: EmailEntrada): Promise<boolean> {
  const chave = Deno.env.get("RESEND_API_KEY");
  const remetente = Deno.env.get("EMAIL_REMETENTE");

  if (!chave || !remetente) {
    console.warn("E-mail não enviado: RESEND_API_KEY/EMAIL_REMETENTE ausentes.");
    return false;
  }

  const para = (Array.isArray(e.para) ? e.para : [e.para])
    .map((x) => x.trim())
    .filter((x) => /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(x));

  if (para.length === 0) return false;

  // Mantém só o endereço do remetente; o nome pode vir da empresa.
  let de = remetente;

  if (e.nomeRemetente) {
    const m = remetente.match(/<([^>]+)>/);
    const endereco = m ? m[1] : remetente;
    const nome = e.nomeRemetente.replace(/[<>"\r\n]/g, "").slice(0, 60);

    de = `${nome} <${endereco}>`;
  }

  try {
    const r = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${chave}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        from: de,
        to: para,
        subject: e.assunto,
        html: e.html,
        reply_to: e.responderPara || undefined,
      }),
      signal: AbortSignal.timeout(20_000),
    });

    if (!r.ok) {
      console.error("RESEND", r.status, (await r.text()).slice(0, 300));
      return false;
    }

    return true;
  } catch (err) {
    console.error("RESEND falhou:", (err as Error).message);
    return false;
  }
}

/** Moldura simples e legível para os e-mails do sistema. */
export function modeloEmail(titulo: string, corpoHtml: string): string {
  return `<div style="font-family:Arial,Helvetica,sans-serif;max-width:560px;margin:0 auto;padding:24px;color:#1f2937">
<h2 style="margin:0 0 16px;color:#0f172a">${escaparHtml(titulo)}</h2>
${corpoHtml}
<p style="margin-top:32px;font-size:12px;color:#6b7280">Mensagem automática do BaseTec OS.</p>
</div>`;
}
