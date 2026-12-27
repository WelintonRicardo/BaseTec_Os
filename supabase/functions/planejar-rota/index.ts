// Planejamento de rota em MODO SOMBRA (comparação com o plano atual do app).
//
// Entrada (POST, JSON):
//   {
//     tecnico_id: "uuid",
//     data?: "AAAA-MM-DD",              // padrão: hoje (São Paulo)
//     modo?: "equilibrio" | "pontualidade" | "produtividade" | "economia",
//     posicao_atual?: { lat, lng },     // se o técnico já está em campo
//     incluir_concluidas?: boolean,     // simula um dia passado (OS concluídas entram)
//     plano_atual?: [ { os_id, ordem_rota, km_trecho, minutos_trecho, conflito_janela } ]
//   }
//
// Saída: { ok, id, fonte, resultado, contrato, diferenca, resumo }
//
// - Só o gestor da empresa pode chamar.
// - NÃO altera nenhuma OS: só lê e grava o cálculo em rota_calculos_sombra.
// - Não usa estimativas quando o serviço de rotas falha: devolve erro claro.
// Publicar com login obrigatório (sem --no-verify-jwt).

import { createClient } from "jsr:@supabase/supabase-js@2";
import {
  clienteAdmin,
  corsHeaders,
  dataBrasil,
  ErroNegocio,
  resposta,
  usuarioAutenticado,
} from "../_shared/comum.ts";
import { calcularMatriz } from "../_shared/matriz_rotas.ts";
import {
  type Coord,
  ErroPlanejamento,
  type Linha,
  planejarComDados,
  type ProvedorMatriz,
} from "../_shared/planejar_rota_dados.ts";
import type { Modo } from "../_shared/motor_rota.ts";

const MODOS: Modo[] = ["equilibrio", "pontualidade", "produtividade", "economia"];
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const DATA = /^\d{4}-\d{2}-\d{2}$/;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return resposta({ erro: "Método não permitido." }, 405);
  }

  try {
    await usuarioAutenticado(req);
    const entrada = (await req.json().catch(() => ({}))) as Record<string, unknown>;

    return resposta(await executar(req, entrada));
  } catch (e) {
    if (e instanceof ErroNegocio || e instanceof ErroPlanejamento) {
      return resposta({ erro: e.message, codigo: e.codigo }, e.status);
    }

    console.error("ERRO INESPERADO", e);

    return resposta({ erro: "Não foi possível planejar a rota.", codigo: "interno" }, 500);
  }
});

function coordDe(v: unknown): Coord | null {
  const o = v as { lat?: unknown; lng?: unknown } | null;
  const lat = Number(o?.lat);
  const lng = Number(o?.lng);
  if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
    return null;
  }
  return { lat, lng };
}

function diaSeguinte(data: string): string {
  const [a, m, d] = data.split("-").map(Number);
  return new Date(Date.UTC(a, m - 1, d + 1)).toISOString().slice(0, 10);
}

