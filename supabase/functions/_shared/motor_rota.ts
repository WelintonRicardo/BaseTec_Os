// =====================================================================
// BaseTec OS · Motor de roteirização (módulo PURO)
// ---------------------------------------------------------------------
// Sem rede, sem banco, sem relógio: recebe as OS do dia, uma matriz de
// trechos (km e minutos) e a configuração, e devolve a sequência, os
// horários de cada parada, os avisos e os conflitos. Determinístico:
// mesma entrada => mesma saída.
//
// Unidade de tempo: MINUTOS (número). Na Edge Function, usar minutos
// desde 1970 (Date.getTime() / 60000). Nos testes, minutos do dia.
//
// Regras obrigatórias:
//  - Janela do cliente: o técnico não chega depois do fim da janela e
//    não inicia antes do início (se chega cedo, ESPERA até o início).
//    Exceção: execução já iniciada (técnico já dentro da residência)
//    vale a realidade e não é violação.
//  - Almoço: nenhum atendimento atravessa o intervalo de almoço.
//  - OS do mesmo cliente com janelas compatíveis ficam em sequência.
//  - Expediente NUNCA bloqueia: só pesa no custo e marca avisos.
// =====================================================================

export type Modo = 'equilibrio' | 'pontualidade' | 'produtividade' | 'economia';
export type Prioridade = 'normal' | 'alta' | 'emergencial';
export type Situacao = 'normal' | 'em_deslocamento' | 'em_execucao';

export interface Trecho {
  km: number;
  min: number;
}

export interface OsEntrada {
  id: number;
  clienteChave: string;
  temCoordenada: boolean;
  janelaInicio: number | null;
  janelaFim: number | null;
  duracaoMin: number;
  prioridade?: Prioridade;
  situacao?: Situacao;
  /** Obrigatório quando situacao = 'em_execucao'. */
  execucaoIniciadaEm?: number | null;
}

export interface ConfigMotor {
  /** Momento a partir do qual o técnico pode sair (início da jornada ou "agora"). */
  agora: number;
  fimExpediente: number | null;
  almoco: { inicio: number; fim: number } | null;
  intervaloEntreOsMin: number;
  /** Tolerância de chegada: o cronômetro do atendimento começa depois dela. */
  acolhimentoMin: number;
  considerarRetorno: boolean;
  modo: Modo;
}

/**
 * Matriz de trechos. Índices: 0 = ponto de partida (ou posição atual),
 * 1..n = OS na ordem do vetor de entrada, n+1 = ponto de retorno.
 * matriz[i][j] = trecho de i para j (direcional). null = desconhecido.
 */
export type Matriz = (Trecho | null)[][];

export interface Pesos {
  min: number;
  km: number;
  espera: number;
  folgaAlvo: number;
  folga: number;
  fimDia: number;
  apos: number;
}

export const PESOS: Record<Modo, Pesos> = {
  equilibrio: { min: 1, km: 1, espera: 0.5, folgaAlvo: 15, folga: 0.5, fimDia: 0.15, apos: 2 },
  pontualidade: { min: 1, km: 0.3, espera: 0.3, folgaAlvo: 30, folga: 2, fimDia: 0.05, apos: 2 },
  produtividade: { min: 2, km: 0.5, espera: 1.5, folgaAlvo: 10, folga: 0.2, fimDia: 0.5, apos: 2 },
  economia: { min: 0.5, km: 3, espera: 0.5, folgaAlvo: 10, folga: 0.3, fimDia: 0.05, apos: 2 },
};

export interface Parada {
  osId: number;
  ordem: number;
  situacao: Situacao;
  chegada: number;
  inicio: number;
  fim: number;
  esperaMin: number;
  kmTrecho: number;
  minTrecho: number;
  kmAcumulado: number;
  folgaJanelaMin: number | null;
  atrasoJanelaMin: number;
  aposExpediente: boolean;
  ultrapassaExpediente: boolean;
  deslocamentoDesconhecido: boolean;
}

export interface Conflito {
  osId: number;
  tipo: 'janela_perdida' | 'sem_coordenada' | 'apos_expediente';
  atrasoMin?: number;
  mensagem: string;
  /** Sugestão ao gestor. O motor nunca troca técnico ou período sozinho. */
  sugestao?: 'avaliar_outro_periodo_ou_tecnico';
}

