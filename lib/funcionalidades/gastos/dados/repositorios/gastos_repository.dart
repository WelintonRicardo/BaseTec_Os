
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../modelos/gasto_model.dart';

class GastosRepository {
  final SupabaseClient _supabase = Supabase.instance.client;

  // =====================================================
  // IDENTIFICAR TÉCNICO LOGADO
  // =====================================================

  Future<Map<String, dynamic>> _buscarTecnicoLogado() async {
    final user = _supabase.auth.currentUser;

    if (user == null) {
      throw Exception('Usuário não autenticado.');
    }

    final response = await _supabase
        .from('tecnicos')
        .select('id, empresa_id, user_id')
        .eq('user_id', user.id)
        .maybeSingle();

    if (response == null) {
      throw Exception('Técnico não encontrado.');
    }

    return Map<String, dynamic>.from(response);
  }

  
  // =====================================================
  // LISTAR OS REALMENTE ATENDIDAS PELO TÉCNICO
  // =====================================================

  Future<List<Map<String, dynamic>>> listarOrdensServicoDoTecnico() async {
    try {
      final tecnico = await _buscarTecnicoLogado();

      // Busca execuções finalizadas pelo técnico.
      final execucoes = await _supabase
          .from('execucoes_os')
          .select(
            'ordem_servico_id, inicio_execucao, fim_execucao, '
            'solicitacao_cliente, defeito_constatado, '
            'solucao_aplicada, status_execucao',
          )
          .eq('tecnico_id', tecnico['id'])
          .not('fim_execucao', 'is', null)
          .order('fim_execucao', ascending: false);

      if (execucoes.isEmpty) {
        return [];
      }

      // Obtém os IDs das OS que possuem atendimento finalizado.
      final idsOS = execucoes
          .map((item) => item['ordem_servico_id'])
          .where((id) => id != null)
          .map((id) => (id as num).toInt())
          .toSet()
          .toList();

      if (idsOS.isEmpty) {
        return [];
      }

      // Busca somente OS existentes, da empresa e do técnico logado.
      final ordens = await _supabase
          .from('ordens_servico')
          .select(
            'id, numero_os, numero_assistencia, nome_segurado, '
            'cliente, servico, descricao_servico, tipo_servico',
          )
          .eq('empresa_id', tecnico['empresa_id'])
          .eq('tecnico_id', tecnico['id'])
          .inFilter('id', idsOS);

      final ordensPorId = <int, Map<String, dynamic>>{};

      for (final item in ordens) {
        final ordem = Map<String, dynamic>.from(item);
        final id = (ordem['id'] as num).toInt();
        ordensPorId[id] = ordem;
      }

      // A lista de execuções já vem ordenada da mais recente para a antiga.
      // Mantemos apenas uma execução por OS.
      final resultado = <Map<String, dynamic>>[];
      final osAdicionadas = <int>{};

      for (final item in execucoes) {
        final idBruto = item['ordem_servico_id'];

        if (idBruto == null) continue;

        final id = (idBruto as num).toInt();

        if (osAdicionadas.contains(id)) continue;

        final ordem = ordensPorId[id];

        if (ordem == null) continue;

        osAdicionadas.add(id);

        final execucao = Map<String, dynamic>.from(item);

        final produto = [
          ordem['servico'],
          ordem['descricao_servico'],
          ordem['tipo_servico'],
        ]
            .where((v) => v != null && v.toString().trim().isNotEmpty)
            .map((v) => v.toString().trim())
            .toSet()
            .join(' / ');

        final detalhesAtendimento = [
          execucao['solicitacao_cliente'],
          execucao['defeito_constatado'],
          execucao['solucao_aplicada'],
        ]
            .where((v) => v != null && v.toString().trim().isNotEmpty)
            .map((v) => v.toString().trim())
            .toSet()
            .join(' | ');

        resultado.add({
          ...ordem,
          'id': id,
          'numero_os': ordem['numero_os'] ??
              ordem['numero_assistencia'] ??
              id.toString(),
          'nome_segurado': ordem['nome_segurado'] ??
              ordem['cliente'] ??
              'Não informado',
          'data_atendimento': execucao['fim_execucao'] ??
              execucao['inicio_execucao'],
          'produto_verificado': [
            produto,
            detalhesAtendimento,
          ].where((v) => v.trim().isNotEmpty).join(' — '),
        });
      }

      return resultado;
    } catch (e, stackTrace) {
      debugPrint('ERRO LISTAR OS ATENDIDAS: $e');
      debugPrint('$stackTrace');
      rethrow;
    }
  }


