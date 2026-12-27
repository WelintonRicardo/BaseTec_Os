import '../dados/servicos/financeiro_service.dart';
import '../dominio/modelos/transacao_model.dart';

// ============================================================
// PERÍODOS DO FLUXO DE CAIXA
// ============================================================

enum PeriodoFluxo { mes, tresMeses, seisMeses, dozeMeses }

extension PeriodoFluxoInfo on PeriodoFluxo {
  String get rotulo {
    switch (this) {
      case PeriodoFluxo.mes:
        return 'Mês';
      case PeriodoFluxo.tresMeses:
        return '3 meses';
      case PeriodoFluxo.seisMeses:
        return '6 meses';
      case PeriodoFluxo.dozeMeses:
        return '12 meses';
    }
  }

  int get meses {
    switch (this) {
      case PeriodoFluxo.mes:
        return 1;
      case PeriodoFluxo.tresMeses:
        return 3;
      case PeriodoFluxo.seisMeses:
        return 6;
      case PeriodoFluxo.dozeMeses:
        return 12;
    }
  }

  /// No período de um mês os pontos são dias; nos demais, meses.
  bool get diario => this == PeriodoFluxo.mes;
}

// ============================================================
// MODELOS
// ============================================================

class PontoFluxo {
  final DateTime inicio;
  final String rotulo;
  final String rotuloLongo;

  double entradas = 0;
  double saidas = 0;
  double acumulado = 0;

  PontoFluxo({
    required this.inicio,
    required this.rotulo,
    required this.rotuloLongo,
  });

  double get saldo => entradas - saidas;
}

class CategoriaFluxo {
  final String nome;
  final double valor;
  final double percentual;

  const CategoriaFluxo(this.nome, this.valor, this.percentual);
}

class ResumoFluxo {
  final DateTime inicio;
  final DateTime fim; // exclusivo
  final bool diario;
  final List<PontoFluxo> pontos;

  final double totalEntradas;
  final double totalSaidas;
  final double gastosPendentes;
  final int quantidade;

  final Transacao? maiorReceita;
  final Transacao? maiorDespesa;

  final List<CategoriaFluxo> topDespesas;
  final List<CategoriaFluxo> topReceitas;

  const ResumoFluxo({
    required this.inicio,
    required this.fim,
    required this.diario,
    required this.pontos,
    required this.totalEntradas,
    required this.totalSaidas,
    required this.gastosPendentes,
    required this.quantidade,
    required this.maiorReceita,
    required this.maiorDespesa,
    required this.topDespesas,
    required this.topReceitas,
  });

  double get saldo => totalEntradas - totalSaidas;

  double get margem => totalEntradas == 0 ? 0 : (saldo / totalEntradas) * 100;

  /// Quanto das entradas foi consumido pelas saídas (0 a 100+).
  double get comprometimento =>
      totalEntradas == 0 ? (totalSaidas > 0 ? 100 : 0) : (totalSaidas / totalEntradas) * 100;

  int get diasNoPeriodo => fim.difference(inicio).inDays;

  double get mediaEntradasPorPonto =>
      pontos.isEmpty ? 0 : totalEntradas / pontos.length;

  double get mediaSaidasPorPonto =>
      pontos.isEmpty ? 0 : totalSaidas / pontos.length;

  PontoFluxo? get melhorPonto {
    PontoFluxo? melhor;

    for (final p in pontos) {
      if (p.entradas == 0 && p.saidas == 0) continue;
      if (melhor == null || p.saldo > melhor.saldo) melhor = p;
    }

    return melhor;
  }

  PontoFluxo? get piorPonto {
    PontoFluxo? pior;

    for (final p in pontos) {
      if (p.entradas == 0 && p.saidas == 0) continue;
      if (pior == null || p.saldo < pior.saldo) pior = p;
    }

    return pior;
  }

  bool get semMovimento => quantidade == 0;
}

// ============================================================
// CARGA E CÁLCULO
// ============================================================

class FluxoCaixaDados {
  FluxoCaixaDados._();

  static const _mesesCurtos = [
    '', 'Jan', 'Fev', 'Mar', 'Abr', 'Mai', 'Jun',
    'Jul', 'Ago', 'Set', 'Out', 'Nov', 'Dez',
  ];

  static const _mesesLongos = [
    '', 'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho',
    'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
  ];

  static String nomeMes(int mes) => _mesesLongos[mes];

  /// Início do intervalo. Para [PeriodoFluxo.mes], [deslocamento] navega
  /// entre os meses (0 = mês atual, -1 = mês anterior...).
  static DateTime inicioDe(PeriodoFluxo periodo, {int deslocamento = 0}) {
    final hoje = DateTime.now();

    if (periodo == PeriodoFluxo.mes) {
      return DateTime(hoje.year, hoje.month + deslocamento, 1);
    }

    return DateTime(hoje.year, hoje.month - (periodo.meses - 1), 1);
  }

  static DateTime fimDe(PeriodoFluxo periodo, {int deslocamento = 0}) {
    final hoje = DateTime.now();

    if (periodo == PeriodoFluxo.mes) {
      return DateTime(hoje.year, hoje.month + deslocamento + 1, 1);
    }

    return DateTime(hoje.year, hoje.month + 1, 1);
  }

  static Future<ResumoFluxo> carregar(
    PeriodoFluxo periodo, {
    int deslocamento = 0,
    FinanceiroService? servico,
  }) async {
    final inicio = inicioDe(periodo, deslocamento: deslocamento);
    final fim = fimDe(periodo, deslocamento: deslocamento);

    final transacoes = await (servico ?? FinanceiroService()).buscarTransacoes(
      dataInicial: inicio,
      dataFinal: fim,
    );

    return calcular(
      transacoes,
      inicio: inicio,
      fim: fim,
      diario: periodo.diario,
    );
  }

