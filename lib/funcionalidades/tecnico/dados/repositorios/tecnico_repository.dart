// lib/funcionalidades/tecnico/dados/repositorios/tecnico_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

import '../../../../compartilhado/utils/filtro_mes.dart';
import '../../../../compartilhado/utils/vinculo_os.dart';

class TecnicoRepository {
  final SupabaseClient _supabase = Supabase.instance.client;

  // ======================================================
  // BUSCA DADOS DO DASHBOARD DO TÉCNICO
  // ======================================================
  //
  // Responsável por:
  //
  // - Buscar técnico logado
  // - Buscar empresa do técnico
  // - Buscar OS do técnico
  // - Calcular estatísticas
  //
  // ======================================================

  Future<Map<String, dynamic>> carregarDashboardTecnico() async {
    try {
      // ======================================================
      // USUÁRIO LOGADO
      // ======================================================

      final user = _supabase.auth.currentUser;

      if (user == null) {
        throw Exception('Usuário não autenticado');
      }

      // ======================================================
      // TÉCNICO
      // ======================================================

      final tecnico = await _supabase
          .from('tecnicos')
          .select()
          .eq('user_id', user.id)
          .maybeSingle();

      if (tecnico == null) {
        throw Exception('Técnico não encontrado');
      }

      // ======================================================
      // EMPRESA
      // ======================================================

      String empresaNome = 'Empresa';

      final empresaId = tecnico['empresa_id'];

      if (empresaId != null) {
        final empresa = await _supabase
            .from('empresas')
            .select('nome')
            .eq('id', empresaId)
            .maybeSingle();

        if (empresa != null) {
          empresaNome = empresa['nome'] ?? 'Empresa';
        }
      }

      // ======================================================
      // ORDENS DE SERVIÇO
      // ======================================================

      final ordens = await _supabase
          .from('ordens_servico')
          .select()
          .eq('tecnico_id', tecnico['id'])
          .eq('deletado', false);

      // Vínculo entre visitas (/1, /2...): o retorno pode ser de outro técnico,
      // então busca as visitas irmãs das OS que estão aguardando peça.
      try {
        final lista = ordens.map((e) => e as Map<String, dynamic>).toList();
        final bases = <String>{};

        for (final o in lista) {
          if (VinculoOS.statusNorm(o['status']) == 'aguardando_peca') {
            final b = VinculoOS.base(o);
            if (b != null) bases.add(b);
          }
        }

        var todas = lista;

        if (bases.isNotEmpty && empresaId != null) {
          final filtro = bases
              .expand((b) => [
                    'numero_assistencia.ilike.$b/%',
                    'numero_os.ilike.$b/%',
                  ])
              .join(',');

          final irmas = await _supabase
              .from('ordens_servico')
              .select('id, numero_assistencia, numero_os, status, deletado')
              .eq('empresa_id', empresaId)
              .or(filtro);

          final ids = lista.map((o) => o['id'].toString()).toSet();

          todas = [
            ...lista,
            ...irmas
                .map((e) => Map<String, dynamic>.from(e as Map))
                .where((o) => !ids.contains(o['id'].toString())),
          ];
        }

        VinculoOS.marcar(todas);
      } catch (e) {
        debugPrint('Vínculo de OS (técnico): $e');
      }

      // ======================================================
      // CONTADORES
      // ======================================================

      int concluidos = 0;
      int pendentes = 0;
      int aguardandoPeca = 0;
      int ausentes = 0;

      for (final os in ordens) {
        // Somente as OS do mês atual entram nos contadores.
        if (!osDoMes(Map<String, dynamic>.from(os))) continue;

        final status = (os['status'] ?? '').toString().trim().toLowerCase();

        switch (status) {
          case 'concluido':
          case 'concluida':
            concluidos++;
            break;

          case 'pendente':
            pendentes++;
            break;

          case 'aguardando_peca':
            if (!VinculoOS.resolvida(Map<String, dynamic>.from(os))) {
              aguardandoPeca++;
            }
            break;

          case 'cliente ausente':
          case 'cliente_ausente':
            ausentes++;
            break;
        }
      }

      // ======================================================
      // TOTAL REAL
      // ======================================================

      final totalOS = concluidos + pendentes + aguardandoPeca + ausentes;

      // ======================================================
      // RETORNO
      // ======================================================

      return {
        'empresa': empresaNome,
        'nomeTecnico': tecnico['nome'] ?? 'Técnico',

        'concluidos': concluidos,
        'pendentes': pendentes,
        'aguardandoPeca': aguardandoPeca,
        'ausentes': ausentes,

        'totalMes': totalOS,
      };
    } catch (e) {
      return {
        'empresa': 'Empresa',
        'nomeTecnico': 'Técnico',

        'concluidos': 0,
        'pendentes': 0,
        'aguardandoPeca': 0,
        'ausentes': 0,

        'totalMes': 0,
      };
    }
  }

