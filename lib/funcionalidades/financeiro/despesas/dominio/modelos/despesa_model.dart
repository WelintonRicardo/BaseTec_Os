class DespesaModel {
  final String id;
  final String empresaId;
  final String tecnicoId;
  final String tecnicoNome;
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

  const DespesaModel({
    required this.id,
    required this.empresaId,
    required this.tecnicoId,
    required this.tecnicoNome,
    this.ordemServicoId,
    required this.categoria,
    required this.descricao,
    required this.valor,
    this.formaPagamento,
    required this.dataGasto,
    this.comprovanteUrl,
    required this.status,
    this.observacaoRevisao,
    this.revisadoPor,
    this.revisadoEm,
    this.criadoEm,
  });

  factory DespesaModel.fromMap(
    Map<String, dynamic> map, {
    String tecnicoNome = 'Técnico não identificado',
  }) {
    final data = DateTime.tryParse(map['data_gasto']?.toString() ?? '');

    if (data == null) {
      throw FormatException('Data inválida na despesa ${map['id']}');
    }

    return DespesaModel(
      id: map['id']?.toString() ?? '',
      empresaId: map['empresa_id']?.toString() ?? '',
      tecnicoId: map['tecnico_id']?.toString() ?? '',
      tecnicoNome: tecnicoNome,
      ordemServicoId: map['ordem_servico_id'] == null
          ? null
          : int.tryParse(map['ordem_servico_id'].toString()),
      categoria: map['categoria']?.toString() ?? 'Outros',
      descricao: map['descricao']?.toString() ?? '',
      valor: _converterValor(map['valor']),
      formaPagamento: map['forma_pagamento']?.toString(),
      dataGasto: data.toLocal(),
      comprovanteUrl: map['comprovante_url']?.toString(),
      status: (map['status']?.toString() ?? 'pendente').trim().toLowerCase(),
      observacaoRevisao: map['observacao_revisao']?.toString(),
      revisadoPor: map['revisado_por']?.toString(),
      revisadoEm: _converterData(map['revisado_em']),
      criadoEm: _converterData(map['criado_em']),
    );
  }

  static double _converterValor(dynamic valor) {
    if (valor == null) return 0;

    if (valor is num) return valor.toDouble();

    var texto = valor.toString().trim();

    if (texto.isEmpty) return 0;

    if (texto.contains(',')) {
      texto = texto.replaceAll('.', '').replaceAll(',', '.');
    }

    return double.tryParse(texto) ?? 0;
  }

  static DateTime? _converterData(dynamic valor) {
    if (valor == null) return null;

    return DateTime.tryParse(valor.toString())?.toLocal();
  }

  bool get aprovado => status == 'aprovado';

  bool get pendente => status == 'pendente';

  bool get rejeitado => status == 'rejeitado';
}

class CategoriasDespesas {
  static const List<String> todas = [
    'Combustível',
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
