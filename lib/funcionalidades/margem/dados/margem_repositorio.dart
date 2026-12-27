import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:basetec_os/funcionalidades/configuracoes/apresentacao/widgets/rotas_base.dart';

double _n(dynamic v) => (v as num?)?.toDouble() ?? 0;

/// Resultado financeiro de uma OS.
class MargemOs {
  final int id;
  final String numero;
  final String cliente;
  final String servico;
  final String tecnico;
  final DateTime? data;
  final double receitaMaoObra;
  final double receitaDeslocamento;
  final double receitaPecas;
  final double receita;
  final double custoKm;
  final double custoGastos;
  final double custoHora;
  final double custoComissao;
  final double custo;
  final double lucro;
  final double? margem; // % (nula quando a OS não tem valor cobrado)
  final double horas;
  final double? lucroPorHora;

  const MargemOs({
    required this.id,
    required this.numero,
    required this.cliente,
    required this.servico,
    required this.tecnico,
    required this.data,
    required this.receitaMaoObra,
    required this.receitaDeslocamento,
    required this.receitaPecas,
    required this.receita,
    required this.custoKm,
    required this.custoGastos,
    required this.custoHora,
    required this.custoComissao,
    required this.custo,
    required this.lucro,
    required this.margem,
    required this.horas,
    required this.lucroPorHora,
  });

  bool get semCustos => receita > 0 && custo == 0;

  factory MargemOs.fromMap(Map<String, dynamic> m) => MargemOs(
        id: (m['os_id'] as num).toInt(),
        numero: (m['numero'] ?? '').toString(),
        cliente: (m['cliente'] ?? '').toString(),
        servico: (m['servico'] ?? '').toString(),
        tecnico: (m['tecnico'] ?? '').toString(),
        data: DateTime.tryParse((m['data_os'] ?? '').toString()),
        receitaMaoObra: _n(m['receita_mao_obra']),
        receitaDeslocamento: _n(m['receita_deslocamento']),
        receitaPecas: _n(m['receita_pecas']),
        receita: _n(m['receita_total']),
        custoKm: _n(m['custo_km']),
        custoGastos: _n(m['custo_gastos']),
        custoHora: _n(m['custo_hora']),
        custoComissao: _n(m['custo_comissao']),
        custo: _n(m['custo_total']),
        lucro: _n(m['lucro']),
        margem: (m['margem_pct'] as num?)?.toDouble(),
        horas: _n(m['horas']),
        lucroPorHora: (m['lucro_por_hora'] as num?)?.toDouble(),
      );
}

/// Totais de um conjunto de OS.
class ResumoMargem {
  final int quantidade;
  final double receita;
  final double custo;
  final double lucro;
  final double horas;
  final int prejuizo;
  final int margemBaixa;

  const ResumoMargem({
    required this.quantidade,
    required this.receita,
    required this.custo,
    required this.lucro,
    required this.horas,
    required this.prejuizo,
    required this.margemBaixa,
  });

  /// Nenhum custo entrou na conta: o "lucro" seria só a receita.
  bool get semCustos => quantidade > 0 && receita > 0 && custo == 0;

  double? get margem => receita > 0 ? lucro / receita * 100 : null;
  double? get lucroPorHora => horas > 0 ? lucro / horas : null;

  factory ResumoMargem.de(List<MargemOs> l) {
    var rec = 0.0, cus = 0.0, luc = 0.0, h = 0.0;
    var prej = 0, baixa = 0;

    for (final o in l) {
      rec += o.receita;
      cus += o.custo;
      luc += o.lucro;
      h += o.horas;
      if (o.lucro < 0) {
        prej++;
      } else if (o.margem != null && o.margem! < MargemFaixas.baixa) {
        baixa++;
      }
    }

    return ResumoMargem(
      quantidade: l.length,
      receita: rec,
      custo: cus,
      lucro: luc,
      horas: h,
      prejuizo: prej,
      margemBaixa: baixa,
    );
  }
}

