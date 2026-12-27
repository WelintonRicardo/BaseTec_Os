// Preenche a localização (latitude/longitude) das OS que estão sem coordenada.
//
// Entrada (POST, JSON):
//   { simular?: boolean (padrão true), limite?: number (1 a 50, padrão 25),
//     aceitar_rua?: boolean (padrão false) }
//
// Como funciona:
//  - Só o gestor da empresa pode chamar; só OS da empresa do login.
//  - Agrupa por endereço: cada endereço distinto = 1 consulta (e vai ao Google
//    uma única vez, pois a função `geocodificar` guarda em cache).
//  - Usa a função `geocodificar` (mesmo cache, mesmo teto diário, sem repetição).
//  - Começa pelas OS mais recentes.
//  - simular = true: consulta e mostra o resultado, NÃO altera nenhuma OS.
//  - simular = false: grava endereços de precisão "exato" (e "rua", se
//    aceitar_rua = true). Os demais ficam numa lista para o gestor revisar.
//  - Para na hora se o teto diário for atingido ou se o serviço recusar a chave.
// Grava apenas latitude_local e longitude_local (não dispara aviso nem push).
// Publicar com login obrigatório (sem --no-verify-jwt).

import { createClient } from "jsr:@supabase/supabase-js@2";
import {
  clienteAdmin,
  corsHeaders,
  ErroNegocio,
  resposta,
  usuarioAutenticado,
} from "../_shared/comum.ts";

const LIMITE_MAX = 50;
const LIMITE_PADRAO = 25;
const FALHAS_SEGUIDAS_MAX = 5;
const PAUSA_ENTRE_CONSULTAS_MS = 450; // respeita o limite por minuto do serviço gratuito
const ORCAMENTO_TEMPO_MS = 100_000; // para antes do limite da função (150 s); o resto continua no próximo toque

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
    if (e instanceof ErroNegocio) {
      return resposta({ erro: e.message, codigo: e.codigo }, e.status);
    }

    console.error("ERRO INESPERADO", e);

    return resposta({ erro: "Não foi possível localizar os endereços.", codigo: "interno" }, 500);
  }
});

const texto = (v: unknown) => String(v ?? "").trim();

const normalizar = (v: string) =>
  v.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/\s+/g, " ").trim();

type Linha = {
  id: string;
  rua: string | null;
  numero: string | null;
  bairro: string | null;
  cidade: string | null;
  estado: string | null;
  cep: string | null;
  deletado: boolean | null;
};

type Grupo = {
  chave: string;
  rua: string;
  numero: string;
  bairro: string;
  cidade: string;
  estado: string;
  cep: string;
  ids: string[];
};

type Item = {
  endereco: string;
  qtd_os: number;
  precisao: "exato" | "rua" | "aproximado" | "nao_encontrado" | "falha";
  fonte: string | null;
  gravado: boolean;
  motivo?: string;
  /** OS que tiveram o endereço atualizado (para a tela mostrar quais foram). */
  os?: { numero: string; cliente: string }[];
};

