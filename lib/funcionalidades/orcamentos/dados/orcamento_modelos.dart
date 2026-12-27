// lib/funcionalidades/orcamentos/dados/orcamento_modelos.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

// ============================================================
// FORMATAÇÃO
// ============================================================

class OrcFmt {
  const OrcFmt._();

  static final NumberFormat _moeda = NumberFormat('#,##0.00', 'pt_BR');
  static final NumberFormat _inteiro = NumberFormat('#,##0', 'pt_BR');

  static String moeda(num valor) => 'R\$ ${_moeda.format(valor)}';

  /// Sem centavos, para espaços pequenos: "R$ 1.890".
  static String moedaCurta(num valor) => 'R\$ ${_inteiro.format(valor)}';

  static String quantidade(double q) => q == q.roundToDouble()
      ? q.toInt().toString()
      : q.toStringAsFixed(2).replaceAll('.', ',');

  static String dois(int n) => n.toString().padLeft(2, '0');

  static String data(DateTime? d) =>
      d == null ? '' : '${dois(d.day)}/${dois(d.month)}/${d.year}';

  static String dataHora(DateTime? d) => d == null
      ? ''
      : '${dois(d.day)}/${dois(d.month)}/${d.year} às '
            '${dois(d.hour)}:${dois(d.minute)}';

  static String dataIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${dois(d.month)}-${dois(d.day)}';

  /// Aceita "1.234,56", "1234,5" e "1234.56".
  static double? numero(String texto) {
    var t = texto.trim().replaceAll(RegExp(r'[R$\s]'), '');
    if (t.isEmpty) return null;
    if (t.contains(',')) {
      t = t.replaceAll('.', '').replaceAll(',', '.');
    } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(t)) {
      // "1.500" é mil e quinhentos, não um e meio.
      t = t.replaceAll('.', '');
    }
    return double.tryParse(t);
  }

  static String campo(double v) => v == 0 ? '' : _moeda.format(v);

  static const List<String> meses = [
    'Jan', 'Fev', 'Mar', 'Abr', 'Mai', 'Jun', //
    'Jul', 'Ago', 'Set', 'Out', 'Nov', 'Dez',
  ];
}

// ============================================================
// STATUS
// ============================================================

enum StatusOrcamento {
  rascunho('Rascunho', Color(0xFF94A3B8), Icons.edit_note_rounded),
  aguardando('Aguardando', Color(0xFFFFC61A), Icons.schedule_rounded),
  aprovado('Aprovado', Color(0xFF39E01A), Icons.check_rounded),
  recusado('Recusado', Color(0xFFFF4D4F), Icons.close_rounded),

  /// Aguardando com a validade vencida (calculado, não existe no banco).
  vencido('Vencido', Color(0xFFFF9838), Icons.event_busy_rounded);

  const StatusOrcamento(this.rotulo, this.cor, this.icone);

  final String rotulo;
  final Color cor;
  final IconData icone;
}

// ============================================================
// ITENS
// ============================================================

enum TipoItem {
  maoObra('mao_obra', 'Mão de obra', Icons.handyman_rounded),
  peca('peca', 'Peça', Icons.settings_suggest_rounded),
  deslocamento('deslocamento', 'Deslocamento', Icons.directions_car_rounded);

  const TipoItem(this.codigo, this.rotulo, this.icone);

  final String codigo;
  final String rotulo;
  final IconData icone;

  static TipoItem de(dynamic v) =>
      values.firstWhere((t) => t.codigo == v, orElse: () => TipoItem.maoObra);
}

class ItemOrcamento {
  const ItemOrcamento({
    required this.tipo,
    required this.descricao,
    required this.quantidade,
    required this.valor,
  });

  final TipoItem tipo;
  final String descricao;
  final double quantidade;
  final double valor;

  double get total => (quantidade * valor * 100).roundToDouble() / 100;

  String get titulo => descricao.trim().isEmpty ? tipo.rotulo : descricao.trim();

  Map<String, dynamic> toMap() => {
        'tipo': tipo.codigo,
        'descricao': descricao.trim(),
        'quantidade': quantidade,
        'valor': valor,
      };

  static ItemOrcamento fromMap(Map<String, dynamic> m) => ItemOrcamento(
        tipo: TipoItem.de(m['tipo']),
        descricao: (m['descricao'] ?? '').toString(),
        quantidade: _num(m['quantidade'], 1),
        valor: _num(m['valor']),
      );

  static List<ItemOrcamento> lista(dynamic v) => v is List
      ? [
          for (final e in v)
            if (e is Map) fromMap(Map<String, dynamic>.from(e)),
        ]
      : [];
}

double _num(dynamic v, [double padrao = 0]) => v is num
    ? v.toDouble()
    : double.tryParse((v ?? '').toString()) ?? padrao;

DateTime? _data(dynamic v) => DateTime.tryParse((v ?? '').toString())?.toLocal();

// ============================================================
// ORÇAMENTO
// ============================================================

class Orcamento {
  Orcamento._(this._m)
      : itens = ItemOrcamento.lista(_m['itens']),
        validade = _data(_m['validade']),
        criadoEm = _data(_m['criado_em']) ?? DateTime.now(),
        enviadoEm = _data(_m['enviado_em']),
        visualizadoEm = _data(_m['visualizado_em']),
        respondidoEm = _data(_m['respondido_em']),
        convertidoEm = _data(_m['convertido_em']);