  // ======================================================
  // LISTAR TÉCNICOS
  // ======================================================

  Future<List<Map<String, dynamic>>> listarTecnicos() async {
    try {
      final response = await _supabase
          .from('tecnicos')
          .select()
          .order('nome', ascending: true);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  // ======================================================
  // BUSCAR TÉCNICO POR ID
  // ======================================================

  Future<Map<String, dynamic>?> buscarTecnicoPorId(String id) async {
    try {
      final response = await _supabase
          .from('tecnicos')
          .select()
          .eq('id', id)
          .maybeSingle();

      if (response == null) {
        return null;
      }

      return Map<String, dynamic>.from(response);
    } catch (e) {
      return null;
    }
  }

  // ======================================================
  // CRIAR TÉCNICO
  // ======================================================

  Future<bool> criarTecnico(Map<String, dynamic> dados) async {
    try {
      await _supabase.from('tecnicos').insert(dados);

      return true;
    } catch (e) {
      return false;
    }
  }

  // ======================================================
  // ATUALIZAR TÉCNICO
  // ======================================================

  Future<bool> atualizarTecnico(String id, Map<String, dynamic> dados) async {
    try {
      await _supabase.from('tecnicos').update(dados).eq('id', id);

      return true;
    } catch (e) {
      return false;
    }
  }

  // ======================================================
  // DELETAR TÉCNICO
  // ======================================================

  Future<bool> deletarTecnico(String id) async {
    try {
      await _supabase.from('tecnicos').delete().eq('id', id);

      return true;
    } catch (e) {
      return false;
    }
  }

  // ======================================================
  // BUSCAR TÉCNICO LOGADO
  // ======================================================

  Future<Map<String, dynamic>?> buscarTecnicoLogado() async {
    final user = _supabase.auth.currentUser;

    if (user == null) {
      throw Exception('Usuário não autenticado.');
    }

    final tecnico = await _supabase
        .from('tecnicos')
        .select()
        .eq('user_id', user.id)
        .maybeSingle();

    if (tecnico == null) {
      return null;
    }

    return Map<String, dynamic>.from(tecnico);
  }

  // ======================================================
  // BUSCAR OS DO TÉCNICO
  // ======================================================

  Future<List<Map<String, dynamic>>> buscarOSDoTecnico({
    required String tecnicoId,
    required DateTime data,
  }) async {
    try {
      // Normaliza a data selecionada para o calendário local.
      final dataLocal = DateTime(
        data.toLocal().year,
        data.toLocal().month,
        data.toLocal().day,
      );
      final diaSeguinte = DateTime(
        dataLocal.year,
        dataLocal.month,
        dataLocal.day + 1,
      );

      // Busca só as OS do dia. Sem este filtro o histórico inteiro do técnico
      // era baixado a cada atualização e, ao passar do limite de linhas do
      // banco (1000), as OS mais novas deixariam de vir.
      final response = await _supabase
          .from('ordens_servico')
          .select()
          .eq('tecnico_id', tecnicoId)
          .eq('deletado', false)
          .gte('janela_inicio_agendada', dataLocal.toUtc().toIso8601String())
          .lt('janela_inicio_agendada', diaSeguinte.toUtc().toIso8601String())
          .order('janela_inicio_agendada', ascending: true);

      final listaFiltrada = <Map<String, dynamic>>[];

      for (final item in response) {
        final valorData = item['janela_inicio_agendada'];

        if (valorData == null) continue;

        final dataOS = DateTime.tryParse(valorData.toString());

        if (dataOS == null) continue;

        // Converte UTC para horário local antes de comparar.
        final dataLocalOS = dataOS.toLocal();

        final mesmoDia =
            dataLocalOS.year == dataLocal.year &&
            dataLocalOS.month == dataLocal.month &&
            dataLocalOS.day == dataLocal.day;

        if (mesmoDia) {
          listaFiltrada.add(Map<String, dynamic>.from(item));
        }
      }

      // Mantém a sequência cronológica para o planejador.
      listaFiltrada.sort((a, b) {
        final dataA = DateTime.tryParse(
          a['janela_inicio_agendada']?.toString() ?? '',
        );

        final dataB = DateTime.tryParse(
          b['janela_inicio_agendada']?.toString() ?? '',
        );

        if (dataA == null) return 1;
        if (dataB == null) return -1;

        return dataA.compareTo(dataB);
      });

      debugPrint(
        'ROTA: ${listaFiltrada.length} OS encontradas para '
        '${dataLocal.day}/${dataLocal.month}/${dataLocal.year}',
      );

      for (final os in listaFiltrada) {
        debugPrint(
          'ROTA DADOS | '
          'OS: ${os['id']} | '
          'Assistência: ${os['numero_assistencia']} | '
          'Agendamento: ${os['janela_inicio_agendada']} | '
          'Latitude: ${os['latitude_local']} | '
          'Longitude: ${os['longitude_local']} | '
          'Ordem: ${os['ordem_rota']}',
        );
      }

      return listaFiltrada;
    } catch (e, stackTrace) {
      debugPrint('ERRO BUSCAR OS DO TÉCNICO: $e');
      debugPrint('$stackTrace');
      return [];
    }
  }

  // ======================================================
  // INICIAR DESLOCAMENTO DE UMA OS
  // ======================================================

  Future<Map<String, dynamic>> iniciarDeslocamentoOS({
    required dynamic ordemServicoId,
  }) async {
    try {
      if (ordemServicoId == null) {
        throw Exception('ID da OS não informado.');
      }

      final id = ordemServicoId is num
          ? ordemServicoId.toInt()
          : int.parse(ordemServicoId.toString());

      final resposta = await _supabase.rpc(
        'iniciar_deslocamento_os',
        params: {'p_os_id': id},
      );

      if (resposta is Map) {
        return Map<String, dynamic>.from(resposta);
      }

      throw Exception('Resposta inválida ao iniciar deslocamento.');
    } catch (e) {
      debugPrint('Erro ao iniciar deslocamento: $e');
      rethrow;
    }
  }

  // ======================================================
  // BUSCAR EXECUÇÃO ATIVA DO TÉCNICO
  // ======================================================

  Future<Map<String, dynamic>?> buscarExecucaoAtiva({
    required String tecnicoId,
  }) async {
    final resposta = await _supabase
        .from('execucoes_os')
        .select()
        .eq('tecnico_id', tecnicoId)
        .eq('status_execucao', 'EM_EXECUCAO')
        .order('inicio_execucao', ascending: false)
        .limit(1)
        .maybeSingle();

    if (resposta == null) return null;

    return Map<String, dynamic>.from(resposta);
  }

  // ======================================================
  // BUSCAR DESLOCAMENTOS DO DIA (KM RODADO E TEMPO NA ESTRADA)
  // ======================================================

  Future<List<Map<String, dynamic>>> buscarDeslocamentosDoDia({
    required String tecnicoId,
    required DateTime data,
  }) async {
    final inicioLocal = DateTime(data.year, data.month, data.day);
    final fimLocal = inicioLocal.add(const Duration(days: 1));

    final resposta = await _supabase
        .from('deslocamentos_os')
        .select()
        .eq('tecnico_id', tecnicoId)
        .gte('inicio_em', inicioLocal.toUtc().toIso8601String())
        .lt('inicio_em', fimLocal.toUtc().toIso8601String())
        .order('inicio_em', ascending: true);

    return List<Map<String, dynamic>>.from(resposta);
  }

  // ======================================================
  // BUSCAR DESLOCAMENTO ATIVO DO TÉCNICO
  // ======================================================

  Future<Map<String, dynamic>?> buscarDeslocamentoAtivo({
    required String tecnicoId,
  }) async {
    final resposta = await _supabase
        .from('deslocamentos_os')
        .select()
        .eq('tecnico_id', tecnicoId)
        .eq('status', 'em_andamento')
        .order('inicio_em', ascending: false)
        .limit(1)
        .maybeSingle();

    if (resposta == null) return null;

    return Map<String, dynamic>.from(resposta);
  }
}