  // =====================================================
  // PRIMEIRO TEXTO VÁLIDO
  // =====================================================

  String? _primeiroTextoValido(List<String?> valores) {
    for (final valor in valores) {
      if (valor != null && valor.trim().isNotEmpty) {
        return valor.trim();
      }
    }

    return null;
  }

  // =====================================================
  // VALIDAR VÍNCULO DA OS ANTES DE SALVAR
  // =====================================================

  Future<void> _validarOrdemServico({
    required int ordemServicoId,
    required Map<String, dynamic> tecnico,
    bool exigirAtendimentoFinalizado = true,
  }) async {
    final ordem = await _supabase
        .from('ordens_servico')
        .select('id')
        .eq('id', ordemServicoId)
        .eq('empresa_id', tecnico['empresa_id'])
        .eq('tecnico_id', tecnico['id'])
        .maybeSingle();

    if (ordem == null) {
      throw Exception(
        'A OS selecionada não pertence ao técnico logado.',
      );
    }

    // Gasto registrado direto da OS em andamento não exige finalização.
    if (!exigirAtendimentoFinalizado) return;

    // Confirma que existe uma execução finalizada
    // dessa OS pelo técnico autenticado.
    final execucao = await _supabase
        .from('execucoes_os')
        .select('id')
        .eq('ordem_servico_id', ordemServicoId)
        .eq('tecnico_id', tecnico['id'])
        .not('fim_execucao', 'is', null)
        .limit(1);

    if ((execucao as List).isEmpty) {
      throw Exception(
        'Essa OS não possui atendimento finalizado por você.',
      );
    }
  }

  // =====================================================
  // REGISTRAR GASTO
  // =====================================================

  Future<GastoModel> registrarGasto({
    required GastoModel gasto,
    bool exigirAtendimentoFinalizado = true,
  }) async {
    try {
      final tecnico = await _buscarTecnicoLogado();

      final exigeOS =
          gasto.categoria == 'Peças' ||
          gasto.categoria == 'Materiais';

      if (exigeOS) {
        if (gasto.ordemServicoId == null) {
          throw Exception(
            'Selecione uma OS atendida para registrar essa compra.',
          );
        }

        await _validarOrdemServico(
          ordemServicoId: gasto.ordemServicoId!,
          tecnico: tecnico,
          exigirAtendimentoFinalizado: exigirAtendimentoFinalizado,
        );
      }

      final dados = gasto.toMap();

      // Dados de identificação sempre vêm do usuário autenticado.
      dados['empresa_id'] = tecnico['empresa_id'];
      dados['tecnico_id'] = tecnico['id'];

      final response = await _supabase
          .from('gastos_tecnicos')
          .insert(dados)
          .select()
          .single();

      debugPrint('GASTO REGISTRADO COM SUCESSO');

      return GastoModel.fromMap(
        Map<String, dynamic>.from(response),
      );
    } catch (e, stackTrace) {
      debugPrint('ERRO REGISTRAR GASTO: $e');
      debugPrint('$stackTrace');
      rethrow;
    }
  }

  // =====================================================
  // LISTAR GASTOS DO TÉCNICO
  // =====================================================

