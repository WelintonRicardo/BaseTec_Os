
class PagamentoRecorrenteModel {
  final String? id;
  final String empresaId;
  final String contaRecorrenteId;
  final DateTime dataVencimento;
  final double valorPrevisto;
  final double valorPago;
  final String status;
  final DateTime? dataPagamento;
  final String? formaPagamento;
  final String? observacoes;
  final String? financeiroLancamentoId;

  const PagamentoRecorrenteModel({
    this.id,
    required this.empresaId,
    required this.contaRecorrenteId,
    required this.dataVencimento,
    required this.valorPrevisto,
    this.valorPago = 0,
    this.status = 'pendente',
    this.dataPagamento,
    this.formaPagamento,
    this.observacoes,
    this.financeiroLancamentoId,
  });

  double get valorRestante {
    final restante = valorPrevisto - valorPago;
    return restante > 0 ? restante : 0;
  }

  bool get estaPago => status == 'pago';

  bool get pagamentoParcial =>
      valorPago > 0 && valorPago < valorPrevisto;

  factory PagamentoRecorrenteModel.fromMap(
    Map<String, dynamic> map,
  ) {
    return PagamentoRecorrenteModel(
      id: map['id']?.toString(),
      empresaId: map['empresa_id'].toString(),
      contaRecorrenteId: map['conta_recorrente_id'].toString(),
      dataVencimento:
          DateTime.parse(map['data_vencimento'].toString()),
      valorPrevisto:
          (map['valor_previsto'] as num?)?.toDouble() ?? 0,
      valorPago: (map['valor_pago'] as num?)?.toDouble() ?? 0,
      status: map['status']?.toString() ?? 'pendente',
      dataPagamento: map['data_pagamento'] == null
          ? null
          : DateTime.parse(map['data_pagamento'].toString()),
      formaPagamento: map['forma_pagamento']?.toString(),
      observacoes: map['observacoes']?.toString(),
      financeiroLancamentoId:
          map['financeiro_lancamento_id']?.toString(),
    );
  }
}
