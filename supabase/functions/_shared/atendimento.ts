// Aviso automático para a equipe do BaseTec OS (atendimento).
// Destino padrão: atendimento@basetecos.com.br.
// Para trocar sem mexer no código, crie o secret ATENDIMENTO_EMAIL.
//
// Nunca derruba a operação principal: qualquer falha só vai para o log.

import {
  emailConfigurado,
  enviarEmail,
  escaparHtml,
  modeloEmail,
} from "./email.ts";

export const EMAIL_ATENDIMENTO = "atendimento@basetecos.com.br";

export function emailDoAtendimento(): string {
  return (Deno.env.get("ATENDIMENTO_EMAIL") ?? "").trim() || EMAIL_ATENDIMENTO;
}

export function dataHoraBrasil(data: Date = new Date()): string {
  return new Intl.DateTimeFormat("pt-BR", {
    timeZone: "America/Sao_Paulo",
    dateStyle: "short",
    timeStyle: "short",
  }).format(data);
}

export interface OpcoesAviso {
  /** HTML extra no fim da mensagem (ex.: link do WhatsApp). */
  extraHtml?: string;
  /** Outro endereço que também recebe o aviso. */
  tambem?: string;
}

/**
 * Envia um aviso curto para o atendimento com uma lista de "rótulo: valor".
 * Devolve true se o e-mail foi aceito pelo provedor.
 */
export async function avisarAtendimento(
  assunto: string,
  titulo: string,
  linhas: Array<[string, unknown]>,
  opcoes: OpcoesAviso = {},
): Promise<boolean> {
  try {
    if (!emailConfigurado()) {
      console.warn("Aviso ao atendimento não enviado: e-mail não configurado.");
      return false;
    }

    const itens = [...linhas, ["Quando", dataHoraBrasil()] as [string, unknown]]
      .filter(([, v]) => v !== undefined && v !== null && String(v).trim() !== "")
      .map(([r, v]) => `<b>${escaparHtml(r)}:</b> ${escaparHtml(v)}`)
      .join("<br>");

    const html = modeloEmail(
      titulo,
      `<p>${itens}</p>${opcoes.extraHtml ?? ""}`,
    );

    const destinos = [emailDoAtendimento()];

    if (opcoes.tambem && opcoes.tambem.trim()) destinos.push(opcoes.tambem.trim());

    return await enviarEmail({
      para: [...new Set(destinos)],
      assunto: `[BaseTec OS] ${assunto}`,
      html,
    });
  } catch (e) {
    console.error("avisarAtendimento:", (e as Error).message);
    return false;
  }
}