async function executar(req: Request, entrada: Record<string, unknown>) {
  const simular = entrada.simular !== false;
  const aceitarRua = entrada.aceitar_rua === true;
  const limite = Math.min(LIMITE_MAX, Math.max(1, Math.floor(Number(entrada.limite)) || LIMITE_PADRAO));

  const authorization = req.headers.get("Authorization")!;

  const cliente = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
    { global: { headers: { Authorization: authorization } }, auth: { persistSession: false } },
  );

  const { data: gestor } = await cliente.rpc("sou_gestor");
  if (gestor !== true) {
    throw new ErroNegocio(403, "Somente o gestor pode localizar os endereços das OS.", "sem_permissao");
  }

  const { data: empresaId } = await cliente.rpc("minha_empresa_id");
  if (!empresaId) {
    throw new ErroNegocio(403, "Empresa não encontrada para este login.", "sem_empresa");
  }

  const db = clienteAdmin();

  const { data: linhas, error } = await db
    .from("ordens_servico")
    .select("id, rua, numero, bairro, cidade, estado, cep, deletado")
    .eq("empresa_id", empresaId)
    .or("latitude_local.is.null,longitude_local.is.null")
    .order("janela_inicio_agendada", { ascending: false, nullsFirst: false })
    .limit(2000);

  if (error) {
    console.error("LEITURA OS", error.message);
    throw new ErroNegocio(500, "Não foi possível ler as OS.", "interno");
  }

  // Agrupa por endereço (mesma chave usada pela função `geocodificar`).
  const grupos = new Map<string, Grupo>();
  let osSemCoordenada = 0;
  let osSemEndereco = 0;

  for (const l of (linhas ?? []) as Linha[]) {
    if (l.deletado === true) continue;

    osSemCoordenada++;

    const rua = texto(l.rua);
    const cidade = texto(l.cidade);
    const estado = texto(l.estado);

    if (rua.length < 3 || cidade.length < 2 || estado.length < 2) {
      osSemEndereco++;
      continue;
    }

    const numero = texto(l.numero);
    const bairro = texto(l.bairro);
    const cep = texto(l.cep).replace(/\D/g, "");
    const chave = [rua, numero, bairro, cidade, estado, cep].map(normalizar).join("|");

    const g = grupos.get(chave);
    if (g) g.ids.push(l.id);
    else grupos.set(chave, { chave, rua, numero, bairro, cidade, estado, cep, ids: [l.id] });
  }

  const todos = [...grupos.values()];

  const inicio = Date.now();
  const itens: Item[] = [];
  let parouPor: string | null = null;
  let ultimoMotivo: string | null = null;
  let falhasSeguidas = 0;
  let consultasNovas = 0;
  let doCache = 0;
  let osAtualizadas = 0;

  const descrever = (g: Grupo) =>
    [
      `${g.rua}${g.numero ? `, ${g.numero}` : ""}`,
      g.bairro,
      `${g.cidade}/${g.estado}`,
    ].filter(Boolean).join(" - ");

  // Registra o resultado de um endereço e, se permitido, grava nas OS.
  const registrar = async (
    g: Grupo,
    lat: number,
    lng: number,
    precisao: Item["precisao"],
    fonte: string,
  ) => {
    let gravado = false;
    const atualizadasInfo: { numero: string; cliente: string }[] = [];

    if (
      !simular && Number.isFinite(lat) && Number.isFinite(lng) &&
      (precisao === "exato" || (aceitarRua && precisao === "rua"))
    ) {
      const { data: atualizadas, error: erroUp } = await db
        .from("ordens_servico")
        .update({ latitude_local: lat, longitude_local: lng })
        .in("id", g.ids)
        .eq("empresa_id", empresaId)
        .or("latitude_local.is.null,longitude_local.is.null")
        .select();

      if (erroUp) {
        console.error("GRAVAR", erroUp.message);
      } else {
        gravado = true;
        osAtualizadas += atualizadas?.length ?? 0;

        for (const o of (atualizadas ?? []).slice(0, 8) as Record<string, unknown>[]) {
          atualizadasInfo.push({
            numero: texto(o.numero_assistencia) || texto(o.numero_os),
            cliente: texto(o.nome_segurado) || texto(o.cliente),
          });
        }
      }
    }

    itens.push({
      endereco: descrever(g),
      qtd_os: g.ids.length,
      precisao,
      fonte,
      gravado,
      ...(atualizadasInfo.length ? { os: atualizadasInfo } : {}),
    });
  };

  // 1) O que já está guardado vale na hora, sem chamar o serviço.
  const emCache = await lerCache(db, todos.map((g) => g.chave));
  const pendentes: Grupo[] = [];

  for (const g of todos) {
    const c = emCache.get(g.chave);

    if (!c) {
      pendentes.push(g);
      continue;
    }

    doCache++;

    const precisao = (["exato", "rua", "aproximado"].includes(c.precisao)
      ? c.precisao
      : "aproximado") as Item["precisao"];

    await registrar(g, c.latitude, c.longitude, precisao, "cache");
  }

  // 2) Só os novos vão ao serviço. A ordem é sorteada a cada rodada, para um
  //    endereço problemático não travar sempre os mesmos lugares da fila.
  for (let i = pendentes.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [pendentes[i], pendentes[j]] = [pendentes[j], pendentes[i]];
  }

  let tentados = 0;

  for (const g of pendentes) {
    if (tentados >= limite) break;

    // Sem tempo para mais uma consulta: devolve o que já foi feito.
    if (Date.now() - inicio > ORCAMENTO_TEMPO_MS) {
      parouPor = "tempo";
      break;
    }

    tentados++;

    let r: Record<string, unknown> = {};
    let ok = false;
    let statusHttp = 0;

    try {
      const resp = await fetch(`${Deno.env.get("SUPABASE_URL")}/functions/v1/geocodificar`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: authorization,
          apikey: Deno.env.get("SUPABASE_ANON_KEY")!,
        },
        body: JSON.stringify({
          rua: g.rua,
          numero: g.numero,
          bairro: g.bairro,
          cidade: g.cidade,
          estado: g.estado,
          cep: g.cep,
        }),
        signal: AbortSignal.timeout(28_000), // até 2 buscas no serviço (10 s cada) + folga
      });

      statusHttp = resp.status;
      r = await resp.json().catch(() => ({}));
      ok = resp.ok;
    } catch (e) {
      console.error("CHAMADA geocodificar", (e as Error).message);
    }

    // Motivo legível, para o gestor saber por que falhou (sem dados sensíveis).
    const motivo = ok
      ? ""
      : statusHttp === 0
      ? "sem resposta (rede ou tempo esgotado)"
      : [
        `HTTP ${statusHttp}`,
        texto(r.codigo),
        texto(r.erro) || texto(r.message) || texto(r.msg),
      ].filter(Boolean).join(" · ");

    if (!ok) {
      const codigo = texto(r.codigo);

      // Situações em que continuar só gastaria consulta ou repetiria o erro.
      if (
        codigo === "limite_diario" || codigo === "sem_chave" ||
        codigo.startsWith("google_") || codigo.startsWith("ors_")
      ) {
        parouPor = codigo;
        ultimoMotivo = motivo;
        break;
      }

      // Falha isolada: anota e segue para o próximo (não trava a rodada).
      itens.push({
        endereco: descrever(g),
        qtd_os: g.ids.length,
        precisao: "falha",
        fonte: null,
        gravado: false,
        motivo,
      });
      ultimoMotivo = motivo;
      falhasSeguidas++;

      // Muitas falhas seguidas indicam o serviço fora do ar: para.
      if (falhasSeguidas >= FALHAS_SEGUIDAS_MAX) {
        parouPor = "falhas_seguidas";
        break;
      }

      continue;
    }

    falhasSeguidas = 0;

    if (r.encontrado !== true) {
      itens.push({
        endereco: descrever(g),
        qtd_os: g.ids.length,
        precisao: "nao_encontrado",
        fonte: null,
        gravado: false,
      });
      continue;
    }

    const fonte = texto(r.fonte);
    if (fonte === "cache") doCache++;
    else consultasNovas++;

    const precisao = (["exato", "rua", "aproximado"].includes(texto(r.precisao))
      ? texto(r.precisao)
      : "aproximado") as Item["precisao"];

    await registrar(g, Number(r.latitude), Number(r.longitude), precisao, fonte || "servico");

    // Pausa curta para não estourar o limite por minuto do serviço.
    if (fonte !== "cache") await new Promise((ok) => setTimeout(ok, PAUSA_ENTRE_CONSULTAS_MS));
  }

  // Endereços que ainda não foram resolvidos (não tentados nesta rodada).
  const naoTentados = Math.max(0, pendentes.length - tentados);

  const conta = (p: Item["precisao"]) => itens.filter((i) => i.precisao === p).length;

  return {
    ok: true,
    simulacao: simular,
    resumo: {
      os_sem_coordenada: osSemCoordenada,
      os_sem_endereco_utilizavel: osSemEndereco,
      enderecos_distintos: todos.length,
      processados: itens.length,
      restantes: naoTentados,
      exatos: conta("exato"),
      rua: conta("rua"),
      aproximados: conta("aproximado"),
      nao_encontrados: conta("nao_encontrado"),
      falhas: conta("falha"),
      consultas_google: consultasNovas,
      do_cache: doCache,
      os_atualizadas: osAtualizadas,
      parou_por: parouPor,
      ultimo_erro: ultimoMotivo,
    },
    itens,
  };
}

type EmCache = { latitude: number; longitude: number; precisao: string };

/** Lê de uma vez o que já está guardado (mesma chave usada pela função `geocodificar`). */
async function lerCache(
  db: ReturnType<typeof clienteAdmin>,
  chaves: string[],
): Promise<Map<string, EmCache>> {
  const mapa = new Map<string, EmCache>();
  const limiteCache = new Date(Date.now() - 365 * 86_400_000).toISOString();

  for (let i = 0; i < chaves.length; i += 40) {
    const { data, error } = await db
      .from("cache_geocodificacao")
      .select("chave, latitude, longitude, precisao")
      .in("chave", chaves.slice(i, i + 40))
      .gte("atualizado_em", limiteCache);

    if (error) {
      console.error("CACHE LEITURA", error.message);
      continue;
    }

    for (const l of data ?? []) {
      mapa.set(l.chave as string, {
        latitude: Number(l.latitude),
        longitude: Number(l.longitude),
        precisao: String(l.precisao ?? "aproximado"),
      });
    }
  }

  return mapa;
}
