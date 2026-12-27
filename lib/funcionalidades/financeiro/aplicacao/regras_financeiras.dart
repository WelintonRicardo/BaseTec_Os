import 'package:supabase_flutter/supabase_flutter.dart';

/// Regras e parâmetros financeiros da empresa.
/// O banco aplica as regras (aprovação automática, prazo, categoria...)
/// e o app usa os demais valores (meta, juros, alertas dos relatórios).
class RegrasFinanceiras {
  bool exigirCategoria;
  double aprovacaoAcima;
  int retroativoDias;
  double multaPct;
  double jurosMesPct;
  bool tecnicoLancaDespesa;

  double metaLucroMensal;

  int alertaQuedaReceita;
  int alertaAltaDespesa;
  int alertaCustoTecnico;
  int alertaPerdaVisitas;
  int alertaMargemServico;
  int alertaDependenciaCliente;
  int alertaDiasVencimento;

  RegrasFinanceiras({
    this.exigirCategoria = true,
    this.aprovacaoAcima = 0,
    this.retroativoDias = 30,
    this.multaPct = 2,
    this.jurosMesPct = 1,
    this.tecnicoLancaDespesa = true,
    this.metaLucroMensal = 0,
    this.alertaQuedaReceita = 15,
    this.alertaAltaDespesa = 15,
    this.alertaCustoTecnico = 40,
    this.alertaPerdaVisitas = 10,
    this.alertaMargemServico = 15,
    this.alertaDependenciaCliente = 50,
    this.alertaDiasVencimento = 7,
  });

  static double _d(dynamic v, double padrao) =>
      double.tryParse(v?.toString() ?? '') ?? padrao;

  static int _i(dynamic v, int padrao) =>
      (double.tryParse(v?.toString() ?? '') ?? padrao.toDouble()).round();

  factory RegrasFinanceiras.fromMap(Map<String, dynamic> m) {
    return RegrasFinanceiras(
      exigirCategoria: m['exigir_categoria'] as bool? ?? true,
      aprovacaoAcima: _d(m['aprovacao_acima'], 0),
      retroativoDias: _i(m['retroativo_dias'], 30),
      multaPct: _d(m['multa_atraso_pct'], 2),
      jurosMesPct: _d(m['juros_mes_pct'], 1),
      tecnicoLancaDespesa: m['tecnico_lanca_despesa'] as bool? ?? true,
      metaLucroMensal: _d(m['meta_lucro_mensal'], 0),
      alertaQuedaReceita: _i(m['alerta_queda_receita_pct'], 15),
      alertaAltaDespesa: _i(m['alerta_alta_despesa_pct'], 15),
      alertaCustoTecnico: _i(m['alerta_custo_tecnico_pct'], 40),
      alertaPerdaVisitas: _i(m['alerta_perda_visitas_pct'], 10),
      alertaMargemServico: _i(m['alerta_margem_servico_pct'], 15),
      alertaDependenciaCliente: _i(m['alerta_dependencia_cliente_pct'], 50),
      alertaDiasVencimento: _i(m['alerta_dias_vencimento'], 7),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'exigir_categoria': exigirCategoria,
      'aprovacao_acima': aprovacaoAcima,
      'retroativo_dias': retroativoDias,
      'multa_atraso_pct': multaPct,
      'juros_mes_pct': jurosMesPct,
      'tecnico_lanca_despesa': tecnicoLancaDespesa,
      'meta_lucro_mensal': metaLucroMensal,
      'alerta_queda_receita_pct': alertaQuedaReceita,
      'alerta_alta_despesa_pct': alertaAltaDespesa,
      'alerta_custo_tecnico_pct': alertaCustoTecnico,
      'alerta_perda_visitas_pct': alertaPerdaVisitas,
      'alerta_margem_servico_pct': alertaMargemServico,
      'alerta_dependencia_cliente_pct': alertaDependenciaCliente,
      'alerta_dias_vencimento': alertaDiasVencimento,
    };
  }

  RegrasFinanceiras copia() => RegrasFinanceiras.fromMap(toMap());

  /// Valor de uma conta vencida com multa e juros (juros proporcionais
  /// aos dias de atraso).
  double valorComEncargos(double valor, int diasAtraso) {
    if (diasAtraso <= 0) return valor;

    return valor +
        valor * multaPct / 100 +
        valor * (jurosMesPct / 100) * (diasAtraso / 30);
  }
}

class RegrasFinanceirasRepositorio {
  RegrasFinanceirasRepositorio._();

  static final SupabaseClient _db = Supabase.instance.client;

  /// Lê as regras da empresa. Sem nada salvo, devolve os padrões.
  static Future<RegrasFinanceiras> obter() async {
    final r = await _db.rpc('obter_regras_financeiras');

    if (r is Map) {
      return RegrasFinanceiras.fromMap(Map<String, dynamic>.from(r));
    }

    return RegrasFinanceiras();
  }

  /// Mesma leitura, mas nunca falha (usa padrões se algo der errado).
  static Future<RegrasFinanceiras> obterOuPadrao() async {
    try {
      return await obter();
    } catch (_) {
      return RegrasFinanceiras();
    }
  }

  static Future<void> salvar(RegrasFinanceiras regras) async {
    await _db.rpc('salvar_regras_financeiras', params: {'p': regras.toMap()});
  }
}
