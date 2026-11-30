
import 'package:flutter/foundation.dart';

import '../dados/metas_receitas_repository.dart';
import '../dominio/modelos/meta_receita_model.dart';
import '../dominio/modelos/desempenho_meta_model.dart';
import 'desempenho_metas_service.dart';

class MetasReceitasController extends ChangeNotifier {
  MetasReceitasController({
    MetasReceitasRepository? repository,
    DesempenhoMetasService? service,
  }) : _repository = repository ?? MetasReceitasRepository(),
       _service = service ?? DesempenhoMetasService();

  final MetasReceitasRepository _repository;
  final DesempenhoMetasService _service;

  List<MetaReceitaModel> _metas = [];
  List<DesempenhoMetaModel> _desempenhos = [];

  bool _carregando = false;
  String? _erro;

  double _faturamentoMensal = 0;
  double _recebimentosMensais = 0;
  double _faturamentoAnual = 0;
  double _recebimentosAnuais = 0;

  DateTime _referencia = DateTime.now();
  String _periodicidade = 'mensal';

  List<MetaReceitaModel> get metas => _metas;

  List<MetaReceitaModel> get metasAtivas =>
      _metas.where((meta) => meta.ativo).toList();

  List<DesempenhoMetaModel> get desempenhos => _desempenhos;

  bool get carregando => _carregando;

  String? get erro => _erro;

  DateTime get referencia => _referencia;

  String get periodicidade => _periodicidade;

  // ==========================================================
  // RECEBER INDICADORES FINANCEIROS E PERÍODO SELECIONADO
  // ==========================================================

  void atualizarIndicadores({
    required double faturamentoMensal,
    required double recebimentosMensais,
    required double faturamentoAnual,
    required double recebimentosAnuais,
    DateTime? referencia,
    String? periodicidade,
  }) {
    _faturamentoMensal = faturamentoMensal;
    _recebimentosMensais = recebimentosMensais;
    _faturamentoAnual = faturamentoAnual;
    _recebimentosAnuais = recebimentosAnuais;

    if (referencia != null) {
      _referencia = _normalizarReferencia(
        referencia,
        periodicidade ?? _periodicidade,
      );
    }

    if (periodicidade != null) {
      _periodicidade = periodicidade;
      _referencia = _normalizarReferencia(
        _referencia,
        _periodicidade,
      );
    }

    _calcularDesempenhos();
    notifyListeners();
  }

  DateTime _normalizarReferencia(
    DateTime data,
    String periodicidade,
  ) {
    if (periodicidade == 'anual') {
      return DateTime(data.year, 1, 1);
    }

    return DateTime(data.year, data.month, 1);
  }

  // ==========================================================
  // CARREGAR METAS
  // ==========================================================

  Future<void> carregarMetas({bool somenteAtivas = false}) async {
    if (_carregando) return;

    _carregando = true;
    _erro = null;
    notifyListeners();

    try {
      final resposta = await _repository.listarMetas(
        somenteAtivas: somenteAtivas,
      );

      _metas = resposta
          .map((item) => MetaReceitaModel.fromMap(item))
          .toList();

      _calcularDesempenhos();
    } catch (e) {
      _erro = 'Não foi possível carregar as metas: $e';
    } finally {
      _carregando = false;
      notifyListeners();
    }
  }

  // ==========================================================
  // CALCULAR DESEMPENHO DAS METAS
  // ==========================================================

  void _calcularDesempenhos() {
    final metasDoPeriodo = _metas.where((meta) {
      return meta.ativo && meta.periodicidade == _periodicidade;
    }).toList();

    _desempenhos = _service.calcularTodas(
      metas: metasDoPeriodo,
      referencia: _referencia,
      faturamentoMensal: _faturamentoMensal,
      recebimentosMensais: _recebimentosMensais,
      faturamentoAnual: _faturamentoAnual,
      recebimentosAnuais: _recebimentosAnuais,
    );
  }

  // ==========================================================
  // SALVAR META
  // ==========================================================

  Future<bool> salvarMeta({
    required String tipoIndicador,
    required String periodicidade,
    required double percentualCrescimento,
    required double valorBase,
    required DateTime dataReferencia,
  }) async {
    try {
      _erro = null;

      final resposta = await _repository.salvarMeta(
        tipoIndicador: tipoIndicador,
        periodicidade: periodicidade,
        percentualCrescimento: percentualCrescimento,
        valorBase: valorBase,
        dataReferencia: dataReferencia,
      );

      final meta = MetaReceitaModel.fromMap(resposta);

      final indice = _metas.indexWhere((item) => item.id == meta.id);

      if (indice >= 0) {
        _metas[indice] = meta;
      } else {
        _metas.add(meta);
      }

      _metas.sort(
        (a, b) => b.dataReferencia.compareTo(a.dataReferencia),
      );

      _calcularDesempenhos();
      notifyListeners();

      return true;
    } catch (e) {
      _erro = 'Não foi possível salvar a meta: $e';
      notifyListeners();

      return false;
    }
  }

