
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../repositorios/financeiro_repository.dart';
import '../../dominio/modelos/transacao_model.dart';

class FinanceiroService {
  final SupabaseClient _supabase = Supabase.instance.client;
  final FinanceiroRepository _repository = FinanceiroRepository();

  RealtimeChannel? _canal;

  // ==========================================================
  // BUSCAR LANÇAMENTOS E GASTOS DO PERÍODO
  // ==========================================================

  Future<List<Transacao>> buscarTransacoes({
    required DateTime dataInicial,
    required DateTime dataFinal,
  }) async {
    debugPrint('');
    debugPrint('========== DIAGNÓSTICO FINANCEIRO ==========');
    debugPrint('PERÍODO INICIAL: $dataInicial');
    debugPrint('PERÍODO FINAL: $dataFinal');

    try {
      final empresaId = await _repository.obterEmpresaId();

      debugPrint('EMPRESA DO USUÁRIO: $empresaId');

      if (empresaId == null) {
        debugPrint('ERRO: empresa não encontrada.');
        debugPrint('============================================');
        return [];
      }

      final lancamentos = await _repository.listarLancamentos(
        dataInicial: dataInicial,
        dataFinal: dataFinal,
      );

      final gastos = await _repository.listarGastosTecnicos(
        dataInicial: dataInicial,
        dataFinal: dataFinal,
      );

      debugPrint('LANÇAMENTOS ENCONTRADOS: ${lancamentos.length}');
      debugPrint('GASTOS ENCONTRADOS: ${gastos.length}');

      final resultado = <Transacao>[];

      // ======================================================
      // PROCESSAR LANÇAMENTOS FINANCEIROS
      // ======================================================

      for (final item in lancamentos) {
        final valor = double.tryParse(
              item['valor']?.toString() ?? '',
            ) ??
            0;

        final data = DateTime.tryParse(
          item['data_lancamento']?.toString() ?? '',
        );

        if (data == null) {
          debugPrint(
            'LANÇAMENTO IGNORADO: data inválida. ID: ${item['id']}',
          );
          continue;
        }

        final tipo = item['tipo']
                ?.toString()
                .trim()
                .toLowerCase() ??
            '';

        resultado.add(
          Transacao(
            id: item['id'].toString(),
            descricao: item['titulo']?.toString() ?? 'Sem descrição',
            valor: valor,
            data: data,
            isReceita: tipo == 'receita',
            categoria: item['categoria']?.toString() ?? 'Geral',
            status: item['status']?.toString().trim().toLowerCase(),
            origem: item['origem']?.toString() ?? 'financeiro',
          ),
        );
      }

      // ======================================================
      // PROCESSAR GASTOS DOS TÉCNICOS
      // ======================================================

      int gastosPendentes = 0;
      int gastosAprovados = 0;
      int gastosRejeitados = 0;

      double valorPendentes = 0;

      for (final item in gastos) {
        final status = item['status']
                ?.toString()
                .trim()
                .toLowerCase() ??
            '';

        if (status != 'aprovado' &&
            status != 'pendente' &&
            status != 'rejeitado') {
          debugPrint(
            'GASTO IGNORADO: status desconhecido "$status" '
            '| ID: ${item['id']}',
          );
          continue;
        }

        final valor = double.tryParse(
              item['valor']?.toString() ?? '',
            ) ??
            0;

        final data = DateTime.tryParse(
          item['data_gasto']?.toString() ?? '',
        );

        if (data == null) {
          debugPrint(
            'GASTO IGNORADO: data inválida | ID: ${item['id']}',
          );
          continue;
        }

        final descricao = item['descricao']?.toString().trim();
        final categoria = item['categoria']?.toString().trim();

        if (status == 'pendente') {
          gastosPendentes++;
          valorPendentes += valor;
        } else if (status == 'aprovado') {
          gastosAprovados++;
        } else if (status == 'rejeitado') {
          gastosRejeitados++;
        }

        resultado.add(
          Transacao(
            id: 'gasto_${item['id']}',
            descricao: descricao == null || descricao.isEmpty
                ? 'Gasto técnico'
                : descricao,
            valor: valor,
            data: data,
            isReceita: false,
            categoria: categoria == null || categoria.isEmpty
                ? 'Despesas técnicas'
                : categoria,
            status: status,
            origem: 'gasto_tecnico',
          ),
        );
      }

      // ======================================================
      // ORGANIZAR RESULTADO
      // ======================================================

      resultado.sort(
        (a, b) => b.data.compareTo(a.data),
      );

      debugPrint('');
      debugPrint('---------- RESUMO DO DIAGNÓSTICO ----------');
      debugPrint('LANÇAMENTOS: ${lancamentos.length}');
      debugPrint('GASTOS RECEBIDOS: ${gastos.length}');
      debugPrint('GASTOS PENDENTES: $gastosPendentes');
      debugPrint('VALOR PENDENTE: R\$ ${valorPendentes.toStringAsFixed(2)}');
      debugPrint('GASTOS APROVADOS: $gastosAprovados');
      debugPrint('GASTOS REJEITADOS: $gastosRejeitados');
      debugPrint('TOTAL DE TRANSAÇÕES: ${resultado.length}');
      debugPrint('============================================');
      debugPrint('');

      return resultado;
    } catch (e, stackTrace) {
      debugPrint('ERRO AO BUSCAR TRANSAÇÕES: $e');
      debugPrint('$stackTrace');
      debugPrint('============================================');

      rethrow;
    }
  }

