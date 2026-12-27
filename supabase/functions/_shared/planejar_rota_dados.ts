// =====================================================================
// BaseTec OS · Planejamento de rota a partir dos dados do banco (PURO)
// ---------------------------------------------------------------------
// Recebe as linhas já lidas do banco (OS, configuração, horários...) e
// um "provedor de matriz" (função que devolve km e minutos entre pontos),
// monta a entrada do motor, roda e devolve o resultado + o mapeamento
// para o contrato do app + a comparação com o plano atual.
// Sem rede, sem banco: testável com dados de mentira.
//
// Regras copiadas do app (PlanejadorRotaService / ConfigRotaEmpresa) para
// que a comparação seja justa: OS fora da rota, nome do cliente, tempo de
// serviço (aprendido > padrão do tipo > estimado > padrão da empresa),
// expediente, tolerância de 10 min, ponto de partida e retorno.
// =====================================================================

import {
  type Matriz,
  type Modo,
  type OsEntrada,
  paraContratoApp,
  planejarRota,
  type Prioridade,
  type ResultadoMotor,
  type Situacao,
} from "./motor_rota.ts";

export const ACOLHIMENTO_MIN = 10;
// Brasil não tem horário de verão desde 2019: o fuso de São Paulo é fixo.
export const FUSO = "-03:00";
export const MAX_PONTOS_MATRIZ = 25;

export type Linha = Record<string, unknown>;
export interface Coord {
  lat: number;
  lng: number;
}

export interface MatrizProvedor {
  km: (number | null)[][];
  minutos: (number | null)[][];
  fonte: string;
}
export type ProvedorMatriz = (pontos: Coord[]) => Promise<MatrizProvedor>;

export interface EntradaDados {
  /** AAAA-MM-DD (dia da rota, fuso de São Paulo). */
  data: string;
  agoraMs: number;
  tecnico: Linha;
  config: Linha | null;
  horarios: Linha[];
  base: Coord | null;
  ordens: Linha[];
  execucaoAtiva: Linha | null;
  temposAprendidos: Record<string, number>;
  posicaoAtual: Coord | null;
  modoForcado: Modo | null;
  /** Plano que o app está usando agora (para comparar). */
  planoAtual: Linha[] | null;
  /** Simulação: trata as OS já concluídas do dia como se ainda estivessem por fazer. */
  incluirConcluidas?: boolean;
}

export class ErroPlanejamento extends Error {
  codigo: string;
  status: number;
  constructor(status: number, codigo: string, mensagem: string) {
    super(mensagem);
    this.status = status;
    this.codigo = codigo;
  }
}

// ---------------------------------------------------------------------
// Utilidades
// ---------------------------------------------------------------------

const num = (v: unknown): number | null => {
  if (v == null || v === "") return null;
  const n = typeof v === "number" ? v : Number(v);
  return Number.isFinite(n) ? n : null;
};

const r4 = (n: number) => Number(n.toFixed(4));
const chavePonto = (c: Coord) => `${r4(c.lat)},${r4(c.lng)}`;

export function normalizarStatus(v: unknown): string {
  return String(v ?? "")
    .trim()
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toUpperCase()
    .replaceAll("_", " ")
    .replaceAll("-", " ");
}

const STATUS_FORA = new Set([
  "CANCELADA", "CANCELADO", "CONCLUIDA", "CONCLUIDO", "FINALIZADA", "FINALIZADO",
  "AGUARDANDO PECA", "CLIENTE AUSENTE", "EXCLUIDA", "EXCLUIDO", "DELETADA", "DELETADO",
]);

const STATUS_CONCLUIDAS = new Set(["CONCLUIDA", "CONCLUIDO", "FINALIZADA", "FINALIZADO"]);

/**
 * Mesma regra do app (_foraDaRota).
 * Com `incluirConcluidas`, as OS já concluídas entram na rota (simulação de
 * um dia passado). Canceladas, excluídas e demais encerradas continuam fora.
 */
