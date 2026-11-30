import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RotaRepository {
  final SupabaseClient _supabase;

  RotaRepository(this._supabase);

  // ==========================================================
  // SALVAR ROTA CALCULADA
  // ==========================================================
  //
  // DESABILITADO TEMPORARIAMENTE.
  //
  // A gravação da rota na tabela ordens_servico disparava
  // o Realtime novamente e causava um ciclo infinito:
  //
  // organizar rota → UPDATE OS → Realtime → organizar rota...
  //
  // A rota continua sendo calculada normalmente em memória.
  // ==========================================================

  Future<void> salvarRota(
    List<Map<String, dynamic>> ordens,
  ) async {
    debugPrint(
      'SALVAR ROTA DESABILITADO — evitando loop do Realtime.',
    );

    return;
  }

  // ==========================================================
  // LIMPAR ROTA
  // ==========================================================

  Future<void> limparRota(
    List<int> ids,
  ) async {
    try {
      await _supabase
          .from('ordens_servico')
          .update({
            'ordem_rota': null,
            'km_trecho': null,
            'minutos_trecho': null,
            'km_acumulado': null,
          })
          .inFilter('id', ids);
    } catch (e, s) {
      debugPrint('Erro ao limpar rota: $e');
      debugPrintStack(stackTrace: s);
    }
  }

  // ==========================================================
  // ATUALIZAR APENAS UMA OS
  // ==========================================================

  Future<void> atualizarOS({
    required int id,
    required int ordem,
    required double kmTrecho,
    required int minutosTrecho,
    required double kmAcumulado,
  }) async {
    try {
      await _supabase
          .from('ordens_servico')
          .update({
            'ordem_rota': ordem,
            'km_trecho': kmTrecho,
            'minutos_trecho': minutosTrecho,
            'km_acumulado': kmAcumulado,
            'ultima_otimizacao': DateTime.now().toIso8601String(),
          })
          .eq('id', id);
    } catch (e, s) {
      debugPrint('Erro ao atualizar OS da rota: $e');
      debugPrintStack(stackTrace: s);
    }
  }
}

