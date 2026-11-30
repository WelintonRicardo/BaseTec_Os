
import 'package:supabase_flutter/supabase_flutter.dart';

class FinanceiroRepository {
  final SupabaseClient _supabase = Supabase.instance.client;

  // ==========================================================
  // BUSCAR EMPRESA DO USUÁRIO LOGADO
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
  // LISTAR LANÇAMENTOS FINANCEIROS
  // ==========================================================

  Future<List<Map<String, dynamic>>> listarLancamentos({
    DateTime? dataInicial,
    DateTime? dataFinal,
  }) async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) return [];

    dynamic consulta = _supabase
        .from('financeiro_lancamentos')
        .select()
        .eq('empresa_id', empresaId);

    if (dataInicial != null) {
      consulta = consulta.gte(
        'data_lancamento',
        dataInicial.toIso8601String(),
      );
    }

    if (dataFinal != null) {
      consulta = consulta.lt(
        'data_lancamento',
        dataFinal.toIso8601String(),
      );
    }

    final resposta = await consulta.order(
      'data_lancamento',
      ascending: false,
    );

    return List<Map<String, dynamic>>.from(resposta);
  }

  // ==========================================================
  // LISTAR TODOS OS GASTOS DOS TÉCNICOS
  // ==========================================================

  Future<List<Map<String, dynamic>>> listarTodosGastosTecnicos() async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) return [];

    final resposta = await _supabase
        .from('gastos_tecnicos')
        .select(
          'id, empresa_id, tecnico_id, descricao, valor, '
          'categoria, data_gasto, status, forma_pagamento, '
          'ordem_servico_id',
        )
        .eq('empresa_id', empresaId)
        .order('data_gasto', ascending: false);

    return List<Map<String, dynamic>>.from(resposta);
  }

  // ==========================================================
  // LISTAR GASTOS DOS TÉCNICOS POR PERÍODO
  // ==========================================================

  Future<List<Map<String, dynamic>>> listarGastosTecnicos({
    required DateTime dataInicial,
    required DateTime dataFinal,
  }) async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) return [];

    final resposta = await _supabase
        .from('gastos_tecnicos')
        .select(
          'id, empresa_id, tecnico_id, descricao, valor, '
          'categoria, data_gasto, status, forma_pagamento, '
          'ordem_servico_id',
        )
        .eq('empresa_id', empresaId)
        .gte('data_gasto', dataInicial.toIso8601String())
        .lt('data_gasto', dataFinal.toIso8601String())
        .order('data_gasto', ascending: false);

    return List<Map<String, dynamic>>.from(resposta);
  }

  // ==========================================================
  // VALIDAR LANÇAMENTO MANUAL
  // ==========================================================

  Future<void> _validarLancamentoManual({
    required String id,
    required String empresaId,
  }) async {
    final lancamento = await _supabase
        .from('financeiro_lancamentos')
        .select('id, origem')
        .eq('id', id)
        .eq('empresa_id', empresaId)
        .maybeSingle();

    if (lancamento == null) {
      throw Exception('Lançamento não encontrado.');
    }

    final origem = lancamento['origem']?.toString().toLowerCase();

    if (origem == 'os') {
      throw Exception(
        'Este lançamento foi gerado automaticamente por uma O.S. '
        'e não pode ser alterado manualmente.',
      );
    }

    if (origem != null &&
        origem != 'manual' &&
        origem != 'financeiro') {
      throw Exception(
        'Este lançamento possui origem automática e não pode '
        'ser alterado manualmente.',
      );
    }
  }

  // ==========================================================
  // INSERIR LANÇAMENTO MANUAL
  // ==========================================================

  Future<void> inserirLancamento({
    required String titulo,
    required String categoria,
    required double valor,
    required String tipo,
    required String status,
    required String formaPagamento,
    required bool recorrente,
    String? descricao,
    String? observacoes,
    DateTime? dataLancamento,
  }) async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) {
      throw Exception('Empresa não encontrada.');
    }

    await _supabase.from('financeiro_lancamentos').insert({
      'empresa_id': empresaId,
      'titulo': titulo,
      'descricao': descricao,
      'categoria': categoria,
      'valor': valor,
      'tipo': tipo,
      'status': status,
      'forma_pagamento': formaPagamento,
      'recorrente': recorrente,
      'observacoes': observacoes,
      'origem': 'manual',
      'data_lancamento':
          (dataLancamento ?? DateTime.now()).toIso8601String(),
    });
  }

  // ==========================================================
  // EXCLUIR LANÇAMENTO MANUAL
  // ==========================================================

  Future<void> excluirLancamento(String id) async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) {
      throw Exception('Empresa não encontrada.');
    }

    await _validarLancamentoManual(
      id: id,
      empresaId: empresaId,
    );

    await _supabase
        .from('financeiro_lancamentos')
        .delete()
        .eq('id', id)
        .eq('empresa_id', empresaId);
  }

  // ==========================================================
  // ATUALIZAR LANÇAMENTO MANUAL
  // ==========================================================

  Future<void> atualizarLancamento({
    required String id,
    required String titulo,
    required String categoria,
    required double valor,
    required String tipo,
    required String status,
    required String formaPagamento,
    required bool recorrente,
    String? descricao,
    String? observacoes,
    DateTime? dataLancamento,
  }) async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) {
      throw Exception('Empresa não encontrada.');
    }

    await _validarLancamentoManual(
      id: id,
      empresaId: empresaId,
    );

    final dados = <String, dynamic>{
      'titulo': titulo,
      'descricao': descricao,
      'categoria': categoria,
      'valor': valor,
      'tipo': tipo,
      'status': status,
      'forma_pagamento': formaPagamento,
      'recorrente': recorrente,
      'observacoes': observacoes,
    };

    if (dataLancamento != null) {
      dados['data_lancamento'] =
          dataLancamento.toIso8601String();
    }

    await _supabase
        .from('financeiro_lancamentos')
        .update(dados)
        .eq('id', id)
        .eq('empresa_id', empresaId);
  }

  // ==========================================================
  // CONVERTER VALORES FINANCEIROS
  // ==========================================================

  double _converterValor(dynamic valor) {
    if (valor == null) return 0;

    if (valor is num) {
      return valor.toDouble();
    }

    var texto = valor.toString().trim();

    if (texto.isEmpty) return 0;

    if (texto.contains(',')) {
      texto = texto.replaceAll('.', '').replaceAll(',', '.');
    }

    return double.tryParse(texto) ?? 0;
  }

  // ==========================================================
  // SINCRONIZAR RECEITA DA O.S
  // ==========================================================

  Future<void> gerarLancamentoPorOS(
    Map<String, dynamic> os,
  ) async {
    final empresaId = os['empresa_id']?.toString();
    final osId = os['id']?.toString();

    if (empresaId == null || osId == null) return;

    final maoObra = _converterValor(os['valor_mao_obra']);
    final deslocamento = _converterValor(os['valor_deslocamento']);
    final pecas = _converterValor(os['valor_pecas']);

    final total = maoObra + deslocamento + pecas;

    final numeroOS = os['numero_os']?.toString() ?? osId;

    final dados = <String, dynamic>{
      'titulo': 'OS $numeroOS',
      'numero_os': os['numero_os'],
      'descricao': os['descricao_servico'],
      'categoria': 'Serviços',
      'valor': total,
      'tipo': 'receita',
      'origem': 'os',
      'origem_id': osId,
    };

    final existente = await _supabase
        .from('financeiro_lancamentos')
        .select('id')
        .eq('empresa_id', empresaId)
        .eq('origem', 'os')
        .eq('origem_id', osId)
        .maybeSingle();

    if (existente != null) {
      await _supabase
          .from('financeiro_lancamentos')
          .update(dados)
          .eq('id', existente['id'].toString())
          .eq('empresa_id', empresaId);

      return;
    }

    if (total <= 0) return;

    await _supabase
        .from('financeiro_lancamentos')
        .insert({
      ...dados,
      'empresa_id': empresaId,
      'status': 'pendente',
      'forma_pagamento': 'PIX',
      'data_lancamento': DateTime.now().toIso8601String(),
    });
  }
}
