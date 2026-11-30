
class OpcaoResposta {
  final String id;
  final String titulo;
  final String? proximaPerguntaId;
  final String? orientacao;
  final bool encerraDiagnostico;

  const OpcaoResposta({
    required this.id,
    required this.titulo,
    this.proximaPerguntaId,
    this.orientacao,
    this.encerraDiagnostico = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'titulo': titulo,
      'proxima_pergunta_id': proximaPerguntaId,
      'orientacao': orientacao,
      'encerra_diagnostico': encerraDiagnostico,
    };
  }
}