export interface ResultadoMotor {
  ordem: number[];
  paradas: Parada[];
  totais: {
    kmIda: number;
    kmVolta: number;
    minIda: number;
    minVolta: number;
    esperaMin: number;
    minServico: number;
    fimDia: number;
  };
  viavel: boolean;
  conflitos: Conflito[];
  avisosGerais: string[];
  modo: Modo;
  pesos: Pesos;
  metodo: 'vazio' | 'exato' | 'heuristico';
  custo: number;
}

// ---------------------------------------------------------------------
// Núcleo
// ---------------------------------------------------------------------

interface Ctx {
  os: OsEntrada[];
  matriz: Matriz;
  cfg: ConfigMotor;
  w: Pesos;
  n: number;
}

interface Estado {
  t: number;
  pos: number;
  km: number;
  min: number;
  custo: number;
  viol: number;
}

const LIMITE_BUSCA_EXATA = 9;
const PENALIDADE_VIOLACAO = 1000;
const PENALIDADE_ATRASO_POR_MIN = 50;
const PENALIDADE_APOS_EXPEDIENTE = 200;

function trecho(ctx: Ctx, i: number, j: number): { km: number; min: number; desc: boolean } {
  if (i === j) return { km: 0, min: 0, desc: false };
  const m = ctx.matriz[i]?.[j];
  if (!m) return { km: 0, min: 0, desc: true };
  return { km: m.km, min: m.min, desc: false };
}

function aplicar(
  ctx: Ctx,
  est: Estado,
  idx: number,
  estrito: boolean,
  fixa: boolean,
): { est: Estado; parada: Omit<Parada, 'ordem'> } | null {
  const o = ctx.os[idx - 1];
  const { cfg, w } = ctx;
  const dur = Math.max(0, o.duracaoMin);
  const emExec = o.situacao === 'em_execucao' && o.execucaoIniciadaEm != null;

  let tr = { km: 0, min: 0, desc: false };
  let chegada: number;
  let inicio: number;
  let fim: number;
  let espera = 0;
  let ociosa = 0;

  if (emExec) {
    // Técnico já está dentro da residência: vale a realidade.
    chegada = inicio = o.execucaoIniciadaEm as number;
    fim = Math.max(inicio + dur, cfg.agora);
  } else {
    tr = o.temCoordenada ? trecho(ctx, est.pos, idx) : { km: 0, min: 0, desc: true };
    chegada = est.t + tr.min;
    inicio = chegada;

    if (o.janelaInicio != null && inicio < o.janelaInicio) {
      const e = o.janelaInicio - inicio;
      espera += e;
      ociosa += e;
      inicio = o.janelaInicio;
    }

    const a = cfg.almoco;
    if (a && inicio < a.fim && inicio + cfg.acolhimentoMin + dur > a.inicio) {
      ociosa += Math.max(0, a.inicio - inicio);
      espera += a.fim - inicio;
      inicio = a.fim;
    }
    fim = inicio + cfg.acolhimentoMin + dur;
  }

  let atraso = 0;
  if (!emExec && o.janelaFim != null && inicio > o.janelaFim) atraso = inicio - o.janelaFim;
  if (atraso > 0 && estrito && !fixa) return null;

  const folga = o.janelaFim != null ? o.janelaFim - inicio : null;
  const aposExp = cfg.fimExpediente != null && inicio > cfg.fimExpediente;
  const ultrapassa = cfg.fimExpediente != null && fim > cfg.fimExpediente;

  let c = w.min * tr.min + w.km * tr.km + w.espera * ociosa;
  if (folga != null && atraso === 0 && folga < w.folgaAlvo) {
    c += w.folga * (w.folgaAlvo - Math.max(folga, 0));
  }
  const urg = o.prioridade === 'emergencial' ? 0.4 : o.prioridade === 'alta' ? 0.15 : 0;
  c += urg * Math.max(0, inicio - cfg.agora);
  if (cfg.fimExpediente != null && fim > cfg.fimExpediente) c += w.apos * (fim - cfg.fimExpediente);
  if (aposExp) c += PENALIDADE_APOS_EXPEDIENTE;
  if (atraso > 0) c += PENALIDADE_VIOLACAO + PENALIDADE_ATRASO_POR_MIN * atraso;

  const kmAcum = est.km + tr.km;
  return {
    est: {
      t: fim + cfg.intervaloEntreOsMin,
      pos: idx,
      km: kmAcum,
      min: est.min + tr.min,
      custo: est.custo + c,
      viol: est.viol + (atraso > 0 ? 1 : 0),
    },
    parada: {
      osId: o.id,
      situacao: o.situacao ?? 'normal',
      chegada,
      inicio,
      fim,
      esperaMin: espera,
      kmTrecho: tr.km,
      minTrecho: tr.min,
      kmAcumulado: kmAcum,
      folgaJanelaMin: folga,
      atrasoJanelaMin: atraso,
      aposExpediente: aposExp,
      ultrapassaExpediente: ultrapassa,
      deslocamentoDesconhecido: tr.desc,
    },
  };
}

