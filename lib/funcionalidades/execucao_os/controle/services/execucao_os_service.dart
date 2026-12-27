import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../dados/servicos/execucao_local_service.dart';

class ExecucaoOSService {
  final supabase = Supabase.instance.client;
  final ExecucaoLocalService localService = ExecucaoLocalService();
  static bool _sincronizacaoEmAndamento = false;

  /// Sempre UTC para o banco. Sem isso o início ia em UTC e o fim no horário
  /// local, e o fim ficava 3 horas antes do que deveria. Também corrige o que
  /// estava guardado no aparelho no formato antigo.
  static String _utc(dynamic valor) =>
      (DateTime.tryParse(valor?.toString() ?? '') ?? DateTime.now())
          .toUtc()
          .toIso8601String();

  /// Envia conclusões pendentes e as evidências guardadas no dispositivo.
  /// Os caminhos determinísticos tornam uploads repetidos seguros.
  Future<int> sincronizarPendentes() async {
    if (_sincronizacaoEmAndamento) return 0;
    _sincronizacaoEmAndamento = true;
    var concluidas = 0;
    try {
      final pendentes = await localService.listarPendentes();
      for (final dados in pendentes) {
        final id = dados['execucao_id']?.toString();
        if (id == null || id.isEmpty) continue;
        try {
          await localService.marcarSincronizando(execucaoId: id);
          await garantirExecucaoRemota(execucaoId: id);

          final agora = _utc(null);
          final linha = await supabase.from('execucoes_os').update({
            'solicitacao_cliente': (dados['solicitacao'] ?? '').toString(),
            'defeito_constatado': (dados['defeito'] ?? '').toString(),
            'solucao_aplicada': (dados['solucao'] ?? '').toString(),
            'observacao_final': (dados['observacao_final'] ?? '').toString(),
            'status_final': dados['status_final'] ?? 'concluido',
            'reparo_efetuado': dados['reparo_efetuado'] == true,
            'modelo_checklist': dados['modelo_checklist'],
            'checklist': dados['checklist'] ?? <dynamic>[],
            'dados_tecnicos': dados['dados_tecnicos'] ?? <String, dynamic>{},
            'fim_execucao': _utc(dados['fim_execucao']),
            'duracao_segundos': dados['duracao_segundos'] ?? dados['segundos'] ?? 0,
            'status_execucao': 'finalizado',
            'updated_at': agora,
            // Só envia quando preenchido (a coluna vem do SQL 55).
            if ((dados['assinante_cliente_nome'] ?? '').toString().trim().isNotEmpty)
              'assinante_cliente_nome':
                  dados['assinante_cliente_nome'].toString().trim(),
          }).eq('id', id).select('id');
          if (linha.isEmpty) throw Exception('Execução não encontrada no servidor.');

          final midias = await localService.carregarTodasMidias(id);
          final uploads = <Future<String>>[];
          final caminhosAtualizar = <String, String>{};
          for (final item in midias.entries) {
            final nome = item.key.toLowerCase();
            final coluna = nome.startsWith('foto_inicio.')
                ? 'foto_inicio'
                : nome.startsWith('foto_fim.')
                    ? 'foto_fim'
                    : nome.startsWith('assinatura_cliente.')
                        ? 'assinatura_cliente_url'
                        : nome.startsWith('assinatura_tecnico.')
                            ? 'assinatura_tecnico_url'
                            : null;
            if (coluna == null) continue;

            final caminho = 'execucoes/${id}_$nome';
            caminhosAtualizar[coluna] = caminho;
            uploads.add(supabase.storage.from('execucoes-os').uploadBinary(
                  caminho,
                  item.value,
                  fileOptions: const FileOptions(upsert: true),
                ));
          }
          if (uploads.isNotEmpty) {
            await Future.wait(uploads);
            await supabase.from('execucoes_os')
                .update(caminhosAtualizar).eq('id', id);
          }

          final osId = dados['ordem_servico_id'];
          if (osId == null) throw Exception('Execução sem ordem de serviço vinculada.');
          final osAtualizada = await supabase.from('ordens_servico').update({
            'status': dados['status_final'] ?? 'concluido',
            'updated_at': agora,
          }).eq('id', osId).select('id');
          if (osAtualizada.isEmpty) throw Exception('A OS não foi atualizada no servidor.');

          await localService.marcarSincronizada(execucaoId: id);
          concluidas++;
        } catch (e, stack) {
          debugPrint('Falha ao sincronizar execução $id: $e');
          debugPrint('$stack');
          await localService.registrarFalha(execucaoId: id, erro: e.toString());
        }
      }
    } finally {
      _sincronizacaoEmAndamento = false;
    }
    return concluidas;
  }

  // =========================================================
  // BUSCAR EXECUÇÃO ATIVA NO SUPABASE
  // =========================================================

