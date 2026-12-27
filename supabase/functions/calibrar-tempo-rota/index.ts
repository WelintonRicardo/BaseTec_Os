// Calibra o tempo de deslocamento do planejador com os deslocamentos REAIS da empresa.
//
// Entrada (POST, JSON):  { aplicar?: boolean (padrão false), limite?: number (5 a 45, padrão 40) }
//
// Como funciona:
//  - Só o gestor da empresa pode chamar; só dados da empresa do login.
//  - Pega os deslocamentos mais recentes que têm ponto de saída e de chegada,
//    com km e tempo plausíveis (mais de 0,5 km e pelo menos 3 min).
//  - Faz UMA consulta de matriz ao OpenRouteService (origens x destinos),
//    para saber a distância por estrada de cada trecho.
//  - O tempo previsto é calculado do MESMO jeito que o planejador do app:
//    km por estrada / velocidade média da empresa x 60 (sem a margem).
//  - Compara com o tempo real (início até a chegada pelo GPS ou o toque do técnico).
//  - Sugere a "margem de trânsito" (%) = (mediana real / previsto - 1) x 100.
//    Se o planejador já superestima mesmo com margem 0, sugere também uma
//    velocidade média maior (velocidade_sugerida_kmh).
//  - aplicar = true: grava a margem sugerida em empresa_config_rotas.margem_transito_pct.
//  - Mostra também o km do app contra o km por estrada (indica se o app subconta km).
// Publicar com login obrigatório (sem --no-verify-jwt).

import { createClient } from "jsr:@supabase/supabase-js@2";
import {
  clienteAdmin,
  corsHeaders,
  ErroNegocio,
  resposta,
  usuarioAutenticado,
} from "../_shared/comum.ts";

const MARGEM_MAX_PCT = 300;
const MIN_AMOSTRAS = 8;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return resposta({ erro: "Método não permitido." }, 405);

  try {
    await usuarioAutenticado(req);
    const entrada = (await req.json().catch(() => ({}))) as Record<string, unknown>;
    return resposta(await executar(req, entrada));
  } catch (e) {
    if (e instanceof ErroNegocio) return resposta({ erro: e.message, codigo: e.codigo }, e.status);
    console.error("ERRO INESPERADO", e);
    return resposta({ erro: "Não foi possível calibrar agora.", codigo: "interno" }, 500);
  }
});

const mediana = (v: number[]) => {
  const o = [...v].sort((a, b) => a - b);
  if (!o.length) return 0;
  const m = Math.floor(o.length / 2);
  return o.length % 2 ? o[m] : (o[m - 1] + o[m]) / 2;
};

const percentil = (v: number[], p: number) => {
  const o = [...v].sort((a, b) => a - b);
  if (!o.length) return 0;
  return o[Math.min(o.length - 1, Math.max(0, Math.round((o.length - 1) * p)))];
};

const r1 = (n: number) => Math.round(n * 10) / 10;

function linhaReta(a: { lat: number; lng: number }, b: { lat: number; lng: number }) {
  const R = 6371;
  const rad = (x: number) => (x * Math.PI) / 180;
  const dLat = rad(b.lat - a.lat);
  const dLng = rad(b.lng - a.lng);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(h));
}