function finalizar(ctx: Ctx, est: Estado, temParadas: boolean) {
  const { cfg, w, n } = ctx;
  if (!temParadas) return { custo: 0, kmVolta: 0, minVolta: 0, fimDia: cfg.agora };
  const tFinal = est.t - cfg.intervaloEntreOsMin;
  let custo = w.fimDia * Math.max(0, tFinal - cfg.agora);
  let kmVolta = 0;
  let minVolta = 0;
  if (cfg.considerarRetorno) {
    const tr = trecho(ctx, est.pos, n + 1);
    kmVolta = tr.km;
    minVolta = tr.min;
    custo += w.min * tr.min + w.km * tr.km;
  }
  return { custo, kmVolta, minVolta, fimDia: tFinal + minVolta };
}

function aplicarBloco(ctx: Ctx, est: Estado, bloco: number[], estrito: boolean): Estado | null {
  let e: Estado = est;
  for (const idx of bloco) {
    const r = aplicar(ctx, e, idx, estrito, false);
    if (!r) return null;
    e = r.est;
  }
  return e;
}

function buscaExata(ctx: Ctx, inicial: Estado, blocos: number[][], estrito: boolean, jaTemParadas: boolean) {
  const nb = blocos.length;
  const usado: boolean[] = new Array(nb).fill(false);
  const ordem: number[] = [];
  const mel: { ordem: number[]; custo: number } = { ordem: [], custo: Infinity };

  const rec = (est: Estado) => {
    if (est.custo >= mel.custo) return;
    if (ordem.length === nb) {
      const f = finalizar(ctx, est, true);
      const total = est.custo + f.custo;
      if (total < mel.custo) {
        mel.custo = total;
        mel.ordem = ordem.slice();
      }
      return;
    }
    for (let b = 0; b < nb; b++) {
      if (usado[b]) continue;
      const e = aplicarBloco(ctx, est, blocos[b], estrito);
      if (!e) continue;
      usado[b] = true;
      ordem.push(b);
      rec(e);
      ordem.pop();
      usado[b] = false;
    }
  };
  void jaTemParadas;
  rec(inicial);
  return mel.ordem.length === nb && mel.custo < Infinity ? mel : null;
}

function custoDaOrdem(ctx: Ctx, inicial: Estado, blocos: number[][], ordem: number[]): number {
  let e: Estado = inicial;
  for (const b of ordem) {
    const r = aplicarBloco(ctx, e, blocos[b], false);
    if (!r) return Infinity;
    e = r;
  }
  return e.custo + finalizar(ctx, e, true).custo;
}

const ORCAMENTO_AVALIACOES = 40000;

