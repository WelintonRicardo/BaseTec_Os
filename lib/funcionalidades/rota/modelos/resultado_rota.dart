
class ResultadoRota {
  final List<Map<String, dynamic>> ordens;

  // Distância da residência até a última OS.
  final double kmIda;

  // Distância da última OS até a residência.
  final double kmVolta;

  final int minutosIda;
  final int minutosVolta;

  final int tempoServico;

  const ResultadoRota({
    required this.ordens,
    required this.kmIda,
    required this.kmVolta,
    required this.minutosIda,
    required this.minutosVolta,
    required this.tempoServico,
  });

  // Tempo total estimado, incluindo retorno.
  int get minutosTotais =>
      tempoServico + minutosIda + minutosVolta;

  int get totalAtendimentos => ordens.length;

  // Quilometragem total estimada, incluindo retorno.
  double get kmTotal => kmIda + kmVolta;
}
