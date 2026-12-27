// lib/funcionalidades/nfse/dados/nfse_repositorio.dart
//
// Acesso ao Supabase para a NFS-e. Tudo é filtrado pela empresa do usuário
// (e o banco ainda confere pela segurança de linha).

import 'package:supabase_flutter/supabase_flutter.dart';

import 'nfse_modelos.dart';
import 'nfse_seguradora_modelos.dart';

class NfseRepositorio {
  final SupabaseClient _db = Supabase.instance.client;

  String? _empresaId;

  Future<String> empresaId() async {
    final guardado = _empresaId;

    if (guardado != null) return guardado;

    final user = _db.auth.currentUser;

    if (user == null) throw Exception('Faça login para continuar.');

    final perfil = await _db
        .from('perfis')
        .select('empresa_id')
        .eq('id', user.id)
        .maybeSingle();

    final id = perfil?['empresa_id']?.toString();

    if (id == null || id.isEmpty) {
      throw Exception('Empresa não encontrada para este usuário.');
    }

    _empresaId = id;

    return id;
  }

  // ----------------------------------------------------------
  // CONFIGURAÇÃO
  // ----------------------------------------------------------

  Future<NfseConfig?> obterConfig() async {
    final empresa = await empresaId();

    final r = await _db
        .from('nfse_config')
        .select()
        .eq('empresa_id', empresa)
        .maybeSingle();

    if (r == null) return null;

    return NfseConfig.fromMap(Map<String, dynamic>.from(r));
  }

  Future<void> salvarConfig(NfseConfig config) async {
    final empresa = await empresaId();

    await _db.from('nfse_config').upsert(
      {...config.toMap(), 'empresa_id': empresa},
      onConflict: 'empresa_id',
    );
  }

  /// Dados cadastrais da empresa, para sugerir o preenchimento da config.
  Future<Map<String, dynamic>?> dadosEmpresa() async {
    final empresa = await empresaId();

    final r = await _db
        .from('empresas')
        .select()
        .eq('id', empresa)
        .maybeSingle();

    return r == null ? null : Map<String, dynamic>.from(r);
  }

  // ----------------------------------------------------------
  // NOTAS
  // ----------------------------------------------------------

