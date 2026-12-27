import 'package:flutter/foundation.dart';

import '../dados/receitas_repository.dart';
import '../dominio/modelos/resumo_receitas_model.dart';
import '../dominio/modelos/desempenho_tecnico_receita_model.dart';

class ReceitasController extends ChangeNotifier {
  ReceitasController({ReceitasRepository? repository})
    : _repository = repository ?? ReceitasRepository() {
    final hoje = DateTime.now();
    dataReferencia = DateTime(hoje.year, hoje.month, 1);
    dataInicio = DateTime(hoje.year, hoje.month, 1);
    dataFim = DateTime(hoje.year, hoje.month, hoje.day);
  }

  final ReceitasRepository _repository;

  ResumoReceitasModel resumo = const ResumoReceitasModel();

  bool carregando = false;
  String? erro;

  // ==========================================================
  // FILTRO GLOBAL
  // ==========================================================

  String periodicidade = 'mensal';

  late DateTime dataReferencia;

  /// Modo 'dia': período livre, de [dataInicio] até [dataFim] (inclusive).
  late DateTime dataInicio;
  late DateTime dataFim;

  int get anoSelecionado => dataReferencia.year;

  int get mesSelecionado => dataReferencia.month;

  DateTime get periodoAnterior {
    if (periodicidade == 'dia') return _intervaloAnterior.ini;

    if (periodicidade == 'anual') {
      return DateTime(dataReferencia.year - 1, 1, 1);
    }

    return DateTime(dataReferencia.year, dataReferencia.month - 1, 1);
  }