function buscaHeuristica(ctx: Ctx, inicial: Estado, blocos: number[][]) {
  const nb = blocos.length;
  let avaliacoes = 0;
  const aval = (o: number[]) => {
    avaliacoes++;
    return custoDaOrdem(ctx, inicial, blocos, o);
  };

  // Busca local: realocar e trocar, primeira melhoria, até não melhorar.
  const buscaLocal = (o0: number[]) => {
    let ordem = o0.slice();
    let melhor = aval(ordem);
    for (let passe = 0; passe < 200 && avaliacoes < ORCAMENTO_AVALIACOES; passe++) {
      let melhorou = false;
      for (let i = 0; i < nb && !melhorou; i++) {
        for (let j = 0; j < nb && !melhorou; j++) {
          if (i === j) continue;
          const cand = ordem.slice();
          const [x] = cand.splice(i, 1);
          cand.splice(j, 0, x);
          const c = aval(cand);
          if (c < melhor - 1e-9) { melhor = c; ordem = cand; melhorou = true; }
        }
      }
      for (let i = 0; i < nb && !melhorou; i++) {
        for (let j = i + 1; j < nb && !melhorou; j++) {
          const cand = ordem.slice();
          [cand[i], cand[j]] = [cand[j], cand[i]];
          const c = aval(cand);
          if (c < melhor - 1e-9) { melhor = c; ordem = cand; melhorou = true; }
        }
      }
      if (!melhorou) break;
    }
    return { ordem, custo: melhor };
  };

  // Pontos de partida: por prazo, por vizinho mais barato e por início de janela.
  const porPrazo = blocos.map((_, i) => i);

  const vizinho: number[] = [];
  {
    const livre = new Set(porPrazo);
    let e: Estado = inicial;
    while (livre.size > 0) {
      let melhorB = -1;
      let melhorC = Infinity;
      let melhorE: Estado | null = null;
      for (const b of porPrazo) {
        if (!livre.has(b)) continue;
        const r = aplicarBloco(ctx, e, blocos[b], false);
        if (!r) continue;
        const c = r.custo - e.custo;
        if (c < melhorC) { melhorC = c; melhorB = b; melhorE = r; }
      }
      if (melhorB < 0 || !melhorE) break;
      vizinho.push(melhorB);
      livre.delete(melhorB);
      e = melhorE;
    }
    for (const b of porPrazo) if (livre.has(b)) vizinho.push(b);
  }

  const porInicio = porPrazo.slice().sort((a, b) => {
    const ia = ctx.os[blocos[a][0] - 1].janelaInicio ?? Infinity;
    const ib = ctx.os[blocos[b][0] - 1].janelaInicio ?? Infinity;
    return ia - ib || a - b;
  });

  let melhor = buscaLocal(porPrazo);
  for (const s of [vizinho, porInicio]) {
    if (avaliacoes >= ORCAMENTO_AVALIACOES) break;
    const r = buscaLocal(s);
    if (r.custo < melhor.custo - 1e-9) melhor = r;
  }

  // Perturbações determinísticas (gerador congruente fixo) a partir da melhor.
  let semente = 123456789;
  const prox = (m: number) => {
    semente = (Math.imul(semente, 1103515245) + 12345) & 0x7fffffff;
    return semente % m;
  };
  while (avaliacoes < ORCAMENTO_AVALIACOES && nb > 2) {
    const cand = melhor.ordem.slice();
    const movs = 2 + prox(2);
    for (let k = 0; k < movs; k++) {
      const i = prox(nb);
      const j = prox(nb);
      if (i === j) continue;
      if (prox(2) === 0) {
        [cand[i], cand[j]] = [cand[j], cand[i]];
      } else {
        const [x] = cand.splice(i, 1);
        cand.splice(j, 0, x);
      }
    }
    const r = buscaLocal(cand);
    if (r.custo < melhor.custo - 1e-9) melhor = r;
  }
  return melhor;
}

// ---------------------------------------------------------------------
// Agrupamento por cliente (só quando as janelas são compatíveis)
// ---------------------------------------------------------------------

function janelasCompativeis(a: OsEntrada, b: OsEntrada): boolean {
  if (a.janelaInicio == null || a.janelaFim == null) return true;
  if (b.janelaInicio == null || b.janelaFim == null) return true;
  return a.janelaInicio < b.janelaFim && b.janelaInicio < a.janelaFim;
}

function chavePrazo(o: OsEntrada): [number, number, number] {
  return [o.janelaFim ?? Infinity, o.janelaInicio ?? Infinity, o.id];
}

function compararChave(a: [number, number, number], b: [number, number, number]): number {
  for (let k = 0; k < 3; k++) {
    if (a[k] !== b[k]) return a[k] < b[k] ? -1 : 1;
  }
  return 0;
}