  static bool _despesaEfetiva(Transacao t) {
    if (t.isReceita) return false;

    // Gasto de técnico só conta depois de aprovado.
    if (t.origem == 'gasto_tecnico') return t.status == 'aprovado';

    return true;
  }

  static String _nomeCategoria(String? bruto) {
    final t = (bruto ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');

    if (t.isEmpty) return 'Sem categoria';

    return t[0].toUpperCase() + t.substring(1);
  }

  static ResumoFluxo calcular(
    List<Transacao> transacoes, {
    required DateTime inicio,
    required DateTime fim,
    required bool diario,
  }) {
    // ----- pontos do eixo -----
    final pontos = <PontoFluxo>[];

    if (diario) {
      var dia = inicio;

      while (dia.isBefore(fim)) {
        pontos.add(
          PontoFluxo(
            inicio: dia,
            rotulo: '${dia.day}',
            rotuloLongo:
                '${dia.day.toString().padLeft(2, '0')}/${dia.month.toString().padLeft(2, '0')}',
          ),
        );

        dia = DateTime(dia.year, dia.month, dia.day + 1);
      }
    } else {
      var mes = DateTime(inicio.year, inicio.month, 1);

      while (mes.isBefore(fim)) {
        pontos.add(
          PontoFluxo(
            inicio: mes,
            rotulo: _mesesCurtos[mes.month],
            rotuloLongo: '${_mesesLongos[mes.month]} de ${mes.year}',
          ),
        );

        mes = DateTime(mes.year, mes.month + 1, 1);
      }
    }

    int indiceDe(DateTime d) {
      if (diario) return d.day - 1;

      return (d.year - inicio.year) * 12 + (d.month - inicio.month);
    }

    // ----- acumulação -----
    double entradas = 0;
    double saidas = 0;
    double pendentes = 0;
    int quantidade = 0;

    Transacao? maiorReceita;
    Transacao? maiorDespesa;

    final catDespesas = <String, double>{};
    final catReceitas = <String, double>{};
    final nomes = <String, String>{};

    for (final t in transacoes) {
      if (t.data.isBefore(inicio) || !t.data.isBefore(fim)) continue;

      if (!t.isReceita &&
          t.origem == 'gasto_tecnico' &&
          t.status == 'pendente') {
        pendentes += t.valor;
        continue;
      }

      if (!t.isReceita && !_despesaEfetiva(t)) continue;

      final i = indiceDe(t.data);

      if (i < 0 || i >= pontos.length) continue;

      quantidade++;

      final nome = _nomeCategoria(t.categoria);
      final chave = nome.toLowerCase();

      nomes.putIfAbsent(chave, () => nome);

      if (t.isReceita) {
        pontos[i].entradas += t.valor;
        entradas += t.valor;
        catReceitas[chave] = (catReceitas[chave] ?? 0) + t.valor;

        if (maiorReceita == null || t.valor > maiorReceita.valor) {
          maiorReceita = t;
        }
      } else {
        pontos[i].saidas += t.valor;
        saidas += t.valor;
        catDespesas[chave] = (catDespesas[chave] ?? 0) + t.valor;

        if (maiorDespesa == null || t.valor > maiorDespesa.valor) {
          maiorDespesa = t;
        }
      }
    }

    var acumulado = 0.0;

    for (final p in pontos) {
      acumulado += p.saldo;
      p.acumulado = acumulado;
    }

    List<CategoriaFluxo> top(Map<String, double> mapa, double total) {
      final lista = mapa.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      return lista
          .take(6)
          .map(
            (e) => CategoriaFluxo(
              nomes[e.key] ?? e.key,
              e.value,
              total == 0 ? 0 : (e.value / total) * 100,
            ),
          )
          .toList();
    }

    return ResumoFluxo(
      inicio: inicio,
      fim: fim,
      diario: diario,
      pontos: pontos,
      totalEntradas: entradas,
      totalSaidas: saidas,
      gastosPendentes: pendentes,
      quantidade: quantidade,
      maiorReceita: maiorReceita,
      maiorDespesa: maiorDespesa,
      topDespesas: top(catDespesas, saidas),
      topReceitas: top(catReceitas, entradas),
    );
  }
}

// ============================================================
// FORMATADORES
// ============================================================

String moedaBR(double valor) {
  final negativo = valor < 0;
  final partes = valor.abs().toStringAsFixed(2).split('.');
  final inteiro = partes[0];

  final buffer = StringBuffer();

  for (var i = 0; i < inteiro.length; i++) {
    if (i > 0 && (inteiro.length - i) % 3 == 0) buffer.write('.');
    buffer.write(inteiro[i]);
  }

  return '${negativo ? '-' : ''}R\$ ${buffer.toString()},${partes[1]}';
}

/// Versão curta para o eixo dos gráficos: "R$ 1,5 mil", "R$ 2 mi".
String moedaCurta(double valor) {
  final abs = valor.abs();
  final sinal = valor < 0 ? '-' : '';

  String fmt(double v) {
    final s = v.toStringAsFixed(1);

    return (s.endsWith('.0') ? s.substring(0, s.length - 2) : s)
        .replaceAll('.', ',');
  }

  if (abs >= 1000000) return '${sinal}R\$ ${fmt(abs / 1000000)} mi';
  if (abs >= 1000) return '${sinal}R\$ ${fmt(abs / 1000)} mil';

  return '${sinal}R\$ ${abs.toStringAsFixed(0)}';
}