export function foraDaRota(os: Linha, incluirConcluidas = false): boolean {
  if (os["deletado"] === true) return true;
  const s = normalizarStatus(os["status"]);
  if (incluirConcluidas && STATUS_CONCLUIDAS.has(s)) return false;
  return STATUS_FORA.has(s) || s.includes("IMPROCEDENTE");
}

/** Mesma regra do app (PlanejadorRotaService.chaveCliente). */
export function chaveCliente(os: Linha): string {
  for (const campo of ["cliente_id", "segurado_id"]) {
    const v = String(os[campo] ?? "").trim();
    if (v !== "" && v !== "null") return `id:${v}`;
  }
  const nome = String(os["nome_segurado"] ?? os["cliente"] ?? "")
    .toLowerCase().replace(/\s+/g, " ").trim();
  if (nome === "" || nome === "null") return "";
  return `nome:${nome}`;
}

export interface TempoServico {
  minutos: number;
  origem: "aprendido" | "padrao_tipo" | "estimado" | "padrao_empresa";
}

/** Mesma ordem de prioridade do app (_tempoServico). */
export function tempoServico(
  os: Linha,
  aprender: boolean,
  aprendidos: Record<string, number>,
  padraoEmpresa: number,
): TempoServico {
  const tipo = os["tipo_servico"] == null ? null : String(os["tipo_servico"]).trim().toLowerCase();

  if (aprender && tipo) {
    const a = aprendidos[tipo];
    if (a != null && a > 0) return { minutos: a, origem: "aprendido" };
  }

  switch (tipo) {
    case "serviço novo":
    case "servico novo":
    case "emergencial":
      return { minutos: 40, origem: "padrao_tipo" };
    case "retorno":
    case "conclusão":
    case "conclusao":
      return { minutos: 60, origem: "padrao_tipo" };
    case "garantia":
      return { minutos: 90, origem: "padrao_tipo" };
  }

  const est = num(os["tempo_estimado_minutos"]);
  if (est != null && est > 0) return { minutos: Math.trunc(est), origem: "estimado" };

  return { minutos: padraoEmpresa, origem: "padrao_empresa" };
}

function minutosDoTexto(v: unknown, padrao: number): number {
  const p = String(v ?? "").split(":");
  if (p.length < 2) return padrao;
  const h = parseInt(p[0], 10);
  const m = parseInt(p[1], 10);
  if (Number.isNaN(h) || Number.isNaN(m)) return padrao;
  return h * 60 + m;
}

const EXPEDIENTE_INICIO = 8 * 60;
const EXPEDIENTE_FIM = 17 * 60;

export interface HorarioDia {
  abre: number;
  fecha: number;
  almoco: { inicio: number; fim: number } | null;
}

/** Horário do dia (minutos desde 00:00). Dia fechado/inválido: padrão 08:00-17:00. */
export function horarioDoDia(horarios: Linha[], data: string): HorarioDia {
  const [a, m, d] = data.split("-").map(Number);
  const dia = new Date(Date.UTC(a, m - 1, d)).getUTCDay(); // 0 = domingo
  const h = horarios.find((x) => num(x["dia_semana"]) === dia);

  const abre = minutosDoTexto(h?.["abre"], EXPEDIENTE_INICIO);
  const fecha = minutosDoTexto(h?.["fecha"], EXPEDIENTE_FIM);
  const util = h != null && h["aberto"] !== false && fecha > abre;

  const ai = h?.["almoco_inicio"];
  const af = h?.["almoco_fim"];
  let almoco: { inicio: number; fim: number } | null = null;
  if (util && ai && af) {
    const i = minutosDoTexto(ai, -1);
    const f = minutosDoTexto(af, -1);
    if (i >= 0 && f > i) almoco = { inicio: i, fim: f };
  }

  return util ? { abre, fecha, almoco } : { abre: EXPEDIENTE_INICIO, fecha: EXPEDIENTE_FIM, almoco: null };
}

