
import 'meta_receita_model.dart';

class DesempenhoMetaModel {
  final MetaReceitaModel meta;
  final double valorRealizado;

  const DesempenhoMetaModel({
    required this.meta,
    required this.valorRealizado,
  });

  // Valor que precisa ser alcançado.
  double get valorMeta => meta.valorMeta;

  // Quanto falta para alcançar a meta.
  double get valorRestante {
    return meta.valorRestante(valorRealizado);
  }

  // Percentual efetivamente alcançado.
  double get percentualAlcancado {
    return meta.percentualAlcancado(valorRealizado);
  }

  // Progresso visual limitado a 100%.
  double get progresso {
    return meta.progresso(valorRealizado);
  }

  // Verifica se a meta foi alcançada.
  bool get atingiuMeta {
    return valorRealizado >= valorMeta;
  }

  // Valor excedente da meta.
  double get valorExcedente {
    if (!atingiuMeta) return 0;

    return valorRealizado - valorMeta;
  }

  String get nomeIndicador => meta.nomeIndicador;

  String get nomePeriodicidade => meta.nomePeriodicidade;

  String get periodoFormatado => meta.periodoFormatado;
}
