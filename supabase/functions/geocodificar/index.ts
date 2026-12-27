// Endereço -> coordenada, com travas de custo.
//
// Entrada: { rua, numero, bairro, cidade, estado, cep }
// Saída:   { encontrado, latitude, longitude, precisao, exato, fonte }
//          precisao: "exato" (casa/prédio) | "rua" | "aproximado"
//
// Provedor (secret GEOCODING_PROVEDOR):
//   "ors"    (padrão, se existir ORS_API_KEY) -> OpenRouteService, gratuito
//   "google" -> Google Geocoding (exige faturamento ativo no Google Cloud)
//
// Travas contra cobrança e abuso:
//  - cache por endereço (cada endereço vai ao provedor uma única vez);
//  - teto diário de consultas (secret GEOCODING_LIMITE_DIA, padrão 300);
//  - sem repetição automática em caso de erro.
// As chaves ficam SOMENTE nos secrets do Supabase.
// Publicar com login obrigatório (sem --no-verify-jwt).

import {
  clienteAdmin,
  corsHeaders,
  ErroNegocio,
  resposta,
  usuarioAutenticado,
} from "../_shared/comum.ts";

const LIMITE_DIA_PADRAO = 300;
const VALIDADE_CACHE_DIAS = 365;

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

    return resposta(await localizar(entrada));
  } catch (e) {
    if (e instanceof ErroNegocio) {
      return resposta({ erro: e.message, codigo: e.codigo }, e.status);
    }

    console.error("ERRO INESPERADO", e);

    return resposta({ erro: "Não foi possível localizar o endereço.", codigo: "interno" }, 500);
  }
});

const texto = (v: unknown) => String(v ?? "").trim();

const normalizar = (v: string) =>
  v.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/\s+/g, " ").trim();

type Precisao = "exato" | "rua" | "aproximado";
type Provedor = "ors" | "google";

type Endereco = {
  rua: string;
  numero: string;
  bairro: string;
  cidade: string;
  estado: string;
  cep: string;
};

type Achado = { latitude: number; longitude: number; precisao: Precisao } | null;

function escolherProvedor(): Provedor {
  const pedido = texto(Deno.env.get("GEOCODING_PROVEDOR")).toLowerCase();

  if (pedido === "google") return "google";
  if (pedido === "ors") return "ors";

  // Sem escolha explícita: usa o gratuito, se a chave existir.
  return Deno.env.get("ORS_API_KEY") ? "ors" : "google";
}

async function localizar(entrada: Record<string, unknown>) {
  const e: Endereco = {
    rua: texto(entrada.rua),
    numero: texto(entrada.numero),
    bairro: texto(entrada.bairro),
    cidade: texto(entrada.cidade),
    estado: texto(entrada.estado),
    cep: texto(entrada.cep).replace(/\D/g, ""),
  };

  if (e.rua.length < 3 || e.cidade.length < 2 || e.estado.length < 2) {
    throw new ErroNegocio(400, "Informe rua, cidade e estado.", "entrada");
  }

  const provedor = escolherProvedor();
  const db = clienteAdmin();

  const chave = [e.rua, e.numero, e.bairro, e.cidade, e.estado, e.cep].map(normalizar).join("|");

  const limiteCache = new Date(Date.now() - VALIDADE_CACHE_DIAS * 86_400_000).toISOString();

  // O cache vale só para o mesmo provedor: trocar de provedor refaz a consulta.
  const { data: emCache } = await db
    .from("cache_geocodificacao")
    .select("latitude, longitude, precisao")
    .eq("chave", chave)
    .eq("fonte", provedor)
    .gte("atualizado_em", limiteCache)
    .maybeSingle();

  if (emCache) {
    return {
      encontrado: true,
      latitude: Number(emCache.latitude),
      longitude: Number(emCache.longitude),
      precisao: emCache.precisao,
      exato: emCache.precisao === "exato",
      fonte: "cache",
    };
  }

  const chaveProvedor = provedor === "ors"
    ? Deno.env.get("ORS_API_KEY")
    : Deno.env.get("GOOGLE_GEOCODING_API_KEY");

  if (!chaveProvedor) {
    throw new ErroNegocio(503, "Serviço de localização não configurado.", "sem_chave");
  }

  const limite = Number(Deno.env.get("GEOCODING_LIMITE_DIA")) || LIMITE_DIA_PADRAO;

  const { data: reservou, error: erroReserva } = await db.rpc("reservar_geocodificacao", {
    p_limite: limite,
  });

  if (erroReserva) {
    console.error("RESERVA", erroReserva.message);
    throw new ErroNegocio(500, "Não foi possível localizar o endereço.", "interno");
  }

  if (reservou !== true) {
    throw new ErroNegocio(429, "Limite diário de localizações atingido.", "limite_diario");
  }

  const achado = provedor === "ors"
    ? await consultarOrs(e, chaveProvedor)
    : await consultarGoogle(e, chaveProvedor);

  if (!achado) return { encontrado: false };

  const { error: erroCache } = await db.from("cache_geocodificacao").upsert({
    chave,
    latitude: achado.latitude,
    longitude: achado.longitude,
    precisao: achado.precisao,
    fonte: provedor,
    atualizado_em: new Date().toISOString(),
  }, { onConflict: "chave" });

  if (erroCache) console.error("CACHE", erroCache.message);

  return {
    encontrado: true,
    latitude: achado.latitude,
    longitude: achado.longitude,
    precisao: achado.precisao,
    exato: achado.precisao === "exato",
    fonte: provedor,
  };
}

