// Envia por e-mail os alertas e o resumo diário configurados em
// Configurações > Notificações. Roda a cada 10 minutos (agendador do banco).
//
// Segurança: NÃO usa o login do Supabase. Quem chama é o agendador, com o
// cabeçalho "x-cron-secret" igual ao secret CRON_SECRET.
// Publicar com --no-verify-jwt.
//
// Secrets usados: CRON_SECRET, RESEND_API_KEY, EMAIL_REMETENTE, APP_URL (opcional).
// O e-mail que RECEBE os alertas é o campo "e-mail dos alertas" da tela de
// Alertas do sistema (se vazio, usa o e-mail da empresa). Para trocar de
// endereço basta editar esse campo no app.

import { clienteAdmin, dataBrasil } from "../_shared/comum.ts";
import {
  emailConfigurado,
  enviarEmail,
  escaparHtml,
  modeloEmail,
} from "../_shared/email.ts";

// deno-lint-ignore no-explicit-any
type Linha = any;

const JANELA_DIAS = 3;      // só olha OS movimentadas nos últimos dias
const MAX_ITENS = 30;       // itens por e-mail

function tokensIguais(a: string, b: string): boolean {
  const c = new TextEncoder();
  const x = c.encode(a);
  const y = c.encode(b);

  if (x.length !== y.length) return false;

  let d = 0;

  for (let i = 0; i < x.length; i++) d |= x[i] ^ y[i];

  return d === 0;
}

function normalizar(s: unknown): string {
  return String(s ?? "").trim().toUpperCase().replaceAll("_", " ").replace(/\s+/g, " ");
}

const CONCLUIDAS = ["CONCLUIDO", "CONCLUIDA"];
const CANCELADAS = ["CANCELADO", "CANCELADA"];
const AUSENTE = ["CLIENTE AUSENTE"];
const ENCERRADAS = [...CONCLUIDAS, ...CANCELADAS, ...AUSENTE, "AGUARDANDO PECA"];

function horaSaoPaulo(d = new Date()): string {
  return new Intl.DateTimeFormat("en-GB", {
    timeZone: "America/Sao_Paulo",
    hour: "2-digit",
    minute: "2-digit",
    hour12: false,
  }).format(d);
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return new Response("Método não permitido.", { status: 405 });
  }

  const esperado = Deno.env.get("CRON_SECRET");

  if (!esperado) {
    console.error("CRON_SECRET não configurado.");
    return new Response("Configuração ausente.", { status: 500 });
  }

  if (!tokensIguais(req.headers.get("x-cron-secret") ?? "", esperado)) {
    return new Response("Não autorizado.", { status: 401 });
  }

  if (!emailConfigurado()) {
    return Response.json({ ok: true, ignorado: "email_nao_configurado" });
  }

  const db = clienteAdmin();

  const { data: configs, error } = await db
    .from("empresa_config_notificacoes")
    .select("*")
    .eq("canal_email", true);

  if (error) {
    console.error("Erro ao ler configurações:", error.message);
    return new Response("Erro.", { status: 500 });
  }

  let enviados = 0;

  for (const cfg of configs ?? []) {
    try {
      if (await processarEmpresa(db, cfg)) enviados++;
    } catch (e) {
      console.error(`Empresa ${cfg.empresa_id}:`, (e as Error).message);
    }
  }

  return Response.json({ ok: true, empresas: configs?.length ?? 0, enviados });
});