function montarBlocos(ctx: Ctx, indices: number[]): number[][] {
  const blocos: number[][] = [];
  for (const idx of indices) {
    const o = ctx.os[idx - 1];
    const alvo = blocos.find((b) =>
      b.every((k) => {
        const p = ctx.os[k - 1];
        return p.clienteChave === o.clienteChave && o.clienteChave !== '' && janelasCompativeis(p, o);
      }),
    );
    if (alvo) alvo.push(idx);
    else blocos.push([idx]);
  }
  for (const b of blocos) {
    b.sort((x, y) => compararChave(
      [ctx.os[x - 1].janelaInicio ?? Infinity, ctx.os[x - 1].id, 0],
      [ctx.os[y - 1].janelaInicio ?? Infinity, ctx.os[y - 1].id, 0],
    ));
  }
  blocos.sort((a, b) => compararChave(chavePrazo(ctx.os[a[0] - 1]), chavePrazo(ctx.os[b[0] - 1])));
  return blocos;
}

// ---------------------------------------------------------------------
// API principal
// ---------------------------------------------------------------------

export interface OpcoesMotor {
  /** Até quantos blocos usar a busca exata (padrão 9). Útil para testes. */
  limiteExato?: number;
}

export function planejarRota(
  os: OsEntrada[],
  matriz: Matriz,
  cfg: ConfigMotor,
  opcoes: OpcoesMotor = {},
): ResultadoMotor {
  const n = os.length;
  const w = PESOS[cfg.modo];
  const ctx: Ctx = { os, matriz, cfg, w, n };

  if (n === 0) {
    return {
      ordem: [], paradas: [],
      totais: { kmIda: 0, kmVolta: 0, minIda: 0, minVolta: 0, esperaMin: 0, minServico: 0, fimDia: cfg.agora },
      viavel: true, conflitos: [], avisosGerais: [], modo: cfg.modo, pesos: w, metodo: 'vazio', custo: 0,
    };
  }

  const todos = os.map((_, i) => i + 1);
  const emExec = todos
    .filter((i) => os[i - 1].situacao === 'em_execucao' && os[i - 1].execucaoIniciadaEm != null)
    .sort((a, b) => (os[a - 1].execucaoIniciadaEm as number) - (os[b - 1].execucaoIniciadaEm as number) || a - b);
  const emDesloc = todos.filter((i) => os[i - 1].situacao === 'em_deslocamento');
  const fixas = [...emExec, ...emDesloc];
  const fixasSet = new Set(fixas);
  const resto = todos.filter((i) => !fixasSet.has(i));

  let est: Estado = { t: cfg.agora, pos: 0, km: 0, min: 0, custo: 0, viol: 0 };
  for (const idx of fixas) {
    const r = aplicar(ctx, est, idx, false, true);
    if (r) est = r.est;
  }

  // OS do mesmo cliente da última OS fixa vêm logo depois dela.
  let prefixo: number[] = [];
  let restante = resto;
  if (fixas.length > 0) {
    const chave = os[fixas[fixas.length - 1] - 1].clienteChave;
    if (chave !== '') {
      prefixo = resto.filter((i) => os[i - 1].clienteChave === chave);
      restante = resto.filter((i) => os[i - 1].clienteChave !== chave);
    }
  }
  for (const idx of prefixo) {
    const r = aplicar(ctx, est, idx, false, false);
    if (r) est = r.est;
  }

  const blocos = montarBlocos(ctx, restante);
  let ordemBlocos: number[] = [];
  let metodo: ResultadoMotor['metodo'] = 'exato';

  if (blocos.length > 0) {
    if (blocos.length <= (opcoes.limiteExato ?? LIMITE_BUSCA_EXATA)) {
      const r = buscaExata(ctx, est, blocos, true, fixas.length + prefixo.length > 0)
        ?? buscaExata(ctx, est, blocos, false, fixas.length + prefixo.length > 0);
      ordemBlocos = r ? r.ordem : blocos.map((_, i) => i);
    } else {
      metodo = 'heuristico';
      ordemBlocos = buscaHeuristica(ctx, est, blocos).ordem;
    }
  }

  const sequencia = [...fixas, ...prefixo, ...ordemBlocos.flatMap((b) => blocos[b])];

  // Simulação final, guardando as paradas.
  let e: Estado = { t: cfg.agora, pos: 0, km: 0, min: 0, custo: 0, viol: 0 };
  const paradas: Parada[] = [];
  sequencia.forEach((idx, k) => {
    const r = aplicar(ctx, e, idx, false, k < fixas.length);
    if (!r) return;
    e = r.est;
    paradas.push({ ...r.parada, ordem: k + 1 });
  });
  const fin = finalizar(ctx, e, paradas.length > 0);

  const conflitos: Conflito[] = [];
  for (const p of paradas) {
    if (p.atrasoJanelaMin > 0) {
      conflitos.push({
        osId: p.osId,
        tipo: 'janela_perdida',
        atrasoMin: Math.round(p.atrasoJanelaMin),
        mensagem: `Chegada prevista ${Math.round(p.atrasoJanelaMin)} min após o fim da janela do cliente.`,
        sugestao: 'avaliar_outro_periodo_ou_tecnico',
      });
    }
    if (p.aposExpediente) {
      conflitos.push({
        osId: p.osId,
        tipo: 'apos_expediente',
        mensagem: 'O atendimento só começaria depois do fim do expediente.',
      });
    }
    if (p.deslocamentoDesconhecido) {
      conflitos.push({
        osId: p.osId,
        tipo: 'sem_coordenada',
        mensagem: 'Sem localização confiável: o tempo de deslocamento até esta OS é desconhecido.',
      });
    }
  }

  const avisosGerais: string[] = [];
  const semCoord = paradas.filter((p) => p.deslocamentoDesconhecido).length;
  if (semCoord > 0) {
    avisosGerais.push(`${semCoord} OS sem localização confiável: o deslocamento até elas não foi contado.`);
  }
  const perdidas = conflitos.filter((c) => c.tipo === 'janela_perdida').length;
  if (perdidas > 0) {
    avisosGerais.push(`${perdidas} OS não cabem na janela do cliente neste dia: avaliar outro período ou outro técnico.`);
  }

  const esperaTotal = paradas.reduce((s, p) => s + p.esperaMin, 0);
  const servico = sequencia.reduce((s, idx) => s + Math.max(0, os[idx - 1].duracaoMin), 0);

  return {
    ordem: paradas.map((p) => p.osId),
    paradas,
    totais: {
      kmIda: e.km, kmVolta: fin.kmVolta, minIda: e.min, minVolta: fin.minVolta,
      esperaMin: esperaTotal, minServico: servico, fimDia: fin.fimDia,
    },
    viavel: e.viol === 0,
    conflitos,
    avisosGerais,
    modo: cfg.modo,
    pesos: w,
    metodo,
    custo: e.custo + fin.custo,
  };
}

