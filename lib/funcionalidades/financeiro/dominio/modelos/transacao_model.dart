
class Transacao {
  final String id;
  final String descricao;
  final double valor;
  final DateTime data;
  final bool isReceita;
  final String categoria;
  final String? status;
  final String? origem;

  Transacao({
    required this.id,
    required this.descricao,
    required this.valor,
    required this.data,
    required this.isReceita,
    required this.categoria,
    this.status,
    this.origem,
  });
}
