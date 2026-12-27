// Trajeto por ruas entre a posição do técnico e o destino (OS), com o tempo
// que falta para chegar. Usado pelo mini mapa da página do técnico.
//
// Entrada: { origem: { lat, lng }, destino: { lat, lng } }
// Saída:   { km, minutos, linha: [[lat, lng], ...], fonte }
//
// Usa o OpenRouteService (chave SOMENTE no secret ORS_API_KEY do Supabase) e,
// se falhar ou não tiver chave, o OSRM público como reserva.
// Publicar com login obrigatório (sem --no-verify-jwt).

import {
  corsHeaders,
  ErroNegocio,
  resposta,
  usuarioAutenticado,
} from "../_shared/comum.ts";

type Ponto = { lat: number; lng: number };
type Trajeto = { km: number; minutos: number; linha: [number, number][] };

function lerPonto(bruto: unknown, nome: string): Ponto {
  const lat = Number((bruto as Ponto)?.lat);
  const lng = Number((bruto as Ponto)?.lng);

  if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
    throw new ErroNegocio(400, `Ponto de ${nome} inválido.`, "entrada");
  }

  return { lat, lng };
}

// Mantém no máximo ~300 pontos da linha (deixa a resposta leve para o celular).
function reduzir(coords: number[][]): [number, number][] {
  const passo = Math.max(1, Math.ceil(coords.length / 300));
  const saida: [number, number][] = [];

  for (let i = 0; i < coords.length; i += passo) {
    saida.push([coords[i][1], coords[i][0]]); // GeoJSON é [lng, lat]
  }

  const ultimo = coords[coords.length - 1];
  saida.push([ultimo[1], ultimo[0]]);

  return saida;
}

async function viaOrs(a: Ponto, b: Ponto, chave: string): Promise<Trajeto> {
  const resp = await fetch(
    "https://api.heigit.org/openrouteservice/v2/directions/driving-car/geojson",
    {
      method: "POST",
      headers: { "Authorization": chave, "Content-Type": "application/json" },
      body: JSON.stringify({
        coordinates: [[a.lng, a.lat], [b.lng, b.lat]],
        instructions: false,
      }),
      signal: AbortSignal.timeout(15_000),
    },
  );

  if (!resp.ok) {
    throw new Error(`HTTP ${resp.status} ${(await resp.text()).slice(0, 200)}`);
  }

  const d = await resp.json() as {
    features?: {
      geometry?: { coordinates?: number[][] };
      properties?: { summary?: { distance?: number; duration?: number } };
    }[];
  };

  const f = d.features?.[0];
  const coords = f?.geometry?.coordinates;
  const resumo = f?.properties?.summary;

  if (!coords || coords.length < 2 || !resumo) throw new Error("resposta sem trajeto");

  return {
    km: (resumo.distance ?? 0) / 1000,
    minutos: Math.max(1, Math.round((resumo.duration ?? 0) / 60)),
    linha: reduzir(coords),
  };
}

async function viaOsrm(a: Ponto, b: Ponto): Promise<Trajeto> {
  const url =
    `https://router.project-osrm.org/route/v1/driving/${a.lng},${a.lat};${b.lng},${b.lat}?overview=full&geometries=geojson`;

  const resp = await fetch(url, { signal: AbortSignal.timeout(15_000) });

  if (!resp.ok) {
    throw new Error(`HTTP ${resp.status} ${(await resp.text()).slice(0, 200)}`);
  }

  const d = await resp.json() as {
    code?: string;
    routes?: { distance?: number; duration?: number; geometry?: { coordinates?: number[][] } }[];
  };

  const r = d.routes?.[0];

  if (d.code !== "Ok" || !r?.geometry?.coordinates || r.geometry.coordinates.length < 2) {
    throw new Error(`código ${d.code ?? "?"}`);
  }

  return {
    km: (r.distance ?? 0) / 1000,
    minutos: Math.max(1, Math.round((r.duration ?? 0) / 60)),
    linha: reduzir(r.geometry.coordinates),
  };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return resposta({ erro: "Método não permitido." }, 405);
  }

  try {
    await usuarioAutenticado(req);

    const entrada = (await req.json().catch(() => ({}))) as {
      origem?: unknown;
      destino?: unknown;
    };

    const a = lerPonto(entrada.origem, "origem");
    const b = lerPonto(entrada.destino, "destino");

    const chave = Deno.env.get("ORS_API_KEY");
    let fonte = "ors";
    let trajeto: Trajeto | null = null;

    if (chave) {
      try {
        trajeto = await viaOrs(a, b, chave);
      } catch (e) {
        console.error("ORS falhou, usando OSRM:", e);
      }
    }

    if (!trajeto) {
      fonte = "osrm";
      trajeto = await viaOsrm(a, b);
    }

    return resposta({
      km: Math.round(trajeto.km * 10) / 10,
      minutos: trajeto.minutos,
      linha: trajeto.linha,
      fonte,
    });
  } catch (e) {
    if (e instanceof ErroNegocio) {
      return resposta({ erro: e.message, codigo: e.codigo }, e.status);
    }

    console.error("ERRO INESPERADO", e);

    return resposta({ erro: "Não foi possível calcular o trajeto.", codigo: "interno" }, 500);
  }
});
