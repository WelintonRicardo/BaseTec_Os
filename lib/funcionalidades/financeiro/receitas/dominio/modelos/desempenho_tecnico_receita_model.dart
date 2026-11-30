
class DesempenhoTecnicoReceitaModel {
  final String tecnicoId;
  final String nomeTecnico;

  // ==========================================================
  // VALORES FATURADOS
  // ==========================================================

  final double maoObraFaturada;
  final double pecasFaturadas;
  final double deslocamentoFaturado;

  // ==========================================================
  // VALORES RECEBIDOS
  // ==========================================================

  final double maoObraRecebida;
  final double pecasRecebidas;
  final double deslocamentoRecebido;

  // ==========================================================
  // QUILOMETRAGEM E QUANTIDADE DE OS
  // ==========================================================

  final double kmRodados;
  final int quantidadeOSConcluidas;
  final int quantidadeOSRecebidas;

  const DesempenhoTecnicoReceitaModel({
    required this.tecnicoId,
    required this.nomeTecnico,
    this.maoObraFaturada = 0,
    this.pecasFaturadas = 0,
    this.deslocamentoFaturado = 0,
    this.maoObraRecebida = 0,
    this.pecasRecebidas = 0,
    this.deslocamentoRecebido = 0,
    this.kmRodados = 0,
    this.quantidadeOSConcluidas = 0,
    this.quantidadeOSRecebidas = 0,
  });

  // ==========================================================
  // TOTAL FATURADO
  // ==========================================================

  double get totalFaturado =>
      maoObraFaturada +
      pecasFaturadas +
      deslocamentoFaturado;

  // ==========================================================
  // TOTAL RECEBIDO
  // ==========================================================

  double get totalRecebido =>
      maoObraRecebida +
      pecasRecebidas +
      deslocamentoRecebido;

  // ==========================================================
  // VALOR MÉDIO POR QUILÔMETRO
  // ==========================================================

  double get valorRecebidoPorKm {
    if (kmRodados <= 0) return 0;

    return deslocamentoRecebido / kmRodados;
  }

  // ==========================================================
  // CONVERTER PARA MAPA
  // ==========================================================

  Map<String, dynamic> toMap() {
    return {
      'tecnico_id': tecnicoId,
      'nome_tecnico': nomeTecnico,
      'mao_obra_faturada': maoObraFaturada,
      'pecas_faturadas': pecasFaturadas,
      'deslocamento_faturado': deslocamentoFaturado,
      'mao_obra_recebida': maoObraRecebida,
      'pecas_recebidas': pecasRecebidas,
      'deslocamento_recebido': deslocamentoRecebido,
      'km_rodados': kmRodados,
      'quantidade_os_concluidas': quantidadeOSConcluidas,
      'quantidade_os_recebidas': quantidadeOSRecebidas,
      'total_faturado': totalFaturado,
      'total_recebido': totalRecebido,
      'valor_recebido_por_km': valorRecebidoPorKm,
    };
  }
}
