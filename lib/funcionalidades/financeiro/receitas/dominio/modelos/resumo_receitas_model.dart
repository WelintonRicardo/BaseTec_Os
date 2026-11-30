
class ResumoReceitasModel {
  // ==========================================================
  // SERVIÇOS CONCLUÍDOS - ACUMULADO
  // ==========================================================

  final int quantidadeOSConcluidas;
  final double valorServicosConcluidos;

  // ==========================================================
  // RECEBIMENTOS DE OS - ACUMULADO
  // ==========================================================

  final int quantidadeOSRecebidas;
  final double valorRecebidoOS;

  // ==========================================================
  // RECEITAS MANUAIS - ACUMULADO
  // ==========================================================

  final int quantidadeReceitasManuais;
  final double valorReceitasManuais;
  final double valorReceitasManuaisRecebidas;
  final double valorReceitasManuaisPendentes;
  final double valorReceitasManuaisCanceladas;

  // ==========================================================
  // FATURAMENTO - MÊS ATUAL
  // ==========================================================

  final int quantidadeOSConcluidasMesAtual;
  final double valorServicosConcluidosMesAtual;

  // ==========================================================
  // FATURAMENTO - MÊS ANTERIOR
  // ==========================================================

  final int quantidadeOSConcluidasMesAnterior;
  final double valorServicosConcluidosMesAnterior;

  // ==========================================================
  // RECEBIMENTOS DE OS - MÊS ATUAL
  // ==========================================================

  final int quantidadeOSRecebidasMesAtual;
  final double valorRecebidoOSMesAtual;

  // ==========================================================
  // RECEBIMENTOS DE OS - MÊS ANTERIOR
  // ==========================================================

  final int quantidadeOSRecebidasMesAnterior;
  final double valorRecebidoOSMesAnterior;

  const ResumoReceitasModel({
    this.quantidadeOSConcluidas = 0,
    this.valorServicosConcluidos = 0,
    this.quantidadeOSRecebidas = 0,
    this.valorRecebidoOS = 0,
    this.quantidadeReceitasManuais = 0,
    this.valorReceitasManuais = 0,
    this.valorReceitasManuaisRecebidas = 0,
    this.valorReceitasManuaisPendentes = 0,
    this.valorReceitasManuaisCanceladas = 0,
    this.quantidadeOSConcluidasMesAtual = 0,
    this.valorServicosConcluidosMesAtual = 0,
    this.quantidadeOSConcluidasMesAnterior = 0,
    this.valorServicosConcluidosMesAnterior = 0,
    this.quantidadeOSRecebidasMesAtual = 0,
    this.valorRecebidoOSMesAtual = 0,
    this.quantidadeOSRecebidasMesAnterior = 0,
    this.valorRecebidoOSMesAnterior = 0,
  });

  // ==========================================================
  // TOTAIS ACUMULADOS
  // ==========================================================

  double get totalRecebido =>
      valorRecebidoOS + valorReceitasManuaisRecebidas;

  double get totalValoresRegistrados =>
      valorServicosConcluidos + valorReceitasManuais;

  // ==========================================================
  // VARIAÇÃO PERCENTUAL
  // Retorna null quando não existe base de comparação.
  // ==========================================================

  double? get variacaoFaturamentoPercentual {
    if (valorServicosConcluidosMesAnterior == 0) {
      return null;
    }

    return ((valorServicosConcluidosMesAtual -
                valorServicosConcluidosMesAnterior) /
            valorServicosConcluidosMesAnterior) *
        100;
  }

  double? get variacaoRecebimentosPercentual {
    if (valorRecebidoOSMesAnterior == 0) {
      return null;
    }

    return ((valorRecebidoOSMesAtual -
                valorRecebidoOSMesAnterior) /
            valorRecebidoOSMesAnterior) *
        100;
  }
}