  static String _dma(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';

  String get descricaoPeriodo {
    if (periodicidade == 'dia') {
      return dataInicio == dataFim
          ? _dma(dataInicio)
          : '${_dma(dataInicio)} a ${_dma(dataFim)}';
    }

    if (periodicidade == 'anual') {
      return dataReferencia.year.toString();
    }

    return _nomeMes(dataReferencia.month) + ' ${dataReferencia.year}';
  }

  String get descricaoPeriodoAnterior {
    if (periodicidade == 'dia') {
      final a = _intervaloAnterior;
      final ultimo = DateTime(a.fim.year, a.fim.month, a.fim.day - 1);

      return a.ini == ultimo
          ? _dma(a.ini)
          : '${_dma(a.ini)} a ${_dma(ultimo)}';
    }

    if (periodicidade == 'anual') {
      return periodoAnterior.year.toString();
    }

    return _nomeMes(periodoAnterior.month) + ' ${periodoAnterior.year}';
  }

  // ==========================================================
  // INDICADORES ANUAIS
  // ==========================================================

  double faturamentoAnoAtual = 0;
  double recebimentosAnoAtual = 0;

  // ==========================================================
  // DESEMPENHO POR TÉCNICO
  // ==========================================================

  List<DesempenhoTecnicoReceitaModel> desempenhoPorTecnico = [];

  // ==========================================================
  // CACHE DOS DADOS
  // ==========================================================

  List<Map<String, dynamic>> _ordensConcluidas = [];
  List<Map<String, dynamic>> _recebimentosOS = [];
  List<Map<String, dynamic>> _receitasManuais = [];

  bool _dadosCarregados = false;

  // ==========================================================
  // CONVERSÃO DE VALORES
  // ==========================================================

  double _valor(dynamic valor) {
    return _repository.converterValor(valor);
  }

  // ==========================================================
  // CONVERSÃO DE LISTAS
  // ==========================================================

  List<Map<String, dynamic>> _lista(
    Map<String, List<Map<String, dynamic>>> dados,
    String chave,
  ) {
    return dados[chave] ?? [];
  }

  // ==========================================================
  // NORMALIZAR STATUS
  // ==========================================================

  String _status(dynamic valor) {
    return valor?.toString().toLowerCase().trim() ?? '';
  }

  bool _estaRecebido(String status) {
    return ['pago', 'recebido', 'concluido', 'concluído'].contains(status);
  }

  bool _estaCancelado(String status) {
    return ['cancelado', 'cancelada'].contains(status);
  }

  // ==========================================================
  // CONVERTER DATA
  // ==========================================================

  DateTime? _converterData(dynamic valor) {
    if (valor == null) return null;

    return DateTime.tryParse(valor.toString())?.toLocal();
  }

  // ==========================================================
  // INTERVALOS DO PERÍODO (início inclusivo, fim exclusivo)
  // ==========================================================

  ({DateTime ini, DateTime fim}) get _intervaloAtual {
    if (periodicidade == 'anual') {
      return (
        ini: DateTime(dataReferencia.year, 1, 1),
        fim: DateTime(dataReferencia.year + 1, 1, 1),
      );
    }

    if (periodicidade == 'dia') {
      return (
        ini: DateTime(dataInicio.year, dataInicio.month, dataInicio.day),
        fim: DateTime(dataFim.year, dataFim.month, dataFim.day + 1),
      );
    }

    return (
      ini: DateTime(dataReferencia.year, dataReferencia.month, 1),
      fim: DateTime(dataReferencia.year, dataReferencia.month + 1, 1),
    );
  }

  /// Período anterior equivalente: mês anterior, ano anterior ou, no modo
  /// 'dia', o mesmo número de dias imediatamente antes do início.
  ({DateTime ini, DateTime fim}) get _intervaloAnterior {
    final atual = _intervaloAtual;

    if (periodicidade == 'anual') {
      return (
        ini: DateTime(atual.ini.year - 1, 1, 1),
        fim: DateTime(atual.ini.year, 1, 1),
      );
    }

    if (periodicidade == 'dia') {
      final dias = atual.fim.difference(atual.ini).inDays;

      return (
        ini: DateTime(atual.ini.year, atual.ini.month, atual.ini.day - dias),
        fim: atual.ini,
      );
    }

    return (
      ini: DateTime(atual.ini.year, atual.ini.month - 1, 1),
      fim: atual.ini,
    );
  }

  bool _entre(DateTime? data, ({DateTime ini, DateTime fim}) intervalo) {
    if (data == null) return false;

    return !data.isBefore(intervalo.ini) && data.isBefore(intervalo.fim);
  }

  // ==========================================================
  // IDENTIFICAR TÉCNICO
  // ==========================================================

  String _identificadorTecnico(Map<String, dynamic> os) {
    final id = os['tecnico_id']?.toString().trim();

    if (id != null && id.isNotEmpty) {
      return id;
    }

    final nome = os['tecnico']?.toString().trim();

    if (nome != null && nome.isNotEmpty) {
      return 'sem_id:${nome.toLowerCase()}';
    }

    return 'sem_tecnico';
  }

  String _nomeTecnico(Map<String, dynamic> os) {
    final nomeOficial = os['nome_tecnico']?.toString().trim();

    if (nomeOficial != null && nomeOficial.isNotEmpty) {
      return nomeOficial;
    }

    final nome = os['tecnico']?.toString().trim();

    if (nome != null && nome.isNotEmpty) {
      return nome;
    }

    return 'Técnico não identificado';
  }

  // ==========================================================
  // SELECIONAR PERIODICIDADE E REFERÊNCIA
  // ==========================================================

  void selecionarPeriodo({
    required String novaPeriodicidade,
    required DateTime novaReferencia,
  }) {
    if (novaPeriodicidade != 'mensal' && novaPeriodicidade != 'anual') {
      return;
    }

    periodicidade = novaPeriodicidade;

    dataReferencia = novaPeriodicidade == 'anual'
        ? DateTime(novaReferencia.year, 1, 1)
        : DateTime(novaReferencia.year, novaReferencia.month, 1);

    if (_dadosCarregados) {
      _recalcularIndicadores();
      notifyListeners();
    }
  }

  // ==========================================================
  // PERÍODO LIVRE (DE X DATA A X DATA)
  // ==========================================================

  void selecionarIntervalo({required DateTime inicio, required DateTime fim}) {
    var i = DateTime(inicio.year, inicio.month, inicio.day);
    var f = DateTime(fim.year, fim.month, fim.day);

    if (f.isBefore(i)) {
      final troca = i;
      i = f;
      f = troca;
    }

    periodicidade = 'dia';
    dataInicio = i;
    dataFim = f;
    dataReferencia = DateTime(i.year, i.month, 1);

    if (_dadosCarregados) {
      _recalcularIndicadores();
      notifyListeners();
    }
  }

  // ==========================================================
  // CARREGAR RECEITAS
  // ==========================================================

  Future<void> carregarReceitas() async {
    if (carregando) return;

    carregando = true;
    erro = null;
    notifyListeners();

    try {
      final dados = await _repository.carregarDadosReceitas();

      _ordensConcluidas = _lista(dados, 'ordens_concluidas');

      _recebimentosOS = _lista(dados, 'recebimentos_os');

      _receitasManuais = _lista(dados, 'receitas_manuais');

      _dadosCarregados = true;

      _recalcularIndicadores();
    } catch (e, stackTrace) {
      erro = e.toString();

      debugPrint('ERRO AO CARREGAR RECEITAS: $e');
      debugPrint('$stackTrace');
    } finally {
      carregando = false;
      notifyListeners();
    }
  }

  // ==========================================================
  // RECALCULAR TODOS OS INDICADORES DO PERÍODO
  // ==========================================================

  void _recalcularIndicadores() {
    final referenciaAtual = dataReferencia;
    final intervaloAtual = _intervaloAtual;
    final intervaloAnterior = _intervaloAnterior;

    // ========================================================
    // ACUMULADORES DE FATURAMENTO
    // ========================================================

    double faturamentoPeriodo = 0;
    double faturamentoAnterior = 0;

    int quantidadeOSPeriodo = 0;
    int quantidadeOSAnterior = 0;

    // Indicador anual da referência selecionada.
    double faturamentoAnual = 0;

    // ========================================================
    // ACUMULADORES DE RECEBIMENTOS
    // ========================================================

    double recebimentosPeriodo = 0;
    double recebimentosAnterior = 0;

    int quantidadeRecebidaPeriodo = 0;
    int quantidadeRecebidaAnterior = 0;

    double recebimentosAnuais = 0;

    // ========================================================
    // ACUMULADORES POR TÉCNICO
    // ========================================================

    final Map<String, _AcumuladorTecnico> tecnicos = {};

    _AcumuladorTecnico obterAcumulador(Map<String, dynamic> os) {
      final id = _identificadorTecnico(os);

      return tecnicos.putIfAbsent(
        id,
        () => _AcumuladorTecnico(tecnicoId: id, nomeTecnico: _nomeTecnico(os)),
      );
    }

    // ========================================================
    // 1. SERVIÇOS CONCLUÍDOS
    // DATA REAL: data_conclusao
    // ========================================================

    for (final os in _ordensConcluidas) {
      final valor = _repository.calcularValorOS(os);

      final dataConclusao = _converterData(os['data_conclusao']);

      // Faturamento anual da referência selecionada.
      if (dataConclusao != null && dataConclusao.year == referenciaAtual.year) {
        faturamentoAnual += valor;
      }

      if (_entre(dataConclusao, intervaloAtual)) {
        faturamentoPeriodo += valor;
        quantidadeOSPeriodo++;

        final tecnico = obterAcumulador(os);

        tecnico.maoObraFaturada += _valor(os['valor_mao_obra']);

        tecnico.pecasFaturadas += _valor(os['valor_pecas']);

        tecnico.deslocamentoFaturado += _valor(os['valor_deslocamento']);

        tecnico.quantidadeOSConcluidas++;

        // Quilometragem do período.
        // Não utilizar km_acumulado.
        tecnico.kmRodados += _valor(os['km_trecho']);
      } else if (_entre(dataConclusao, intervaloAnterior)) {
        faturamentoAnterior += valor;
        quantidadeOSAnterior++;
      }
    }

    // ========================================================
    // 2. RECEBIMENTOS DE OS
    // DATA REAL: data_recebimento
    // ========================================================

    for (final os in _recebimentosOS) {
      final valor = _repository.calcularValorOS(os);

      final dataRecebimento = _converterData(os['data_recebimento']);

      if (dataRecebimento != null &&
          dataRecebimento.year == referenciaAtual.year) {
        recebimentosAnuais += valor;
      }

      if (_entre(dataRecebimento, intervaloAtual)) {
        recebimentosPeriodo += valor;
        quantidadeRecebidaPeriodo++;

        final tecnico = obterAcumulador(os);

        tecnico.maoObraRecebida += _valor(os['valor_mao_obra']);

        tecnico.pecasRecebidas += _valor(os['valor_pecas']);

        tecnico.deslocamentoRecebido += _valor(os['valor_deslocamento']);

        tecnico.quantidadeOSRecebidas++;
      } else if (_entre(dataRecebimento, intervaloAnterior)) {
        recebimentosAnterior += valor;
        quantidadeRecebidaAnterior++;
      }
    }

    // ========================================================
    // 3. RECEITAS MANUAIS
    // DATA REAL: data_lancamento
    // ========================================================

    double valorReceitasManuais = 0;
    double valorManuaisRecebidas = 0;
    double valorManuaisPendentes = 0;
    double valorManuaisCanceladas = 0;

    int quantidadeManuais = 0;

    for (final lancamento in _receitasManuais) {
      final dataLancamento = _converterData(lancamento['data_lancamento']);

      if (!_entre(dataLancamento, intervaloAtual)) {
        continue;
      }

      quantidadeManuais++;

      final valor = _valor(lancamento['valor']);
      final status = _status(lancamento['status']);

      if (_estaCancelado(status)) {
        valorManuaisCanceladas += valor;
        continue;
      }

      valorReceitasManuais += valor;

      if (_estaRecebido(status)) {
        valorManuaisRecebidas += valor;
      } else {
        valorManuaisPendentes += valor;
      }
    }

    // ========================================================
    // 4. DESEMPENHO POR TÉCNICO
    // ========================================================

    desempenhoPorTecnico = tecnicos.values.map((tecnico) {
      return DesempenhoTecnicoReceitaModel(
        tecnicoId: tecnico.tecnicoId,
        nomeTecnico: tecnico.nomeTecnico,
        maoObraFaturada: tecnico.maoObraFaturada,
        pecasFaturadas: tecnico.pecasFaturadas,
        deslocamentoFaturado: tecnico.deslocamentoFaturado,
        maoObraRecebida: tecnico.maoObraRecebida,
        pecasRecebidas: tecnico.pecasRecebidas,
        deslocamentoRecebido: tecnico.deslocamentoRecebido,
        kmRodados: tecnico.kmRodados,
        quantidadeOSConcluidas: tecnico.quantidadeOSConcluidas,
        quantidadeOSRecebidas: tecnico.quantidadeOSRecebidas,
      );
    }).toList()..sort((a, b) => b.totalFaturado.compareTo(a.totalFaturado));

    // ========================================================
    // 5. ATUALIZAR RESUMO
    //
    // Os campos anteriormente chamados de "acumulado"
    // passam a representar o período global selecionado.
    // ========================================================

    resumo = ResumoReceitasModel(
      quantidadeOSConcluidas: quantidadeOSPeriodo,
      valorServicosConcluidos: faturamentoPeriodo,

      quantidadeOSRecebidas: quantidadeRecebidaPeriodo,
      valorRecebidoOS: recebimentosPeriodo,

      quantidadeReceitasManuais: quantidadeManuais,
      valorReceitasManuais: valorReceitasManuais,
      valorReceitasManuaisRecebidas: valorManuaisRecebidas,
      valorReceitasManuaisPendentes: valorManuaisPendentes,
      valorReceitasManuaisCanceladas: valorManuaisCanceladas,

      // Período selecionado.
      quantidadeOSConcluidasMesAtual: quantidadeOSPeriodo,
      valorServicosConcluidosMesAtual: faturamentoPeriodo,

      // Período anterior equivalente.
      quantidadeOSConcluidasMesAnterior: quantidadeOSAnterior,
      valorServicosConcluidosMesAnterior: faturamentoAnterior,

      // Recebimentos do período selecionado.
      quantidadeOSRecebidasMesAtual: quantidadeRecebidaPeriodo,
      valorRecebidoOSMesAtual: recebimentosPeriodo,

      // Recebimentos do período anterior.
      quantidadeOSRecebidasMesAnterior: quantidadeRecebidaAnterior,
      valorRecebidoOSMesAnterior: recebimentosAnterior,
    );

    // ========================================================
    // 6. INDICADORES ANUAIS
    // ========================================================

    faturamentoAnoAtual = faturamentoAnual;
    recebimentosAnoAtual = recebimentosAnuais;

    // ========================================================
    // 7. DIAGNÓSTICO
    // ========================================================

    debugPrint('========== INTELIGÊNCIA DE RECEITA ==========');
    debugPrint('PERÍODO: $descricaoPeriodo');
    debugPrint('PERÍODO ANTERIOR: $descricaoPeriodoAnterior');

    debugPrint('--- FATURAMENTO ---');
    debugPrint('OS CONCLUÍDAS: $quantidadeOSPeriodo');
    debugPrint('FATURAMENTO: $faturamentoPeriodo');
    debugPrint('FATURAMENTO ANTERIOR: $faturamentoAnterior');
    debugPrint('FATURAMENTO ANUAL: $faturamentoAnoAtual');

    debugPrint('--- RECEBIMENTOS DE OS ---');
    debugPrint('RECEBIMENTOS: $recebimentosPeriodo');
    debugPrint('RECEBIMENTOS ANTERIORES: $recebimentosAnterior');
    debugPrint('RECEBIMENTOS ANUAIS: $recebimentosAnoAtual');

    debugPrint('--- DESEMPENHO POR TÉCNICO ---');

    for (final tecnico in desempenhoPorTecnico) {
      debugPrint(
        '${tecnico.nomeTecnico}: '
        'Faturado ${tecnico.totalFaturado} | '
        'Recebido ${tecnico.totalRecebido} | '
        'KM ${tecnico.kmRodados}',
      );
    }

    debugPrint('--- RECEITAS MANUAIS ---');
    debugPrint('REGISTRADAS: $valorReceitasManuais');
    debugPrint('RECEBIDAS: $valorManuaisRecebidas');
    debugPrint('PENDENTES: $valorManuaisPendentes');
    debugPrint('CANCELADAS: $valorManuaisCanceladas');

    debugPrint('=============================================');
  }

  // ==========================================================
  // FILTRO DE TÉCNICO
  // ==========================================================

  String? tecnicoSelecionadoId;

  List<DesempenhoTecnicoReceitaModel> get desempenhoPorTecnicoFiltrado {
    if (tecnicoSelecionadoId == null) {
      return desempenhoPorTecnico;
    }

    return desempenhoPorTecnico.where((tecnico) {
      return tecnico.tecnicoId == tecnicoSelecionadoId;
    }).toList();
  }

  void selecionarTecnico(String? tecnicoId) {
    tecnicoSelecionadoId = tecnicoId;
    notifyListeners();
  }

  // ==========================================================
  // NOME DO MÊS
  // ==========================================================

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

// ==========================================================
// ACUMULADOR INTERNO DE DADOS DO TÉCNICO
// ==========================================================

class _AcumuladorTecnico {
  _AcumuladorTecnico({required this.tecnicoId, required this.nomeTecnico});

  final String tecnicoId;
  final String nomeTecnico;

  double maoObraFaturada = 0;
  double pecasFaturadas = 0;
  double deslocamentoFaturado = 0;

  double maoObraRecebida = 0;
  double pecasRecebidas = 0;
  double deslocamentoRecebido = 0;

  double kmRodados = 0;

  int quantidadeOSConcluidas = 0;
  int quantidadeOSRecebidas = 0;
}
