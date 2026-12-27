import 'package:supabase_flutter/supabase_flutter.dart';

import 'contratacao_modelos.dart';

/// Valores calculados pelo servidor para adicionar técnicos.
class SimulacaoTecnico {
  final int quantidade;
  final String plano;
  final double precoTecnico;
  final double mensalDosNovos;
  final double valorAgora;
  final int diasRestantes;
  final int diasCiclo;
  final double novoValorMensal;
  final int tecnicosTotalDepois;
  final String? proximoVencimento;

  const SimulacaoTecnico({
    required this.quantidade,
    required this.plano,
    required this.precoTecnico,
    required this.mensalDosNovos,
    required this.valorAgora,
    required this.diasRestantes,
    required this.diasCiclo,
    required this.novoValorMensal,
    required this.tecnicosTotalDepois,
    required this.proximoVencimento,
  });

  factory SimulacaoTecnico.fromMap(Map<String, dynamic> m) {
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    int i(dynamic v) => (v as num?)?.toInt() ?? 0;

    return SimulacaoTecnico(
      quantidade: i(m['quantidade']),
      plano: (m['plano'] ?? '').toString(),
      precoTecnico: d(m['preco_tecnico']),
      mensalDosNovos: d(m['mensal_dos_novos']),
      valorAgora: d(m['valor_agora']),
      diasRestantes: i(m['dias_restantes']),
      diasCiclo: i(m['dias_ciclo']),
      novoValorMensal: d(m['novo_valor_mensal']),
      tecnicosTotalDepois: i(m['tecnicos_total_depois']),
      proximoVencimento: m['proximo_vencimento']?.toString(),
    );
  }

  /// Mensalidade atual (antes de adicionar).
  double get valorMensalAtual => novoValorMensal - mensalDosNovos;
}

/// Fala com a Edge Function `adicionar-tecnico`. O preço é sempre calculado
/// no servidor; o app só envia a quantidade e a forma de pagamento.
class TecnicoAdicionalRepositorio {
  TecnicoAdicionalRepositorio({SupabaseClient? cliente})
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

  Future<SimulacaoTecnico> simular(int quantidade) async {
    try {
      final r = await _db.functions.invoke(
        'adicionar-tecnico',
        body: {'quantidade': quantidade, 'simular': true},
      );

      final dados = r.data;
      if (dados is Map && dados['ok'] == true) {
        return SimulacaoTecnico.fromMap(Map<String, dynamic>.from(dados));
      }

      throw ErroContratacao(
        dados is Map && dados['erro'] != null
            ? dados['erro'].toString()
            : 'Não foi possível calcular o valor.',
        codigo: dados is Map ? dados['codigo']?.toString() : null,
      );
    } catch (e) {
      throw _erro(e);
    }
  }

  Future<ResultadoContratacao> adicionar({
    required int quantidade,
    required MetodoPagamento metodo,
  }) async {
    try {
      final r = await _db.functions.invoke(
        'adicionar-tecnico',
        body: {'quantidade': quantidade, 'metodo': metodo.codigo},
      );

      final dados = r.data;
      if (dados is Map && dados['ok'] == true) {
        return ResultadoContratacao.fromMap(Map<String, dynamic>.from(dados));
      }

      throw ErroContratacao(
        dados is Map && dados['erro'] != null
            ? dados['erro'].toString()
            : 'Não foi possível gerar o pagamento.',
        codigo: dados is Map ? dados['codigo']?.toString() : null,
      );
    } catch (e) {
      throw _erro(e);
    }
  }
}