async function processarEmpresa(db: Linha, cfg: Linha): Promise<boolean> {
  const empresaId: string = cfg.empresa_id;

  const { data: empresa } = await db
    .from("empresas")
    .select("nome, nome_fantasia, email")
    .eq("id", empresaId)
    .maybeSingle();

  const destino = String(cfg.email_alertas || empresa?.email || "").trim();

  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(destino)) return false;

  // ---- o que já foi avisado
  const desde45 = new Date(Date.now() - 45 * 86_400_000).toISOString();
  const { data: ja } = await db
    .from("notificacoes_enviadas")
    .select("chave")
    .eq("empresa_id", empresaId)
    .gte("enviado_em", desde45);

  const jaEnviado = new Set<string>((ja ?? []).map((x: Linha) => x.chave));

  // ---- OS movimentadas recentemente
  const desde = new Date(Date.now() - JANELA_DIAS * 86_400_000).toISOString();
  const { data: osLista } = await db
    .from("ordens_servico")
    .select("*")
    .eq("empresa_id", empresaId)
    .or(`criado_em.gte.${desde},updated_at.gte.${desde},janela_fim_agendada.gte.${desde}`)
    .limit(500);

  const os: Linha[] = (osLista ?? []).filter(
    (o: Linha) => String(o.deletado ?? "false") !== "true",
  );

  const agora = Date.now();
  const itens: { chave: string; texto: string }[] = [];

  const nomeOs = (o: Linha) =>
    `OS ${escaparHtml(o.numero_os ?? o.numero_assistencia ?? o.id)}` +
    (o.cliente ? ` — ${escaparHtml(o.cliente)}` : "");

  const tolerancia = Number(cfg.tolerancia_atraso_min ?? 15);

  // Tolerância vem das regras da OS (se existir).
  const { data: regras } = await db
    .from("empresa_regras_os")
    .select("tolerancia_atraso_min")
    .eq("empresa_id", empresaId)
    .maybeSingle();

  const tolMin = Number(regras?.tolerancia_atraso_min ?? tolerancia);

  for (const o of os) {
    const st = normalizar(o.status);

    // Atrasada
    if (cfg.alerta_os_atrasada && !ENCERRADAS.includes(st) && o.janela_fim_agendada) {
      const fim = new Date(o.janela_fim_agendada).getTime();

      if (Number.isFinite(fim) && agora > fim + tolMin * 60_000) {
        const chave = `atrasada:${o.id}`;

        if (!jaEnviado.has(chave)) {
          itens.push({ chave, texto: `⏰ <b>Atrasada:</b> ${nomeOs(o)}${o.tecnico ? ` (técnico ${escaparHtml(o.tecnico)})` : ""}` });
        }
      }
    }

    // Sem técnico
    if (cfg.alerta_os_sem_tecnico && !o.tecnico_id && !o.tecnico && !ENCERRADAS.includes(st)) {
      const criada = new Date(o.criado_em ?? 0).getTime();

      if (agora - criada > 30 * 60_000) {
        const chave = `sem_tecnico:${o.id}`;

        if (!jaEnviado.has(chave)) {
          itens.push({ chave, texto: `👤 <b>Sem técnico:</b> ${nomeOs(o)}` });
        }
      }
    }

    // Cancelada / cliente ausente (recentes)
    const mexida = new Date(o.updated_at ?? o.criado_em ?? 0).getTime();

    if (agora - mexida <= 2 * 86_400_000) {
      if (cfg.alerta_os_cancelada && CANCELADAS.includes(st)) {
        const chave = `cancelada:${o.id}`;

        if (!jaEnviado.has(chave)) itens.push({ chave, texto: `🚫 <b>Cancelada:</b> ${nomeOs(o)}` });
      }

      if (cfg.alerta_cliente_ausente && AUSENTE.includes(st)) {
        const chave = `ausente:${o.id}`;

        if (!jaEnviado.has(chave)) itens.push({ chave, texto: `🚪 <b>Cliente ausente:</b> ${nomeOs(o)}` });
      }
    }
  }

  // ---- Limites do plano
  if (cfg.alerta_limite_tecnicos || cfg.alerta_limite_os) {
    const { data: ass } = await db
      .from("assinaturas_empresa")
      .select("plano_codigo, tecnicos_adicionais, status, acesso_ilimitado")
      .eq("empresa_id", empresaId)
      .maybeSingle();

    if (ass && !ass.acesso_ilimitado) {
      const { data: plano } = await db
        .from("planos_assinatura")
        .select("nome, limite_os, tecnicos_incluidos")
        .eq("codigo", ass.plano_codigo)
        .maybeSingle();

      const mes = dataBrasil().slice(0, 7);

      if (plano && cfg.alerta_limite_tecnicos) {
        const limite = Number(plano.tecnicos_incluidos) + Number(ass.tecnicos_adicionais ?? 0);
        const { count } = await db
          .from("tecnicos")
          .select("id", { count: "exact", head: true })
          .eq("empresa_id", empresaId);
        const chave = `limite_tecnicos:${mes}:${limite}`;

        if ((count ?? 0) >= limite && !jaEnviado.has(chave)) {
          itens.push({
            chave,
            texto: `👥 <b>Limite de técnicos:</b> você usa ${count} de ${limite} técnico(s) do plano ${escaparHtml(plano.nome)}.`,
          });
        }
      }

      if (plano && cfg.alerta_limite_os && plano.limite_os) {
        const inicioMes = `${mes}-01T00:00:00-03:00`;
        const { count } = await db
          .from("ordens_servico")
          .select("id", { count: "exact", head: true })
          .eq("empresa_id", empresaId)
          .gte("criado_em", inicioMes);
        const pct = Number(cfg.alerta_limite_os_pct ?? 80);
        const usado = count ?? 0;
        const chave = `limite_os:${mes}:${pct}`;

        if (usado >= Math.ceil((Number(plano.limite_os) * pct) / 100) && !jaEnviado.has(chave)) {
          itens.push({
            chave,
            texto: `📄 <b>Limite de OS:</b> ${usado} de ${plano.limite_os} OS do plano ${escaparHtml(plano.nome)} neste mês (${pct}% ou mais).`,
          });
        }
      }
    }
  }

  // ---- Resumo diário
  const hoje = dataBrasil();
  const chaveResumo = `resumo:${hoje}`;

  if (cfg.resumo_diario && !jaEnviado.has(chaveResumo) && horaSaoPaulo() >= String(cfg.resumo_hora ?? "18:00")) {
    const ehHoje = (v: unknown) => !!v && dataBrasil(new Date(String(v))) === hoje;
    const criadas = os.filter((o) => ehHoje(o.criado_em)).length;
    const concluidas = os.filter((o) => CONCLUIDAS.includes(normalizar(o.status)) && ehHoje(o.updated_at)).length;
    const canceladas = os.filter((o) => CANCELADAS.includes(normalizar(o.status)) && ehHoje(o.updated_at)).length;
    const atrasadas = os.filter((o) =>
      !ENCERRADAS.includes(normalizar(o.status)) && o.janela_fim_agendada &&
      agora > new Date(o.janela_fim_agendada).getTime() + tolMin * 60_000
    ).length;

    itens.push({
      chave: chaveResumo,
      texto: `📊 <b>Resumo de hoje:</b> ${criadas} OS criada(s), ${concluidas} concluída(s), ${canceladas} cancelada(s) e ${atrasadas} em atraso.`,
    });
  }

  if (itens.length === 0) return false;

  const mostrar = itens.slice(0, MAX_ITENS);
  const resto = itens.length - mostrar.length;
  const nomeEmpresa = escaparHtml(empresa?.nome_fantasia || empresa?.nome || "sua empresa");
  const appUrl = (Deno.env.get("APP_URL") ?? "").replace(/\/+$/, "");

  const html = modeloEmail(
    "Alertas do BaseTec OS",
    `<p>Olá! Novidades de <b>${nomeEmpresa}</b>:</p>` +
      `<ul style="padding-left:18px;line-height:1.7">${mostrar.map((i) => `<li>${i.texto}</li>`).join("")}</ul>` +
      (resto > 0 ? `<p>… e mais ${resto} aviso(s) no próximo envio.</p>` : "") +
      (appUrl ? `<p><a href="${escaparHtml(appUrl)}">Abrir o BaseTec OS</a></p>` : "") +
      `<p style="font-size:12px;color:#6b7280">Você controla estes avisos em Configurações &gt; Notificações.</p>`,
  );

  const ok = await enviarEmail({
    para: destino,
    assunto: mostrar.length === 1 && mostrar[0].chave.startsWith("resumo:")
      ? "Resumo do dia - BaseTec OS"
      : `${mostrar.length} aviso(s) - BaseTec OS`,
    html,
    nomeRemetente: cfg.email_remetente_nome || undefined,
    responderPara: cfg.email_responder_para || undefined,
  });

  if (!ok) return false;

  await db.from("notificacoes_enviadas").upsert(
    mostrar.map((i) => ({ empresa_id: empresaId, chave: i.chave })),
    { onConflict: "empresa_id,chave", ignoreDuplicates: true },
  );

  return true;
}
