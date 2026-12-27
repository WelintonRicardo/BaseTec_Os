// Distâncias REAIS por ruas entre vários pontos (matriz origem x destino).
//
// Entrada: { pontos: [{ lat, lng }, ...] }   (2 a 25 pontos)
// Saída:   { km: [[...]], minutos: [[...]] } (mesma ordem dos pontos;
//           null onde não foi possível calcular)
//
// Usa o OpenRouteService (chave SOMENTE no secret ORS_API_KEY do Supabase)
// e, se ele falhar ou não tiver chave, o OSRM público como reserva.
// Resultados ficam em cache (tabela cache_rotas). A resposta traz `fonte`.
// Publicar com login obrigatório (sem --no-verify-jwt).

import {
  corsHeaders,
  ErroNegocio,
  resposta,
  usuarioAutenticado,
} from "../_shared/comum.ts";
import { calcularMatriz } from "../_shared/matriz_rotas.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return resposta({ erro: "Método não permitido." }, 405);
  }

  try {
    await usuarioAutenticado(req);

    const entrada = (await req.json().catch(() => ({}))) as { pontos?: unknown };

    return resposta(await calcularMatriz(entrada.pontos));
  } catch (e) {
    if (e instanceof ErroNegocio) {
      return resposta({ erro: e.message, codigo: e.codigo }, e.status);
    }

    console.error("ERRO INESPERADO", e);

    return resposta({ erro: "Não foi possível calcular as rotas.", codigo: "interno" }, 500);
  }
});
