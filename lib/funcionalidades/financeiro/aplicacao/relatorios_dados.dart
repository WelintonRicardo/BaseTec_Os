import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../contas_recorrentes/dados/repositorios/contas_recorrentes_repository.dart';
import '../dados/servicos/financeiro_service.dart';
import '../dominio/modelos/transacao_model.dart';
import 'fluxo_caixa_dados.dart';
import 'regras_financeiras.dart';

// ============================================================
// MODELOS
// ============================================================

class OsRel {
  final String id;
  final String cliente;
  final String tecnicoId;
  final String tecnicoNome;
  final String servico;
  final String status;
  final double mao;
  final double deslocamento;
  final double pecas;
  final double km;
  final DateTime? data;
  final double? minutos;

  const OsRel({
    required this.id,
    required this.cliente,
    required this.tecnicoId,
    required this.tecnicoNome,
    required this.servico,
    required this.status,
    required this.mao,
    required this.deslocamento,
    required this.pecas,
    required this.km,
    required this.data,
    required this.minutos,
  });

  double get receita => mao + deslocamento + pecas;

  bool get concluida =>
      status == 'concluido' ||
      status == 'concluida' ||
      status == 'finalizado' ||
      status == 'finalizada';

  bool get cancelada => status.startsWith('cancel');

  bool get ausente => status.contains('ausent');
}

class GastoRel {
  final String tecnicoId;
  final String osId;
  final double valor;
  final String categoria;
  final String descricao;
  final DateTime? data;
  final String status;

  const GastoRel({
    required this.tecnicoId,
    required this.osId,
    required this.valor,
    required this.categoria,
    required this.descricao,
    required this.data,
    required this.status,
  });

  bool get aprovado => status == 'aprovado';
  bool get pendente => status == 'pendente';

  bool get veiculo {
    final txt = '$categoria $descricao'.toLowerCase();

    const chaves = [
      'combust', 'gasolina', 'etanol', 'alcool', 'álcool', 'diesel',
      'pedag', 'pedág', 'estacion', 'veicul', 'veícul', 'carro',
      'oleo', 'óleo', 'pneu', 'uber',
    ];

    return chaves.any(txt.contains);
  }
}

class LinhaServico {
  final String nome;
  int qtd = 0;
  double receita = 0;
  double gastos = 0;

  LinhaServico(this.nome);

  double get resultado => receita - gastos;
  double get ticket => qtd == 0 ? 0 : receita / qtd;
  double get margem => receita == 0 ? 0 : resultado / receita * 100;
}

class LinhaCliente {
  final String nome;
  int qtd = 0;
  double receita = 0;

  LinhaCliente(this.nome);

  double get ticket => qtd == 0 ? 0 : receita / qtd;
}

class LinhaTecnico {
  final String id;
  final String nome;

  int qtd = 0;
  int ausentes = 0;
  int canceladas = 0;
  double receita = 0;
  double gastos = 0;
  double gastosVeiculo = 0;
  double km = 0;
  double kmPerdido = 0;
  double minutosTotal = 0;
  int comTempo = 0;
  final Set<String> dias = {};

  LinhaTecnico(this.id, this.nome);

  double get resultado => receita - gastos;
  double get ticket => qtd == 0 ? 0 : receita / qtd;
  double get gastoPorOs => qtd == 0 ? 0 : gastos / qtd;
  double get minutosMedios => comTempo == 0 ? 0 : minutosTotal / comTempo;
  double get osPorDia => dias.isEmpty ? 0 : qtd / dias.length;
  double get kmPorOs => qtd == 0 ? 0 : km / qtd;
  double get receitaPorKm => km == 0 ? 0 : receita / km;
  double get veiculoPorKm => km == 0 ? 0 : gastosVeiculo / km;
}

enum NivelAlerta { critico, atencao, info, positivo }

class AlertaRel {
  final NivelAlerta nivel;
  final String titulo;
  final String texto;

  const AlertaRel(this.nivel, this.titulo, this.texto);
}

class ContaProxima {
  final String nome;
  final double valor;
  final DateTime vencimento;
  final bool atrasada;

  const ContaProxima(this.nome, this.valor, this.vencimento, this.atrasada);
}

/// Variação percentual (null se não há base de comparação).
double? variacaoPct(double atual, double anterior) {
  if (anterior == 0) return null;

  return (atual - anterior) / anterior.abs() * 100;
}

// ============================================================
// RELATÓRIO COMPLETO
// ============================================================

