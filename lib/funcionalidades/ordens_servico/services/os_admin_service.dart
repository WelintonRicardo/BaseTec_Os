
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class OsAdminService {
  final SupabaseClient _supabase = Supabase.instance.client;

  /// Avisa as telas abertas neste aparelho (ex.: painel do administrativo)
  /// que uma OS foi cancelada, excluída ou alterada, para recarregarem na hora.
  static final StreamController<void> _mudancas =
      StreamController<void>.broadcast();

  static Stream<void> get mudancas => _mudancas.stream;

  static void _avisarMudanca() {
    if (!_mudancas.isClosed) _mudancas.add(null);
  }

  // =========================================================
  // CANCELAR OS
  // =========================================================

  Future<bool> cancelarOS({
    required String osId,
  }) async {
    try {
      debugPrint('CANCELANDO OS: $osId');

      final alteradas = await _supabase
          .from('ordens_servico')
          .update({
            'status': 'cancelada',
          })
          .eq('id', osId)
          .select('id');

      // Se o banco bloquear a alteração (permissão), a lista vem vazia.
      if (alteradas.isEmpty) {
        debugPrint('CANCELAMENTO NÃO APLICADO: nenhuma linha alterada.');
        return false;
      }

      debugPrint('OS CANCELADA');

      _avisarMudanca();

      return true;
    } catch (e) {
      debugPrint('ERRO AO CANCELAR OS: $e');

      return false;
    }
  }

  // =========================================================
  // EXCLUIR OS
  // =========================================================

  Future<bool> excluirOS({
    required String osId,
  }) async {
    try {
      debugPrint('EXCLUINDO OS: $osId');

      final excluidas = await _supabase
          .from('ordens_servico')
          .delete()
          .eq('id', osId)
          .select('id');

      // O Supabase não dá erro quando a permissão (RLS) bloqueia a exclusão:
      // ele só não apaga nada. Por isso confere se alguma linha foi apagada.
      if (excluidas.isEmpty) {
        debugPrint(
          'EXCLUSÃO NÃO APLICADA: nenhuma linha apagada (permissão do banco?).',
        );
        return false;
      }

      debugPrint('OS EXCLUIDA');

      _avisarMudanca();

      return true;
    } catch (e) {
      debugPrint('ERRO AO EXCLUIR OS: $e');

      return false;
    }
  }

  // =========================================================
  // ALTERAR STATUS
  // =========================================================

  Future<bool> alterarStatus({
    required String osId,
    required String novoStatus,
  }) async {
    try {
      debugPrint('ALTERANDO STATUS DA OS: $osId');
      debugPrint('NOVO STATUS: $novoStatus');

      await _supabase
          .from('ordens_servico')
          .update({
            'status': novoStatus,
          })
          .eq('id', osId);

      debugPrint('STATUS ALTERADO');

      return true;
    } catch (e) {
      debugPrint('ERRO AO ALTERAR STATUS: $e');

      return false;
    }
  }

  // =========================================================
  // REAGENDAR OS
  // =========================================================
  //
  // Atualiza somente a janela de atendimento da OS.
  //
  // Não cria uma nova OS.
  // Não cria uma nova estrutura de agendamento.
  //
  // A lista do administrador utiliza:
  //   janela_inicio_agendada
  //
  // Portanto, ao alterar a data, a OS automaticamente deixa
  // de aparecer no dia antigo e passa a aparecer no novo dia
  // após a atualização/realtime.
  //
  // =========================================================

  Future<bool> reagendarOS({
    required String osId,
    required DateTime novaDataInicio,
    required DateTime novaDataFim,
  }) async {
    try {
      debugPrint('========================================');
      debugPrint('REAGENDANDO OS');
      debugPrint('OS ID: $osId');
      debugPrint('NOVO INÍCIO: $novaDataInicio');
      debugPrint('NOVO FIM: $novaDataFim');
      debugPrint('========================================');

      // -------------------------------------------------------
      // VALIDAÇÃO
      // -------------------------------------------------------

      if (novaDataFim.isBefore(novaDataInicio)) {
        debugPrint(
          'ERRO: horário final anterior ao horário inicial.',
        );

        return false;
      }

      // -------------------------------------------------------
      // ATUALIZAR AGENDAMENTO
      // -------------------------------------------------------

      await _supabase
          .from('ordens_servico')
          .update({
            // Hora local convertida para UTC (com fuso). Sem isso o banco
            // entendia 08:00 como 08:00 UTC e a OS aparecia às 05:00.
            'janela_inicio_agendada':
                novaDataInicio.toUtc().toIso8601String(),
            'janela_fim_agendada':
                novaDataFim.toUtc().toIso8601String(),
          })
          .eq('id', osId);

      debugPrint('AGENDAMENTO ATUALIZADO COM SUCESSO');

      return true;
    } catch (e) {
      debugPrint('ERRO AO REAGENDAR OS: $e');

      return false;
    }
  }
}
