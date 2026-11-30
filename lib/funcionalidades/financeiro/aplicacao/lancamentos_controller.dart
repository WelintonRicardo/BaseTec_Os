
import 'package:flutter/foundation.dart';

import '../dados/repositorios/financeiro_repository.dart';
import '../dominio/modelos/lancamento_model.dart';

class LancamentosController {
  // =========================================================
  // SINGLETON
  // =========================================================

  static final LancamentosController _instance =
      LancamentosController._internal();

  factory LancamentosController() => _instance;

  LancamentosController._internal()
      : _repository = FinanceiroRepository();

  final FinanceiroRepository _repository;

  final List<LancamentoModel> _lancamentos = [];

  // Guarda a origem real de cada lançamento.
  final Map<String, String> _origensPorId = {};

  bool carregando = false;

  List<LancamentoModel> get lancamentos =>
      List.unmodifiable(_lancamentos);

  // =========================================================
  // CONVERSORES
  // =========================================================

  double _converterValor(dynamic valor) {
    if (valor == null) return 0;

    if (valor is num) return valor.toDouble();

    var texto = valor.toString().trim();

    if (texto.isEmpty) return 0;

    if (texto.contains(',')) {
      texto = texto.replaceAll('.', '').replaceAll(',', '.');
    }

    return double.tryParse(texto) ?? 0;
  }

  DateTime _converterData(dynamic valor) {
    if (valor == null) return DateTime.now();

    return DateTime.tryParse(valor.toString()) ??
        DateTime.now();
  }

  StatusLancamento _converterStatus(dynamic valor) {
    final status = valor?.toString().toLowerCase().trim();

    switch (status) {
      case 'pago':
      case 'recebido':
      case 'concluido':
      case 'concluído':
        return StatusLancamento.pago;

      case 'vencido':
      case 'atrasado':
        return StatusLancamento.vencido;

      case 'cancelado':
      case 'cancelada':
        return StatusLancamento.cancelado;

      case 'pendente':
      case 'aberto':
      case 'aguardando':
      default:
        return StatusLancamento.pendente;
    }
  }

  // =========================================================
  // CARREGAR TODAS AS FONTES FINANCEIRAS
  // =========================================================

  Future<void> carregarLancamentos() async {
    if (carregando) return;

    carregando = true;

    try {
      // Busca as duas fontes.
      final dadosFinanceiros =
          await _repository.listarLancamentos();

      final gastosTecnicos =
          await _repository.listarTodosGastosTecnicos();

      final novosLancamentos = <LancamentoModel>[];
      final novasOrigens = <String, String>{};

      // =====================================================
      // 1. LANÇAMENTOS DO FINANCEIRO
      // =====================================================

      for (final registro in dadosFinanceiros) {
        try {
          final mapa = Map<String, dynamic>.from(registro);

          final origem =
              mapa['origem']?.toString().toLowerCase() ??
                  'financeiro';

          mapa['id'] = mapa['id']?.toString() ?? '';

          if (mapa['id'].toString().isEmpty) {
            continue;
          }

          mapa['titulo'] =
              mapa['titulo']?.toString() ?? '';

          mapa['categoria'] =
              mapa['categoria']?.toString() ?? 'Geral';

          mapa['valor'] = _converterValor(mapa['valor']);

          final tipo = mapa['tipo']?.toString().toLowerCase();

          mapa['tipo'] =
              tipo == 'receita' ? 'receita' : 'despesa';

          mapa['status'] =
              _converterStatus(mapa['status']).name;

          mapa['data_lancamento'] ??=
              DateTime.now().toIso8601String();

          mapa['forma_pagamento'] =
              mapa['forma_pagamento']?.toString();

          mapa['recorrente'] = mapa['recorrente'] == true;

          mapa['gerado_automaticamente'] =
              origem != 'manual' && origem != 'financeiro';

          // Preserva a origem da OS.
          mapa['origem_automacao'] = origem;

          // Compatibilidade com o relacionamento da OS.
          mapa['ordem_servico_id'] ??= mapa['origem_id'];

          final lancamento = LancamentoModel.fromMap(mapa);

          novosLancamentos.add(lancamento);
          novasOrigens[lancamento.id] = origem;
        } catch (e, stackTrace) {
          debugPrint(
            'ERRO AO CONVERTER LANÇAMENTO '
            '${registro['id']}: $e',
          );
          debugPrint('$stackTrace');
        }
      }

      // =====================================================
      // 2. GASTOS DOS TÉCNICOS
      // =====================================================

      for (final registro in gastosTecnicos) {
        try {
          final mapa = Map<String, dynamic>.from(registro);

          final idOriginal = mapa['id']?.toString() ?? '';

          if (idOriginal.isEmpty) continue;

          // Prefixo evita colisão com IDs do financeiro.
          final id = 'gasto_tecnico_$idOriginal';

          final descricao =
              mapa['descricao']?.toString() ?? 'Gasto técnico';

          final data = _converterData(mapa['data_gasto']);

          final lancamento = LancamentoModel(
            id: id,
            titulo: descricao,
            descricao: descricao,
            valor: _converterValor(mapa['valor']),
            tipo: TipoLancamento.despesa,
            categoria:
                mapa['categoria']?.toString() ?? 'Gastos técnicos',
            dataLancamento: data,
            status: _converterStatus(mapa['status']),
            formaPagamento:
                mapa['forma_pagamento']?.toString(),
            recorrente: false,
            geradoAutomaticamente: true,
            origemAutomacao: 'gastos_tecnicos',
            tecnicoId: mapa['tecnico_id']?.toString(),
            ordemServicoId:
                mapa['ordem_servico_id']?.toString(),
          );

          novosLancamentos.add(lancamento);
          novasOrigens[id] = 'gastos_tecnicos';
        } catch (e, stackTrace) {
          debugPrint(
            'ERRO AO CONVERTER GASTO TÉCNICO '
            '${registro['id']}: $e',
          );
          debugPrint('$stackTrace');
        }
      }

      // =====================================================
      // 3. ORDENAR TUDO POR DATA
      // =====================================================

      novosLancamentos.sort(
        (a, b) => b.dataLancamento.compareTo(a.dataLancamento),
      );

      // Substitui a lista somente após carregar as fontes.
      _lancamentos
        ..clear()
        ..addAll(novosLancamentos);

      _origensPorId
        ..clear()
        ..addAll(novasOrigens);

      debugPrint('========== EXTRATO GERAL ==========');
      debugPrint(
        'LANÇAMENTOS FINANCEIROS: ${dadosFinanceiros.length}',
      );
      debugPrint(
        'GASTOS DOS TÉCNICOS: ${gastosTecnicos.length}',
      );
      debugPrint(
        'TOTAL NA TELA: ${_lancamentos.length}',
      );
      debugPrint('===================================');
    } catch (e, stackTrace) {
      debugPrint('ERRO AO BUSCAR LANÇAMENTOS: $e');
      debugPrint('$stackTrace');

      rethrow;
    } finally {
      carregando = false;
    }
  }

