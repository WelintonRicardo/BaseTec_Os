
import 'package:supabase_flutter/supabase_flutter.dart';

class ReceitasRepository {
  final SupabaseClient _supabase = Supabase.instance.client;

  // ==========================================================
  // IDENTIFICAR EMPRESA DO USUÁRIO LOGADO
  // ==========================================================

  Future<String?> obterEmpresaId() async {
    final user = _supabase.auth.currentUser;

    if (user == null) return null;

    final perfil = await _supabase
        .from('perfis')
        .select('empresa_id')
        .eq('id', user.id)
        .maybeSingle();

    return perfil?['empresa_id']?.toString();
  }

  // ==========================================================
  // BUSCAR NOMES OFICIAIS DOS TÉCNICOS
  // ==========================================================

  Future<Map<String, String>> _buscarNomesTecnicos(
    String empresaId,
  ) async {
    final resposta = await _supabase
        .from('tecnicos')
        .select('id, nome')
        .eq('empresa_id', empresaId);

    final nomes = <String, String>{};

    for (final tecnico in resposta) {
      final id = tecnico['id']?.toString().trim();
      final nome = tecnico['nome']?.toString().trim();

      if (id == null || id.isEmpty ||
          nome == null || nome.isEmpty) {
        continue;
      }

      nomes[id] = nome;
    }

    return nomes;
  }

  // ==========================================================
  // ASSOCIAR NOME OFICIAL ÀS ORDENS
  // ==========================================================

  void _associarNomesTecnicos(
    List<Map<String, dynamic>> ordens,
    Map<String, String> nomesTecnicos,
  ) {
    for (final os in ordens) {
      final tecnicoId = os['tecnico_id']?.toString().trim();

      final nomeOficial = tecnicoId == null
          ? null
          : nomesTecnicos[tecnicoId];

      if (nomeOficial != null && nomeOficial.isNotEmpty) {
        os['nome_tecnico'] = nomeOficial;
      } else {
        // Mantém o nome antigo como alternativa.
        os['nome_tecnico'] =
            os['tecnico']?.toString().trim().isNotEmpty == true
                ? os['tecnico'].toString().trim()
                : 'Técnico não identificado';
      }
    }
  }

  // ==========================================================
  // BUSCAR DATAS REAIS DE CONCLUSÃO DAS EXECUÇÕES
  // ==========================================================

  Future<Map<int, String>> _buscarDatasConclusao(
    List<int> idsOS,
  ) async {
    if (idsOS.isEmpty) return {};

    final resposta = await _supabase
        .from('execucoes_os')
        .select(
          'ordem_servico_id, status_execucao, '
          'status_final, fim_execucao',
        )
        .inFilter('ordem_servico_id', idsOS)
        .eq('status_execucao', 'finalizado')
        .eq('status_final', 'concluido')
        .not('fim_execucao', 'is', null);

    final datas = <int, String>{};

    for (final registro in resposta) {
      final id = int.tryParse(
        registro['ordem_servico_id']?.toString() ?? '',
      );

      final data = registro['fim_execucao']?.toString();

      if (id == null || data == null || data.isEmpty) {
        continue;
      }

      final dataAtual = DateTime.tryParse(data);

      if (dataAtual == null) continue;

      final dataAnterior = datas[id];

      if (dataAnterior == null) {
        datas[id] = dataAtual.toLocal().toIso8601String();
        continue;
      }

      final dataAnteriorConvertida =
          DateTime.tryParse(dataAnterior);

      if (dataAnteriorConvertida == null ||
          dataAtual.isAfter(dataAnteriorConvertida)) {
        datas[id] = dataAtual.toLocal().toIso8601String();
      }
    }

    return datas;
  }

  // ==========================================================
  // BUSCAR ORDENS DE SERVIÇO CONCLUÍDAS
  // ==========================================================

