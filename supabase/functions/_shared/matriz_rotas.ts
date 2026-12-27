// Cálculo da matriz de distâncias por ruas (km e minutos entre pontos).
// Usado pelas Edge Functions `matriz-rotas` e `planejar-rota`.
// Usa o OpenRouteService (secret ORS_API_KEY) e, se falhar, o OSRM público.
// Endereço atual da API: api.heigit.org (o antigo api.openrouteservice.org foi
// desligado em 24/11/2026 e responde 410). A chave é a mesma.
// Resultados ficam em cache (tabela cache_rotas).

import { clienteAdmin, ErroNegocio } from "./comum.ts";

export const MAX_PONTOS = 25;
const VALIDADE_CACHE_DIAS = 90;

export type Ponto = { lat: number; lng: number };
type Matriz = { km: (number | null)[][]; seg: (number | null)[][] };

async function viaOrs(pontos: Ponto[], chaveOrs: string): Promise<Matriz> {
  const resp = await fetch("https://api.heigit.org/openrouteservice/v2/matrix/driving-car", {
    method: "POST",
    headers: { "Authorization": chaveOrs, "Content-Type": "application/json" },
    body: JSON.stringify({
      locations: pontos.map((p) => [p.lng, p.lat]), // ORS usa [lng, lat]
      metrics: ["distance", "duration"],
      units: "km",
    }),
    signal: AbortSignal.timeout(15_000),
  });

  if (!resp.ok) {
    throw new Error(`HTTP ${resp.status} ${(await resp.text()).slice(0, 200)}`);
  }

  const d = await resp.json() as { distances?: (number | null)[][]; durations?: (number | null)[][] };

  if (!d.distances) throw new Error("resposta sem distâncias");

  return { km: d.distances, seg: d.durations ?? [] };
}

// Servidor público do OSRM (sem chave). Serve de reserva; para uso pesado
// o ideal é manter a chave do ORS configurada.
async function viaOsrm(pontos: Ponto[]): Promise<Matriz> {
  const coords = pontos.map((p) => `${p.lng},${p.lat}`).join(";");
  const url = `https://router.project-osrm.org/table/v1/driving/${coords}?annotations=distance,duration`;

  const resp = await fetch(url, { signal: AbortSignal.timeout(15_000) });

  if (!resp.ok) {
    throw new Error(`HTTP ${resp.status} ${(await resp.text()).slice(0, 200)}`);
  }

  const d = await resp.json() as {
    code?: string;
    distances?: (number | null)[][];
    durations?: (number | null)[][];
  };

  if (d.code !== "Ok" || !d.distances) throw new Error(`código ${d.code ?? "?"}`);

  // OSRM devolve metros.
  return {
    km: d.distances.map((l) => l.map((v) => (typeof v === "number" ? v / 1000 : null))),
    seg: d.durations ?? [],
  };
}

const r4 = (n: number) => Number(n.toFixed(4));
const chave = (a: Ponto, b: Ponto) => `${a.lat},${a.lng}>${b.lat},${b.lng}`;

export function validar(bruto: unknown): Ponto[] {
  if (!Array.isArray(bruto) || bruto.length < 2 || bruto.length > MAX_PONTOS) {
    throw new ErroNegocio(400, `Informe de 2 a ${MAX_PONTOS} pontos.`, "entrada");
  }

  const pontos: Ponto[] = [];

  for (const p of bruto) {
    const lat = Number((p as Ponto)?.lat);
    const lng = Number((p as Ponto)?.lng);

    if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
      throw new ErroNegocio(400, "Ponto com coordenadas inválidas.", "entrada");
    }

    pontos.push({ lat: r4(lat), lng: r4(lng) });
  }

  return pontos;
}

export async function calcularMatriz(bruto: unknown) {
  const pontos = validar(bruto);
  const n = pontos.length;
  const db = clienteAdmin();

  const chaves: string[] = [];

  for (let i = 0; i < n; i++) {
    for (let j = 0; j < n; j++) {
      if (i !== j) chaves.push(chave(pontos[i], pontos[j]));
    }
  }

  const limite = new Date(Date.now() - VALIDADE_CACHE_DIAS * 86_400_000).toISOString();

  const mapa = new Map<string, { km: number; minutos: number | null }>();

  // Em lotes, para a consulta não ficar grande demais.
  for (let i = 0; i < chaves.length; i += 80) {
    const { data: emCache } = await db
      .from("cache_rotas")
      .select("chave, km, minutos")
      .in("chave", chaves.slice(i, i + 80))
      .gte("atualizado_em", limite);

    for (const l of emCache ?? []) {
      mapa.set(l.chave as string, { km: Number(l.km), minutos: l.minutos == null ? null : Number(l.minutos) });
    }
  }

  // Falta algum par? Uma única consulta traz a matriz inteira.
  let fonte = "cache";

  if (chaves.some((c) => !mapa.has(c))) {
    let matriz: Matriz | null = null;
    const motivos: string[] = [];

    // 1) OpenRouteService (precisa da chave ORS_API_KEY).
    const chaveOrs = Deno.env.get("ORS_API_KEY");

    if (chaveOrs) {
      try {
        matriz = await viaOrs(pontos, chaveOrs);
        fonte = "ors";
      } catch (e) {
        motivos.push(`ORS: ${(e as Error).message}`);
      }
    } else {
      motivos.push("ORS: sem chave (ORS_API_KEY)");
    }

    // 2) Reserva: OSRM público (sem chave). Também calcula por ruas reais.
    if (!matriz) {
      try {
        matriz = await viaOsrm(pontos);
        fonte = "osrm";
      } catch (e) {
        motivos.push(`OSRM: ${(e as Error).message}`);
      }
    }

    if (!matriz) {
      console.error("ROTAS INDISPONÍVEIS", motivos.join(" | "));
      throw new ErroNegocio(502, "O serviço de rotas não respondeu.", "gateway");
    }

    const novos: {
      chave: string;
      km: number;
      minutos: number | null;
      atualizado_em: string;
      provedor: string;
      faixa_horario: string;
    }[] = [];
    const agora = new Date().toISOString();

    for (let i = 0; i < n; i++) {
      for (let j = 0; j < n; j++) {
        if (i === j) continue;

        const km = matriz.km[i]?.[j];
        const seg = matriz.seg[i]?.[j];

        if (typeof km !== "number" || !Number.isFinite(km)) continue;

        const c = chave(pontos[i], pontos[j]);
        const minutos = typeof seg === "number" ? Math.round((seg / 60) * 10) / 10 : null;

        mapa.set(c, { km, minutos });
        novos.push({
          chave: c,
          km: Math.round(km * 1000) / 1000,
          minutos,
          atualizado_em: agora,
          provedor: fonte,
          faixa_horario: "sem_transito",
        });
      }
    }

    if (novos.length > 0) {
      const { error } = await db.from("cache_rotas").upsert(novos, { onConflict: "chave" });
      if (error) console.error("CACHE", error.message);
    }
  }

  const km: (number | null)[][] = [];
  const minutos: (number | null)[][] = [];

  for (let i = 0; i < n; i++) {
    km.push([]);
    minutos.push([]);

    for (let j = 0; j < n; j++) {
      if (i === j) {
        km[i].push(0);
        minutos[i].push(0);
        continue;
      }

      const v = mapa.get(chave(pontos[i], pontos[j]));
      km[i].push(v ? v.km : null);
      minutos[i].push(v ? v.minutos : null);
    }
  }

  return { km, minutos, fonte };
}