async function executar(req: Request, entrada: Record<string, unknown>) {
  const aplicar = entrada.aplicar === true;
  const limite = Math.min(45, Math.max(5, Math.floor(Number(entrada.limite)) || 40));

  const cliente = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
    { global: { headers: { Authorization: req.headers.get("Authorization")! } }, auth: { persistSession: false } },
  );

  const { data: gestor } = await cliente.rpc("sou_gestor");
  if (gestor !== true) throw new ErroNegocio(403, "Somente o gestor pode calibrar o tempo de rota.", "sem_permissao");

  const { data: empresaId } = await cliente.rpc("minha_empresa_id");
  if (!empresaId) throw new ErroNegocio(403, "Empresa não encontrada para este login.", "sem_empresa");

  const chave = Deno.env.get("ORS_API_KEY");
  if (!chave) throw new ErroNegocio(503, "Chave do serviço de rotas não configurada.", "sem_chave");

  const db = clienteAdmin();

  // Velocidade média usada pelo planejador do app (Configurações > Rotas).
  const { data: cfgRotas } = await db
    .from("empresa_config_rotas")
    .select("velocidade_media_kmh")
    .eq("empresa_id", empresaId)
    .maybeSingle();

  const velocidadeKmh = Number(cfgRotas?.velocidade_media_kmh) > 0
    ? Number(cfgRotas?.velocidade_media_kmh)
    : 40;

  const { data: linhas, error } = await db
    .from("deslocamentos_os")
    .select("id, inicio_em, fim_em, chegada_gps_em, km_percorrido, latitude_inicio, longitude_inicio, latitude_fim, longitude_fim")
    .eq("empresa_id", empresaId)
    .not("inicio_em", "is", null)
    .not("latitude_inicio", "is", null)
    .not("longitude_inicio", "is", null)
    .not("latitude_fim", "is", null)
    .not("longitude_fim", "is", null)
    .order("inicio_em", { ascending: false })
    .limit(300);

  if (error) {
    console.error("LER DESLOCAMENTOS", error.message);
    throw new ErroNegocio(500, "Não foi possível ler os deslocamentos.", "interno");
  }

  type Amostra = {
    minReais: number;
    kmApp: number;
    de: { lat: number; lng: number };
    para: { lat: number; lng: number };
  };

  const amostras: Amostra[] = [];

  for (const l of linhas ?? []) {
    const fim = l.chegada_gps_em ?? l.fim_em;
    if (!fim) continue;

    const minReais = (new Date(fim as string).getTime() - new Date(l.inicio_em as string).getTime()) / 60000;
    const kmApp = Number(l.km_percorrido);
    const de = { lat: Number(l.latitude_inicio), lng: Number(l.longitude_inicio) };
    const para = { lat: Number(l.latitude_fim), lng: Number(l.longitude_fim) };

    if (![minReais, kmApp, de.lat, de.lng, para.lat, para.lng].every(Number.isFinite)) continue;
    if (minReais < 3 || minReais > 240 || kmApp <= 0.5) continue;
    if (linhaReta(de, para) < 1) continue; // origem e destino quase iguais: dado ruim

    amostras.push({ minReais, kmApp, de, para });
    if (amostras.length >= limite) break;
  }

  if (amostras.length < MIN_AMOSTRAS) {
    return {
      ok: false,
      motivo: "poucos_dados",
      amostras: amostras.length,
      minimo: MIN_AMOSTRAS,
      mensagem: `Só ${amostras.length} deslocamentos com saída e chegada válidas. São necessários pelo menos ${MIN_AMOSTRAS}.`,
    };
  }

  const n = amostras.length;
  const locais = [
    ...amostras.map((a) => [a.de.lng, a.de.lat]),
    ...amostras.map((a) => [a.para.lng, a.para.lat]),
  ];

  const resp = await fetch("https://api.heigit.org/openrouteservice/v2/matrix/driving-car", {
    method: "POST",
    headers: { "Authorization": chave, "Content-Type": "application/json" },
    body: JSON.stringify({
      locations: locais,
      sources: Array.from({ length: n }, (_, i) => i),
      destinations: Array.from({ length: n }, (_, i) => n + i),
      metrics: ["distance", "duration"],
      units: "km",
    }),
    signal: AbortSignal.timeout(25_000),
  }).catch(() => null);

  if (!resp || !resp.ok) {
    const corpo = resp ? (await resp.text()).slice(0, 160) : "sem resposta";
    console.error("ORS MATRIZ", resp?.status, corpo);
    throw new ErroNegocio(502, `O serviço de rotas não respondeu${resp ? ` (HTTP ${resp.status})` : ""}.`, "gateway");
  }

  const d = await resp.json() as { distances?: (number | null)[][]; durations?: (number | null)[][] };

  const razoesTempo: number[] = [];
  const razoesKm: number[] = [];
  const itens: { km_estrada: number; km_app: number; min_previsto: number; min_real: number; razao: number }[] = [];

  for (let i = 0; i < n; i++) {
    const kmOrs = d.distances?.[i]?.[i];
    const segOrs = d.durations?.[i]?.[i];
    if (typeof kmOrs !== "number" || typeof segOrs !== "number" || segOrs <= 30 || kmOrs <= 0.5) continue;

    // Mesma conta do planejador do app: km por estrada / velocidade média.
    const minPrev = (kmOrs / velocidadeKmh) * 60;
    const razao = amostras[i].minReais / minPrev;
    if (razao < 0.4 || razao > 8) continue; // trecho fora do normal (parada no meio, GPS ruim)

    razoesTempo.push(razao);
    razoesKm.push(amostras[i].kmApp / kmOrs);
    itens.push({
      km_estrada: r1(kmOrs),
      km_app: r1(amostras[i].kmApp),
      min_previsto: Math.round(minPrev),
      min_real: Math.round(amostras[i].minReais),
      razao: Math.round(razao * 100) / 100,
    });
  }

  if (razoesTempo.length < MIN_AMOSTRAS) {
    return { ok: false, motivo: "poucos_dados", amostras: razoesTempo.length, minimo: MIN_AMOSTRAS,
      mensagem: "Poucos trechos utilizáveis depois de descartar os fora do normal." };
  }

  const med = mediana(razoesTempo);
  const margemSugerida = Math.min(MARGEM_MAX_PCT, Math.max(0, Math.round((med - 1) * 100)));

  let aplicada = false;

  if (aplicar) {
    const { data: atual } = await db
      .from("empresa_config_rotas")
      .select("empresa_id")
      .eq("empresa_id", empresaId)
      .maybeSingle();

    const { error: erroGravar } = atual
      ? await db.from("empresa_config_rotas").update({ margem_transito_pct: margemSugerida }).eq("empresa_id", empresaId)
      : await db.from("empresa_config_rotas").insert({ empresa_id: empresaId, margem_transito_pct: margemSugerida });

    if (erroGravar) {
      console.error("GRAVAR MARGEM", erroGravar.message);
      throw new ErroNegocio(500, "Não foi possível gravar a margem.", "interno");
    }
    aplicada = true;
  }

  // Se o planejador já prevê mais tempo que o real mesmo sem margem,
  // o certo é subir a velocidade média (a margem não pode ser negativa).
  const velocidadeSugerida = med < 1 ? Math.round((velocidadeKmh / med) * 10) / 10 : velocidadeKmh;

  return {
    ok: true,
    aplicada,
    velocidade_atual_kmh: velocidadeKmh,
    velocidade_sugerida_kmh: velocidadeSugerida,
    amostras: razoesTempo.length,
    razao_tempo: { p25: Math.round(percentil(razoesTempo, 0.25) * 100) / 100, mediana: Math.round(med * 100) / 100, p75: Math.round(percentil(razoesTempo, 0.75) * 100) / 100 },
    margem_transito_sugerida_pct: margemSugerida,
    km_app_sobre_km_estrada_mediana: Math.round(mediana(razoesKm) * 100) / 100,
    itens: itens.slice(0, 15),
  };
}
