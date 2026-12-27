import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Um gasto de técnico, com os nomes já resolvidos para exibir na tela.
class GastoRevisao {
  final String id;
  final String tecnicoId;
  final String tecnicoNome;
  final String categoria;
  final String descricao;
  final double valor;
  final String status; // pendente | aprovado | rejeitado
  final DateTime data;
  final String? formaPagamento;
  final String? comprovanteUrl;
  final String? numeroOs;
  final String? clienteOs;
  final String? observacaoRevisao;
  final DateTime? revisadoEm;

  const GastoRevisao({
    required this.id,
    required this.tecnicoId,
    required this.tecnicoNome,
    required this.categoria,
    required this.descricao,
    required this.valor,
    required this.status,
    required this.data,
    this.formaPagamento,
    this.comprovanteUrl,
    this.numeroOs,
    this.clienteOs,
    this.observacaoRevisao,
    this.revisadoEm,
  });

  bool get pendente => status == 'pendente';
  bool get aprovado => status == 'aprovado';
  bool get rejeitado => status == 'rejeitado';
}

/// Lista e revisa os gastos dos técnicos (uso do gestor).
class AprovacaoGastosRepositorio {
  SupabaseClient get _db => Supabase.instance.client;

  Future<String?> _empresaId() async {
    final user = _db.auth.currentUser;

    if (user == null) return null;

    final perfil = await _db
        .from('perfis')
        .select('empresa_id')
        .eq('id', user.id)
        .maybeSingle();

    return perfil?['empresa_id']?.toString();
  }

  /// Gastos da empresa. Sem [inicio]/[fim], traz todo o histórico (até 1000).
  Future<List<GastoRevisao>> listar({DateTime? inicio, DateTime? fim}) async {
    final empresa = await _empresaId();

    if (empresa == null) return [];

    dynamic consulta = _db
        .from('gastos_tecnicos')
        .select(
          'id, tecnico_id, categoria, descricao, valor, status, data_gasto, '
          'forma_pagamento, comprovante_url, ordem_servico_id, '
          'observacao_revisao, revisado_em',
        )
        .eq('empresa_id', empresa);

    if (inicio != null) {
      consulta = consulta.gte('data_gasto', inicio.toIso8601String());
    }

    if (fim != null) {
      consulta = consulta.lt('data_gasto', fim.toIso8601String());
    }

    final linhas = List<Map<String, dynamic>>.from(
      await consulta.order('data_gasto', ascending: false).limit(1000),
    );

    // Nomes dos técnicos
    final tecnicos = <String, String>{};

    try {
      final t = await _db
          .from('tecnicos')
          .select('id, nome')
          .eq('empresa_id', empresa);

      for (final e in t) {
        tecnicos[e['id'].toString()] = (e['nome'] ?? '').toString();
      }
    } catch (e) {
      debugPrint('APROVAÇÃO GASTOS: técnicos não carregados: $e');
    }

    // Números das OS ligadas aos gastos
    final idsOs = <int>{
      for (final l in linhas)
        if (l['ordem_servico_id'] != null)
          if (int.tryParse('${l['ordem_servico_id']}') != null)
            int.parse('${l['ordem_servico_id']}'),
    };

    final os = <int, Map<String, dynamic>>{};

    if (idsOs.isNotEmpty) {
      try {
        final r = await _db
            .from('ordens_servico')
            .select('id, numero_os, numero_assistencia, cliente, nome_segurado')
            .inFilter('id', idsOs.toList());

        for (final e in r) {
          os[int.parse('${e['id']}')] = Map<String, dynamic>.from(e);
        }
      } catch (e) {
        debugPrint('APROVAÇÃO GASTOS: OS não carregadas: $e');
      }
    }

    return [
      for (final l in linhas)
        _montar(l, tecnicos, os),
    ];
  }

  GastoRevisao _montar(
    Map<String, dynamic> l,
    Map<String, String> tecnicos,
    Map<int, Map<String, dynamic>> os,
  ) {
    final idOs = int.tryParse('${l['ordem_servico_id']}');
    final ordem = idOs == null ? null : os[idOs];

    String? texto(dynamic v) {
      final s = v?.toString().trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    final nomeTec = tecnicos['${l['tecnico_id']}'];

    return GastoRevisao(
      id: '${l['id']}',
      tecnicoId: '${l['tecnico_id']}',
      tecnicoNome: (nomeTec == null || nomeTec.isEmpty)
          ? 'Técnico removido'
          : nomeTec,
      categoria: texto(l['categoria']) ?? 'Sem categoria',
      descricao: texto(l['descricao']) ?? 'Sem descrição',
      valor: double.tryParse('${l['valor']}') ?? 0,
      status: (texto(l['status']) ?? 'pendente').toLowerCase(),
      data: DateTime.tryParse('${l['data_gasto']}')?.toLocal() ??
          DateTime.now(),
      formaPagamento: texto(l['forma_pagamento']),
      comprovanteUrl: texto(l['comprovante_url']),
      numeroOs: ordem == null
          ? null
          : texto(ordem['numero_os']) ??
              texto(ordem['numero_assistencia']) ??
              '$idOs',
      clienteOs: ordem == null
          ? null
          : texto(ordem['cliente']) ?? texto(ordem['nome_segurado']),
      observacaoRevisao: texto(l['observacao_revisao']),
      revisadoEm: DateTime.tryParse('${l['revisado_em']}')?.toLocal(),
    );
  }

  /// Aprova, reprova ou devolve para "aguardando". Só o gestor consegue
  /// (a regra está no banco, na função revisar_gasto_tecnico).
  ///
  /// Devolve uma mensagem de erro, ou null se deu certo.
  Future<String?> revisar({
    required List<String> ids,
    required String status,
    String? observacao,
    String? categoria,
    double? valor,
  }) async {
    try {
      await _db.rpc('revisar_gasto_tecnico', params: {
        'p_ids': ids,
        'p_status': status,
        'p_observacao': observacao,
        'p_categoria': categoria,
        'p_valor': valor,
      });

      return null;
    } on PostgrestException catch (e) {
      debugPrint('APROVAÇÃO GASTOS: ${e.message}');

      if (e.code == 'PGRST202' || e.message.contains('Could not find')) {
        return 'Falta rodar o 24_aprovacao_gastos.sql no Supabase.';
      }

      return e.message;
    } catch (e) {
      debugPrint('APROVAÇÃO GASTOS: $e');
      return 'Não foi possível salvar. Verifique a conexão e tente de novo.';
    }
  }
}
