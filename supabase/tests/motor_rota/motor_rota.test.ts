import test from 'node:test';
import assert from 'node:assert/strict';
import {
  planejarRota, paraContratoApp,
  type OsEntrada, type ConfigMotor, type Matriz, type Modo,
} from '../../functions/_shared/motor_rota.ts';

const hm = (h: number, m = 0) => h * 60 + m;

function cfgPadrao(extra: Partial<ConfigMotor> = {}): ConfigMotor {
  return {
    agora: hm(8), fimExpediente: hm(17), almoco: null,
    intervaloEntreOsMin: 0, acolhimentoMin: 0,
    considerarRetorno: false, modo: 'equilibrio', ...extra,
  };
}

interface P { x: number; y: number }
/** Matriz a partir de pontos num plano (km); 40 km/h; null para ponto ausente. */
function matrizDe(partida: P, pts: (P | null)[], retorno: P | null = null, kmh = 40): Matriz {
  const todos: (P | null)[] = [partida, ...pts, retorno];
  return todos.map((a) => todos.map((b) => {
    if (!a || !b) return null;
    const km = Math.hypot(a.x - b.x, a.y - b.y);
    return { km, min: (km / kmh) * 60 };
  }));
}

function os(id: number, extra: Partial<OsEntrada> = {}): OsEntrada {
  return {
    id, clienteChave: `c${id}`, temCoordenada: true,
    janelaInicio: null, janelaFim: null, duracaoMin: 30, ...extra,
  };
}

test('1. janelas cruzadas: vai primeiro para a OS mais distante com janela cedo', () => {
  const lista = [
    os(1, { janelaInicio: hm(14), janelaFim: hm(16) }),   // A: perto
    os(2, { janelaInicio: hm(9), janelaFim: hm(10, 30) }), // B: longe, cedo
  ];
  const m = matrizDe({ x: 0, y: 0 }, [{ x: 2, y: 0 }, { x: 20, y: 0 }]);
  const r = planejarRota(lista, m, cfgPadrao());
  assert.deepEqual(r.ordem, [2, 1]);
  assert.equal(r.viavel, true);
  assert.equal(r.conflitos.length, 0);
});

test('2. chegada cedo: espera até o início da janela, nunca entra antes', () => {
  const lista = [os(1, { janelaInicio: hm(10), janelaFim: hm(12) })];
  const m = matrizDe({ x: 0, y: 0 }, [{ x: 1, y: 0 }]);
  const r = planejarRota(lista, m, cfgPadrao());
  const p = r.paradas[0];
  assert.equal(p.inicio, hm(10));
  assert.ok(p.chegada < p.inicio);
  assert.ok(Math.abs(p.esperaMin - (hm(10) - (hm(8) + 1.5))) < 1e-9);
  assert.equal(r.viavel, true);
});

test('3. almoço: nenhum atendimento atravessa o intervalo', () => {
  const lista = [os(1, { duracaoMin: 200 }), os(2, { duracaoMin: 60 })];
  const m = matrizDe({ x: 0, y: 0 }, [{ x: 0.1, y: 0 }, { x: 0.1, y: 0.1 }]);
  const r = planejarRota(lista, m, cfgPadrao({ almoco: { inicio: hm(12), fim: hm(13) } }));
  for (const p of r.paradas) {
    assert.ok(!(p.inicio < hm(13) && p.fim > hm(12)), `OS ${p.osId} atravessa o almoço`);
  }
  assert.equal(r.paradas.length, 2);
});

test('4. dia impossível: aponta o conflito e sugere, sem forçar', () => {
  const lista = [
    os(1, { janelaInicio: hm(10), janelaFim: hm(10, 15), duracaoMin: 60 }),
    os(2, { janelaInicio: hm(10), janelaFim: hm(10, 15), duracaoMin: 60 }),
  ];
  const m = matrizDe({ x: 0, y: 0 }, [{ x: 0, y: 10 }, { x: 20, y: 10 }]);
  const r = planejarRota(lista, m, cfgPadrao());
  assert.equal(r.viavel, false);
  assert.equal(r.ordem.length, 2);
  const c = r.conflitos.filter((x) => x.tipo === 'janela_perdida');
  assert.equal(c.length, 1);
  assert.equal(c[0].sugestao, 'avaliar_outro_periodo_ou_tecnico');
  assert.ok(r.avisosGerais.length > 0);
});