// ---------------------------------------------------------------------
// OpenRouteService (Pelias) - gratuito
// ---------------------------------------------------------------------
async function consultarOrs(e: Endereco, chave: string): Promise<Achado> {
  // 1) Endereço completo (rua, número, bairro, cidade).
  const completa = [
    `${e.rua}${e.numero ? `, ${e.numero}` : ""}`,
    e.bairro,
    e.cidade,
    e.estado,
    "Brasil",
  ].filter(Boolean).join(", ");

  const primeira = await buscarOrs(completa, e.cidade, chave);

  if (primeira) return primeira;

  // 2) Não achou: tenta só rua + cidade (ruas de bairro novo ou condomínio
  //    às vezes só existem sem o número/bairro). Nunca conta como "exato".
  const simples = [e.rua, e.cidade, e.estado, "Brasil"].join(", ");
  const segunda = await buscarOrs(simples, e.cidade, chave);

  if (!segunda) return null;

  return { ...segunda, precisao: segunda.precisao === "exato" ? "rua" : segunda.precisao };
}

async function buscarOrs(consulta: string, cidade: string, chave: string): Promise<Achado> {
  const params = new URLSearchParams({
    text: consulta,
    "boundary.country": "BR",
    size: "5",
  });

  let dados: {
    features?: {
      geometry?: { coordinates?: number[] };
      properties?: Record<string, unknown>;
    }[];
  };

  // A chave vai no cabeçalho. Se o serviço recusar, tenta uma vez no formato
  // alternativo (parâmetro api_key), que alguns endpoints de geocodificação exigem.
  const pedir = (comoParametro: boolean) => {
    const p = new URLSearchParams(params);

    if (comoParametro) p.set("api_key", chave);

    return fetch(`https://api.heigit.org/pelias/v1/search?${p}`, {
      headers: comoParametro
        ? { Accept: "application/json" }
        : { Authorization: chave, Accept: "application/json" },
      signal: AbortSignal.timeout(10_000),
    });
  };

  try {
    let resp = await pedir(false);

    if (resp.status === 401 || resp.status === 403) {
      await resp.body?.cancel();
      resp = await pedir(true);
    }

    if (resp.status === 401 || resp.status === 403) {
      const corpo = (await resp.text().catch(() => "")).replace(/\s+/g, " ").slice(0, 200);

      console.error("ORS HTTP", resp.status, corpo);
      throw new ErroNegocio(
        502,
        `O serviço de localização recusou a chave (HTTP ${resp.status}${corpo ? `: ${corpo}` : ""}).`,
        "ors_chave",
      );
    }

    if (resp.status === 429) {
      console.error("ORS HTTP 429");
      throw new ErroNegocio(
        502,
        "Limite do serviço de localização atingido (por minuto ou por dia). Aguarde e tente de novo.",
        "ors_limite",
      );
    }

    if (!resp.ok) {
      // Resposta de erro do ORS: ajuda a achar a causa (não contém a chave).
      const corpo = (await resp.text().catch(() => "")).replace(/\s+/g, " ").slice(0, 200);

      console.error("ORS HTTP", resp.status, corpo);
      throw new ErroNegocio(
        502,
        `O serviço de localização não respondeu (ORS HTTP ${resp.status}${corpo ? `: ${corpo}` : ""}).`,
        "gateway",
      );
    }

    dados = await resp.json();
  } catch (erro) {
    if (erro instanceof ErroNegocio) throw erro;

    const detalhe = (erro as Error).message ?? "";

    console.error("ORS FALHA", detalhe);
    throw new ErroNegocio(
      502,
      `O serviço de localização não respondeu (falha de conexão: ${detalhe.slice(0, 120)}).`,
      "gateway",
    );
  }

  const cidadeAlvo = normalizar(cidade);

  // Só aceita resultado que esteja na cidade informada (evita rua homônima de outra cidade).
  for (const f of dados.features ?? []) {
    const p = f.properties ?? {};
    const coords = f.geometry?.coordinates;

    if (!coords || coords.length < 2) continue;

    const lng = Number(coords[0]);
    const lat = Number(coords[1]);

    if (!Number.isFinite(lat) || !Number.isFinite(lng)) continue;

    const cidades = [p.locality, p.localadmin, p.county, p.macrocounty]
      .map((c) => normalizar(texto(c)))
      .filter(Boolean);

    if (!cidades.includes(cidadeAlvo)) continue;

    const camada = texto(p.layer);
    const tipo = texto(p.match_type);
    const exatidao = texto(p.accuracy);

    let precisao: Precisao = "aproximado";

    if (camada === "address" && tipo === "exact" && exatidao === "point" && texto(p.housenumber)) {
      precisao = "exato";
    } else if (camada === "address" || camada === "street") {
      precisao = "rua";
    }

    return { latitude: lat, longitude: lng, precisao };
  }

  return null;
}