class RelatorioGerencial {
  final PeriodoFluxo periodo;
  final DateTime inicio;
  final DateTime fim;
  final int meses;

  // ----- caixa (mesmos números da aba Fluxo de Caixa) -----
  final ResumoFluxo caixa;
  final ResumoFluxo caixaAnterior;

  // ----- ordens de serviço no período -----
  final List<OsRel> concluidas;
  final int totalOs;
  final int canceladas;
  final int ausentes;

  // período anterior (só totais)
  final int concluidasAnt;
  final double receitaOsAnt;

  // ----- gastos de técnicos -----
  final double gastosAprovados;
  final double gastosPendentes;
  final double gastosVeiculo;
  final double gastosSemOs;

  // ----- agrupamentos -----
  final List<LinhaServico> servicos;
  final List<LinhaCliente> clientes;
  final List<LinhaTecnico> tecnicos;

  // ----- rotas -----
  final double kmTotal;
  final double kmPerdido;

  // ----- planejamento -----
  final double fixosMensais;
  final List<ContaProxima> contas;

  final List<AlertaRel> alertas;

  final RegrasFinanceiras regras;

  const RelatorioGerencial({
    required this.periodo,
    required this.inicio,
    required this.fim,
    required this.meses,
    required this.caixa,
    required this.caixaAnterior,
    required this.concluidas,
    required this.totalOs,
    required this.canceladas,
    required this.ausentes,
    required this.concluidasAnt,
    required this.receitaOsAnt,
    required this.gastosAprovados,
    required this.gastosPendentes,
    required this.gastosVeiculo,
    required this.gastosSemOs,
    required this.servicos,
    required this.clientes,
    required this.tecnicos,
    required this.kmTotal,
    required this.kmPerdido,
    required this.fixosMensais,
    required this.contas,
    required this.alertas,
    required this.regras,
  });

  // ----- atalhos de caixa -----
  double get entradas => caixa.totalEntradas;
  double get saidas => caixa.totalSaidas;
  double get lucro => caixa.saldo;
  double get margem => caixa.margem;

  // ----- atalhos de OS -----
  double get receitaOs => concluidas.fold(0, (a, o) => a + o.receita);
  double get receitaMao => concluidas.fold(0, (a, o) => a + o.mao);
  double get receitaDeslocamento =>
      concluidas.fold(0, (a, o) => a + o.deslocamento);
  double get receitaPecas => concluidas.fold(0, (a, o) => a + o.pecas);

  int get qtdConcluidas => concluidas.length;

  double get ticketMedio => qtdConcluidas == 0 ? 0 : receitaOs / qtdConcluidas;

  double get ticketMedioAnt =>
      concluidasAnt == 0 ? 0 : receitaOsAnt / concluidasAnt;

  double get taxaPerda =>
      totalOs == 0 ? 0 : (ausentes + canceladas) / totalOs * 100;

  double get kmPorOs => qtdConcluidas == 0 ? 0 : kmTotal / qtdConcluidas;
  double get receitaPorKm => kmTotal == 0 ? 0 : receitaOs / kmTotal;
  double get veiculoPorKm => kmTotal == 0 ? 0 : gastosVeiculo / kmTotal;

  /// Faturamento mensal necessário para cobrir as despesas.
  double get pontoEquilibrio {
    final despesasMedias = meses == 0 ? 0.0 : saidas / meses;

    return despesasMedias > fixosMensais ? despesasMedias : fixosMensais;
  }

  double get entradasMediaMensal => meses == 0 ? 0 : entradas / meses;

  /// Meta de lucro para todo o período (meta mensal x meses).
  double get metaLucroPeriodo => regras.metaLucroMensal * meses;

  bool get periodoEmAndamento => DateTime.now().isBefore(fim);

  /// Lucro estimado no fim do período, mantendo o ritmo até agora.
  double get lucroProjetado {
    if (!periodoEmAndamento) return lucro;

    final passados = DateTime.now().difference(inicio).inDays + 1;
    final total = fim.difference(inicio).inDays;

    if (passados <= 0 || total <= 0) return lucro;

    return lucro / passados * total;
  }

  double get totalContasProximas =>
      contas.fold(0, (a, c) => a + c.valor);
}

// ============================================================
// CARGA
// ============================================================

class RelatoriosDados {
  RelatoriosDados._();

  static final SupabaseClient _db = Supabase.instance.client;

  static const int _pagina = 1000;

