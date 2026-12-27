
import 'package:flutter/foundation.dart';

import '../dominio/modelos/transacao_model.dart';

class FinanceiroController extends ChangeNotifier {
  final List<Transacao> _transacoes = [];

  int _mesSelecionado = DateTime.now().month;
  int _anoSelecionado = DateTime.now().year;

  int get mesSelecionado => _mesSelecionado;
  int get anoSelecionado => _anoSelecionado;

  DateTime get dataInicial =>
      DateTime(_anoSelecionado, _mesSelecionado, 1);

  DateTime get dataFinal =>
      DateTime(_anoSelecionado, _mesSelecionado + 1, 1);

  List<Transacao> get transacoes {
    final lista = _transacoes.where((t) {
      return !t.data.isBefore(dataInicial) &&
          t.data.isBefore(dataFinal);
    }).toList();

    lista.sort((a, b) => b.data.compareTo(a.data));

    return List.unmodifiable(lista);
  }

  List<Transacao> get _transacoesDoMes => transacoes;

  void selecionarPeriodo({
    required int mes,
    required int ano,
  }) {
    _mesSelecionado = mes;
    _anoSelecionado = ano;
    notifyListeners();
  }

  void mesAnterior() {
    if (_mesSelecionado == 1) {
      _mesSelecionado = 12;
      _anoSelecionado--;
    } else {
      _mesSelecionado--;
    }

    notifyListeners();
  }

  void proximoMes() {
    if (_mesSelecionado == 12) {
      _mesSelecionado = 1;
      _anoSelecionado++;
    } else {
      _mesSelecionado++;
    }

    notifyListeners();
  }

  void adicionarTransacao(Transacao transacao) {
    _transacoes.add(transacao);
    notifyListeners();
  }

  void carregarTransacoes(List<Transacao> lista) {
    _transacoes
      ..clear()
      ..addAll(lista);

    notifyListeners();
  }

  void atualizarTransacao(Transacao transacao) {
    final index = _transacoes.indexWhere(
      (item) => item.id == transacao.id,
    );

    if (index != -1) {
      _transacoes[index] = transacao;
      notifyListeners();
    }
  }

  void removerTransacao(String id) {
    _transacoes.removeWhere((item) => item.id == id);
    notifyListeners();
  }

  Transacao? buscarPorId(String id) {
    try {
      return _transacoes.firstWhere((item) => item.id == id);
    } catch (_) {
      return null;
    }
  }

  void limpar() {
    _transacoes.clear();
    notifyListeners();
  }

  bool _despesaAprovada(Transacao t) {
    if (t.isReceita) return false;

    // Para gastos de técnicos, somente aprovados
    // entram nas despesas efetivas.
    if (t.origem == 'gasto_tecnico') {
      return t.status == 'aprovado';
    }

    return true;
  }

  double get totalReceitas => _transacoesDoMes
      .where((t) => t.isReceita)
      .fold(0, (total, t) => total + t.valor);

  double get totalDespesas => _transacoesDoMes
      .where(_despesaAprovada)
      .fold(0, (total, t) => total + t.valor);

  double get totalGastosPendentes => _transacoesDoMes
      .where(
        (t) =>
            t.origem == 'gasto_tecnico' &&
            t.status == 'pendente',
      )
      .fold(0, (total, t) => total + t.valor);

  double get totalGastosRejeitados => _transacoesDoMes
      .where(
        (t) =>
            t.origem == 'gasto_tecnico' &&
            t.status == 'rejeitado',
      )
      .fold(0, (total, t) => total + t.valor);

  double get saldo => totalReceitas - totalDespesas;

  Map<String, double> calcularPercentuaisPorCategoria() {
    final total = totalDespesas;

    if (total == 0) return {};

    final categorias = <String, double>{};

    for (final t in _transacoesDoMes.where(_despesaAprovada)) {
      categorias[t.categoria] =
          (categorias[t.categoria] ?? 0) + t.valor;
    }

    return categorias.map((categoria, valor) {
      return MapEntry(categoria, (valor / total) * 100);
    });
  }

  Map<int, double> agruparPorMes({
    required bool receitas,
  }) {
    final dados = <int, double>{};

    for (final t in _transacoesDoMes.where(
      (t) => t.isReceita == receitas &&
          (receitas || _despesaAprovada(t)),
    )) {
      dados[t.data.month] =
          (dados[t.data.month] ?? 0) + t.valor;
    }

    return dados;
  }

  Map<String, double> agruparPorCategoria() {
    final dados = <String, double>{};

    for (final t in _transacoesDoMes.where(_despesaAprovada)) {
      dados[t.categoria] =
          (dados[t.categoria] ?? 0) + t.valor;
    }

    return dados;
  }

  /// Nome da fatia dos gastos de técnicos ainda não aprovados.
  static const String categoriaPendente = 'Aguardando aprovação';

  /// Ajusta o nome da categoria: sem espaços sobrando e com a primeira
  /// letra maiúscula ("gasolina " e "Gasolina" viram a mesma coisa).
  static String _nomeCategoria(String? bruto) {
    final t = (bruto ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');

    if (t.isEmpty) return 'Sem categoria';

    return t[0].toUpperCase() + t.substring(1);
  }

  /// Despesas do mês por categoria, para o gráfico "Visão Geral de Gastos".
  ///
  /// Sempre inclui as despesas efetivas (lançamentos e gastos aprovados).
  /// Com [incluirPendentes], os gastos de técnicos que aguardam aprovação
  /// entram numa fatia separada ([categoriaPendente]).
  Map<String, double> gastosParaGrafico({bool incluirPendentes = false}) {
    final porChave = <String, double>{};
    final nomes = <String, String>{};

    for (final t in _transacoesDoMes.where(_despesaAprovada)) {
      final nome = _nomeCategoria(t.categoria);
      final chave = nome.toLowerCase();

      nomes.putIfAbsent(chave, () => nome);
      porChave[chave] = (porChave[chave] ?? 0) + t.valor;
    }

    final resultado = <String, double>{
      for (final e in porChave.entries) nomes[e.key]!: e.value,
    };

    if (incluirPendentes && totalGastosPendentes > 0) {
      resultado[categoriaPendente] = totalGastosPendentes;
    }

    return resultado;
  }

  double get percentualLucro {
    if (totalReceitas == 0) return 0;

    return (saldo / totalReceitas) * 100;
  }

  int get quantidadeLancamentos => _transacoesDoMes.length;
}