async function executar(req: Request, entrada: Record<string, unknown>) {
  // --- validação da entrada ---
  const tecnicoId = String(entrada.tecnico_id ?? "");
  if (!UUID.test(tecnicoId)) {
    throw new ErroNegocio(400, "Informe o técnico (tecnico_id).", "entrada");
  }

  const data = entrada.data == null ? dataBrasil() : String(entrada.data);
  if (!DATA.test(data)) {
    throw new ErroNegocio(400, "Data inválida. Use AAAA-MM-DD.", "entrada");
  }

  let modoForcado: Modo | null = null;
  if (entrada.modo != null) {
    if (!MODOS.includes(entrada.modo as Modo)) {
      throw new ErroNegocio(400, "Modo de rota inválido.", "entrada");
    }
    modoForcado = entrada.modo as Modo;
  }

  const posicaoAtual = entrada.posicao_atual == null ? null : coordDe(entrada.posicao_atual);
  if (entrada.posicao_atual != null && !posicaoAtual) {
    throw new ErroNegocio(400, "Posição atual inválida.", "entrada");
  }

  // Só guardamos do plano atual o que a comparação usa.
  let planoAtual: Linha[] | null = null;
  if (Array.isArray(entrada.plano_atual)) {
    planoAtual = (entrada.plano_atual as Linha[]).slice(0, 100).map((l) => ({
      os_id: l?.os_id ?? l?.id,
      ordem_rota: l?.ordem_rota ?? null,
      km_trecho: l?.km_trecho ?? null,
      minutos_trecho: l?.minutos_trecho ?? null,
      conflito_janela: l?.conflito_janela === true,
    }));
  }

  // --- quem está chamando: precisa ser gestor, e a empresa vem do login ---
  const cliente = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
    {
      global: { headers: { Authorization: req.headers.get("Authorization")! } },
      auth: { persistSession: false },
    },
  );

  const { data: gestor } = await cliente.rpc("sou_gestor");
  if (gestor !== true) {
    throw new ErroNegocio(403, "Somente o gestor pode comparar rotas.", "sem_permissao");
  }

  const { data: empresaId } = await cliente.rpc("minha_empresa_id");
  if (!empresaId) {
    throw new ErroNegocio(403, "Empresa não encontrada para este login.", "sem_empresa");
  }

  // --- leitura dos dados (sempre filtrando pela empresa do login) ---
  const db = clienteAdmin();

  const { data: tecnico } = await db
    .from("tecnicos")
    .select("id, empresa_id, latitude_residencia, longitude_residencia")
    .eq("id", tecnicoId)
    .eq("empresa_id", empresaId)
    .maybeSingle();

  if (!tecnico) {
    throw new ErroNegocio(404, "Técnico não encontrado nesta empresa.", "tecnico");
  }

  const [cfgR, horR, empR, ordR, exeR] = await Promise.all([
    db.from("empresa_config_rotas").select("*").eq("empresa_id", empresaId).maybeSingle(),
    db.from("empresa_horarios").select("*").eq("empresa_id", empresaId),
    db.from("empresas").select("latitude_base, longitude_base").eq("id", empresaId).maybeSingle(),
    db
      .from("ordens_servico")
      .select(
        "id, status, deletado, janela_inicio_agendada, janela_fim_agendada, " +
          "latitude_local, longitude_local, tipo_servico, tempo_estimado_minutos, " +
          "prioridade, cliente, nome_segurado",
      )
      .eq("empresa_id", empresaId)
      .eq("tecnico_id", tecnicoId)
      .eq("deletado", false)
      .gte("janela_inicio_agendada", `${data}T00:00:00-03:00`)
      .lt("janela_inicio_agendada", `${diaSeguinte(data)}T00:00:00-03:00`),
    db
      .from("execucoes_os")
      .select("ordem_servico_id, inicio_execucao")
      .eq("tecnico_id", tecnicoId)
      .eq("status_execucao", "EM_EXECUCAO")
      .order("inicio_execucao", { ascending: false })
      .limit(1)
      .maybeSingle(),
  ]);

  if (ordR.error) {
    console.error("OS", ordR.error.message);
    throw new ErroNegocio(500, "Não foi possível ler as OS do dia.", "leitura");
  }

  const config = (cfgR.data ?? null) as Linha | null;

  // Tempos aprendidos (mesma função que o app usa; roda com o login do gestor).
  const temposAprendidos: Record<string, number> = {};
  if (config?.aprender_tempo_servico !== false) {
    const { data: linhas, error } = await cliente.rpc("tempo_medio_por_servico");
    if (!error && Array.isArray(linhas)) {
      for (const l of linhas as Linha[]) {
        const tipo = String(l.tipo ?? "");
        const min = Number(l.minutos);
        if (tipo && Number.isFinite(min)) temposAprendidos[tipo] = Math.min(480, Math.max(10, min));
      }
    }
  }

  const e = (empR.data ?? null) as Linha | null;
  const lat = Number(e?.latitude_base);
  const lng = Number(e?.longitude_base);
  const base: Coord | null = e && Number.isFinite(lat) && Number.isFinite(lng) && !(lat === 0 && lng === 0)
    ? { lat, lng }
    : null;

  const provedor: ProvedorMatriz = async (pontos) => {
    const r = await calcularMatriz(pontos);
    return { km: r.km, minutos: r.minutos, fonte: r.fonte };
  };

  // --- planejamento ---
  const saida = await planejarComDados({
    data,
    agoraMs: Date.now(),
    tecnico: tecnico as Linha,
    config,
    horarios: (horR.data ?? []) as Linha[],
    base,
    ordens: (ordR.data ?? []) as unknown as Linha[],
    execucaoAtiva: (exeR.data ?? null) as Linha | null,
    temposAprendidos,
    posicaoAtual,
    modoForcado,
    planoAtual,
    incluirConcluidas: entrada.incluir_concluidas === true,
  }, provedor);

  // --- guarda o cálculo (sem coordenadas, nomes ou telefones) ---
  const r = saida.resultado;
  const { data: gravado, error: erroGravacao } = await db
    .from("rota_calculos_sombra")
    .insert({
      empresa_id: empresaId,
      tecnico_id: tecnicoId,
      data_rota: data,
      modo: r.modo,
      provedor: saida.fonte,
      com_transito: false,
      qtd_os: r.paradas.length,
      entrada: saida.resumo,
      resultado_novo: {
        ordem: r.ordem,
        paradas: r.paradas,
        totais: r.totais,
        viavel: r.viavel,
        conflitos: r.conflitos,
        avisos: r.avisosGerais,
        metodo: r.metodo,
        custo: r.custo,
      },
      resultado_atual: planoAtual,
      diferenca: saida.diferenca,
    })
    .select("id")
    .single();

  if (erroGravacao) console.error("GRAVAR SOMBRA", erroGravacao.message);

  return {
    ok: true,
    id: gravado?.id ?? null,
    gravado: !erroGravacao,
    fonte: saida.fonte,
    resultado: r,
    contrato: saida.contrato,
    diferenca: saida.diferenca,
    resumo: saida.resumo,
  };
}