  Future<List<Map<String, dynamic>>> listarOrdensConcluidas() async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) return [];

    final resposta = await _supabase
        .from('ordens_servico')
        .select(
          'id, empresa_id, numero_os, numero_assistencia, '
          'cliente, nome_segurado, tecnico_id, tecnico, '
          'servico, tipo_servico, descricao_servico, '
          'status, financeiro_status, '
          'valor_mao_obra, valor_deslocamento, valor_pecas, '
          'km_trecho, km_acumulado, '
          'data_recebimento, forma_recebimento, '
          'criado_em, updated_at, deletado',
        )
        .eq('empresa_id', empresaId)
        .inFilter('status', ['concluido', 'concluida'])
        .or('deletado.is.null,deletado.eq.false')
        .order('criado_em', ascending: false);

    final ordens = List<Map<String, dynamic>>.from(
      resposta.map((item) => Map<String, dynamic>.from(item)),
    );

    // Busca os nomes oficiais dos técnicos.
    final nomesTecnicos = await _buscarNomesTecnicos(empresaId);

    _associarNomesTecnicos(ordens, nomesTecnicos);

    final idsOS = ordens
        .map((os) => int.tryParse(os['id']?.toString() ?? ''))
        .whereType<int>()
        .toSet()
        .toList();

    final datasConclusao = await _buscarDatasConclusao(idsOS);

    for (final os in ordens) {
      final id = int.tryParse(os['id']?.toString() ?? '');

      os['data_conclusao'] =
          id == null ? null : datasConclusao[id];
    }

    ordens.sort((a, b) {
      final dataA = DateTime.tryParse(
        a['data_conclusao']?.toString() ?? '',
      );

      final dataB = DateTime.tryParse(
        b['data_conclusao']?.toString() ?? '',
      );

      if (dataA == null && dataB == null) return 0;
      if (dataA == null) return 1;
      if (dataB == null) return -1;

      return dataB.compareTo(dataA);
    });

    return ordens;
  }

  // ==========================================================
  // BUSCAR RECEBIMENTOS DAS ORDENS DE SERVIÇO
  // ==========================================================

  Future<List<Map<String, dynamic>>> listarRecebimentosOS() async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) return [];

    final resposta = await _supabase
        .from('ordens_servico')
        .select(
          'id, empresa_id, numero_os, cliente, '
          'tecnico_id, tecnico, '
          'valor_mao_obra, valor_deslocamento, valor_pecas, '
          'km_trecho, km_acumulado, '
          'financeiro_status, data_recebimento, '
          'forma_recebimento, status',
        )
        .eq('empresa_id', empresaId)
        .not('data_recebimento', 'is', null)
        .or('deletado.is.null,deletado.eq.false')
        .order('data_recebimento', ascending: false);

    final ordens = List<Map<String, dynamic>>.from(
      resposta.map((item) => Map<String, dynamic>.from(item)),
    );

    final nomesTecnicos = await _buscarNomesTecnicos(empresaId);

    _associarNomesTecnicos(ordens, nomesTecnicos);

    return ordens;
  }

  // ==========================================================
  // BUSCAR RECEITAS MANUAIS
  // ==========================================================

  Future<List<Map<String, dynamic>>> listarReceitasManuais() async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) return [];

    final resposta = await _supabase
        .from('financeiro_lancamentos')
        .select(
          'id, empresa_id, titulo, descricao, categoria, '
          'valor, tipo, status, forma_pagamento, '
          'data_lancamento, criado_em, origem, origem_id, '
          'numero_os, recorrente, observacoes',
        )
        .eq('empresa_id', empresaId)
        .eq('tipo', 'receita')
        .inFilter('origem', ['manual', 'financeiro'])
        .order('data_lancamento', ascending: false);

    return List<Map<String, dynamic>>.from(resposta);
  }

  // ==========================================================
  // BUSCAR TODAS AS FONTES DA ÁREA DE RECEITAS
  // ==========================================================

  Future<Map<String, List<Map<String, dynamic>>>>
      carregarDadosReceitas() async {
    final resultados = await Future.wait([
      listarOrdensConcluidas(),
      listarRecebimentosOS(),
      listarReceitasManuais(),
    ]);

    return {
      'ordens_concluidas': resultados[0],
      'recebimentos_os': resultados[1],
      'receitas_manuais': resultados[2],
    };
  }

  // ==========================================================
  // CONVERTER VALORES FINANCEIROS
  // ==========================================================

  double converterValor(dynamic valor) {
    if (valor == null) return 0;

    if (valor is num) return valor.toDouble();

    var texto = valor.toString().trim();

    if (texto.isEmpty) return 0;

    if (texto.contains(',')) {
      texto = texto.replaceAll('.', '').replaceAll(',', '.');
    }

    return double.tryParse(texto) ?? 0;
  }

  // ==========================================================
  // CALCULAR VALOR TOTAL DE UMA ORDEM DE SERVIÇO
  // ==========================================================

  double calcularValorOS(Map<String, dynamic> os) {
    final maoObra = converterValor(os['valor_mao_obra']);
    final deslocamento = converterValor(os['valor_deslocamento']);
    final pecas = converterValor(os['valor_pecas']);

    return maoObra + deslocamento + pecas;
  }
}
