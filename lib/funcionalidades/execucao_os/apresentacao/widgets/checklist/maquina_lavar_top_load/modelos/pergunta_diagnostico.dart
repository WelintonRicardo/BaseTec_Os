
import 'opcao_resposta.dart';

class PerguntaDiagnostico {
  final String id;
  final String titulo;
  final String? descricao;
  final String tipo;
  final List<OpcaoResposta> opcoes;
  final bool exigeTesteTecnico;
  final String? alertaSeguranca;

  const PerguntaDiagnostico({
    required this.id,
    required this.titulo,
    this.descricao,
    this.tipo = 'escolha',
    this.opcoes = const [],
    this.exigeTesteTecnico = false,
    this.alertaSeguranca,
  });
}