// ---------------------------------------------------------------------
// Mapeamento para o contrato que o app Flutter já consome
// (mesmas chaves do PlanejadorRotaService). Tempos em minutos desde 1970.
// ---------------------------------------------------------------------

export function paraContratoApp(
  res: ResultadoMotor,
  acolhimentoMin: number,
  ordemInicial = 0,
): Record<number, Record<string, unknown>> {
  const iso = (m: number) => new Date(Math.round(m * 60000)).toISOString();
  const saida: Record<number, Record<string, unknown>> = {};
  for (const p of res.paradas) {
    const emExec = p.situacao === 'em_execucao';
    const inicioCron = emExec ? p.inicio : p.inicio + acolhimentoMin;
    const janelaValida = p.atrasoJanelaMin === 0;
    saida[p.osId] = {
      ordem_rota: ordemInicial + p.ordem,
      km_trecho: p.kmTrecho,
      minutos_trecho: Math.round(p.minTrecho),
      km_acumulado: p.kmAcumulado,
      previsao_chegada: iso(p.inicio),
      inicio_cronometro: iso(inicioCron),
      previsao_fim_atendimento: iso(p.fim),
      apos_expediente: p.aposExpediente,
      ultrapassa_expediente: p.ultrapassaExpediente,
      rota_janela_valida: janelaValida,
      conflito_janela: !janelaValida,
      motivo_conflito_rota: janelaValida
        ? null
        : 'Chegada prevista após o fim da janela do cliente. Avaliar reagendamento ou outro técnico.',
      minutos_tolerancia_chegada: acolhimentoMin,
      // Campos novos (o app ignora o que não conhece):
      espera_min: Math.round(p.esperaMin),
      folga_janela_min: p.folgaJanelaMin == null ? null : Math.round(p.folgaJanelaMin),
      deslocamento_desconhecido: p.deslocamentoDesconhecido,
    };
  }
  return saida;
}
