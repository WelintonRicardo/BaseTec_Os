
import 'package:flutter/foundation.dart';

import '../dados/modelos/conta_recorrente_model.dart';
import '../dados/modelos/pagamento_recorrente_model.dart';
import '../dados/repositorios/contas_recorrentes_repository.dart';

enum FiltroFrequenciaConta {
  todas,
  semanal,
  quinzenal,
  mensal,
  anual,
  recorrente,
}

class ContasRecorrentesController extends ChangeNotifier {
  final ContasRecorrentesRepository _repository;

  ContasRecorrentesController({ContasRecorrentesRepository? repository})
    : _repository = repository ?? ContasRecorrentesRepository();

  List<ContaRecorrenteModel> _contas = [];

  bool _carregando = false;
  String? _erro;
  String _pesquisa = '';

  FiltroFrequenciaConta _filtroFrequencia = FiltroFrequenciaConta.todas;

  List<ContaRecorrenteModel> get contas => _contas;

  bool get carregando => _carregando;

  String? get erro => _erro;

  FiltroFrequenciaConta get filtroFrequencia => _filtroFrequencia;

  // ==========================================================
  // PESQUISA E FILTROS
  // ==========================================================

  void definirPesquisa(String valor) {
    _pesquisa = valor.trim().toLowerCase();
    notifyListeners();
  }

  void definirFiltro(FiltroFrequenciaConta filtro) {
    _filtroFrequencia = filtro;
    notifyListeners();
  }

  // ==========================================================
  // CARREGAR CONTAS
  // ==========================================================

  Future<void> carregarContas() async {
    _carregando = true;
    _erro = null;
    notifyListeners();

    try {
      _contas = await _repository.listarContas();
      _ordenarContas();
    } catch (e) {
      _erro = e.toString();
    } finally {
      _carregando = false;
      notifyListeners();
    }
  }

  // ==========================================================
  // CADASTRAR CONTA
  // ==========================================================

  Future<int> cadastrarConta(ContaRecorrenteModel conta) async {
    _erro = null;
    _carregando = true;
    notifyListeners();

    try {
      final ocorrenciasCriadas = await _repository.cadastrarConta(conta);

      await carregarContas();

      return ocorrenciasCriadas;
    } catch (e) {
      _erro = e.toString();
      rethrow;
    } finally {
      _carregando = false;
      notifyListeners();
    }
  }

  // ==========================================================
  // LISTAR VENCIMENTOS
  // ==========================================================