const epochMinDoDia = (data: string, minutosDoDia: number) =>
  Date.parse(`${data}T00:00:00${FUSO}`) / 60000 + minutosDoDia;

const isoParaMin = (v: unknown): number | null => {
  if (v == null || v === "") return null;
  const t = Date.parse(String(v));
  return Number.isNaN(t) ? null : t / 60000;
};

/** Dia (AAAA-MM-DD) de um instante, no fuso de São Paulo. */
export function diaLocal(iso: unknown): string | null {
  if (iso == null || iso === "") return null;
  const t = Date.parse(String(iso));
  if (Number.isNaN(t)) return null;
  return new Intl.DateTimeFormat("sv-SE", { timeZone: "America/Sao_Paulo" }).format(new Date(t));
}

function coordDe(lat: unknown, lng: unknown): Coord | null {
  const a = num(lat);
  const b = num(lng);
  if (a == null || b == null || (a === 0 && b === 0)) return null;
  return { lat: a, lng: b };
}

function pontoEscolhido(escolha: string, tecnico: Linha, base: Coord | null): Coord | null {
  const casa = coordDe(tecnico["latitude_residencia"], tecnico["longitude_residencia"]);
  return escolha === "base_empresa" ? (base ?? casa) : (casa ?? base);
}

function prioridadeDe(v: unknown): Prioridade {
  const p = String(v ?? "").trim().toLowerCase();
  if (p === "emergencial" || p === "urgente") return "emergencial";
  if (p === "alta") return "alta";
  return "normal";
}

// ---------------------------------------------------------------------
// Comparação com o plano atual do app
// ---------------------------------------------------------------------

export interface Diferenca {
  mesma_ordem: boolean;
  ordem_atual: number[];
  ordem_nova: number[];
  km_atual: number;
  km_novo: number;
  min_deslocamento_atual: number;
  min_deslocamento_novo: number;
  conflitos_janela_atual: number;
  conflitos_janela_novo: number;
  so_no_atual: number[];
  so_no_novo: number[];
}

export function compararComPlanoAtual(planoAtual: Linha[], res: ResultadoMotor): Diferenca {
  const idDe = (l: Linha) => Number(l["os_id"] ?? l["id"]);
  const comOrdem = planoAtual
    .filter((l) => num(l["ordem_rota"]) != null)
    .sort((a, b) => (num(a["ordem_rota"]) as number) - (num(b["ordem_rota"]) as number));
  const ordemAtual = comOrdem.map(idDe);
  const idsAtual = new Set(planoAtual.map(idDe));
  const idsNovo = new Set(res.ordem);

  const novoComuns = res.ordem.filter((i) => idsAtual.has(i));
  const atualComuns = ordemAtual.filter((i) => idsNovo.has(i));

  const soma = (campo: string) =>
    planoAtual.reduce((s, l) => s + (num(l[campo]) ?? 0), 0);

  return {
    mesma_ordem: novoComuns.length === atualComuns.length &&
      novoComuns.every((v, i) => v === atualComuns[i]),
    ordem_atual: ordemAtual,
    ordem_nova: res.ordem,
    km_atual: Number(soma("km_trecho").toFixed(2)),
    km_novo: Number(res.totais.kmIda.toFixed(2)),
    min_deslocamento_atual: Math.round(soma("minutos_trecho")),
    min_deslocamento_novo: Math.round(res.totais.minIda),
    conflitos_janela_atual: planoAtual.filter((l) => l["conflito_janela"] === true).length,
    conflitos_janela_novo: res.conflitos.filter((c) => c.tipo === "janela_perdida").length,
    so_no_atual: [...idsAtual].filter((i) => !idsNovo.has(i)),
    so_no_novo: res.ordem.filter((i) => !idsAtual.has(i)),
  };
}

// ---------------------------------------------------------------------
// Orquestração
// ---------------------------------------------------------------------