  // =========================================================
  // CADASTRAR LANÇAMENTO
  // =========================================================

  Future<void> adicionarLancamento(
    LancamentoModel lancamento,
  ) async {
    try {
      await _repository.inserirLancamento(
        titulo: lancamento.titulo,
        categoria: lancamento.categoria,
        valor: lancamento.valor,
        tipo: lancamento.tipo.name,
        status: lancamento.status.name,
        formaPagamento: lancamento.formaPagamento ?? '',
        recorrente: lancamento.recorrente,
        descricao: lancamento.descricao,
        observacoes: lancamento.observacoes,
        dataLancamento: lancamento.dataLancamento,
      );

      await carregarLancamentos();
    } catch (e) {
      debugPrint('ERRO AO ADICIONAR LANÇAMENTO: $e');
      rethrow;
    }
  }

  // =========================================================
  // EDITAR LANÇAMENTO
  // =========================================================

  Future<void> atualizarLancamento(
    LancamentoModel lancamento,
  ) async {
    try {
      _verificarLancamentoManual(lancamento.id);

      await _repository.atualizarLancamento(
        id: lancamento.id,
        titulo: lancamento.titulo,
        categoria: lancamento.categoria,
        valor: lancamento.valor,
        tipo: lancamento.tipo.name,
        status: lancamento.status.name,
        formaPagamento: lancamento.formaPagamento ?? '',
        recorrente: lancamento.recorrente,
        descricao: lancamento.descricao,
        observacoes: lancamento.observacoes,
        dataLancamento: lancamento.dataLancamento,
      );

      await carregarLancamentos();
    } catch (e) {
      debugPrint('ERRO AO ATUALIZAR LANÇAMENTO: $e');
      rethrow;
    }
  }

  // =========================================================
  // EXCLUIR LANÇAMENTO
  // =========================================================

  Future<void> removerLancamento(String id) async {
    try {
      _verificarLancamentoManual(id);

      await _repository.excluirLancamento(id);

      await carregarLancamentos();
    } catch (e) {
      debugPrint('ERRO AO EXCLUIR LANÇAMENTO: $e');
      rethrow;
    }
  }

  // =========================================================
  // PROTEGER LANÇAMENTOS AUTOMÁTICOS
  // =========================================================

  void _verificarLancamentoManual(String id) {
    final origem = _origensPorId[id];

    if (origem == null) {
      throw Exception(
        'Lançamento não encontrado. Atualize a lista e tente novamente.',
      );
    }

    if (origem != 'manual' && origem != 'financeiro') {
      throw Exception(
        'Este lançamento pertence a uma origem automática '
        'e não pode ser alterado ou excluído por esta tela.',
      );
    }
  }