  factory Orcamento.fromMap(Map<String, dynamic> m) => Orcamento._(m);

  final Map<String, dynamic> _m;

  final List<ItemOrcamento> itens;
  final DateTime? validade;
  final DateTime criadoEm;
  final DateTime? enviadoEm;
  final DateTime? visualizadoEm;
  final DateTime? respondidoEm;
  final DateTime? convertidoEm;

  /// Valor de um campo de texto do banco ('' quando vazio).
  String t(String campo) => (_m[campo] ?? '').toString().trim();

  String get id => t('id');
  int get numero => _num(_m['numero']).toInt();
  String get codigo => 'OR-${numero.toString().padLeft(4, '0')}';
  String get cliente => t('cliente_nome');
  String get telefone => t('cliente_telefone');
  String get servico => t('servico');
  String get tecnico => t('tecnico_nome');
  String get tecnicoId => t('tecnico_id');
  String get token => t('token');

  double get subtotal => _num(_m['subtotal']);
  double get desconto => _num(_m['desconto']);
  double get total => _num(_m['total']);
  int get garantiaDias => _num(_m['garantia_dias']).toInt();
  int get visualizacoes => _num(_m['visualizacoes']).toInt();
  int? get osId => _m['os_id'] == null ? null : _num(_m['os_id']).toInt();

  bool get virouOs => osId != null;
  bool get respondidoPeloCliente => t('resposta_origem') == 'cliente';

  int? get diasParaVencer {
    final v = validade;
    if (v == null) return null;
    final h = DateTime.now();
    return DateTime.utc(v.year, v.month, v.day)
        .difference(DateTime.utc(h.year, h.month, h.day))
        .inDays;
  }

  StatusOrcamento get status {
    switch (t('status')) {
      case 'aguardando':
        final dias = diasParaVencer;
        return dias != null && dias < 0
            ? StatusOrcamento.vencido
            : StatusOrcamento.aguardando;
      case 'aprovado':
        return StatusOrcamento.aprovado;
      case 'recusado':
        return StatusOrcamento.recusado;
      default:
        return StatusOrcamento.rascunho;
    }
  }

  bool get podeEditar => !virouOs &&
      status != StatusOrcamento.aprovado &&
      status != StatusOrcamento.recusado;

  bool get podeExcluir => !virouOs && status != StatusOrcamento.aprovado;

  String get equipamentoCompleto => [
        t('equipamento'),
        t('marca'),
        t('modelo'),
      ].where((e) => e.isNotEmpty).join(' · ');

  String get endereco {
    final rua = [t('rua'), t('numero_casa')].where((e) => e.isNotEmpty).join(', ');
    final cidade = [t('cidade'), t('estado')].where((e) => e.isNotEmpty).join('/');
    return [rua, t('complemento'), t('bairro'), cidade]
        .where((e) => e.isNotEmpty)
        .join(' - ');
  }

  double _somaTipo(TipoItem tipo) =>
      itens.where((i) => i.tipo == tipo).fold(0, (s, i) => s + i.total);

  /// Valores para a OS, já com o desconto. O desconto sai primeiro da mão de
  /// obra, depois do deslocamento e por último das peças.
  ({double maoObra, double deslocamento, double pecas}) get valoresOs {
    var falta = desconto;

    double abater(double valor) {
      final d = falta > valor ? valor : falta;
      falta -= d;
      return ((valor - d) * 100).roundToDouble() / 100;
    }

    final mao = abater(_somaTipo(TipoItem.maoObra));
    final desl = abater(_somaTipo(TipoItem.deslocamento));
    final pecas = abater(_somaTipo(TipoItem.peca));

    return (maoObra: mao, deslocamento: desl, pecas: pecas);
  }

  /// Campos usados pelo PDF e pela página do cliente.
  Map<String, dynamic> get paraDocumento => _m;
}

/// Dados da empresa que aparecem no documento.
class EmpresaOrcamento {
  const EmpresaOrcamento(this._m);

  final Map<String, dynamic> _m;

  String t(String campo) => (_m[campo] ?? '').toString().trim();

  String get nome => t('nome_fantasia').isNotEmpty ? t('nome_fantasia') : t('nome');
  String get telefone => t('whatsapp').isNotEmpty ? t('whatsapp') : t('telefone');
  String get logoUrl => t('logo_url');
  String get cidade =>
      [t('cidade'), t('estado')].where((e) => e.isNotEmpty).join('/');
}

/// Padrões de Configurações > Informações comerciais.
class PadroesOrcamento {
  const PadroesOrcamento({
    this.validadeDias = 15,
    this.garantiaDias = 90,
    this.condicoes = '',
    this.observacoes = '',
    this.msgWhatsapp = '',
    this.msgAprovado = '',
    this.cor = '',
    this.destaques = '',
    this.garantiaTermos = '',
  });

  final int validadeDias;
  final int garantiaDias;
  final String condicoes;
  final String observacoes;

  /// Modelo da mensagem do WhatsApp (vazio = modelo padrão).
  final String msgWhatsapp;

  /// Mensagem que o cliente envia à empresa ao aprovar (vazio = padrão).
  final String msgAprovado;

  /// Cor da empresa na página do cliente ("#15803D"; vazio = verde).
  final String cor;

  /// Até 4 frases de destaque da página, uma por linha.
  final String destaques;

  /// Termos da garantia já filtrados pela escolha da empresa
  /// (vazio = não mostrar no orçamento).
  final String garantiaTermos;
}