export interface SaidaPlanejamento {
  resultado: ResultadoMotor;
  contrato: Record<number, Record<string, unknown>>;
  /** Resumo SEM coordenadas, nomes ou telefones (vai para o histórico). */
  resumo: Record<string, unknown>;
  diferenca: Diferenca | null;
  fonte: string;
}

export async function planejarComDados(
  d: EntradaDados,
  provedor: ProvedorMatriz,
): Promise<SaidaPlanejamento> {
  const cfg = d.config ?? {};
  const velocidade = num(cfg["velocidade_media_kmh"]) ?? 40;
  const margem = num(cfg["margem_transito_pct"]) ?? 10;
  const padraoEmpresa = num(cfg["tempo_servico_padrao_min"]) ?? 60;
  const intervalo = num(cfg["intervalo_entre_os_min"]) ?? 10;
  const considerarRetorno = cfg["considerar_retorno"] !== false;
  const aprender = cfg["aprender_tempo_servico"] !== false;
  const modo = d.modoForcado ?? ((cfg["modo_rota"] as Modo | undefined) ?? "equilibrio");
  const escolhaPartida = String(cfg["ponto_partida"] ?? "residencia_tecnico");
  const escolhaRetorno = String(cfg["ponto_retorno"] ?? "mesmo_da_partida");

  // OS do dia que participam da rota
  const doDia = d.ordens.filter((o) => diaLocal(o["janela_inicio_agendada"]) === d.data);
  const incluirConcluidas = d.incluirConcluidas === true;
  const naRota = doDia.filter((o) => !foraDaRota(o, incluirConcluidas));
  const foraCount = doDia.length - naRota.length;

  if (naRota.length === 0) {
    throw new ErroPlanejamento(422, "sem_os", "Não há OS ativas deste técnico neste dia.");
  }

  // Situação de cada OS (em andamento vale a realidade)
  const execId = d.execucaoAtiva ? String(d.execucaoAtiva["ordem_servico_id"] ?? "") : "";
  const execInicio = d.execucaoAtiva ? isoParaMin(d.execucaoAtiva["inicio_execucao"]) : null;
  const situacaoDe = (o: Linha): { s: Situacao; inicio: number | null } => {
    if (execId !== "" && String(o["id"]) === execId && execInicio != null) {
      return { s: "em_execucao", inicio: execInicio };
    }
    if (normalizarStatus(o["status"]) === "EM DESLOCAMENTO") return { s: "em_deslocamento", inicio: null };
    return { s: "normal", inicio: null };
  };
  const haFixas = naRota.some((o) => situacaoDe(o).s !== "normal");

  // Pontos de partida e retorno
  const partida = pontoEscolhido(escolhaPartida, d.tecnico, d.base);
  const retorno = escolhaRetorno === "mesmo_da_partida"
    ? partida
    : pontoEscolhido(escolhaRetorno, d.tecnico, d.base);
  const origem = d.posicaoAtual ?? partida;
  if (!origem) {
    throw new ErroPlanejamento(
      422, "sem_partida",
      "O técnico não tem ponto de partida: cadastre a residência dele ou a base da empresa.",
    );
  }

  // Entrada do motor
  const duracoes: { os_id: number; minutos: number; origem: string }[] = [];
  const entradas: OsEntrada[] = naRota.map((o) => {
    const t = tempoServico(o, aprender, d.temposAprendidos, padraoEmpresa);
    const sit = situacaoDe(o);
    const id = Number(o["id"]);
    duracoes.push({ os_id: id, minutos: t.minutos, origem: t.origem });
    return {
      id,
      clienteChave: chaveCliente(o),
      temCoordenada: coordDe(o["latitude_local"], o["longitude_local"]) != null,
      janelaInicio: isoParaMin(o["janela_inicio_agendada"]),
      janelaFim: isoParaMin(o["janela_fim_agendada"]),
      duracaoMin: t.minutos,
      prioridade: prioridadeDe(o["prioridade"]),
      situacao: sit.s,
      execucaoIniciadaEm: sit.inicio,
    };
  });
  const coordsOs = naRota.map((o) => coordDe(o["latitude_local"], o["longitude_local"]));
  const n = entradas.length;

  // Pontos únicos (mesmo endereço = mesmo ponto: 0 km, e menos consulta)
  const unicos: Coord[] = [];
  const indiceUnico = new Map<string, number>();
  const registrar = (c: Coord | null): number => {
    if (!c) return -1;
    const k = chavePonto(c);
    let i = indiceUnico.get(k);
    if (i == null) {
      i = unicos.length;
      unicos.push({ lat: r4(c.lat), lng: r4(c.lng) });
      indiceUnico.set(k, i);
    }
    return i;
  };
  const mapa: number[] = [registrar(origem)];
  for (let i = 0; i < n; i++) mapa.push(registrar(coordsOs[i]));
  mapa.push(considerarRetorno ? registrar(retorno) : -1);

  if (unicos.length > MAX_PONTOS_MATRIZ) {
    throw new ErroPlanejamento(
      400, "muitos_pontos",
      `São ${unicos.length} endereços diferentes; o limite por cálculo é ${MAX_PONTOS_MATRIZ}.`,
    );
  }

  let fonte = "sem_consulta";
  let K: (number | null)[][] = [];
  let M: (number | null)[][] = [];
  if (unicos.length >= 2) {
    let r: MatrizProvedor;
    try {
      r = await provedor(unicos);
    } catch (e) {
      if (e instanceof ErroPlanejamento) throw e;
      throw new ErroPlanejamento(
        502, "provedor_indisponivel",
        "O serviço de rotas não respondeu; nenhuma estimativa foi usada no lugar.",
      );
    }
    K = r.km;
    M = r.minutos;
    fonte = r.fonte;
  }

  const fator = 1 + margem / 100;
  const matriz: Matriz = mapa.map((ua) =>
    mapa.map((ub) => {
      if (ua < 0 || ub < 0) return null;
      if (ua === ub) return { km: 0, min: 0 };
      const km = K[ua]?.[ub];
      if (typeof km !== "number" || !Number.isFinite(km)) return null;
      const m = M[ua]?.[ub];
      const base = typeof m === "number" && Number.isFinite(m) ? m : (km / velocidade) * 60;
      return { km, min: base * fator };
    })
  );

  // Jornada
  const hd = horarioDoDia(d.horarios, d.data);
  const inicioDia = epochMinDoDia(d.data, hd.abre);
  const agoraMin = d.agoraMs / 60000;
  const agora = haFixas ? Math.max(agoraMin, inicioDia) : inicioDia;

  const resultado = planejarRota(entradas, matriz, {
    agora,
    fimExpediente: epochMinDoDia(d.data, hd.fecha),
    almoco: hd.almoco
      ? { inicio: epochMinDoDia(d.data, hd.almoco.inicio), fim: epochMinDoDia(d.data, hd.almoco.fim) }
      : null,
    intervaloEntreOsMin: intervalo,
    acolhimentoMin: ACOLHIMENTO_MIN,
    considerarRetorno,
    modo,
  });

  const contrato = paraContratoApp(resultado, ACOLHIMENTO_MIN);

  const origensTempo: Record<string, number> = {};
  for (const x of duracoes) origensTempo[x.origem] = (origensTempo[x.origem] ?? 0) + 1;

  return {
    resultado,
    contrato,
    fonte,
    diferenca: d.planoAtual ? compararComPlanoAtual(d.planoAtual, resultado) : null,
    resumo: {
      data: d.data,
      modo,
      os_planejadas: n,
      os_fora_da_rota: foraCount,
      incluiu_concluidas: incluirConcluidas,
      pontos_unicos: unicos.length,
      partida_atual_do_tecnico: d.posicaoAtual != null,
      config: { velocidade, margem, intervalo, acolhimento: ACOLHIMENTO_MIN, considerarRetorno, aprender },
      origem_dos_tempos: origensTempo,
      duracoes,
    },
  };
}