  Future<Map<String, dynamic>?> buscarExecucaoAtiva({
    required int ordemServicoId,
    required String tecnicoId,
  }) async {
    final resposta = await supabase
        .from('execucoes_os')
        .select()
        .eq('ordem_servico_id', ordemServicoId)
        .eq('tecnico_id', tecnicoId)
        .eq('status_execucao', 'EM_EXECUCAO')
        .order('inicio_execucao', ascending: false)
        .limit(1)
        .maybeSingle();

    if (resposta == null) {
      debugPrint(
        'NENHUMA EXECUÇÃO ATIVA REMOTA ENCONTRADA. OS: $ordemServicoId',
      );

      return null;
    }

    final dados = Map<String, dynamic>.from(resposta);

    debugPrint('EXECUÇÃO ATIVA ENCONTRADA NO SUPABASE');
    debugPrint('ID: ${dados['id']}');
    debugPrint('OS: ${dados['ordem_servico_id']}');
    debugPrint('STATUS: ${dados['status_execucao']}');

    return dados;
  }

  // =========================================================
  // GARANTIR QUE A EXECUÇÃO EXISTA NO SUPABASE
  // =========================================================

  Future<void> garantirExecucaoRemota({required String execucaoId}) async {
    final dadosLocais = await localService.carregar(execucaoId);

    if (dadosLocais == null) {
      throw Exception(
        'Execução não encontrada no armazenamento local: $execucaoId',
      );
    }

    final ordemServicoId = dadosLocais['ordem_servico_id'];
    final tecnicoId = dadosLocais['tecnico_id'];
    final inicioExecucao = dadosLocais['inicio_execucao'];

    if (ordemServicoId == null || tecnicoId == null) {
      throw Exception(
        'Não foi possível identificar a OS ou o técnico '
        'para criar a execução no servidor.',
      );
    }

    // Primeiro verifica se a execução já existe.
    final existente = await supabase
        .from('execucoes_os')
        .select('id')
        .eq('id', execucaoId)
        .maybeSingle();

    if (existente != null) {
      await localService.marcarCriacaoSincronizada(execucaoId: execucaoId);

      debugPrint('EXECUÇÃO JÁ EXISTE NO SUPABASE: $execucaoId');
      return;
    }

    // Cria usando exatamente o UUID gerado no dispositivo.
    await supabase.from('execucoes_os').upsert({
      'id': execucaoId,
      'ordem_servico_id': ordemServicoId,
      'tecnico_id': tecnicoId,
      'status_execucao': 'EM_EXECUCAO',
      'inicio_execucao': _utc(inicioExecucao),
    }, onConflict: 'id');

    await localService.marcarCriacaoSincronizada(execucaoId: execucaoId);

    debugPrint('EXECUÇÃO CRIADA NO SUPABASE: $execucaoId');
  }

  // =========================================================
  // SALVAR EXECUÇÃO COMPLETA
  // =========================================================

  Future<void> salvarExecucaoCompleta({
    required String execucaoId,
    required String solicitacao,
    required String defeito,
    required String solucao,
    required String observacaoFinal,
    required String statusFinal,
    required bool reparoEfetuado,
    String? modeloChecklist,
    List<Map<String, dynamic>>? checklist,
    Map<String, dynamic>? dadosTecnicos,
  }) async {
    try {
      debugPrint('================================');
      debugPrint('SALVAR EXECUCAO COMPLETA');
      debugPrint('EXECUCAO ID: $execucaoId');
      debugPrint('MODELO CHECKLIST: $modeloChecklist');

      if (execucaoId.trim().isEmpty) {
        throw Exception('Execução ID inválido');
      }

      final dados = <String, dynamic>{
        'solicitacao_cliente': solicitacao.trim(),
        'defeito_constatado': defeito.trim(),
        'solucao_aplicada': solucao.trim(),
        'observacao_final': observacaoFinal.trim(),
        'status_final': statusFinal,
        'reparo_efetuado': reparoEfetuado,
        'updated_at': _utc(null),
        if (modeloChecklist != null && modeloChecklist.isNotEmpty)
          'modelo_checklist': modeloChecklist,
        if (checklist != null) 'checklist': checklist,
        if (dadosTecnicos != null) 'dados_tecnicos': dadosTecnicos,
      };

      debugPrint('DADOS ENVIADOS:');
      debugPrint(dados.toString());

      // 1. Salvar primeiro no dispositivo.
      await localService.salvar(
        execucaoId: execucaoId,
        dados: {
          'solicitacao': solicitacao.trim(),
          'defeito': defeito.trim(),
          'solucao': solucao.trim(),
          'observacao_final': observacaoFinal.trim(),
          'status_final': statusFinal,
          'reparo_efetuado': reparoEfetuado,
          if (modeloChecklist != null) 'modelo_checklist': modeloChecklist,
          if (checklist != null) 'checklist': checklist,
          if (dadosTecnicos != null) 'dados_tecnicos': dadosTecnicos,
        },
      );

      // 2. Garantir a existência da linha no Supabase.
      await garantirExecucaoRemota(execucaoId: execucaoId);

      // 3. Atualizar os dados do formulário no servidor.
      final response = await supabase
          .from('execucoes_os')
          .update(dados)
          .eq('id', execucaoId)
          .select();

      if (response.isEmpty) {
        throw Exception('Nenhuma execução foi atualizada no banco.');
      }

      debugPrint('================================');
      debugPrint('EXECUÇÃO SALVA COM SUCESSO');
      debugPrint(response.toString());
      debugPrint('================================');
    } on PostgrestException catch (e) {
      debugPrint('POSTGREST ERROR SALVAR EXECUCAO');
      debugPrint('Código: ${e.code}');
      debugPrint('Mensagem: ${e.message}');
      debugPrint('Detalhes: ${e.details}');
      rethrow;
    } catch (e, stack) {
      debugPrint('================================');
      debugPrint('ERRO SALVAR EXECUCAO COMPLETA');
      debugPrint(e.toString());
      debugPrint(stack.toString());
      debugPrint('================================');
      rethrow;
    }
  }

