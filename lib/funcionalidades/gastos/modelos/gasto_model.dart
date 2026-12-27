
class GastoModel {
  final String? id;
  final String empresaId;
  final String tecnicoId;
  final int? ordemServicoId;

  final String categoria;
  final String descricao;
  final double valor;

  final String? formaPagamento;

  final DateTime dataGasto;

  final String? comprovanteUrl;

  final String status;

  final String? observacaoRevisao;
  final String? revisadoPor;
  final DateTime? revisadoEm;

  final DateTime? criadoEm;

  GastoModel({
    this.id,
    required this.empresaId,
    required this.tecnicoId,
    this.ordemServicoId,
    required this.categoria,
    required this.descricao,
    required this.valor,
    this.formaPagamento,
    required this.dataGasto,
    this.comprovanteUrl,
    this.status = 'pendente',
    this.observacaoRevisao,
    this.revisadoPor,
    this.revisadoEm,
    this.criadoEm,
  });

  // =====================================================
  // CONVERTER SUPABASE PARA MODEL
  // =====================================================

  factory GastoModel.fromMap(Map<String, dynamic> map) {
    return GastoModel(
      id: map['id']?.toString(),

      empresaId: map['empresa_id'].toString(),

      tecnicoId: map['tecnico_id'].toString(),

      ordemServicoId: map['ordem_servico_id'] == null
          ? null
          : int.tryParse(map['ordem_servico_id'].toString()),

      categoria: map['categoria']?.toString() ?? '',

      descricao: map['descricao']?.toString() ?? '',

      valor: double.tryParse(map['valor'].toString()) ?? 0,

      formaPagamento: map['forma_pagamento']?.toString(),

      dataGasto: DateTime.parse(map['data_gasto'].toString()),

      comprovanteUrl: map['comprovante_url']?.toString(),

      status: map['status']?.toString() ?? 'pendente',

      observacaoRevisao:
          map['observacao_revisao']?.toString(),

      revisadoPor: map['revisado_por']?.toString(),

      revisadoEm: map['revisado_em'] == null
          ? null
          : DateTime.tryParse(map['revisado_em'].toString()),

      criadoEm: map['criado_em'] == null
          ? null
          : DateTime.tryParse(map['criado_em'].toString()),
    );
  }

  // =====================================================
  // CONVERTER MODEL PARA SUPABASE
  // =====================================================

  Map<String, dynamic> toMap() {
    return {
      'empresa_id': empresaId,
      'tecnico_id': tecnicoId,
      'ordem_servico_id': ordemServicoId,
      'categoria': categoria,
      'descricao': descricao,
      'valor': valor,
      'forma_pagamento': formaPagamento,
      'data_gasto': dataGasto.toIso8601String(),
      'comprovante_url': comprovanteUrl,
    };
  }

  // =====================================================
  // STATUS
  // =====================================================

  bool get pendente => status == 'pendente';

  bool get aprovado => status == 'aprovado';

  bool get rejeitado => status == 'rejeitado';
}

// =====================================================
// CATEGORIAS DE DESPESAS
// =====================================================

class CategoriasGastos {
  static const List<String> todas = [
    'Combustível',
    'Carro',
    'Almoço',
    'Café da manhã',
    'Jantar',
    'Peças',
    'Materiais',
    'Pedágio',
    'Estacionamento',
    'Hospedagem',
    'Transporte',
    'Outros',
  ];
}

// =====================================================
// FORMAS DE PAGAMENTO
// =====================================================

class FormasPagamentoGasto {
  static const List<String> todas = [
    'Dinheiro',
    'Pix',
    'Cartão de débito',
    'Cartão de crédito',
    'Outros',
  ];
}
