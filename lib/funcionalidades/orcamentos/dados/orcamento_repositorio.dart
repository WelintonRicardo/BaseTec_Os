// lib/funcionalidades/orcamentos/dados/orcamento_repositorio.dart
//
// Acesso ao Supabase. A segurança por empresa e os totais ficam no banco
// (63_orcamentos.sql).

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../equipe/desligados.dart';
import 'orcamento_modelos.dart';

class OrcamentoRepositorio {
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

    final id = perfil?['empresa_id']?.toString() ?? '';
    if (id.isEmpty) throw Exception('Empresa não encontrada para este usuário.');

    return _empresaId = id;
  }

  Future<List<Orcamento>> listar() async {
    final empresa = await empresaId();

    // O banco devolve no máximo 1000 linhas por consulta: busca em páginas.
    const pagina = 1000;
    final todos = <Orcamento>[];

    for (var inicio = 0; inicio < pagina * 10; inicio += pagina) {
      final r = await _db
          .from('orcamentos')
          .select()
          .eq('empresa_id', empresa)
          .order('numero', ascending: false)
          .range(inicio, inicio + pagina - 1);

      todos.addAll(r.map(Orcamento.fromMap));
      if (r.length < pagina) break;
    }

    return todos;
  }

  Future<Orcamento?> buscar(String id) async {
    final r = await _db.from('orcamentos').select().eq('id', id).maybeSingle();
    return r == null ? null : Orcamento.fromMap(r);
  }

  Future<Orcamento> salvar(Map<String, dynamic> dados, {String? id}) async {
    if (id == null) {
      final r = await _db
          .from('orcamentos')
          .insert({...dados, 'empresa_id': await empresaId()})
          .select()
          .single();
      return Orcamento.fromMap(r);
    }

    final r =
        await _db.from('orcamentos').update(dados).eq('id', id).select().single();
    return Orcamento.fromMap(r);
  }

  Future<void> excluir(String id) async {
    final r = await _db.from('orcamentos').delete().eq('id', id).select('id');
    if (r.isEmpty) throw Exception('Este orçamento não pode ser excluído.');
  }

  Future<void> vincularOs(String id, int osId) => _db.rpc(
        'orcamento_vincular_os',
        params: {'p_id': id, 'p_os_id': osId},
      );

  Future<EmpresaOrcamento> empresa() async {
    final r = await _db
        .from('empresas')
        .select()
        .eq('id', await empresaId())
        .maybeSingle();
    return EmpresaOrcamento(r ?? const {});
  }

  Future<List<Map<String, dynamic>>> tecnicos() async {
    final r = await _db
        .from('tecnicos')
        .select('id, nome, user_id')
        .eq('empresa_id', await empresaId())
        .order('nome');
    return Desligados.semDesligados(r);
  }

  Future<PadroesOrcamento> padroes() async {
    try {
      final r = await _db
          .from('empresa_config_comercial')
          .select()
          .eq('empresa_id', await empresaId())
          .maybeSingle();
      if (r == null) return const PadroesOrcamento();

      String t(String c) => (r[c] ?? '').toString().trim();
      final formas = t('formas_pagamento');
      final condicoes = t('condicoes_pagamento');

      return PadroesOrcamento(
        validadeDias: int.tryParse(t('validade_orcamento_dias')) ?? 15,
        garantiaDias: int.tryParse(t('garantia_dias')) ?? 90,
        condicoes: [
          if (condicoes.isNotEmpty) condicoes,
          if (formas.isNotEmpty) 'Formas de pagamento: $formas',
        ].join('\n'),
        observacoes: t('observacoes_padrao'),
        msgWhatsapp: t('orcamento_msg_whatsapp'),
        msgAprovado: t('orcamento_msg_aprovado'),
        cor: t('orcamento_cor'),
        destaques: t('orcamento_destaques'),
        garantiaTermos: const ['todos', 'orcamento']
                .contains(t('garantia_exibir').isEmpty ? 'todos' : t('garantia_exibir'))
            ? t('termos_garantia')
            : '',
      );
    } catch (_) {
      // Sem a configuração comercial, valem os padrões.
      return const PadroesOrcamento();
    }
  }

  Future<List<Map<String, dynamic>>> buscarClientes(String busca) async {
    final termo = busca.trim().replaceAll(RegExp(r'[,()%*_\\]'), ' ').trim();
    if (termo.length < 2) return [];

    return _db
        .from('clientes')
        .select()
        .eq('empresa_id', await empresaId())
        .ilike('nome_segurado', '%$termo%')
        .order('nome_segurado')
        .limit(6);
  }

  /// Avisa quando qualquer orçamento da empresa muda.
  Future<RealtimeChannel> escutar(
    void Function(PostgresChangePayload mudanca) aoMudar, {
    required String nome,
  }) async {
    final empresa = await empresaId();

    return _db
        .channel('$nome-$empresa')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'orcamentos',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'empresa_id',
            value: empresa,
          ),
          callback: aoMudar,
        )
        .subscribe();
  }

  void pararDeEscutar(RealtimeChannel canal) => _db.removeChannel(canal);

  // ----------------------------------------------------------
  // PÁGINA DO CLIENTE (sem login)
  // ----------------------------------------------------------

  Future<Map<String, dynamic>?> publico(String token) async {
    final r = await _db.rpc('orcamento_publico', params: {'p_token': token});
    if (r is! Map || r['encontrado'] != true) return null;
    return Map<String, dynamic>.from(r);
  }

  Future<void> responder(
    String token, {
    required bool aprovar,
    required String nome,
    String motivo = '',
  }) =>
      _db.rpc('orcamento_responder', params: {
        'p_token': token,
        'p_aprovar': aprovar,
        'p_nome': nome,
        'p_motivo': motivo,
      });

  /// Mensagem de erro em português claro.
  static String erro(Object e) {
    if (e is PostgrestException) {
      if (e.code == 'P0001') return e.message;
      if (e.code == '42P01' || e.code == 'PGRST205' || e.code == 'PGRST202') {
        return 'Os orçamentos ainda não foram criados no banco. Rode o arquivo '
            '63_orcamentos.sql no Supabase e atualize a tela.';
      }
      if (e.code == '42501') {
        return 'Seu acesso não permite esta ação nos orçamentos.';
      }
    }

    final t = e.toString();
    final baixo = t.toLowerCase();
    if (baixo.contains('socket') ||
        baixo.contains('failed host') ||
        baixo.contains('failed to fetch') ||
        baixo.contains('clientexception')) {
      return 'Sem conexão com a internet. Verifique e tente de novo.';
    }
    if (t.startsWith('Exception: ')) return t.substring(11);
    return 'Não foi possível concluir. Tente de novo.';
  }
}