// ---------------------------------------------------------------------
// Google Geocoding - exige faturamento ativo
// ---------------------------------------------------------------------
async function consultarGoogle(e: Endereco, chave: string): Promise<Achado> {
  const endereco = [
    `${e.rua}${e.numero ? `, ${e.numero}` : ""}`,
    e.bairro,
    `${e.cidade} - ${e.estado}`,
    e.cep ? `${e.cep.slice(0, 5)}-${e.cep.slice(5)}` : "",
    "Brasil",
  ].filter(Boolean).join(", ");

  const params = new URLSearchParams({
    address: endereco,
    components: "country:BR",
    region: "br",
    language: "pt-BR",
    key: chave,
  });

  let dados: {
    status?: string;
    error_message?: string;
    results?: {
      geometry?: { location?: { lat: number; lng: number }; location_type?: string };
      partial_match?: boolean;
      address_components?: { long_name: string; types: string[] }[];
    }[];
  };

  try {
    const resp = await fetch(`https://maps.googleapis.com/maps/api/geocode/json?${params}`, {
      signal: AbortSignal.timeout(8_000),
    });

    if (!resp.ok) {
      console.error("GOOGLE HTTP", resp.status);
      throw new ErroNegocio(502, "O serviço de localização não respondeu.", "gateway");
    }

    dados = await resp.json();
  } catch (erro) {
    if (erro instanceof ErroNegocio) throw erro;

    console.error("GOOGLE FALHA", (erro as Error).message);
    throw new ErroNegocio(502, "O serviço de localização não respondeu.", "gateway");
  }

  if (dados.status === "ZERO_RESULTS") return null;

  if (dados.status !== "OK" || !dados.results?.length) {
    // Ex.: REQUEST_DENIED (chave inválida/sem faturamento), OVER_QUERY_LIMIT.
    console.error("GOOGLE", dados.status, dados.error_message ?? "");

    const detalhe = String(dados.error_message ?? "").slice(0, 300);

    throw new ErroNegocio(
      502,
      `O serviço de localização recusou a consulta.${detalhe ? ` Google: ${detalhe}` : ""}`,
      `google_${dados.status}`,
    );
  }

  const r = dados.results[0];
  const loc = r.geometry?.location;

  if (!loc || !Number.isFinite(loc.lat) || !Number.isFinite(loc.lng)) return null;

  const tipo = r.geometry?.location_type ?? "";
  const cidadeAchada = r.address_components?.find((c) => c.types.includes("administrative_area_level_2"))?.long_name;
  const cidadeConfere = !cidadeAchada || normalizar(cidadeAchada) === normalizar(e.cidade);

  let precisao: Precisao = "aproximado";

  if (cidadeConfere) {
    if (tipo === "ROOFTOP") precisao = "exato";
    else if (tipo === "RANGE_INTERPOLATED" && e.numero) precisao = "exato";
    else if (tipo === "GEOMETRIC_CENTER" || tipo === "RANGE_INTERPOLATED") precisao = "rua";

    if (r.partial_match && precisao === "exato" && tipo !== "ROOFTOP") precisao = "rua";
  }

  return { latitude: loc.lat, longitude: loc.lng, precisao };
}
