
import 'pergunta_diagnostico.dart';

class FluxoDiagnostico {
  final String id;
  final String titulo;
  final String fabricante;
  final String familia;
  final String? modeloReferencia;
  final String perguntaInicialId;
  final Map<String, PerguntaDiagnostico> perguntas;

  const FluxoDiagnostico({
    required this.id,
    required this.titulo,
    required this.fabricante,
    required this.familia,
    this.modeloReferencia,
    required this.perguntaInicialId,
    required this.perguntas,
  });

  PerguntaDiagnostico? obterPergunta(String id) {
    return perguntas[id];
  }
}