test('5. sem coordenada: não vira 0 km em silêncio', () => {
  const lista = [os(1), os(2, { temCoordenada: false })];
  const m = matrizDe({ x: 0, y: 0 }, [{ x: 5, y: 0 }, null]);
  const r = planejarRota(lista, m, cfgPadrao());
  const p = r.paradas.find((x) => x.osId === 2)!;
  assert.equal(p.deslocamentoDesconhecido, true);
  assert.ok(r.conflitos.some((c) => c.osId === 2 && c.tipo === 'sem_coordenada'));
  assert.ok(r.avisosGerais.some((a) => a.includes('sem localização')));
});

test('6a. mesmo cliente com janelas compatíveis: ficam em sequência', () => {
  const lista = [
    os(1, { clienteChave: 'X', janelaInicio: hm(9), janelaFim: hm(11) }),
    os(2, { clienteChave: 'Y', janelaInicio: hm(9), janelaFim: hm(11) }),
    os(3, { clienteChave: 'X', janelaInicio: hm(9), janelaFim: hm(11) }),
  ];
  const m = matrizDe({ x: 0, y: 0 }, [{ x: 10, y: 0 }, { x: 5, y: 0 }, { x: 10, y: 0 }]);
  const r = planejarRota(lista, m, cfgPadrao());
  const pos1 = r.ordem.indexOf(1);
  const pos3 = r.ordem.indexOf(3);
  assert.equal(Math.abs(pos1 - pos3), 1);
});

test('6b. mesmo cliente com janelas incompatíveis: não é forçado a ficar junto', () => {
  const lista = [
    os(1, { clienteChave: 'X', janelaInicio: hm(9), janelaFim: hm(10) }),
    os(2, { clienteChave: 'Y', janelaInicio: hm(11), janelaFim: hm(12) }),
    os(3, { clienteChave: 'X', janelaInicio: hm(14), janelaFim: hm(15) }),
  ];
  const m = matrizDe({ x: 0, y: 0 }, [{ x: 10, y: 0 }, { x: 5, y: 0 }, { x: 10, y: 0 }]);
  const r = planejarRota(lista, m, cfgPadrao());
  assert.deepEqual(r.ordem, [1, 2, 3]);
  assert.equal(r.viavel, true);
});

test('7. execução já iniciada antes da janela: vale a realidade, sem conflito', () => {
  const lista = [
    os(1, { janelaInicio: hm(10), janelaFim: hm(12), duracaoMin: 60,
            situacao: 'em_execucao', execucaoIniciadaEm: hm(9) }),
    os(2, { duracaoMin: 30 }),
  ];
  const m = matrizDe({ x: 0, y: 0 }, [{ x: 0, y: 0 }, { x: 4, y: 0 }]);
  const r = planejarRota(lista, m, cfgPadrao({ agora: hm(9, 30) }));
  assert.deepEqual(r.ordem, [1, 2]);
  const a = r.paradas[0];
  assert.equal(a.inicio, hm(9));
  assert.equal(a.atrasoJanelaMin, 0);
  assert.equal(r.conflitos.length, 0);
  assert.ok(r.paradas[1].chegada >= a.fim);
});

test('8. modos mudam a escolha (km x tempo)', () => {
  const lista = [os(1), os(2)];
  const m: Matriz = [
    [null, { km: 5, min: 30 }, { km: 10, min: 10 }, null],
    [null, null, { km: 5, min: 30 }, null],
    [null, { km: 10, min: 10 }, null, null],
    [null, null, null, null],
  ];
  const ordem = (modo: Modo) => planejarRota(lista, m, cfgPadrao({ modo })).ordem;
  assert.deepEqual(ordem('economia'), [1, 2]);       // 10 km
  assert.deepEqual(ordem('produtividade'), [2, 1]);  // 20 min
});

test('9. determinístico: mesma entrada, mesma saída', () => {
  const lista = [
    os(1, { janelaInicio: hm(9), janelaFim: hm(12) }),
    os(2, { janelaInicio: hm(9), janelaFim: hm(12) }),
    os(3), os(4),
  ];
  const m = matrizDe({ x: 0, y: 0 }, [{ x: 3, y: 1 }, { x: 3, y: 1 }, { x: 8, y: 2 }, { x: 1, y: 9 }]);
  const a = JSON.stringify(planejarRota(lista, m, cfgPadrao()));
  const b = JSON.stringify(planejarRota(lista, m, cfgPadrao()));
  assert.equal(a, b);
});