  // =========================================================
  // BUSCAR POR ID
  // =========================================================

  LancamentoModel? buscarPorId(String id) {
    for (final item in _lancamentos) {
      if (item.id == id) return item;
    }

    return null;
  }

  // =========================================================
  // BUSCAR POR CATEGORIA
  // =========================================================

  List<LancamentoModel> buscarPorCategoria(String categoria) {
    return _lancamentos.where((item) {
      return item.categoria.toLowerCase() ==
          categoria.toLowerCase();
    }).toList();
  }

  // =========================================================
  // BUSCAR POR STATUS
  // =========================================================

  List<LancamentoModel> buscarPorStatus(
    StatusLancamento status,
  ) {
    return _lancamentos.where((item) {
      return item.status == status;
    }).toList();
  }

  // =========================================================
  // RECEITAS
  // =========================================================

  List<LancamentoModel> buscarReceitas() {
    return _lancamentos.where((item) {
      return item.tipo == TipoLancamento.receita;
    }).toList();
  }

  // =========================================================
  // DESPESAS
  // =========================================================

  List<LancamentoModel> buscarDespesas() {
    return _lancamentos.where((item) {
      return item.tipo == TipoLancamento.despesa;
    }).toList();
  }

  // =========================================================
  // RECORRENTES
  // =========================================================

  List<LancamentoModel> buscarRecorrentes() {
    return _lancamentos.where((item) {
      return item.recorrente;
    }).toList();
  }

  // =========================================================
  // TOTAIS
  // =========================================================

  double get totalReceitas {
    return buscarReceitas().fold(
      0,
      (total, item) => total + item.valor,
    );
  }

  double get totalDespesas {
    return buscarDespesas().fold(
      0,
      (total, item) => total + item.valor,
    );
  }

  double get saldoAtual => totalReceitas - totalDespesas;

  double get totalPendente {
    return _lancamentos
        .where((item) => item.status == StatusLancamento.pendente)
        .fold(0, (total, item) => total + item.valor);
  }

  double get totalVencido {
    return _lancamentos
        .where((item) => item.status == StatusLancamento.vencido)
        .fold(0, (total, item) => total + item.valor);
  }

  // =========================================================
  // AGRUPAR POR CATEGORIA
  // =========================================================

  Map<String, double> agruparPorCategoria() {
    final mapa = <String, double>{};

    for (final item in _lancamentos) {
      mapa[item.categoria] =
          (mapa[item.categoria] ?? 0) + item.valor;
    }

    return mapa;
  }

  // =========================================================
  // AGRUPAR POR MÊS
  // =========================================================

  Map<int, double> agruparPorMes({
    required bool receitas,
  }) {
    final mapa = <int, double>{};

    final lista = receitas
        ? buscarReceitas()
        : buscarDespesas();

    for (final item in lista) {
      final mes = item.dataLancamento.month;
      mapa[mes] = (mapa[mes] ?? 0) + item.valor;
    }

    return mapa;
  }

  // =========================================================
  // FILTRAR POR PERÍODO
  // =========================================================

  List<LancamentoModel> filtrarPorPeriodo({
    required DateTime inicio,
    required DateTime fim,
  }) {
    return _lancamentos.where((item) {
      return !item.dataLancamento.isBefore(inicio) &&
          item.dataLancamento.isBefore(fim);
    }).toList();
  }

  // =========================================================
  // INDICADORES
  // =========================================================

  double get percentualDespesas {
    if (totalReceitas <= 0) return 0;

    return (totalDespesas / totalReceitas) * 100;
  }

  double get percentualLucro {
    if (totalReceitas <= 0) return 0;

    return (saldoAtual / totalReceitas) * 100;
  }

  // =========================================================
  // DETECTAR CONTAS VENCIDAS
  // =========================================================

  List<LancamentoModel> detectarContasVencidas() {
    final agora = DateTime.now();

    return _lancamentos.where((item) {
      if (item.dataVencimento == null) return false;

      return item.status != StatusLancamento.pago &&
          item.status != StatusLancamento.cancelado &&
          item.dataVencimento!.isBefore(agora);
    }).toList();
  }

  // =========================================================
  // DETECTAR LANÇAMENTOS AUTOMÁTICOS
  // =========================================================

  List<LancamentoModel> detectarLancamentosAutomaticos() {
    return _lancamentos.where((item) {
      return item.geradoAutomaticamente;
    }).toList();
  }

  // =========================================================
  // COMPATIBILIDADE TEMPORÁRIA
  // =========================================================

  @Deprecated('Utilize carregarLancamentos()')
  void carregarDadosMock() {
    // Dados fictícios removidos.
  }
}