  Future<List<GastoModel>> listarGastos({
    DateTime? dataInicial,
    DateTime? dataFinal,
    String? categoria,
    String? status,
  }) async {
    try {
      final tecnico = await _buscarTecnicoLogado();

      dynamic consulta = _supabase
          .from('gastos_tecnicos')
          .select()
          .eq('tecnico_id', tecnico['id'].toString());

      if (dataInicial != null) {
        final inicio = DateTime(
          dataInicial.year,
          dataInicial.month,
          dataInicial.day,
        );

        consulta = consulta.gte(
          'data_gasto',
          inicio.toIso8601String(),
        );
      }

      if (dataFinal != null) {
        final proximoDia = DateTime(
          dataFinal.year,
          dataFinal.month,
          dataFinal.day + 1,
        );

        consulta = consulta.lt(
          'data_gasto',
          proximoDia.toIso8601String(),
        );
      }

      if (categoria != null && categoria.isNotEmpty) {
        consulta = consulta.eq('categoria', categoria);
      }

      if (status != null && status.isNotEmpty) {
        consulta = consulta.eq('status', status);
      }

      final response = await consulta.order(
        'data_gasto',
        ascending: false,
      );

      return (response as List)
          .map(
            (item) => GastoModel.fromMap(
              Map<String, dynamic>.from(item),
            ),
          )
          .toList();
    } catch (e, stackTrace) {
      debugPrint('ERRO LISTAR GASTOS: $e');
      debugPrint('$stackTrace');
      rethrow;
    }
  }

  // =====================================================
  // BUSCAR GASTO POR ID
  // =====================================================

  Future<GastoModel?> buscarGastoPorId(String id) async {
    try {
      final tecnico = await _buscarTecnicoLogado();

      final response = await _supabase
          .from('gastos_tecnicos')
          .select()
          .eq('id', id)
          .eq('tecnico_id', tecnico['id'])
          .maybeSingle();

      if (response == null) {
        return null;
      }

      return GastoModel.fromMap(
        Map<String, dynamic>.from(response),
      );
    } catch (e) {
      debugPrint('ERRO BUSCAR GASTO: $e');
      rethrow;
    }
  }

  // =====================================================
  // TOTALIZAR DESPESAS
  // =====================================================

  Future<double> calcularTotalGastos({
    DateTime? dataInicial,
    DateTime? dataFinal,
    String? categoria,
    String? status,
  }) async {
    try {
      final gastos = await listarGastos(
        dataInicial: dataInicial,
        dataFinal: dataFinal,
        categoria: categoria,
        status: status,
      );

      double total = 0;

      for (final gasto in gastos) {
        total += gasto.valor;
      }

      return total;
    } catch (e) {
      debugPrint('ERRO CALCULAR TOTAL GASTOS: $e');
      rethrow;
    }
  }

  // =====================================================
  // RESUMO POR STATUS
  // =====================================================

  Future<Map<String, double>> buscarResumoGastos({
    DateTime? dataInicial,
    DateTime? dataFinal,
  }) async {
    try {
      final gastos = await listarGastos(
        dataInicial: dataInicial,
        dataFinal: dataFinal,
      );

      double pendentes = 0;
      double aprovados = 0;
      double rejeitados = 0;

      for (final gasto in gastos) {
        switch (gasto.status) {
          case 'pendente':
            pendentes += gasto.valor;
            break;
          case 'aprovado':
            aprovados += gasto.valor;
            break;
          case 'rejeitado':
            rejeitados += gasto.valor;
            break;
        }
      }

      return {
        'total': pendentes + aprovados + rejeitados,
        'pendentes': pendentes,
        'aprovados': aprovados,
        'rejeitados': rejeitados,
      };
    } catch (e) {
      debugPrint('ERRO RESUMO GASTOS: $e');
      rethrow;
    }
  }

  // =====================================================
  // TOTAL POR CATEGORIA
  // =====================================================

  Future<Map<String, double>> buscarGastosPorCategoria({
    DateTime? dataInicial,
    DateTime? dataFinal,
  }) async {
    try {
      final gastos = await listarGastos(
        dataInicial: dataInicial,
        dataFinal: dataFinal,
      );

      final Map<String, double> totais = {};

      for (final gasto in gastos) {
        totais[gasto.categoria] =
            (totais[gasto.categoria] ?? 0) + gasto.valor;
      }

      return totais;
    } catch (e) {
      debugPrint('ERRO GASTOS POR CATEGORIA: $e');
      rethrow;
    }
  }
}
