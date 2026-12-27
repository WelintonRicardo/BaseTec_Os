import test from 'node:test';
import assert from 'node:assert/strict';
import {
  planejarComDados, ErroPlanejamento, foraDaRota, chaveCliente, tempoServico,
  diaLocal, horarioDoDia,
  type EntradaDados, type Linha, type ProvedorMatriz, type Coord,
} from '../../functions/_shared/planejar_rota_dados.ts';

const DATA = '2026-12-22'; // terça-feira
const hhmm = (h: number, m = 0) => `${DATA}T${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}:00-03:00`;
const minLocal = (ms: number) => { // minutos desde 00:00 local (UTC-3)
  const d = new Date(ms * 60000 - 3 * 3600000);
  return d.getUTCHours() * 60 + d.getUTCMinutes();
};

/** Provedor de mentira: distância em linha reta × 1,3 (1 grau ≈ 111 km), 40 km/h. */
const provedorFalso: ProvedorMatriz = async (pts: Coord[]) => {
  const km = pts.map((a) => pts.map((b) =>
    Math.hypot((a.lat - b.lat) * 111, (a.lng - b.lng) * 111 * Math.cos((a.lat * Math.PI) / 180)) * 1.3));
  return { km, minutos: km.map((l) => l.map((v) => (v / 40) * 60)), fonte: 'teste' };
};

function os(id: number, extra: Linha = {}): Linha {
  return {
    id, status: 'pendente', deletado: false,
    janela_inicio_agendada: hhmm(9), janela_fim_agendada: hhmm(17),
    latitude_local: -23.32 + id * 0.01, longitude_local: -46.72 + id * 0.01,
    tipo_servico: 'Serviço novo', tempo_estimado_minutos: 30,
    prioridade: 'normal', cliente: `Cliente ${id}`, nome_segurado: `Segurado ${id}`,
    ...extra,
  };
}

function entrada(extra: Partial<EntradaDados> = {}): EntradaDados {
  return {
    data: DATA,
    agoraMs: Date.parse(hhmm(7)),
    tecnico: { latitude_residencia: -23.3, longitude_residencia: -46.7 },
    config: null,
    horarios: [],
    base: null,
    ordens: [os(1), os(2), os(3)],
    execucaoAtiva: null,
    temposAprendidos: {},
    posicaoAtual: null,
    modoForcado: null,
    planoAtual: null,
    ...extra,
  };
}

test('1. fluxo básico: planeja as OS do dia e devolve o contrato do app', async () => {
  const s = await planejarComDados(entrada(), provedorFalso);
  assert.equal(s.resultado.paradas.length, 3);
  assert.equal(s.fonte, 'teste');
  const c = s.contrato[s.resultado.ordem[0]];
  assert.ok('previsao_chegada' in c && 'inicio_cronometro' in c && 'km_trecho' in c);
  assert.equal(s.resultado.modo, 'equilibrio');
  assert.equal(s.diferenca, null);
});

test('2. OS fora da rota: mesmas regras do app', () => {
  for (const st of ['concluido', 'CONCLUIDA', 'cancelada', 'aguardando_peca', 'CLIENTE AUSENTE',
    'cliente_ausente', 'finalizado', 'Retorno improcedente']) {
    assert.equal(foraDaRota({ status: st, deletado: false }), true, st);
  }
  for (const st of ['pendente', 'em_deslocamento', 'EM_EXECUCAO', 'retorno']) {
    assert.equal(foraDaRota({ status: st, deletado: false }), false, st);
  }
  assert.equal(foraDaRota({ status: 'pendente', deletado: true }), true);
});

test('3. só entram as OS do dia (fuso de São Paulo) e que não estão encerradas', async () => {
  const ordens = [
    os(1),
    os(2, { status: 'concluido' }),
    os(3, { janela_inicio_agendada: '2026-12-22T01:30:00Z' }), // 21/12 22:30 em SP
    os(4),
  ];
  const s = await planejarComDados(entrada({ ordens }), provedorFalso);
  assert.deepEqual([...s.resultado.ordem].sort(), [1, 4]);
  assert.equal(s.resumo.os_fora_da_rota, 1);
  assert.equal(diaLocal('2026-12-22T01:30:00Z'), '2026-12-21');
});

