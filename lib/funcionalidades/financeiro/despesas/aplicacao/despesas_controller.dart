
import 'package:flutter/foundation.dart';

import '../dados/despesas_repository.dart';
import '../dominio/modelos/despesa_model.dart';

class DespesasController extends ChangeNotifier {
  final DespesasRepository _repository = DespesasRepository();

  List<DespesaModel> _despesas = [];

  bool carregando = false;
  String? erro;

  DateTime dataReferencia = DateTime.now();

  String periodicidade = 'mensal';

  String categoriaSelecionada = 'Todas';
  String tecnicoSelecionado = 'Todos';
  String statusSelecionado = 'Todos';

  // ==========================================================
  // GETTERS
  // ==========================================================

  List<DespesaModel> get despesas => List.unmodifiable(_despesas);

  List<String> get categorias => [
        'Todas',
        ...CategoriasDespesas.todas,
        ..._categoriasExtras,
      ];

  List<String> get tecnicos => [
        'Todos',
        ..._tecnicosDisponiveis,
      ];

  List<String> get statusDisponiveis => const [
        'Todos',
        'Aprovado',
        'Pendente',
        'Rejeitado',
      ];

  List<String> get _categoriasExtras {
    final valores = _despesas
        .map((despesa) => despesa.categoria.trim())
        .where(
          (categoria) =>
              categoria.isNotEmpty &&
              !CategoriasDespesas.todas.any(
                (item) => item.toLowerCase() == categoria.toLowerCase(),
              ),
        )
        .toSet()
        .toList();

    valores.sort();
    return valores;
  }

  List<String> get _tecnicosDisponiveis {
    final valores = _despesas
        .map((despesa) => despesa.tecnicoNome.trim())
        .where((nome) => nome.isNotEmpty)
        .toSet()
        .toList();

    valores.sort();
    return valores;
  }

  // ==========================================================
  // INTERVALO DO PERÍODO
  // ==========================================================

  DateTime get dataInicial {
    switch (periodicidade) {
      case 'dia':
        return DateTime(
          dataReferencia.year,
          dataReferencia.month,
          dataReferencia.day,
        );

      case 'anual':
        return DateTime(dataReferencia.year, 1, 1);

      case 'mensal':
      default:
        return DateTime(
          dataReferencia.year,
          dataReferencia.month,
          1,
        );
    }
  }

  DateTime get dataFinalExclusiva {
    switch (periodicidade) {
      case 'dia':
        return dataInicial.add(const Duration(days: 1));

      case 'anual':
        return DateTime(dataReferencia.year + 1, 1, 1);

      case 'mensal':
      default:
        return DateTime(
          dataReferencia.year,
          dataReferencia.month + 1,
          1,
        );
    }
  }

  // ==========================================================
  // CARREGAR DESPESAS
  // ==========================================================

  Future<void> carregarDespesas() async {
    carregando = true;
    erro = null;
    notifyListeners();

    try {
      _despesas = await _repository.listarDespesas();
    } catch (e) {
      erro = 'Não foi possível carregar as despesas: $e';
    } finally {
      carregando = false;
      _validarFiltros();
      notifyListeners();
    }
  }

  // ==========================================================
  // VALIDAR FILTROS
  // ==========================================================

  void _validarFiltros() {
    if (categoriaSelecionada != 'Todas' &&
        !categorias.contains(categoriaSelecionada)) {
      categoriaSelecionada = 'Todas';
    }

    if (tecnicoSelecionado != 'Todos' &&
        !_tecnicosDisponiveis.contains(tecnicoSelecionado)) {
      tecnicoSelecionado = 'Todos';
    }
  }

  // ==========================================================
  // APLICAR FILTROS
  // ==========================================================

  List<DespesaModel> get despesasFiltradas {
    return _despesas.where((despesa) {
      final data = despesa.dataGasto;

      final dentroDoPeriodo =
          !data.isBefore(dataInicial) &&
          data.isBefore(dataFinalExclusiva);

      final categoriaValida =
          categoriaSelecionada == 'Todas' ||
          despesa.categoria.toLowerCase() ==
              categoriaSelecionada.toLowerCase();

      final tecnicoValido =
          tecnicoSelecionado == 'Todos' ||
          despesa.tecnicoNome == tecnicoSelecionado;

      final statusValido =
          statusSelecionado == 'Todos' ||
          despesa.status.toLowerCase() ==
              statusSelecionado.toLowerCase();

      return dentroDoPeriodo &&
          categoriaValida &&
          tecnicoValido &&
          statusValido;
    }).toList();
  }

  // ==========================================================
  // DESPESAS DO PERÍODO
  // Respeita período, categoria e técnico.
  // Não depende do filtro de status.
  // ==========================================================

