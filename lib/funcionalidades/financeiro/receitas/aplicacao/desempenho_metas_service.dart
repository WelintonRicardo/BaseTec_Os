
import '../dominio/modelos/meta_receita_model.dart';
import '../dominio/modelos/desempenho_meta_model.dart';

class DesempenhoMetasService {
  // ==========================================================
  // FILTRAR METAS DO PERÍODO
  // ==========================================================

  List<MetaReceitaModel> filtrarMetasDoPeriodo({
    required List<MetaReceitaModel> metas,
    required DateTime referencia,
  }) {
    return metas.where((meta) {
      if (!meta.ativo) return false;

      if (meta.periodicidade == 'mensal') {
        return meta.dataReferencia.year == referencia.year &&
            meta.dataReferencia.month == referencia.month;
      }

      if (meta.periodicidade == 'anual') {
        return meta.dataReferencia.year == referencia.year;
      }

      return false;
    }).toList();
  }

  // ==========================================================
  // CALCULAR DESEMPENHO DE UMA META
  // ==========================================================

  DesempenhoMetaModel calcular({
    required MetaReceitaModel meta,
    required double valorRealizado,
  }) {
    return DesempenhoMetaModel(
      meta: meta,
      valorRealizado: valorRealizado,
    );
  }

  // ==========================================================
  // CALCULAR TODAS AS METAS
  // ==========================================================

  List<DesempenhoMetaModel> calcularTodas({
    required List<MetaReceitaModel> metas,
    required DateTime referencia,
    required double faturamentoMensal,
    required double recebimentosMensais,
    required double faturamentoAnual,
    required double recebimentosAnuais,
  }) {
    final metasPeriodo = filtrarMetasDoPeriodo(
      metas: metas,
      referencia: referencia,
    );

    return metasPeriodo.map((meta) {
      double realizado = 0;

      if (meta.tipoIndicador == 'faturamento') {
        realizado = meta.periodicidade == 'mensal'
            ? faturamentoMensal
            : faturamentoAnual;
      } else if (meta.tipoIndicador == 'recebimentos') {
        realizado = meta.periodicidade == 'mensal'
            ? recebimentosMensais
            : recebimentosAnuais;
      }

      return calcular(
        meta: meta,
        valorRealizado: realizado,
      );
    }).toList();
  }
}
