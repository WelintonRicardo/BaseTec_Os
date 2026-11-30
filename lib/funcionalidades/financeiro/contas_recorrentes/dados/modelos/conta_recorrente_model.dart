
class ContaRecorrenteModel {
  final String? id;
  final String? empresaId;
  final String nome;
  final String? descricao;
  final String categoria;
  final double valor;
  final String frequencia;
  final int? quantidadePeriodos;
  final DateTime primeiroVencimento;
  final DateTime proximoVencimento;
  final DateTime? dataFim;
  final String? formaPagamento;
  final bool ativo;
  final String? observacoes;

  const ContaRecorrenteModel({
    this.id,
    this.empresaId,
    required this.nome,
    this.descricao,
    required this.categoria,
    required this.valor,
    required this.frequencia,
    this.quantidadePeriodos,
    required this.primeiroVencimento,
    required this.proximoVencimento,
    this.dataFim,
    this.formaPagamento,
    this.ativo = true,
    this.observacoes,
  });

  factory ContaRecorrenteModel.fromMap(
    Map<String, dynamic> map,
  ) {
    return ContaRecorrenteModel(
      id: map['id']?.toString(),
      empresaId: map['empresa_id']?.toString(),
      nome: map['nome']?.toString() ?? '',
      descricao: map['descricao']?.toString(),
      categoria: map['categoria']?.toString() ?? '',
      valor: (map['valor'] as num?)?.toDouble() ?? 0,
      frequencia: map['frequencia']?.toString() ?? 'mensal',
      quantidadePeriodos:
          (map['quantidade_periodos'] as num?)?.toInt(),
      primeiroVencimento: DateTime.parse(
        map['primeiro_vencimento'].toString(),
      ),
      proximoVencimento: DateTime.parse(
        map['proximo_vencimento'].toString(),
      ),
      dataFim: map['data_fim'] == null
          ? null
          : DateTime.parse(map['data_fim'].toString()),
      formaPagamento: map['forma_pagamento']?.toString(),
      ativo: map['ativo'] as bool? ?? true,
      observacoes: map['observacoes']?.toString(),
    );
  }

  Map<String, dynamic> toInsertMap() {
    return {
      'empresa_id': empresaId,
      'nome': nome,
      'descricao': descricao,
      'categoria': categoria,
      'valor': valor,
      'frequencia': frequencia,
      'quantidade_periodos': quantidadePeriodos,
      'primeiro_vencimento': _formatarData(primeiroVencimento),
      'proximo_vencimento': _formatarData(proximoVencimento),
      'data_fim': dataFim == null
          ? null
          : _formatarData(dataFim!),
      'forma_pagamento': formaPagamento,
      'ativo': ativo,
      'observacoes': observacoes,
    };
  }

  static String _formatarData(DateTime data) {
    final ano = data.year.toString().padLeft(4, '0');
    final mes = data.month.toString().padLeft(2, '0');
    final dia = data.day.toString().padLeft(2, '0');

    return '$ano-$mes-$dia';
  }
}
