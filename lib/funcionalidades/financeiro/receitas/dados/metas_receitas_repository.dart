
import 'package:supabase_flutter/supabase_flutter.dart';

class MetasReceitasRepository {
  final SupabaseClient _supabase = Supabase.instance.client;

  static const String _tabela = 'metas_receitas';

  static const String _conflito =
      'empresa_id,tipo_indicador,periodicidade,data_referencia';

  // ==========================================================
  // IDENTIFICAR EMPRESA DO USUARIO LOGADO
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
  // FORMATAR DATA PARA O SUPABASE
  // ==========================================================

  String _formatarData(DateTime data) {
    final ano = data.year.toString().padLeft(4, '0');
    final mes = data.month.toString().padLeft(2, '0');
    final dia = data.day.toString().padLeft(2, '0');

    return '$ano-$mes-$dia';
  }

  // ==========================================================
  // NORMALIZAR DATA DE REFERENCIA
  // ==========================================================

  String _normalizarDataReferencia({
    required String periodicidade,
    required DateTime dataReferencia,
  }) {
    final data = periodicidade == 'mensal'
        ? DateTime(dataReferencia.year, dataReferencia.month, 1)
        : DateTime(dataReferencia.year, 1, 1);

    return _formatarData(data);
  }

  // ==========================================================
  // VALIDAR DADOS DA META
  // ==========================================================

  void _validarDados({
    required String tipoIndicador,
    required String periodicidade,
    required double percentualCrescimento,
    required double valorBase,
  }) {
    if (!['faturamento', 'recebimentos'].contains(tipoIndicador)) {
      throw Exception('Tipo de indicador inválido.');
    }

    if (!['mensal', 'anual'].contains(periodicidade)) {
      throw Exception('Periodicidade inválida.');
    }

    if (percentualCrescimento < 0 || valorBase < 0) {
      throw Exception('Os valores da meta não podem ser negativos.');
    }
  }

  // ==========================================================
  // LISTAR METAS DA EMPRESA
  // ==========================================================

  Future<List<Map<String, dynamic>>> listarMetas({
    bool somenteAtivas = false,
  }) async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) return [];

    var consulta = _supabase
        .from(_tabela)
        .select()
        .eq('empresa_id', empresaId);

    if (somenteAtivas) {
      consulta = consulta.eq('ativo', true);
    }

    final resposta = await consulta
        .order('data_referencia', ascending: false)
        .order('tipo_indicador');

    return List<Map<String, dynamic>>.from(resposta);
  }

  // ==========================================================
  // BUSCAR META DE UM INDICADOR E PERIODO
  // ==========================================================

  Future<Map<String, dynamic>?> buscarMeta({
    required String tipoIndicador,
    required String periodicidade,
    required DateTime dataReferencia,
  }) async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) return null;

    final resposta = await _supabase
        .from(_tabela)
        .select()
        .eq('empresa_id', empresaId)
        .eq('tipo_indicador', tipoIndicador)
        .eq('periodicidade', periodicidade)
        .eq(
          'data_referencia',
          _normalizarDataReferencia(
            periodicidade: periodicidade,
            dataReferencia: dataReferencia,
          ),
        )
        .maybeSingle();

    if (resposta == null) return null;

    return Map<String, dynamic>.from(resposta);
  }

  // ==========================================================
  // CADASTRAR OU ATUALIZAR META POR INDICADOR E PERIODO
  // ==========================================================

  Future<Map<String, dynamic>> salvarMeta({
    required String tipoIndicador,
    required String periodicidade,
    required double percentualCrescimento,
    required double valorBase,
    required DateTime dataReferencia,
  }) async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) {
      throw Exception('Usuário não possui empresa vinculada.');
    }

    _validarDados(
      tipoIndicador: tipoIndicador,
      periodicidade: periodicidade,
      percentualCrescimento: percentualCrescimento,
      valorBase: valorBase,
    );

    final data = _normalizarDataReferencia(
      periodicidade: periodicidade,
      dataReferencia: dataReferencia,
    );

    final resposta = await _supabase
        .from(_tabela)
        .upsert(
          {
            'empresa_id': empresaId,
            'tipo_indicador': tipoIndicador,
            'periodicidade': periodicidade,
            'percentual_crescimento': percentualCrescimento,
            'valor_base': valorBase,
            'data_referencia': data,
            'ativo': true,
          },
          onConflict: _conflito,
        )
        .select()
        .single();

    return Map<String, dynamic>.from(resposta);
  }

  // ==========================================================
  // EDITAR META EXISTENTE PELO ID
  // ==========================================================

  Future<Map<String, dynamic>> atualizarMeta({
    required String id,
    required String tipoIndicador,
    required String periodicidade,
    required double percentualCrescimento,
    required double valorBase,
    required DateTime dataReferencia,
  }) async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) {
      throw Exception('Usuário não possui empresa vinculada.');
    }

    _validarDados(
      tipoIndicador: tipoIndicador,
      periodicidade: periodicidade,
      percentualCrescimento: percentualCrescimento,
      valorBase: valorBase,
    );

    final data = _normalizarDataReferencia(
      periodicidade: periodicidade,
      dataReferencia: dataReferencia,
    );

    final resposta = await _supabase
        .from(_tabela)
        .update({
          'tipo_indicador': tipoIndicador,
          'periodicidade': periodicidade,
          'percentual_crescimento': percentualCrescimento,
          'valor_base': valorBase,
          'data_referencia': data,
        })
        .eq('id', id)
        .eq('empresa_id', empresaId)
        .select()
        .maybeSingle();

    if (resposta == null) {
      throw Exception('Meta não encontrada ou sem permissão para edição.');
    }

    return Map<String, dynamic>.from(resposta);
  }

  // ==========================================================
  // ATIVAR OU DESATIVAR META
  // ==========================================================

  Future<void> alterarStatusMeta({
    required String id,
    required bool ativo,
  }) async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) {
      throw Exception('Usuário não possui empresa vinculada.');
    }

    await _supabase
        .from(_tabela)
        .update({'ativo': ativo})
        .eq('id', id)
        .eq('empresa_id', empresaId);
  }

  // ==========================================================
  // EXCLUIR META
  // ==========================================================

  Future<void> excluirMeta(String id) async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null) {
      throw Exception('Usuário não possui empresa vinculada.');
    }

    await _supabase
        .from(_tabela)
        .delete()
        .eq('id', id)
        .eq('empresa_id', empresaId);
  }
}
