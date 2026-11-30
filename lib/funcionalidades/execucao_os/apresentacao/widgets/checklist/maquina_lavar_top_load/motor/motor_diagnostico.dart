
import '../modelos/fluxo_diagnostico.dart';
import '../modelos/pergunta_diagnostico.dart';
import '../modelos/opcao_resposta.dart';

class MotorDiagnostico {
  final FluxoDiagnostico fluxo;

  final Map<String, dynamic> respostas;

  MotorDiagnostico({
    required this.fluxo,
    Map<String, dynamic>? respostasIniciais,
  }) : respostas = Map<String, dynamic>.from(
          respostasIniciais ?? {},
        ) {
    _limparRespostasForaDoCaminho();
  }

  /// Retorna a pergunta que deve ser exibida ao técnico.
  PerguntaDiagnostico? get perguntaAtual {
    final idAtual = _obterProximaPerguntaId();

    if (idAtual == null) return null;

    return fluxo.obterPergunta(idAtual);
  }

  /// Informa se o diagnóstico chegou ao fim.
  bool get diagnosticoConcluido {
    return perguntaAtual == null;
  }

  /// Registra uma resposta e atualiza o caminho do diagnóstico.
  void responder(String perguntaId, String opcaoId) {
    final pergunta = fluxo.obterPergunta(perguntaId);

    if (pergunta == null) return;

    final opcaoEncontrada = _buscarOpcao(pergunta, opcaoId);

    if (opcaoEncontrada == null) return;

    respostas[perguntaId] = opcaoId;

    _limparRespostasForaDoCaminho();
  }

  /// Localiza uma opção dentro de uma pergunta.
  OpcaoResposta? _buscarOpcao(
    PerguntaDiagnostico pergunta,
    String opcaoId,
  ) {
    for (final opcao in pergunta.opcoes) {
      if (opcao.id == opcaoId) {
        return opcao;
      }
    }

    return null;
  }

  /// Descobre qual é a próxima pergunta seguindo as respostas registradas.
  String? _obterProximaPerguntaId() {
    var perguntaId = fluxo.perguntaInicialId;

    final perguntasVisitadas = <String>{};

    while (true) {
      if (perguntasVisitadas.contains(perguntaId)) {
        return null;
      }

      perguntasVisitadas.add(perguntaId);

      final pergunta = fluxo.obterPergunta(perguntaId);

      if (pergunta == null) return null;

      final resposta = respostas[perguntaId];

      // Ainda não existe resposta: esta é a pergunta atual.
      if (resposta == null) {
        return perguntaId;
      }

      final opcao = _buscarOpcao(
        pergunta,
        resposta.toString(),
      );

      // Resposta inválida ou inexistente.
      if (opcao == null) {
        return null;
      }

      // O diagnóstico terminou nesta opção.
      if (opcao.encerraDiagnostico) {
        return null;
      }

      final proximaPerguntaId = opcao.proximaPerguntaId;

      // Não existe próxima pergunta.
      if (proximaPerguntaId == null) {
        return null;
      }

      perguntaId = proximaPerguntaId;
    }
  }

  /// Remove respostas que não pertencem mais ao caminho atual.
  void _limparRespostasForaDoCaminho() {
    var perguntaId = fluxo.perguntaInicialId;

    final perguntasValidas = <String>{};
    final perguntasVisitadas = <String>{};
    final respostasInvalidas = <String>{};

    while (true) {
      if (perguntasVisitadas.contains(perguntaId)) {
        break;
      }

      perguntasVisitadas.add(perguntaId);
      perguntasValidas.add(perguntaId);

      final pergunta = fluxo.obterPergunta(perguntaId);

      if (pergunta == null) break;

      final resposta = respostas[perguntaId];

      if (resposta == null) break;

      final opcao = _buscarOpcao(
        pergunta,
        resposta.toString(),
      );

      if (opcao == null) {
        respostasInvalidas.add(perguntaId);
        break;
      }

      if (opcao.encerraDiagnostico) {
        break;
      }

      final proximaPerguntaId = opcao.proximaPerguntaId;

      if (proximaPerguntaId == null) {
        break;
      }

      perguntaId = proximaPerguntaId;
    }

    // Identifica respostas que ficaram fora do caminho válido.
    respostas.removeWhere((id, valor) {
      return !perguntasValidas.contains(id) ||
          respostasInvalidas.contains(id);
    });
  }

  /// Apaga todas as respostas do diagnóstico.
  void limparRespostas() {
    respostas.clear();
  }

  /// Exporta as respostas para persistência local.
  Map<String, dynamic> exportarRespostas() {
    return Map<String, dynamic>.from(respostas);
  }
}