function rng(seed: number) {
  return () => {
    seed |= 0; seed = (seed + 0x6D2B79F5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function cenarioAleatorio(qtd: number, seed: number) {
  const r = rng(seed);
  const pts = Array.from({ length: qtd }, () => ({ x: r() * 20, y: r() * 20 }));
  const lista = pts.map((_, i) => {
    const apertado = qtd <= 9; // dias pequenos: metade manhã, metade tarde
    const k = apertado ? i % 2 : i % 4; // dias grandes: só 1/4 manhã, 1/4 tarde, resto livre
    const dur = 30 + Math.floor(r() * 2) * 15;
    if (k === 0) return os(i + 1, { duracaoMin: dur, janelaInicio: hm(8), janelaFim: hm(12) });
    if (k === 1) return os(i + 1, { duracaoMin: dur, janelaInicio: hm(13), janelaFim: hm(18) });
    return os(i + 1, { duracaoMin: dur, janelaInicio: hm(8), janelaFim: hm(18) });
  });
  return { lista, m: matrizDe({ x: 10, y: 10 }, pts) };
}

test('10a. desempenho exato (9 OS) e janelas respeitadas', () => {
  const { lista, m } = cenarioAleatorio(9, 7);
  const t0 = Date.now();
  const r = planejarRota(lista, m, cfgPadrao({ almoco: { inicio: hm(12), fim: hm(13) }, fimExpediente: hm(19) }));
  const ms = Date.now() - t0;
  console.log(`   9 OS: ${ms} ms, método ${r.metodo}, viável ${r.viavel}, km ${r.totais.kmIda.toFixed(1)}`);
  assert.ok(ms < 3000);
  assert.equal(r.metodo, 'exato');
  assert.equal(r.paradas.length, 9);
  assert.equal(r.viavel, true);
  for (const p of r.paradas) assert.equal(p.atrasoJanelaMin, 0);
});

test('10b. busca aproximada (12 OS, 20 dias): acha dia viável na quase totalidade e é rápida', () => {
  let viaveis = 0;
  let maxMs = 0;
  const N = 20;
  for (let seed = 1; seed <= N; seed++) {
    const { lista, m } = cenarioAleatorio(12, seed * 17);
    const t0 = Date.now();
    const r = planejarRota(lista, m, cfgPadrao({ almoco: { inicio: hm(12), fim: hm(13) }, fimExpediente: hm(19) }));
    maxMs = Math.max(maxMs, Date.now() - t0);
    assert.equal(r.metodo, 'heuristico');
    assert.deepEqual([...r.ordem].sort((a, b) => a - b), lista.map((o) => o.id));
    if (r.viavel) {
      viaveis++;
      for (const p of r.paradas) assert.equal(p.atrasoJanelaMin, 0);
    }
  }
  console.log(`   12 OS: ${viaveis}/${N} dias viáveis, pior tempo ${maxMs} ms`);
  assert.ok(viaveis >= 17);
  assert.ok(maxMs < 2000);
});

test('10e. dia grande (25 OS): termina rápido e devolve todas as OS sem repetir', () => {
  const { lista, m } = cenarioAleatorio(25, 5);
  const t0 = Date.now();
  const r = planejarRota(lista, m, cfgPadrao({ almoco: { inicio: hm(12), fim: hm(13) }, fimExpediente: hm(19) }));
  const ms = Date.now() - t0;
  console.log(`   25 OS: ${ms} ms, viável ${r.viavel}, conflitos ${r.conflitos.length}`);
  assert.ok(ms < 4000);
  assert.deepEqual([...r.ordem].sort((a, b) => a - b), lista.map((o) => o.id));
});

test('10c. qualidade: a busca aproximada fica perto da exata (8 OS, 20 cenários)', () => {
  let somaRazao = 0;
  let pior = 1;
  const N = 20;
  for (let seed = 1; seed <= N; seed++) {
    const { lista, m } = cenarioAleatorio(8, seed * 13);
    const cfg = cfgPadrao({ fimExpediente: hm(19), almoco: { inicio: hm(12), fim: hm(13) } });
    const ex = planejarRota(lista, m, cfg);
    const he = planejarRota(lista, m, cfg, { limiteExato: 0 });
    assert.equal(ex.metodo, 'exato');
    assert.equal(he.metodo, 'heuristico');
    assert.ok(he.custo >= ex.custo - 1e-6, 'a exata nunca pode ser pior');
    if (ex.viavel) assert.equal(he.viavel, true, `seed ${seed}: heurística perdeu viabilidade`);
    const razao = he.custo / Math.max(ex.custo, 1e-9);
    somaRazao += razao;
    pior = Math.max(pior, razao);
  }
  console.log(`   custo heurístico/exato: média ${(somaRazao / N).toFixed(3)}, pior ${pior.toFixed(3)}`);
  assert.ok(somaRazao / N < 1.05);
  assert.ok(pior < 1.25);
});

test('10d. pior caso da busca exata (9 OS sem janelas, sem poda por prazo)', () => {
  const r0 = rng(99);
  const pts = Array.from({ length: 9 }, () => ({ x: r0() * 30, y: r0() * 30 }));
  const lista = pts.map((_, i) => os(i + 1, { duracaoMin: 20 }));
  const m = matrizDe({ x: 15, y: 15 }, pts);
  const t0 = Date.now();
  const r = planejarRota(lista, m, cfgPadrao({ considerarRetorno: true }));
  const ms = Date.now() - t0;
  console.log(`   9 OS sem janelas: ${ms} ms`);
  assert.equal(r.metodo, 'exato');
  assert.ok(ms < 5000);
});

test('11. retorno à base entra na conta', () => {
  const lista = [os(1)];
  const m = matrizDe({ x: 0, y: 0 }, [{ x: 8, y: 0 }], { x: 0, y: 0 });
  const sem = planejarRota(lista, m, cfgPadrao());
  const com = planejarRota(lista, m, cfgPadrao({ considerarRetorno: true }));
  assert.equal(sem.totais.kmVolta, 0);
  assert.equal(com.totais.kmVolta, 8);
  assert.ok(com.totais.fimDia > sem.totais.fimDia);
});

test('12. contrato do app: chaves e horários coerentes (com tolerância de 10 min)', () => {
  const base = Date.UTC(2026, 11, 22, 11, 0) / 60000; // 08:00 em Brasília
  const lista = [os(1, { janelaInicio: base + 60, janelaFim: base + 240, duracaoMin: 45 })];
  const m = matrizDe({ x: 0, y: 0 }, [{ x: 4, y: 0 }]);
  const r = planejarRota(lista, m, cfgPadrao({ agora: base, fimExpediente: base + 540, acolhimentoMin: 10 }));
  const c = paraContratoApp(r, 10)[1];
  for (const k of ['ordem_rota', 'km_trecho', 'minutos_trecho', 'km_acumulado', 'previsao_chegada',
    'inicio_cronometro', 'previsao_fim_atendimento', 'apos_expediente', 'ultrapassa_expediente',
    'rota_janela_valida', 'conflito_janela', 'motivo_conflito_rota']) {
    assert.ok(k in c, `falta a chave ${k}`);
  }
  assert.equal(c.previsao_chegada, new Date((base + 60) * 60000).toISOString());
  assert.equal(c.inicio_cronometro, new Date((base + 70) * 60000).toISOString());
  assert.equal(c.previsao_fim_atendimento, new Date((base + 115) * 60000).toISOString());
  assert.equal(c.rota_janela_valida, true);
  assert.equal(c.conflito_janela, false);
});

test('13. sem OS: resultado vazio e viável', () => {
  const r = planejarRota([], [[null]], cfgPadrao());
  assert.equal(r.metodo, 'vazio');
  assert.equal(r.viavel, true);
});

test('14. expediente nunca bloqueia: OS tardia é atendida e só avisa', () => {
  const lista = [os(1, { duracaoMin: 120 }), os(2, { duracaoMin: 120 })];
  const m = matrizDe({ x: 0, y: 0 }, [{ x: 1, y: 0 }, { x: 2, y: 0 }]);
  const r = planejarRota(lista, m, cfgPadrao({ agora: hm(15), fimExpediente: hm(17) }));
  assert.equal(r.paradas.length, 2);
  const tarde = r.paradas.find((p) => p.ultrapassaExpediente);
  assert.ok(tarde);
  assert.equal(r.viavel, true);
});