  Future<List<NfseNota>> listarNotas({int limite = 1000}) async {
    final empresa = await empresaId();

    final r = await _db
        .from('nfse_notas')
        .select()
        .eq('empresa_id', empresa)
        .order('criado_em', ascending: false)
        .limit(limite);

    return (r as List)
        .map((e) => NfseNota.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<NfseNota> criarNota(NfseNota nota) async {
    final empresa = await empresaId();

    final r = await _db
        .from('nfse_notas')
        .insert({...nota.toMap(), 'empresa_id': empresa})
        .select()
        .single();

    return NfseNota.fromMap(Map<String, dynamic>.from(r));
  }

  Future<NfseNota> atualizarNota(String id, Map<String, dynamic> dados) async {
    final empresa = await empresaId();

    final r = await _db
        .from('nfse_notas')
        .update(dados)
        .eq('id', id)
        .eq('empresa_id', empresa)
        .select()
        .single();

    return NfseNota.fromMap(Map<String, dynamic>.from(r));
  }

  Future<void> excluirRascunho(String id) async {
    final empresa = await empresaId();

    await _db
        .from('nfse_notas')
        .delete()
        .eq('id', id)
        .eq('empresa_id', empresa)
        .eq('status', 'rascunho');
  }

  Future<NfseNota> registrarEmissao({
    required String id,
    required String numeroNfse,
    required DateTime dataEmissao,
    String codigoVerificacao = '',
    String link = '',
  }) {
    return atualizarNota(id, {
      'status': 'emitida',
      'numero_nfse': numeroNfse.trim(),
      'codigo_verificacao': codigoVerificacao.trim(),
      'link_nota': link.trim(),
      'data_emissao': NfseFmt.dataIso(dataEmissao),
      'motivo_rejeicao': '',
    });
  }

  Future<NfseNota> cancelar(String id, String motivo) {
    return atualizarNota(id, {
      'status': 'cancelada',
      'motivo_cancelamento': motivo.trim(),
    });
  }

  // ----------------------------------------------------------
  // CLIENTES E OS (para preencher a nota)
  // ----------------------------------------------------------

  String _limpaBusca(String busca) =>
      busca.trim().replaceAll(RegExp(r'[,()%*]'), ' ');

  Future<List<Map<String, dynamic>>> buscarClientes(String busca) async {
    final termo = _limpaBusca(busca);

    if (termo.length < 2) return [];

    final empresa = await empresaId();

    final r = await _db
        .from('clientes')
        .select()
        .eq('empresa_id', empresa)
        .ilike('nome_segurado', '%$termo%')
        .order('nome_segurado')
        .limit(8);

    return List<Map<String, dynamic>>.from(r);
  }

  Future<List<Map<String, dynamic>>> buscarOs(String busca) async {
    final empresa = await empresaId();

    final termo = _limpaBusca(busca);

    dynamic consulta = _db
        .from('ordens_servico')
        .select()
        .eq('empresa_id', empresa)
        .or('deletado.is.false,deletado.is.null');

    if (termo.isNotEmpty) {
      consulta = consulta.or(
        'numero_os.ilike.%$termo%,nome_segurado.ilike.%$termo%',
      );
    }

    final r = await consulta.order('id', ascending: false).limit(30);

    return List<Map<String, dynamic>>.from(r);
  }

  // ----------------------------------------------------------
  // SEGURADORAS (várias OS por nota)
  // ----------------------------------------------------------

  /// Nomes de seguradora já usados nas OS (para sugerir).
  Future<List<String>> listarSeguradoras() async {
    final empresa = await empresaId();

    final r = await _db
        .from('ordens_servico')
        .select('seguradora')
        .eq('empresa_id', empresa)
        .not('seguradora', 'is', null)
        .limit(3000);

    final nomes = <String>{};

    for (final e in (r as List)) {
      final s = (e['seguradora'] ?? '').toString().trim();

      if (s.isNotEmpty) nomes.add(s);
    }

    final lista = nomes.toList()..sort();

    return lista;
  }

  String _dia(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Future<List<OsFaturavel>> osParaFaturar({
    DateTime? inicio,
    DateTime? fim,
    List<String>? seguradoras,
    List<String>? numeros,
    String? notaId,
  }) async {
    final r = await _db.rpc('nfse_os_para_faturar', params: {
      'p_inicio': inicio == null ? null : _dia(inicio),
      'p_fim': fim == null ? null : _dia(fim),
      'p_seguradoras': (seguradoras == null || seguradoras.isEmpty) ? null : seguradoras,
      'p_numeros': numeros,
      'p_nota': notaId,
    });

    return (r as List)
        .map((e) => OsFaturavel.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Itens (OS e partes) já gravados numa nota.
  Future<Map<int, EscolhaOs>> itensDaNota(String notaId) async {
    final r = await _db
        .from('nfse_notas_os')
        .select()
        .eq('nota_id', notaId);

    final mapa = <int, EscolhaOs>{};

    for (final e in (r as List)) {
      double n(dynamic v) =>
          v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

      mapa[(e['os_id'] as num).toInt()] = EscolhaOs(
        maoObra: n(e['valor_mao_obra']) > 0,
        deslocamento: n(e['valor_deslocamento']) > 0,
        pecas: n(e['valor_pecas']) > 0,
      );
    }

    return mapa;
  }

  Future<NfseNota> salvarSeguradora({
    String? id,
    required Map<String, dynamic> nota,
    required List<Map<String, dynamic>> itens,
  }) async {
    final r = await _db.rpc('nfse_salvar_seguradora', params: {
      'p_id': id,
      'p_nota': nota,
      'p_itens': itens,
    });

    return NfseNota.fromMap(Map<String, dynamic>.from(r as Map));
  }
}