  static Future<List<Map<String, dynamic>>> _paginar(
    Future<dynamic> Function(int de, int ate) busca,
  ) async {
    final todos = <Map<String, dynamic>>[];

    var de = 0;

    while (true) {
      final lote = await busca(de, de + _pagina - 1);

      final lista = List<Map<String, dynamic>>.from(
        (lote as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );

      todos.addAll(lista);

      if (lista.length < _pagina) break;

      de += _pagina;
    }

    return todos;
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static double _num(dynamic v) =>
      double.tryParse(v?.toString() ?? '') ?? 0;

  static String _limpo(dynamic v) => v?.toString().trim() ?? '';

  static String _cap(String s) {
    final t = s.trim().replaceAll(RegExp(r'\s+'), ' ');

    if (t.isEmpty) return t;

    return t[0].toUpperCase() + t.substring(1);
  }

  static Future<String> _empresaId() async {
    final user = _db.auth.currentUser;

    if (user == null) throw Exception('Usuário não autenticado.');

    final perfil = await _db
        .from('perfis')
        .select('empresa_id')
        .eq('id', user.id)
        .maybeSingle();

    final id = perfil?['empresa_id']?.toString();

    if (id == null || id.isEmpty) {
      throw Exception('Empresa não encontrada.');
    }

    return id;
  }

  static double? _minutos(dynamic execs) {
    if (execs is! List) return null;

    for (final e in execs) {
      if (e is! Map) continue;

      final ini = DateTime.tryParse(e['inicio_execucao']?.toString() ?? '');
      final fim = DateTime.tryParse(e['fim_execucao']?.toString() ?? '');

      if (ini == null || fim == null) continue;

      final m = fim.difference(ini).inMinutes;

      if (m >= 1 && m <= 720) return m.toDouble();
    }

    return null;
  }

  static Future<List<Map<String, dynamic>>> _buscarOs({
    required String empresaId,
    required DateTime inicio,
    required DateTime fim,
    required bool comExecucao,
  }) {
    final colunas = 'id, cliente, tecnico_id, tecnico, servico, tipo_servico, '
        'status, valor_mao_obra, valor_deslocamento, valor_pecas, km_trecho, '
        'janela_inicio_agendada'
        '${comExecucao ? ', execucoes_os(inicio_execucao, fim_execucao, status_final)' : ''}';

    return _paginar(
      (de, ate) => _db
          .from('ordens_servico')
          .select(colunas)
          .eq('empresa_id', empresaId)
          .gte('janela_inicio_agendada', _iso(inicio))
          .lt('janela_inicio_agendada', _iso(fim))
          .or('deletado.is.null,deletado.eq.false')
          .order('id')
          .range(de, ate),
    );
  }

  static Future<List<Map<String, dynamic>>> _buscarGastos({
    required String empresaId,
    required DateTime inicio,
    required DateTime fim,
  }) {
    return _paginar(
      (de, ate) => _db
          .from('gastos_tecnicos')
          .select(
            'id, tecnico_id, ordem_servico_id, valor, categoria, descricao, '
            'data_gasto, status',
          )
          .eq('empresa_id', empresaId)
          .gte('data_gasto', inicio.toIso8601String())
          .lt('data_gasto', fim.toIso8601String())
          .order('id')
          .range(de, ate),
    );
  }

  static OsRel _paraOs(Map<String, dynamic> m, Map<String, String> nomes) {
    final tipo = _limpo(m['tipo_servico']);
    final serv = _limpo(m['servico']);
    final tid = _limpo(m['tecnico_id']);

    final nomeTec = nomes[tid] ??
        (_limpo(m['tecnico']).isNotEmpty
            ? _limpo(m['tecnico'])
            : 'Técnico não identificado');

    return OsRel(
      id: _limpo(m['id']),
      cliente: _limpo(m['cliente']).isEmpty
          ? 'Sem cliente'
          : _cap(_limpo(m['cliente'])),
      tecnicoId: tid.isEmpty ? 'sem' : tid,
      tecnicoNome: nomeTec,
      servico: tipo.isNotEmpty
          ? _cap(tipo)
          : serv.isNotEmpty
              ? _cap(serv)
              : 'Sem tipo de serviço',
      status: _limpo(m['status']).toLowerCase(),
      mao: _num(m['valor_mao_obra']),
      deslocamento: _num(m['valor_deslocamento']),
      pecas: _num(m['valor_pecas']),
      km: _num(m['km_trecho']),
      data: DateTime.tryParse(_limpo(m['janela_inicio_agendada']))?.toLocal(),
      minutos: _minutos(m['execucoes_os']),
    );
  }

  static GastoRel _paraGasto(Map<String, dynamic> m) {
    return GastoRel(
      tecnicoId: _limpo(m['tecnico_id']),
      osId: _limpo(m['ordem_servico_id']),
      valor: _num(m['valor']),
      categoria: _limpo(m['categoria']),
      descricao: _limpo(m['descricao']),
      data: DateTime.tryParse(_limpo(m['data_gasto']))?.toLocal(),
      status: _limpo(m['status']).toLowerCase(),
    );
  }

  static double _mensal(String freq, double v) {
    switch (freq.toLowerCase()) {
      case 'semanal':
        return v * 52 / 12;
      case 'quinzenal':
        return v * 2;
      case 'bimestral':
        return v / 2;
      case 'trimestral':
        return v / 3;
      case 'semestral':
        return v / 6;
      case 'anual':
        return v / 12;
      default:
        return v;
    }
  }

  // ----------------------------------------------------------
  // CARREGAR TUDO
  // ----------------------------------------------------------

  static Future<RelatorioGerencial> carregar(
    PeriodoFluxo periodo, {
    int deslocamento = 0,
  }) async {
    final inicio = FluxoCaixaDados.inicioDe(periodo, deslocamento: deslocamento);
    final fim = FluxoCaixaDados.fimDe(periodo, deslocamento: deslocamento);

    final meses = periodo.meses;

    // Período anterior com a mesma duração.
    final inicioAnt = DateTime(inicio.year, inicio.month - meses, 1);
    final fimAnt = inicio;

    final empresaId = await _empresaId();
    final financeiro = FinanceiroService();

    final resultados = await Future.wait<dynamic>([
      _buscarOs(
        empresaId: empresaId,
        inicio: inicio,
        fim: fim,
        comExecucao: true,
      ), // 0
      _buscarOs(
        empresaId: empresaId,
        inicio: inicioAnt,
        fim: fimAnt,
        comExecucao: false,
      ), // 1
      _buscarGastos(empresaId: empresaId, inicio: inicio, fim: fim), // 2
      _db.from('tecnicos').select('id, nome').eq('empresa_id', empresaId), // 3
      financeiro.buscarTransacoes(dataInicial: inicio, dataFinal: fim), // 4
      financeiro.buscarTransacoes(dataInicial: inicioAnt, dataFinal: fimAnt), // 5
      _contasRecorrentes(), // 6
      RegrasFinanceirasRepositorio.obterOuPadrao(), // 7
    ]);

    final nomes = <String, String>{
      for (final t in resultados[3] as List)
        t['id'].toString(): _limpo(t['nome']).isEmpty
            ? 'Técnico'
            : _limpo(t['nome']),
    };

    final osAtual = (resultados[0] as List<Map<String, dynamic>>)
        .map((m) => _paraOs(m, nomes))
        .toList();

    final osAnterior = (resultados[1] as List<Map<String, dynamic>>)
        .map((m) => _paraOs(m, nomes))
        .toList();

    final gastosTodos = (resultados[2] as List<Map<String, dynamic>>)
        .map(_paraGasto)
        .toList();

    final gastos = gastosTodos
        .where((g) =>
            g.data != null && !g.data!.isBefore(inicio) && g.data!.isBefore(fim))
        .toList();

    final caixa = FluxoCaixaDados.calcular(
      List<Transacao>.from(resultados[4] as List),
      inicio: inicio,
      fim: fim,
      diario: periodo.diario,
    );

    final caixaAnt = FluxoCaixaDados.calcular(
      List<Transacao>.from(resultados[5] as List),
      inicio: inicioAnt,
      fim: fimAnt,
      diario: periodo.diario,
    );

    final fixos = resultados[6] as double;

    // Contas dos próximos dias (só olhando o período atual).
    var contas = <ContaProxima>[];

    if (deslocamento == 0) {
      try {
        final bruto = await ContasRecorrentesRepository()
            .listarProximasContas(dias: 30, limite: 50);

        contas = bruto.map((c) {
          final partes = c['data'].toString().split('/');

          return ContaProxima(
            c['descricao'].toString(),
            (c['valor'] as num).toDouble(),
            DateTime(
              int.parse(partes[2]),
              int.parse(partes[1]),
              int.parse(partes[0]),
            ),
            c['atrasada'] == true,
          );
        }).toList();
      } catch (e) {
        debugPrint('Relatórios: erro nas contas próximas: $e');
      }
    }

    return _montar(
      periodo: periodo,
      inicio: inicio,
      fim: fim,
      meses: meses,
      caixa: caixa,
      caixaAnt: caixaAnt,
      osAtual: osAtual,
      osAnterior: osAnterior,
      gastos: gastos,
      fixos: fixos,
      contas: contas,
      regras: resultados[7] as RegrasFinanceiras,
    );
  }

  static Future<double> _contasRecorrentes() async {
    try {
      final empresaId = await _empresaId();

      final r = await _db
          .from('contas_recorrentes')
          .select('valor, frequencia, ativo')
          .eq('empresa_id', empresaId)
          .eq('ativo', true);

      var total = 0.0;

      for (final c in r as List) {
        total += _mensal(_limpo(c['frequencia']), _num(c['valor']));
      }

      return total;
    } catch (e) {
      debugPrint('Relatórios: erro nas contas recorrentes: $e');

      return 0;
    }
  }

  // ----------------------------------------------------------
  // CÁLCULOS
  // ----------------------------------------------------------

  static RelatorioGerencial _montar({
    required PeriodoFluxo periodo,
    required DateTime inicio,
    required DateTime fim,
    required int meses,
    required ResumoFluxo caixa,
    required ResumoFluxo caixaAnt,
    required List<OsRel> osAtual,
    required List<OsRel> osAnterior,
    required List<GastoRel> gastos,
    required double fixos,
    required List<ContaProxima> contas,
    required RegrasFinanceiras regras,
  }) {
    final concluidas = osAtual.where((o) => o.concluida).toList();
    final canceladas = osAtual.where((o) => o.cancelada).length;
    final ausentes = osAtual.where((o) => o.ausente).length;

    final concluidasAnt = osAnterior.where((o) => o.concluida).toList();

    final aprovados = gastos.where((g) => g.aprovado).toList();

    final gastosAprovados = aprovados.fold<double>(0, (a, g) => a + g.valor);
    final gastosPendentes =
        gastos.where((g) => g.pendente).fold<double>(0, (a, g) => a + g.valor);
    final gastosVeiculo = aprovados
        .where((g) => g.veiculo)
        .fold<double>(0, (a, g) => a + g.valor);

    final gastosSemOs = aprovados
        .where((g) => g.osId.isEmpty)
        .fold<double>(0, (a, g) => a + g.valor);

    // gastos por OS e por técnico
    final gastoPorOs = <String, double>{};
    final gastoPorTec = <String, double>{};
    final veiculoPorTec = <String, double>{};

    for (final g in aprovados) {
      if (g.osId.isNotEmpty) {
        gastoPorOs[g.osId] = (gastoPorOs[g.osId] ?? 0) + g.valor;
      }

      gastoPorTec[g.tecnicoId] = (gastoPorTec[g.tecnicoId] ?? 0) + g.valor;

      if (g.veiculo) {
        veiculoPorTec[g.tecnicoId] =
            (veiculoPorTec[g.tecnicoId] ?? 0) + g.valor;
      }
    }

    // serviços e clientes
    final servicos = <String, LinhaServico>{};
    final clientes = <String, LinhaCliente>{};

    for (final o in concluidas) {
      final s = servicos.putIfAbsent(o.servico, () => LinhaServico(o.servico));

      s.qtd++;
      s.receita += o.receita;
      s.gastos += gastoPorOs[o.id] ?? 0;

      final c = clientes.putIfAbsent(o.cliente, () => LinhaCliente(o.cliente));

      c.qtd++;
      c.receita += o.receita;
    }

    // técnicos
    final tecnicos = <String, LinhaTecnico>{};

    LinhaTecnico tec(OsRel o) => tecnicos.putIfAbsent(
          o.tecnicoId,
          () => LinhaTecnico(o.tecnicoId, o.tecnicoNome),
        );

    var kmTotal = 0.0;
    var kmPerdido = 0.0;

    for (final o in osAtual) {
      if (o.cancelada) {
        tec(o).canceladas++;
        continue;
      }

      final t = tec(o);

      t.km += o.km;
      kmTotal += o.km;

      if (o.ausente) {
        t.ausentes++;
        t.kmPerdido += o.km;
        kmPerdido += o.km;
        continue;
      }

      if (!o.concluida) continue;

      t.qtd++;
      t.receita += o.receita;

      if (o.minutos != null) {
        t.minutosTotal += o.minutos!;
        t.comTempo++;
      }

      if (o.data != null) {
        t.dias.add('${o.data!.year}-${o.data!.month}-${o.data!.day}');
      }
    }

    for (final t in tecnicos.values) {
      t.gastos = gastoPorTec[t.id] ?? 0;
      t.gastosVeiculo = veiculoPorTec[t.id] ?? 0;
    }

    final listaServicos = servicos.values.toList()
      ..sort((a, b) => b.receita.compareTo(a.receita));

    final listaClientes = clientes.values.toList()
      ..sort((a, b) => b.receita.compareTo(a.receita));

    final listaTecnicos = tecnicos.values
        .where((t) => t.qtd > 0 || t.ausentes > 0 || t.canceladas > 0)
        .toList()
      ..sort((a, b) => b.receita.compareTo(a.receita));

    final relatorio = RelatorioGerencial(
      periodo: periodo,
      inicio: inicio,
      fim: fim,
      meses: meses,
      caixa: caixa,
      caixaAnterior: caixaAnt,
      concluidas: concluidas,
      totalOs: osAtual.length,
      canceladas: canceladas,
      ausentes: ausentes,
      concluidasAnt: concluidasAnt.length,
      receitaOsAnt: concluidasAnt.fold(0, (a, o) => a + o.receita),
      gastosAprovados: gastosAprovados,
      gastosPendentes: gastosPendentes,
      gastosVeiculo: gastosVeiculo,
      gastosSemOs: gastosSemOs,
      servicos: listaServicos,
      clientes: listaClientes,
      tecnicos: listaTecnicos,
      kmTotal: kmTotal,
      kmPerdido: kmPerdido,
      fixosMensais: fixos,
      contas: contas,
      alertas: const [],
      regras: regras,
    );

    return RelatorioGerencial(
      periodo: periodo,
      inicio: inicio,
      fim: fim,
      meses: meses,
      caixa: caixa,
      caixaAnterior: caixaAnt,
      concluidas: concluidas,
      totalOs: osAtual.length,
      canceladas: canceladas,
      ausentes: ausentes,
      concluidasAnt: concluidasAnt.length,
      receitaOsAnt: relatorio.receitaOsAnt,
      gastosAprovados: gastosAprovados,
      gastosPendentes: gastosPendentes,
      gastosVeiculo: gastosVeiculo,
      gastosSemOs: gastosSemOs,
      servicos: listaServicos,
      clientes: listaClientes,
      tecnicos: listaTecnicos,
      kmTotal: kmTotal,
      kmPerdido: kmPerdido,
      fixosMensais: fixos,
      contas: contas,
      alertas: _alertas(relatorio),
      regras: regras,
    );
  }

  // ----------------------------------------------------------
  // ALERTAS E DECISÕES
  // ----------------------------------------------------------

  static String _r(double v) => moedaBR(v);

  static String _pct(double v) =>
      '${v.abs().toStringAsFixed(0)}%';

  static List<AlertaRel> _alertas(RelatorioGerencial r) {
    final lista = <AlertaRel>[];
    final cfg = r.regras;

    final comparavel = r.caixaAnterior.quantidade > 0;

    // ----- resultado do período -----
    if (!r.caixa.semMovimento && r.lucro < 0) {
      lista.add(AlertaRel(
        NivelAlerta.critico,
        'Você está no prejuízo',
        'Saíram ${_r(r.saidas)} e entraram ${_r(r.entradas)} no período: '
            '${_r(r.lucro.abs())} no vermelho. Revise as maiores despesas '
            'e os preços dos serviços.',
      ));
    }

    // ----- lucro contra o período anterior -----
    if (comparavel) {
      final vLucro = variacaoPct(r.lucro, r.caixaAnterior.saldo);

      if (vLucro != null && vLucro <= -10 && r.caixaAnterior.saldo > 0) {
        lista.add(AlertaRel(
          NivelAlerta.critico,
          'O lucro caiu ${_pct(vLucro)}',
          'Era ${_r(r.caixaAnterior.saldo)} no período anterior e agora é '
              '${_r(r.lucro)}.',
        ));
      } else if (vLucro != null && vLucro >= 10 && r.lucro > 0) {
        lista.add(AlertaRel(
          NivelAlerta.positivo,
          'O lucro cresceu ${_pct(vLucro)}',
          'Passou de ${_r(r.caixaAnterior.saldo)} para ${_r(r.lucro)}. '
              'Vale entender o que funcionou e repetir.',
        ));
      }

      // ----- despesas subiram -----
      final vDesp = variacaoPct(r.saidas, r.caixaAnterior.totalSaidas);

      if (vDesp != null && vDesp >= cfg.alertaAltaDespesa) {
        final anterior = {
          for (final c in r.caixaAnterior.topDespesas) c.nome: c.valor,
        };

        CategoriaFluxo? culpada;
        var maior = 0.0;

        for (final c in r.caixa.topDespesas) {
          final diff = c.valor - (anterior[c.nome] ?? 0);

          if (diff > maior) {
            maior = diff;
            culpada = c;
          }
        }

        lista.add(AlertaRel(
          NivelAlerta.atencao,
          'As despesas subiram ${_pct(vDesp)}',
          culpada == null
              ? 'Compare as categorias na aba Fluxo de Caixa.'
              : 'O maior aumento foi em "${culpada.nome}" '
                  '(+${_r(maior)}).',
        ));
      }

      // ----- faturamento caiu -----
      final vRec = variacaoPct(r.entradas, r.caixaAnterior.totalEntradas);

      if (vRec != null && vRec <= -cfg.alertaQuedaReceita) {
        lista.add(AlertaRel(
          NivelAlerta.atencao,
          'O faturamento caiu ${_pct(vRec)}',
          'Entraram ${_r(r.entradas)}, contra '
              '${_r(r.caixaAnterior.totalEntradas)} antes. Veja se faltou '
              'serviço agendado ou se houve perda de clientes.',
        ));
      }
    }

    // ----- ponto de equilíbrio -----
    if (r.pontoEquilibrio > 0 && !r.caixa.semMovimento) {
      final pct = r.entradasMediaMensal / r.pontoEquilibrio * 100;

      if (pct < 100) {
        lista.add(AlertaRel(
          NivelAlerta.atencao,
          'Abaixo do ponto de equilíbrio',
          'Para cobrir as despesas é preciso faturar cerca de '
              '${_r(r.pontoEquilibrio)} por mês. Você está em '
              '${pct.toStringAsFixed(0)}% disso.',
        ));
      }
    }

    // ----- contas -----
    final vencidas = r.contas.where((c) => c.atrasada).toList();
    final hoje = DateTime.now();
    final limite =
        DateTime(hoje.year, hoje.month, hoje.day + cfg.alertaDiasVencimento);

    final semana = r.contas
        .where((c) => !c.atrasada && c.vencimento.isBefore(limite))
        .toList();

    if (vencidas.isNotEmpty) {
      final total = vencidas.fold<double>(0, (a, c) => a + c.valor);

      lista.add(AlertaRel(
        NivelAlerta.critico,
        '${vencidas.length} conta(s) vencida(s)',
        'Somam ${_r(total)}. Pague ou renegocie para evitar juros.',
      ));
    }

    if (semana.isNotEmpty) {
      final total = semana.fold<double>(0, (a, c) => a + c.valor);

      lista.add(AlertaRel(
        NivelAlerta.info,
        '${semana.length} conta(s) vencem nos próximos ${cfg.alertaDiasVencimento} dia(s)',
        'Total de ${_r(total)}. Garanta o caixa antes do vencimento.',
      ));
    }

    // ----- gastos aguardando aprovação -----
    if (r.gastosPendentes > 0) {
      lista.add(AlertaRel(
        NivelAlerta.info,
        'Gastos de técnicos aguardando aprovação',
        '${_r(r.gastosPendentes)} ainda não entraram nas despesas. '
            'Aprove ou rejeite para o resultado ficar correto.',
      ));
    }

    // ----- serviços com prejuízo -----
    for (final s in r.servicos) {
      if (s.qtd >= 2 && s.resultado < 0) {
        lista.add(AlertaRel(
          NivelAlerta.critico,
          'Serviço dando prejuízo: ${s.nome}',
          '${s.qtd} atendimentos geraram ${_r(s.receita)} e consumiram '
              '${_r(s.gastos)} em gastos. Reveja o preço ou o custo.',
        ));
      } else if (s.qtd >= 3 &&
          s.receita > 0 &&
          s.margem < cfg.alertaMargemServico) {
        lista.add(AlertaRel(
          NivelAlerta.atencao,
          'Margem baixa em ${s.nome}',
          'Sobra só ${s.margem.toStringAsFixed(0)}% do que entra neste serviço.',
        ));
      }
    }

    // ----- técnico com custo alto -----
    final comOs = r.tecnicos.where((t) => t.qtd >= 3).toList();

    if (comOs.length >= 2) {
      final mediaCusto = comOs.fold<double>(0, (a, t) => a + t.gastoPorOs) /
          comOs.length;

      if (mediaCusto > 0) {
        for (final t in comOs) {
          if (t.gastoPorOs > mediaCusto * (1 + cfg.alertaCustoTecnico / 100)) {
            lista.add(AlertaRel(
              NivelAlerta.atencao,
              '${t.nome}: custo por OS acima da média',
              'Gasta ${_r(t.gastoPorOs)} por atendimento contra média de '
                  '${_r(mediaCusto)}. Vale conversar sobre rotas e gastos.',
            ));
          }
        }
      }
    }

    // ----- perdas de atendimento -----
    if (r.totalOs >= 10 && r.taxaPerda >= cfg.alertaPerdaVisitas) {
      lista.add(AlertaRel(
        NivelAlerta.atencao,
        '${r.taxaPerda.toStringAsFixed(0)}% das visitas não viraram serviço',
        '${r.ausentes} com cliente ausente e ${r.canceladas} canceladas. '
            'Confirme o atendimento com o cliente na véspera.',
      ));
    }

    // ----- deslocamento -----
    if (r.kmTotal > 0 && r.gastosVeiculo > r.receitaDeslocamento * 1.2) {
      lista.add(AlertaRel(
        NivelAlerta.atencao,
        'O deslocamento não está se pagando',
        'Foram cobrados ${_r(r.receitaDeslocamento)} de deslocamento e '
            'gastos ${_r(r.gastosVeiculo)} com veículo e combustível. '
            'Revise a taxa de deslocamento.',
      ));
    }

    // ----- ticket médio -----
    final vTicket = variacaoPct(r.ticketMedio, r.ticketMedioAnt);

    if (vTicket != null && vTicket <= -15 && r.qtdConcluidas >= 5) {
      lista.add(AlertaRel(
        NivelAlerta.atencao,
        'O valor médio por serviço caiu ${_pct(vTicket)}',
        'Antes ${_r(r.ticketMedioAnt)}, agora ${_r(r.ticketMedio)}. '
            'Pode ser desconto demais ou mudança no tipo de serviço.',
      ));
    }

    // ----- dependência de um cliente -----
    if (r.clientes.length >= 2 && r.receitaOs > 0) {
      final top = r.clientes.first;
      final parte = top.receita / r.receitaOs * 100;

      if (parte >= cfg.alertaDependenciaCliente && r.qtdConcluidas >= 5) {
        lista.add(AlertaRel(
          NivelAlerta.atencao,
          'Muita dependência de um cliente',
          '${top.nome} responde por ${parte.toStringAsFixed(0)}% do '
              'faturamento das OS. Procure diversificar.',
        ));
      }
    }

    // ----- meta de lucro -----
    if (cfg.metaLucroMensal > 0) {
      final meta = r.metaLucroPeriodo;
      final pct = meta == 0 ? 0.0 : r.lucro / meta * 100;

      if (r.lucro >= meta) {
        lista.add(AlertaRel(
          NivelAlerta.positivo,
          'Meta de lucro batida',
          'Lucro de ${_r(r.lucro)} para uma meta de ${_r(meta)}.',
        ));
      } else if (r.periodoEmAndamento) {
        final proj = r.lucroProjetado;

        lista.add(AlertaRel(
          proj < meta * 0.9 ? NivelAlerta.atencao : NivelAlerta.info,
          'Faltam ${_r(meta - r.lucro)} para a meta',
          'Você está em ${pct.toStringAsFixed(0)}% da meta de ${_r(meta)}. '
              'No ritmo atual, deve fechar o período com ${_r(proj)}.',
        ));
      } else {
        lista.add(AlertaRel(
          NivelAlerta.atencao,
          'Meta de lucro não atingida',
          'Ficou em ${pct.toStringAsFixed(0)}% da meta de ${_r(meta)} '
              '(lucro de ${_r(r.lucro)}).',
        ));
      }
    }

    if (lista.isEmpty) {
      lista.add(const AlertaRel(
        NivelAlerta.positivo,
        'Tudo em ordem',
        'Nenhum ponto de atenção encontrado neste período.',
      ));
    }

    const ordem = {
      NivelAlerta.critico: 0,
      NivelAlerta.atencao: 1,
      NivelAlerta.info: 2,
      NivelAlerta.positivo: 3,
    };

    lista.sort((a, b) => ordem[a.nivel]!.compareTo(ordem[b.nivel]!));

    return lista;
  }
}