  // ==========================================================
  // EDITAR META EXISTENTE
  // ==========================================================

  Future<bool> atualizarMeta({
    required String id,
    required String tipoIndicador,
    required String periodicidade,
    required double percentualCrescimento,
    required double valorBase,
    required DateTime dataReferencia,
  }) async {
    try {
      _erro = null;

      final resposta = await _repository.atualizarMeta(
        id: id,
        tipoIndicador: tipoIndicador,
        periodicidade: periodicidade,
        percentualCrescimento: percentualCrescimento,
        valorBase: valorBase,
        dataReferencia: dataReferencia,
      );

      final metaAtualizada = MetaReceitaModel.fromMap(resposta);

      final indice = _metas.indexWhere((meta) => meta.id == id);

      if (indice < 0) {
        _metas.add(metaAtualizada);
      } else {
        _metas[indice] = metaAtualizada;
      }

      _metas.sort(
        (a, b) => b.dataReferencia.compareTo(a.dataReferencia),
      );

      _calcularDesempenhos();
      notifyListeners();

      return true;
    } catch (e) {
      _erro = 'Não foi possível atualizar a meta: $e';
      notifyListeners();

      return false;
    }
  }

  // ==========================================================
  // ATIVAR OU DESATIVAR META
  // ==========================================================

  Future<bool> alterarStatus({
    required String id,
    required bool ativo,
  }) async {
    try {
      _erro = null;

      await _repository.alterarStatusMeta(
        id: id,
        ativo: ativo,
      );

      final indice = _metas.indexWhere((meta) => meta.id == id);

      if (indice >= 0) {
        final meta = _metas[indice];

        _metas[indice] = MetaReceitaModel(
          id: meta.id,
          empresaId: meta.empresaId,
          tipoIndicador: meta.tipoIndicador,
          periodicidade: meta.periodicidade,
          percentualCrescimento: meta.percentualCrescimento,
          valorBase: meta.valorBase,
          dataReferencia: meta.dataReferencia,
          ativo: ativo,
        );

        _calcularDesempenhos();
        notifyListeners();
      }

      return true;
    } catch (e) {
      _erro = 'Não foi possível alterar a meta: $e';
      notifyListeners();

      return false;
    }
  }

  // ==========================================================
  // EXCLUIR META
  // ==========================================================

  Future<bool> excluirMeta(String id) async {
    try {
      _erro = null;

      await _repository.excluirMeta(id);

      _metas.removeWhere((meta) => meta.id == id);

      _calcularDesempenhos();
      notifyListeners();

      return true;
    } catch (e) {
      _erro = 'Não foi possível excluir a meta: $e';
      notifyListeners();

      return false;
    }
  }

  // ==========================================================
  // BUSCAR META LOCAL
  // ==========================================================

  MetaReceitaModel? buscarMetaLocal({
    required String tipoIndicador,
    required String periodicidade,
    required DateTime dataReferencia,
  }) {
    for (final meta in _metas) {
      if (meta.tipoIndicador != tipoIndicador ||
          meta.periodicidade != periodicidade ||
          !meta.ativo) {
        continue;
      }

      final mesmoPeriodo = meta.periodicidade == 'mensal'
          ? meta.dataReferencia.year == dataReferencia.year &&
                meta.dataReferencia.month == dataReferencia.month
          : meta.dataReferencia.year == dataReferencia.year;

      if (mesmoPeriodo) return meta;
    }

    return null;
  }

  // ==========================================================
  // BUSCAR DESEMPENHO DE UMA META
  // ==========================================================

  DesempenhoMetaModel? buscarDesempenho({
    required String tipoIndicador,
    required String periodicidade,
  }) {
    for (final desempenho in _desempenhos) {
      if (desempenho.meta.tipoIndicador == tipoIndicador &&
          desempenho.meta.periodicidade == periodicidade) {
        return desempenho;
      }
    }

    return null;
  }

  // ==========================================================
  // LIMPAR ERRO
  // ==========================================================

  void limparErro() {
    _erro = null;
    notifyListeners();
  }
}
