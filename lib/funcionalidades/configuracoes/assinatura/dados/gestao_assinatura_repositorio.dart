import 'package:supabase_flutter/supabase_flutter.dart';

import 'contratacao_modelos.dart';

/// Resultado do cálculo de uma mudança de plano / de técnicos.
class SimulacaoMudanca {
  final String plano;
  final String planoCodigo;
  final int tecnicosAdicionaisDepois;
  final int tecnicosTotalDepois;
  final double mensalAtual;
  final double novoValorMensal;

  /// 'upgrade' (paga a diferença agora) ou 'na_renovacao' (vale no próximo ciclo).
  final String tipoMudanca;
  final double valorAgora;
  final int diasRestantes;
  final int diasCiclo;
  final String? proximoVencimento;

  const SimulacaoMudanca({
    required this.plano,
    required this.planoCodigo,
    required this.tecnicosAdicionaisDepois,
    required this.tecnicosTotalDepois,
    required this.mensalAtual,
    required this.novoValorMensal,
    required this.tipoMudanca,
    required this.valorAgora,
    required this.diasRestantes,
    required this.diasCiclo,
    required this.proximoVencimento,
  });

  bool get ehUpgrade => tipoMudanca == 'upgrade';

  factory SimulacaoMudanca.fromMap(Map<String, dynamic> m) {
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    int i(dynamic v) => (v as num?)?.toInt() ?? 0;

    return SimulacaoMudanca(
      plano: (m['plano'] ?? '').toString(),
      planoCodigo: (m['plano_codigo'] ?? '').toString(),
      tecnicosAdicionaisDepois: i(m['tecnicos_adicionais_depois']),
      tecnicosTotalDepois: i(m['tecnicos_total_depois']),
      mensalAtual: d(m['mensal_atual']),
      novoValorMensal: d(m['novo_valor_mensal']),
      tipoMudanca: (m['tipo_mudanca'] ?? '').toString(),
      valorAgora: d(m['valor_agora']),
      diasRestantes: i(m['dias_restantes']),
      diasCiclo: i(m['dias_ciclo']),
      proximoVencimento: m['proximo_vencimento']?.toString(),
    );
  }
}

/// Resposta de uma mudança aplicada.
class ResultadoMudanca {
  /// Mudança que só vale na renovação (nada a pagar agora).
  final bool agendado;
  final String? mensagem;

  /// Upgrade: cobrança Pix/boleto para pagar a diferença.
  final ResultadoContratacao? cobranca;

  const ResultadoMudanca({
    required this.agendado,
    required this.mensagem,
    required this.cobranca,
  });
}

/// Fala com a Edge Function `gerenciar-assinatura` e com o RPC `meu_acesso`.
/// O preço é sempre calculado no servidor.
class GestaoAssinaturaRepositorio {
  GestaoAssinaturaRepositorio({SupabaseClient? cliente})
      : _db = cliente ?? Supabase.instance.client;

  final SupabaseClient _db;

  ErroContratacao _erro(Object e) {
    if (e is ErroContratacao) return e;

    dynamic detalhes;
    int? status;

    try {
      detalhes = (e as dynamic).details;
    } catch (_) {}

    try {
      status = (e as dynamic).status as int?;
    } catch (_) {}

    if (detalhes is Map && detalhes['erro'] != null) {
      return ErroContratacao(
        detalhes['erro'].toString(),
        codigo: detalhes['codigo']?.toString(),
      );
    }

    if (status == 401) {
      return const ErroContratacao(
        'Sua sessão expirou. Entre novamente para continuar.',
      );
    }

    return const ErroContratacao(
      'Não foi possível concluir agora. Verifique sua conexão e tente '
      'novamente.',
    );
  }

  Future<Map<String, dynamic>> _chamar(Map<String, dynamic> corpo) async {
    try {
      final r = await _db.functions.invoke('gerenciar-assinatura', body: corpo);
      final dados = r.data;

      if (dados is Map && dados['ok'] == true) {
        return Map<String, dynamic>.from(dados);
      }

      throw ErroContratacao(
        dados is Map && dados['erro'] != null
            ? dados['erro'].toString()
            : 'Não foi possível concluir a operação.',
        codigo: dados is Map ? dados['codigo']?.toString() : null,
      );
    } catch (e) {
      throw _erro(e);
    }
  }

  Future<SimulacaoMudanca> simularTroca({
    required String planoCodigo,
    required int tecnicos,
  }) async {
    final m = await _chamar({
      'acao': 'simular_troca',
      'plano_codigo': planoCodigo,
      'tecnicos': tecnicos,
    });
    return SimulacaoMudanca.fromMap(m);
  }

  Future<ResultadoMudanca> trocarPlano({
    required String planoCodigo,
    required int tecnicos,
    required MetodoPagamento metodo,
  }) async {
    final m = await _chamar({
      'acao': 'trocar_plano',
      'plano_codigo': planoCodigo,
      'tecnicos': tecnicos,
      'metodo': metodo.codigo,
    });

    if (m['agendado'] == true) {
      return ResultadoMudanca(
        agendado: true,
        mensagem: m['mensagem']?.toString(),
        cobranca: null,
      );
    }

    return ResultadoMudanca(
      agendado: false,
      mensagem: null,
      cobranca: ResultadoContratacao.fromMap(m),
    );
  }

  /// Remove técnicos adicionais (vale na próxima renovação).
  Future<String> reduzirTecnicos(int quantidade) async {
    final m = await _chamar({
      'acao': 'reduzir_tecnicos',
      'quantidade': quantidade,
    });
    return (m['mensagem'] ?? 'Mudança agendada para a próxima renovação.')
        .toString();
  }

  Future<String> cancelar() async {
    final m = await _chamar({'acao': 'cancelar'});
    return (m['mensagem'] ?? 'Assinatura cancelada.').toString();
  }

  /// Situação de acesso da empresa. Se o servidor ainda não tiver a função
  /// (SQL não rodado) ou der erro, NÃO bloqueia ninguém.
  Future<AcessoEmpresa> meuAcesso() async {
    try {
      final r = await _db.rpc('meu_acesso');
      if (r is Map) {
        return AcessoEmpresa.fromMap(Map<String, dynamic>.from(r));
      }
    } catch (_) {}
    return const AcessoEmpresa(liberado: true);
  }
}

class AcessoEmpresa {
  final bool liberado;
  final String? motivo;
  final String? mensagem;
  final bool podePagar;

  const AcessoEmpresa({
    required this.liberado,
    this.motivo,
    this.mensagem,
    this.podePagar = false,
  });

  factory AcessoEmpresa.fromMap(Map<String, dynamic> m) => AcessoEmpresa(
        liberado: m['liberado'] != false,
        motivo: m['motivo']?.toString(),
        mensagem: m['mensagem']?.toString(),
        podePagar: m['pode_pagar'] == true,
      );

  /// Acesso liberado, mas com um aviso de cobrança a mostrar.
  bool get emCarencia => liberado && motivo == 'carencia';
}