  // ==========================================================
  // INICIAR ESCUTA DAS O.S
  // ==========================================================

  Future<void> iniciar() async {
    final empresaId = await _repository.obterEmpresaId();

    if (empresaId == null) {
      debugPrint('Empresa não encontrada');
      return;
    }

    await _canal?.unsubscribe();

    _canal = _supabase.channel('financeiro-os-$empresaId');

    // NOVA O.S
    _canal!
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'ordens_servico',
          callback: (payload) async {
            try {
              final os = payload.newRecord;

              if (os['empresa_id']?.toString() != empresaId) {
                return;
              }

              await gerarReceitaOS(os);
            } catch (e) {
              debugPrint('Erro realtime INSERT financeiro: $e');
            }
          },
        )

        // O.S EDITADA
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'ordens_servico',
          callback: (payload) async {
            try {
              final os = payload.newRecord;

              if (os['empresa_id']?.toString() != empresaId) {
                return;
              }

              await gerarReceitaOS(os);
            } catch (e) {
              debugPrint('Erro realtime UPDATE financeiro: $e');
            }
          },
        )
        .subscribe();

    debugPrint('Realtime financeiro iniciado empresa $empresaId');
  }

  // ==========================================================
  // GERAR OU ATUALIZAR RECEITA DA O.S
  // ==========================================================

  Future<void> gerarReceitaOS(Map<String, dynamic> os) async {
    try {
      final origemId = os['id']?.toString();

      if (origemId == null) return;

      await _repository.gerarLancamentoPorOS(os);

      debugPrint(
        'Financeiro sincronizado com OS $origemId',
      );
    } catch (e) {
      debugPrint('Erro gerarReceitaOS: $e');
    }
  }

  // ==========================================================
  // IMPORTAR E SINCRONIZAR O.S EXISTENTES
  // ==========================================================

  Future<void> sincronizarOSExistentes() async {
    final empresaId = await _repository.obterEmpresaId();

    if (empresaId == null) return;

    final listaOS = await _supabase
        .from('ordens_servico')
        .select()
        .eq('empresa_id', empresaId);

    debugPrint('OS encontradas: ${listaOS.length}');

    for (final item in listaOS) {
      await gerarReceitaOS(
        Map<String, dynamic>.from(item),
      );
    }
  }

  // ==========================================================
  // FINALIZAR
  // ==========================================================

  Future<void> dispose() async {
    await _canal?.unsubscribe();
  }
}