test('4. tempo de serviço: aprendido > padrão do tipo > estimado > padrão da empresa', () => {
  const ap = { 'serviço novo': 12 };
  assert.deepEqual(tempoServico({ tipo_servico: 'Serviço novo' }, true, ap, 60), { minutos: 12, origem: 'aprendido' });
  assert.deepEqual(tempoServico({ tipo_servico: 'Serviço novo' }, false, ap, 60), { minutos: 40, origem: 'padrao_tipo' });
  assert.deepEqual(tempoServico({ tipo_servico: 'Garantia' }, false, {}, 60), { minutos: 90, origem: 'padrao_tipo' });
  assert.deepEqual(tempoServico({ tipo_servico: 'Instalação', tempo_estimado_minutos: 75 }, true, {}, 60), { minutos: 75, origem: 'estimado' });
  assert.deepEqual(tempoServico({ tipo_servico: 'Instalação' }, true, {}, 55), { minutos: 55, origem: 'padrao_empresa' });
});

test('5. cliente: usa id quando existe, senão o nome normalizado', () => {
  assert.equal(chaveCliente({ cliente_id: 'abc' }), 'id:abc');
  assert.equal(chaveCliente({ nome_segurado: '  Maria   SILVA ' }), 'nome:maria silva');
  assert.equal(chaveCliente({ cliente: '' }), '');
});

test('6. erros claros: sem OS, sem partida, pontos demais', async () => {
  await assert.rejects(
    planejarComDados(entrada({ ordens: [os(1, { status: 'cancelada' })] }), provedorFalso),
    (e: unknown) => e instanceof ErroPlanejamento && e.codigo === 'sem_os',
  );
  await assert.rejects(
    planejarComDados(entrada({ tecnico: {} }), provedorFalso),
    (e: unknown) => e instanceof ErroPlanejamento && e.codigo === 'sem_partida',
  );
  const muitas = Array.from({ length: 26 }, (_, i) => os(i + 1, { latitude_local: -23 + i * 0.01, longitude_local: -46 }));
  await assert.rejects(
    planejarComDados(entrada({ ordens: muitas }), provedorFalso),
    (e: unknown) => e instanceof ErroPlanejamento && e.codigo === 'muitos_pontos',
  );
});

test('7. se o serviço de rotas falha, NÃO usa estimativa: devolve erro', async () => {
  const falha: ProvedorMatriz = async () => { throw new Error('fora do ar'); };
  await assert.rejects(
    planejarComDados(entrada(), falha),
    (e: unknown) => e instanceof ErroPlanejamento && e.codigo === 'provedor_indisponivel' && e.status === 502,
  );
});

test('8. almoço vem de empresa_horarios e nenhum atendimento o atravessa', async () => {
  const horarios = [{ dia_semana: 2, aberto: true, abre: '08:00', fecha: '18:00', almoco_inicio: '12:00', almoco_fim: '13:00' }];
  const ordens = [
    os(1, { tempo_estimado_minutos: 200, tipo_servico: 'Outro', janela_inicio_agendada: hhmm(8), janela_fim_agendada: hhmm(17) }),
    os(2, { tempo_estimado_minutos: 90, tipo_servico: 'Outro', janela_inicio_agendada: hhmm(8), janela_fim_agendada: hhmm(17) }),
  ];
  const s = await planejarComDados(entrada({ horarios, ordens }), provedorFalso);
  for (const p of s.resultado.paradas) {
    assert.ok(!(minLocal(p.inicio) < 13 * 60 && minLocal(p.fim) > 12 * 60), `OS ${p.osId} atravessa o almoço`);
  }
  assert.deepEqual(horarioDoDia(horarios, DATA).almoco, { inicio: 720, fim: 780 });
});

test('9. dia fechado ou horário inválido: usa 08:00-17:00 sem travar', () => {
  const h = horarioDoDia([{ dia_semana: 2, aberto: false, abre: '08:00', fecha: '18:00' }], DATA);
  assert.equal(h.abre, 480);
  assert.equal(h.fecha, 1020);
  assert.equal(h.almoco, null);
});

test('10. execução em andamento: vale a realidade e não vira conflito', async () => {
  const ordens = [
    os(1, { status: 'em_execucao', janela_inicio_agendada: hhmm(10), janela_fim_agendada: hhmm(12), tempo_estimado_minutos: 60, tipo_servico: 'Outro' }),
    os(2),
  ];
  const s = await planejarComDados(entrada({
    ordens,
    agoraMs: Date.parse(hhmm(9, 30)),
    execucaoAtiva: { ordem_servico_id: 1, inicio_execucao: hhmm(9) },
    posicaoAtual: { lat: -23.33, lng: -46.71 },
  }), provedorFalso);
  assert.equal(s.resultado.ordem[0], 1);
  assert.equal(s.resultado.paradas[0].atrasoJanelaMin, 0);
  assert.equal(minLocal(s.resultado.paradas[0].inicio), 9 * 60);
  assert.equal(s.resumo.partida_atual_do_tecnico, true);
});

