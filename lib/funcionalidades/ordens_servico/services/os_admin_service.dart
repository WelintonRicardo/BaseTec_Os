
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class OsAdminService {
  final SupabaseClient _supabase = Supabase.instance.client;

  // =========================================================
  // CANCELAR OS
  // =========================================================

  Future<bool> cancelarOS({
    required String osId,
  }) async {
    try {
      debugPrint('CANCELANDO OS: $osId');

      await _supabase
          .from('ordens_servico')
          .update({
            'status': 'cancelada',
          })
          .eq('id', osId);

      debugPrint('OS CANCELADA');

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

      await _supabase
          .from('ordens_servico')
          .delete()
          .eq('id', osId);

      debugPrint('OS EXCLUIDA');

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
            'janela_inicio_agendada':
                novaDataInicio.toIso8601String(),
            'janela_fim_agendada':
                novaDataFim.toIso8601String(),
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
