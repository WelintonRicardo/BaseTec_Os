
class MetaReceitaModel {
  final String id;
  final String empresaId;
  final String tipoIndicador;
  final String periodicidade;
  final double percentualCrescimento;
  final double valorBase;
  final DateTime dataReferencia;
  final bool ativo;

  MetaReceitaModel({
    required this.id,
    required this.empresaId,
    required this.tipoIndicador,
    required this.periodicidade,
    required this.percentualCrescimento,
    required this.valorBase,
    required this.dataReferencia,
    required this.ativo,
  });

  // ==========================================================
  // CONVERTER VALORES
  // ==========================================================

  static double _converterValor(dynamic valor) {
    if (valor == null) return 0;

    if (valor is num) return valor.toDouble();

    var texto = valor.toString().trim();

    if (texto.isEmpty) return 0;

    if (texto.contains(',')) {
      texto = texto.replaceAll('.', '').replaceAll(',', '.');
    }

    return double.tryParse(texto) ?? 0;
  }

  // ==========================================================
  // CONVERTER REGISTRO DO SUPABASE
  // ==========================================================

  factory MetaReceitaModel.fromMap(Map<String, dynamic> map) {
    return MetaReceitaModel(
      id: map['id']?.toString() ?? '',
      empresaId: map['empresa_id']?.toString() ?? '',
      tipoIndicador: map['tipo_indicador']?.toString() ?? '',
      periodicidade: map['periodicidade']?.toString() ?? '',
      percentualCrescimento:
          _converterValor(map['percentual_crescimento']),
      valorBase: _converterValor(map['valor_base']),
      dataReferencia: DateTime.tryParse(
            map['data_referencia']?.toString() ?? '',
          ) ??
          DateTime.now(),
      ativo: map['ativo'] == true,
    );
  }

  // ==========================================================
  // CONVERTER PARA MAP
  // ==========================================================

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'empresa_id': empresaId,
      'tipo_indicador': tipoIndicador,
      'periodicidade': periodicidade,
      'percentual_crescimento': percentualCrescimento,
      'valor_base': valorBase,
      'data_referencia':
          '${dataReferencia.year.toString().padLeft(4, '0')}-'
          '${dataReferencia.month.toString().padLeft(2, '0')}-'
          '${dataReferencia.day.toString().padLeft(2, '0')}',
      'ativo': ativo,
    };
  }

  // ==========================================================
  // CALCULOS DA META
  // ==========================================================

  double get valorMeta {
    return valorBase * (1 + percentualCrescimento / 100);
  }

  double progresso(double valorAtual) {
    if (valorMeta <= 0) return 0;

    final resultado = valorAtual / valorMeta;

    return resultado.clamp(0.0, 1.0).toDouble();
  }

  double valorRestante(double valorAtual) {
    final restante = valorMeta - valorAtual;

    return restante > 0 ? restante : 0;
  }

  double percentualAlcancado(double valorAtual) {
    if (valorMeta <= 0) return 0;

    return (valorAtual / valorMeta) * 100;
  }

  // ==========================================================
  // DESCRICOES
  // ==========================================================

  String get nomeIndicador {
    switch (tipoIndicador) {
      case 'faturamento':
        return 'Faturamento';
      case 'recebimentos':
        return 'Recebimentos';
      default:
        return 'Indicador';
    }
  }

  String get nomePeriodicidade {
    switch (periodicidade) {
      case 'mensal':
        return 'Mensal';
      case 'anual':
        return 'Anual';
      default:
        return 'Período';
    }
  }

  String get periodoFormatado {
    if (periodicidade == 'anual') {
      return dataReferencia.year.toString();
    }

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

    return '${meses[dataReferencia.month - 1]} '
        '${dataReferencia.year}';
  }
}