test('11. mesmo endereço = um ponto só (0 km entre elas)', async () => {
  const ordens = [
    os(1, { latitude_local: -23.33, longitude_local: -46.71, nome_segurado: 'Ana' }),
    os(2, { latitude_local: -23.33, longitude_local: -46.71, nome_segurado: 'Ana' }),
  ];
  const s = await planejarComDados(entrada({ ordens }), provedorFalso);
  assert.equal(s.resumo.pontos_unicos, 2); // partida + 1 endereço
  assert.equal(s.resultado.paradas[1].kmTrecho, 0);
});

test('12. OS sem coordenada: aparece o conflito, não vira 0 km em silêncio', async () => {
  const ordens = [os(1), os(2, { latitude_local: null, longitude_local: null })];
  const s = await planejarComDados(entrada({ ordens }), provedorFalso);
  assert.ok(s.resultado.conflitos.some((c) => c.osId === 2 && c.tipo === 'sem_coordenada'));
});

test('13. modo forçado vale mais que o da configuração', async () => {
  const s = await planejarComDados(entrada({ config: { modo_rota: 'economia' }, modoForcado: 'produtividade' }), provedorFalso);
  assert.equal(s.resultado.modo, 'produtividade');
  const s2 = await planejarComDados(entrada({ config: { modo_rota: 'economia' } }), provedorFalso);
  assert.equal(s2.resultado.modo, 'economia');
});

test('14. comparação com o plano atual do app', async () => {
  const base = await planejarComDados(entrada(), provedorFalso);
  const nova = base.resultado.ordem;
  const invertida = [...nova].reverse();
  const planoAtual = invertida.map((id, i) => ({
    os_id: id, ordem_rota: i + 1, km_trecho: 10, minutos_trecho: 20, conflito_janela: i === 0,
  }));
  const s = await planejarComDados(entrada({ planoAtual }), provedorFalso);
  assert.ok(s.diferenca);
  assert.equal(s.diferenca!.mesma_ordem, false);
  assert.deepEqual(s.diferenca!.ordem_atual, invertida);
  assert.equal(s.diferenca!.km_atual, 30);
  assert.equal(s.diferenca!.min_deslocamento_atual, 60);
  assert.equal(s.diferenca!.conflitos_janela_atual, 1);
  const igual = await planejarComDados(entrada({
    planoAtual: nova.map((id, i) => ({ os_id: id, ordem_rota: i + 1, km_trecho: 1, minutos_trecho: 1, conflito_janela: false })),
  }), provedorFalso);
  assert.equal(igual.diferenca!.mesma_ordem, true);
});

test('15. o resumo guardado no histórico não tem coordenadas, nomes nem telefones', async () => {
  const s = await planejarComDados(entrada({
    ordens: [os(1, { nome_segurado: 'Fulano de Tal', telefone: '11999999999' })],
  }), provedorFalso);
  const texto = JSON.stringify(s.resumo);
  assert.ok(!texto.includes('Fulano'));
  assert.ok(!texto.includes('11999999999'));
  assert.ok(!/-23\.\d{2,}/.test(texto));
});

test('16. simulação: com a chave ligada, as OS concluídas entram; canceladas nunca', async () => {
  const ordens = [
    os(1, { status: 'concluido' }),
    os(2, { status: 'CONCLUIDA' }),
    os(3, { status: 'cancelada' }),
    os(4, { status: 'cliente_ausente' }),
    os(5),
  ];
  await assert.rejects(
    planejarComDados(entrada({ ordens: ordens.slice(0, 1) }), provedorFalso),
    (e: unknown) => e instanceof ErroPlanejamento && e.codigo === 'sem_os',
  );
  const normal = await planejarComDados(entrada({ ordens }), provedorFalso);
  assert.deepEqual(normal.resultado.ordem, [5]);
  const sim = await planejarComDados(entrada({ ordens, incluirConcluidas: true }), provedorFalso);
  assert.deepEqual([...sim.resultado.ordem].sort(), [1, 2, 5]);
  assert.equal(sim.resumo.incluiu_concluidas, true);
  assert.equal(foraDaRota({ status: 'concluido' }, true), false);
  assert.equal(foraDaRota({ status: 'cancelada' }, true), true);
});