  // =========================================================
  // INICIAR EXECUÇÃO NO SUPABASE
  // =========================================================

  Future<void> iniciarExecucaoRemota({
    required String execucaoId,
    required int ordemServicoId,
    required String tecnicoId,
    required String inicioExecucao,
  }) async {
    debugPrint('================================');
    debugPrint('INICIANDO EXECUÇÃO REMOTA');
    debugPrint('EXECUÇÃO: $execucaoId');
    debugPrint('OS: $ordemServicoId');
    debugPrint('TÉCNICO: $tecnicoId');

    // Cria a execução com o mesmo UUID do Sembast.
    await supabase.from('execucoes_os').upsert({
      'id': execucaoId,
      'ordem_servico_id': ordemServicoId,
      'tecnico_id': tecnicoId,
      'status_execucao': 'EM_EXECUCAO',
      'inicio_execucao': _utc(inicioExecucao),
    }, onConflict: 'id');

    // Atualiza imediatamente o status da OS.
    final resposta = await supabase
        .from('ordens_servico')
        .update({'status': 'EM_EXECUCAO'})
        .eq('id', ordemServicoId)
        .select();

    if (resposta.isEmpty) {
      throw Exception(
        'Execução criada, mas não foi possível atualizar o status da OS.',
      );
    }

    // Marca a criação remota como sincronizada.
    await localService.marcarCriacaoSincronizada(execucaoId: execucaoId);

    debugPrint('EXECUÇÃO REMOTA INICIADA COM SUCESSO');
    debugPrint('OS ATUALIZADA PARA EM_EXECUCAO');
    debugPrint('================================');
  }

  // =========================================================
  // FINALIZAR EXECUÇÃO
  // =========================================================

  Future<void> finalizarExecucao({
    required String execucaoId,
    required dynamic ordemServicoId,
    required int duracaoSegundos,
    required String statusFinal,
  }) async {
    try {
      debugPrint('================================');
      debugPrint('FINALIZAR EXECUCAO');
      debugPrint('EXECUCAO ID: $execucaoId');
      debugPrint('OS ID: $ordemServicoId');
      debugPrint('STATUS FINAL: $statusFinal');
      debugPrint('DURACAO: $duracaoSegundos');
      debugPrint('================================');

      if (execucaoId.trim().isEmpty) {
        throw Exception('Execução ID inválido');
      }

      if (ordemServicoId == null) {
        throw Exception('Ordem de serviço inválida');
      }

      // Garante que a execução também exista antes de finalizar.
      await garantirExecucaoRemota(execucaoId: execucaoId);

      final agora = _utc(null);

      final dadosExecucao = {
        'fim_execucao': agora,
        'duracao_segundos': duracaoSegundos,
        'status_execucao': 'finalizado',
        'status_final': statusFinal,
        'updated_at': agora,
      };

      final responseExecucao = await supabase
          .from('execucoes_os')
          .update(dadosExecucao)
          .eq('id', execucaoId)
          .select();

      if (responseExecucao.isEmpty) {
        throw Exception('Falha ao finalizar execução no banco');
      }

      debugPrint('EXECUÇÃO FINALIZADA');
      debugPrint(responseExecucao.toString());

      final responseOs = await supabase
          .from('ordens_servico')
          .update({'status': statusFinal, 'updated_at': agora})
          .eq('id', ordemServicoId)
          .select();

      if (responseOs.isEmpty) {
        throw Exception('Falha ao atualizar status da OS');
      }

      debugPrint('STATUS OS ATUALIZADO');
      debugPrint(responseOs.toString());

      final execucaoFinal = await supabase
          .from('execucoes_os')
          .select()
          .eq('id', execucaoId)
          .maybeSingle();

      if (execucaoFinal == null) {
        throw Exception('Execução final não encontrada');
      }

      debugPrint('EXECUCAO FINAL BANCO');
      debugPrint(execucaoFinal.toString());
    } on PostgrestException catch (e) {
      debugPrint('POSTGREST ERROR FINALIZAR');
      debugPrint(e.message);
      rethrow;
    } catch (e, stack) {
      debugPrint('ERRO FINALIZAR EXECUCAO');
      debugPrint(e.toString());
      debugPrint(stack.toString());
      rethrow;
    }
  }
}