  List<DespesaModel> get despesasDoPeriodo {
    return _despesas.where((despesa) {
      final data = despesa.dataGasto;

      final dentroDoPeriodo =
          !data.isBefore(dataInicial) &&
          data.isBefore(dataFinalExclusiva);

      final categoriaValida =
          categoriaSelecionada == 'Todas' ||
          despesa.categoria.toLowerCase() ==
              categoriaSelecionada.toLowerCase();

      final tecnicoValido =
          tecnicoSelecionado == 'Todos' ||
          despesa.tecnicoNome == tecnicoSelecionado;

      return dentroDoPeriodo && categoriaValida && tecnicoValido;
    }).toList();
  }

  // ==========================================================
  // TOTAIS
  // ==========================================================

  double get totalAprovado =>
      _somarPorStatus(despesasDoPeriodo, 'aprovado');

  double get totalPendente =>
      _somarPorStatus(despesasDoPeriodo, 'pendente');

  double get totalRejeitado =>
      _somarPorStatus(despesasDoPeriodo, 'rejeitado');

  // Total efetivo: somente despesas aprovadas.
  double get totalGeral => totalAprovado;

  int get quantidadeAprovada =>
      despesasDoPeriodo.where((d) => d.aprovado).length;

  int get quantidadePendente =>
      despesasDoPeriodo.where((d) => d.pendente).length;

  int get quantidadeRejeitada =>
      despesasDoPeriodo.where((d) => d.rejeitado).length;

  double _somarPorStatus(
    List<DespesaModel> lista,
    String status,
  ) {
    return lista
        .where((despesa) => despesa.status.toLowerCase() == status)
        .fold<double>(
          0,
          (total, despesa) => total + despesa.valor,
        );
  }

  // ==========================================================
  // PERIODICIDADE
  // ==========================================================

  void selecionarPeriodicidade(String novaPeriodicidade) {
    if (!['dia', 'mensal', 'anual'].contains(novaPeriodicidade)) {
      return;
    }

    periodicidade = novaPeriodicidade;
    notifyListeners();
  }

  // ==========================================================
  // DATA
  // ==========================================================

  void selecionarData(DateTime novaData) {
    dataReferencia = novaData;
    notifyListeners();
  }

  void selecionarMes(int mes) {
    if (mes < 1 || mes > 12) return;

    dataReferencia = DateTime(
      dataReferencia.year,
      mes,
      1,
    );

    periodicidade = 'mensal';
    notifyListeners();
  }

  void selecionarAno(int ano) {
    dataReferencia = DateTime(
      ano,
      dataReferencia.month,
      dataReferencia.day,
    );

    notifyListeners();
  }

  // ==========================================================
  // CATEGORIA
  // ==========================================================

  void selecionarCategoria(String? categoria) {
    if (categoria == null) return;

    categoriaSelecionada = categoria;
    notifyListeners();
  }

  // ==========================================================
  // TÉCNICO
  // ==========================================================

  void selecionarTecnico(String? tecnico) {
    if (tecnico == null) return;

    tecnicoSelecionado = tecnico;
    notifyListeners();
  }

  // ==========================================================
  // STATUS
  // ==========================================================

  void selecionarStatus(String? status) {
    if (status == null) return;

    statusSelecionado = status;
    notifyListeners();
  }

  // ==========================================================
  // LIMPAR FILTROS
  // ==========================================================

  void limparFiltros() {
    dataReferencia = DateTime.now();
    periodicidade = 'mensal';
    categoriaSelecionada = 'Todas';
    tecnicoSelecionado = 'Todos';
    statusSelecionado = 'Todos';

    notifyListeners();
  }

  // ==========================================================
  // ATUALIZAR
  // ==========================================================

  Future<void> atualizar() async {
    await carregarDespesas();
  }

  // ==========================================================
  // DESCRIÇÃO DO PERÍODO
  // ==========================================================

  String get descricaoPeriodo {
    switch (periodicidade) {
      case 'dia':
        return '${dataReferencia.day.toString().padLeft(2, '0')}/'
            '${dataReferencia.month.toString().padLeft(2, '0')}/'
            '${dataReferencia.year}';

      case 'anual':
        return 'Ano ${dataReferencia.year}';

      case 'mensal':
      default:
        return '${_nomeMes(dataReferencia.month)} '
            '${dataReferencia.year}';
    }
  }

  String _nomeMes(int mes) {
    const meses = [
      'Janeiro',
      'Fevereiro',
      'Março',
      'Abril',
      'Maio',
      'Junho',
      'Julho',
      'Agosto',
      'Setembro',
      'Outubro',
      'Novembro',
      'Dezembro',
    ];

    return meses[mes - 1];
  }
}