/// Limites usados nas cores do painel.
class MargemFaixas {
  static const double baixa = 10; // abaixo disso: vermelho
  static const double boa = 30; // a partir daqui: verde
}

/// Como a base paga um técnico (usado no custo de cada OS).
class TecnicoCustos {
  final String tecnicoId;
  final String tipo; // hora | salario | nenhum
  final double valorHora;
  final double salario;
  final double horasMes;
  final double? valorKm; // null = usa o valor por km da empresa
  final double comissaoPct;

  const TecnicoCustos({
    required this.tecnicoId,
    this.tipo = 'hora',
    this.valorHora = 0,
    this.salario = 0,
    this.horasMes = 176,
    this.valorKm,
    this.comissaoPct = 0,
  });

  factory TecnicoCustos.fromMap(Map<String, dynamic> m) => TecnicoCustos(
        tecnicoId: m['tecnico_id'].toString(),
        tipo: (m['tipo_pagamento'] ?? 'hora').toString(),
        valorHora: _n(m['valor_hora']),
        salario: _n(m['salario_mensal']),
        horasMes: (m['horas_mes'] as num?)?.toDouble() ?? 176,
        valorKm: (m['valor_km'] as num?)?.toDouble(),
        comissaoPct: _n(m['comissao_pct']),
      );

  /// Custo de uma hora de trabalho, conforme a forma de pagamento.
  double get custoHora {
    if (tipo == 'salario') return horasMes > 0 ? salario / horasMes : 0;
    if (tipo == 'hora') return valorHora;
    return 0;
  }
}

class MargemRepositorio {
  static String _data(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static Future<List<MargemOs>> buscar(
    DateTime inicio,
    DateTime fim, {
    String? tecnicoId,
  }) async {
    final r = await Supabase.instance.client.rpc('margem_por_os', params: {
      'p_inicio': _data(inicio),
      'p_fim': _data(fim),
      if (tecnicoId != null) 'p_tecnico': tecnicoId,
    });

    return (r as List)
        .map((e) => MargemOs.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// Custos individuais de um técnico (null = ainda não cadastrado).
  static Future<TecnicoCustos?> carregarCustosTecnico(String tecnicoId) async {
    final r = await Supabase.instance.client
        .from('tecnico_custos')
        .select()
        .eq('tecnico_id', tecnicoId)
        .maybeSingle();

    return r == null ? null : TecnicoCustos.fromMap(r);
  }

  static Future<void> salvarCustosTecnico(
    String empresaId,
    TecnicoCustos c,
  ) async {
    await Supabase.instance.client.from('tecnico_custos').upsert({
      'tecnico_id': c.tecnicoId,
      'empresa_id': empresaId,
      'tipo_pagamento': c.tipo,
      'valor_hora': c.valorHora,
      'salario_mensal': c.salario,
      'horas_mes': c.horasMes,
      'valor_km': c.valorKm,
      'comissao_pct': c.comissaoPct,
      'atualizado_em': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'tecnico_id');
  }

  static Future<(String, double)> carregarCustoHora() async {
    final (id, r) = await ConfigRotas.carregar();
    return (id, _n(r?['custo_hora_tecnico']));
  }

  static Future<void> salvarCustoHora(String empresaId, double valor) =>
      ConfigRotas.salvar(empresaId, {'custo_hora_tecnico': valor});

  static String erro(Object e) {
    final t = e.toString();
    if (t.contains('margem_por_os') ||
        t.contains('tecnico_custos') ||
        t.contains('custo_hora_tecnico') ||
        t.contains('PGRST202') ||
        t.contains('42883')) {
      return 'O painel ainda não está pronto no banco. '
          'Rode o arquivo 40_margem_por_os.sql no SQL Editor do Supabase.';
    }
    return ConfigRotas.erro(e);
  }
}