  Future<List<PagamentoRecorrenteModel>> listarPagamentos(
    String contaRecorrenteId,
  ) async {
    _erro = null;

    try {
      return await _repository.listarPagamentos(contaRecorrenteId);
    } catch (e) {
      _erro = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  // ==========================================================
  // LISTAR HISTÓRICO DE UM VENCIMENTO
  // ==========================================================

  Future<List<Map<String, dynamic>>> listarHistorico(String pagamentoId) async {
    _erro = null;

    try {
      return await _repository.listarHistorico(pagamentoId);
    } catch (e) {
      _erro = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  // ==========================================================
  // REGISTRAR PAGAMENTO
  // ==========================================================

  Future<void> registrarPagamento({
    required String pagamentoId,
    required double valor,
    String? formaPagamento,
    String? observacoes,
  }) async {
    _erro = null;
    _carregando = true;
    notifyListeners();

    try {
      await _repository.registrarPagamento(
        pagamentoId: pagamentoId,
        valor: valor,
        formaPagamento: formaPagamento,
        observacoes: observacoes,
      );

      await carregarContas();
    } catch (e) {
      _erro = e.toString();
      rethrow;
    } finally {
      _carregando = false;
      notifyListeners();
    }
  }

  // ==========================================================
  // ESTORNAR (DESFAZER) PAGAMENTO
  // ==========================================================

  Future<void> estornarPagamento(String movimentacaoId) async {
    _erro = null;
    _carregando = true;
    notifyListeners();

    try {
      await _repository.estornarPagamento(movimentacaoId);

      await carregarContas();
    } catch (e) {
      _erro = e.toString();
      rethrow;
    } finally {
      _carregando = false;
      notifyListeners();
    }
  }

  // ==========================================================
  // EDITAR CONTA RECORRENTE
  // ==========================================================

  Future<int> editarContaRecorrente(
    ContaRecorrenteModel conta,
  ) async {
    _erro = null;
    _carregando = true;
    notifyListeners();

    try {
      final vencimentosAtualizados =
          await _repository.atualizarContaRecorrente(conta);

      await carregarContas();

      return vencimentosAtualizados;
    } catch (e) {
      _erro = e.toString();
      notifyListeners();
      rethrow;
    } finally {
      _carregando = false;
      notifyListeners();
    }
  }

  // ==========================================================
  // EDITAR CONTA - MÉTODO ANTIGO
  // ==========================================================

  Future<void> atualizarConta(
    String id,
    Map<String, dynamic> dados,
  ) async {
    _erro = null;

    try {
      await _repository.atualizarConta(id, dados);
      await carregarContas();
    } catch (e) {
      _erro = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  // ==========================================================
  // DESATIVAR CONTA
  // ==========================================================

  Future<void> desativarConta(String id) async {
    _erro = null;

    try {
      await _repository.desativarConta(id);
      await carregarContas();
    } catch (e) {
      _erro = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  // ==========================================================
  // EXCLUIR CONTA RECORRENTE
  // ==========================================================

  Future<void> excluirContaRecorrente(String id) async {
    _erro = null;

    try {
      await _repository.excluirContaRecorrente(id);
      await carregarContas();
    } catch (e) {
      _erro = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  // ==========================================================
  // CONTAS FILTRADAS
  // ==========================================================

  List<ContaRecorrenteModel> get contasFiltradas {
    final hoje = _somenteData(DateTime.now());

    final resultado = _contas.where((conta) {
      final frequencia = conta.frequencia.toLowerCase();

      final correspondeFrequencia = switch (_filtroFrequencia) {
        FiltroFrequenciaConta.todas => true,
        FiltroFrequenciaConta.semanal => frequencia == 'semanal',
        FiltroFrequenciaConta.quinzenal => frequencia == 'quinzenal',
        FiltroFrequenciaConta.mensal => frequencia == 'mensal',
        FiltroFrequenciaConta.anual => frequencia == 'anual',
        FiltroFrequenciaConta.recorrente => frequencia == 'recorrente',
      };

      final correspondePesquisa =
          conta.nome.toLowerCase().contains(_pesquisa) ||
          conta.categoria.toLowerCase().contains(_pesquisa);

      return correspondeFrequencia && correspondePesquisa;
    }).toList();

    resultado.sort((a, b) {
      final prioridadeA = _prioridade(a, hoje);
      final prioridadeB = _prioridade(b, hoje);

      if (prioridadeA != prioridadeB) {
        return prioridadeA.compareTo(prioridadeB);
      }

      return _somenteData(
        a.proximoVencimento,
      ).compareTo(_somenteData(b.proximoVencimento));
    });

    return resultado;
  }

  // ==========================================================
  // PRIORIDADE
  // ==========================================================

  int prioridadeDaConta(ContaRecorrenteModel conta) {
    return _prioridade(conta, _somenteData(DateTime.now()));
  }

  int _prioridade(ContaRecorrenteModel conta, DateTime hoje) {
    final vencimento = _somenteData(conta.proximoVencimento);

    if (vencimento.isBefore(hoje)) return 1;

    final diferenca = vencimento.difference(hoje).inDays;

    if (diferenca <= 3) return 2;

    return 3;
  }

  DateTime _somenteData(DateTime data) {
    return DateTime(data.year, data.month, data.day);
  }

  void _ordenarContas() {
    final hoje = _somenteData(DateTime.now());

    _contas.sort((a, b) {
      final prioridadeA = _prioridade(a, hoje);
      final prioridadeB = _prioridade(b, hoje);

      if (prioridadeA != prioridadeB) {
        return prioridadeA.compareTo(prioridadeB);
      }

      return _somenteData(
        a.proximoVencimento,
      ).compareTo(_somenteData(b.proximoVencimento));
    });
  }

  // ==========================================================
  // INDICADORES
  // ==========================================================

  int get quantidadeAtrasadas =>
      _contas.where((conta) => prioridadeDaConta(conta) == 1).length;

  int get quantidadeProximas =>
      _contas.where((conta) => prioridadeDaConta(conta) == 2).length;

  double get totalCadastrado =>
      _contas.fold(0, (total, conta) => total + conta.valor);

  int get quantidadeContas => _contas.length;
}
