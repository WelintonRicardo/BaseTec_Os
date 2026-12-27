import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CompartilhamentoOS {
  const CompartilhamentoOS({
    required this.id,
    required this.criadoEm,
    required this.expiraEm,
    required this.revogadoEm,
    required this.acessos,
    required this.ultimoAcessoEm,
  });

  final String id;
  final DateTime? criadoEm;
  final DateTime? expiraEm;
  final DateTime? revogadoEm;
  final int acessos;
  final DateTime? ultimoAcessoEm;

  bool get ativo => revogadoEm == null &&
      expiraEm != null && expiraEm!.isAfter(DateTime.now());

  factory CompartilhamentoOS.fromMap(Map<String, dynamic> map) =>
      CompartilhamentoOS(
        id: map['id'].toString(),
        criadoEm: DateTime.tryParse(map['criado_em']?.toString() ?? ''),
        expiraEm: DateTime.tryParse(map['expira_em']?.toString() ?? ''),
        revogadoEm: DateTime.tryParse(map['revogado_em']?.toString() ?? ''),
        acessos: (map['acessos'] as num?)?.toInt() ?? 0,
        ultimoAcessoEm: DateTime.tryParse(map['ultimo_acesso_em']?.toString() ?? ''),
      );
}

class ServicoCompartilhamentoOS {
  final SupabaseClient _supabase = Supabase.instance.client;

  Future<String> obterOuCriarLink(int osId) async {
    final resposta = await _supabase.functions.invoke(
      'compartilhar-os',
      body: {'acao': 'criar', 'os_id': osId},
    );
    if (resposta.status != 200 || resposta.data is! Map) {
      final erro = resposta.data is Map ? resposta.data['erro'] : null;
      throw Exception(erro ?? 'Não foi possível criar o link.');
    }
    final token = resposta.data['token']?.toString();
    if (token == null || token.isEmpty) throw Exception('Token inválido.');

    final base = kIsWeb ? Uri.base.origin : 'https://basetec-os.web.app';
    return Uri.parse(base).replace(
      path: '/',
      queryParameters: {'os_compartilhada': token},
      fragment: '',
    ).toString();
  }

  Future<List<CompartilhamentoOS>> listar(int osId) async {
    final resposta = await _supabase.functions.invoke(
      'compartilhar-os',
      body: {'acao': 'listar', 'os_id': osId},
    );
    if (resposta.status != 200 || resposta.data is! Map) {
      final erro = resposta.data is Map ? resposta.data['erro'] : null;
      throw Exception(erro ?? 'Não foi possível consultar os links.');
    }
    final links = resposta.data['links'];
    if (links is! List) return [];
    return links
        .whereType<Map>()
        .map((e) => CompartilhamentoOS.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> revogar(int osId, String linkId) async {
    final resposta = await _supabase.functions.invoke(
      'compartilhar-os',
      body: {'acao': 'revogar', 'os_id': osId, 'link_id': linkId},
    );
    if (resposta.status != 200) {
      final erro = resposta.data is Map ? resposta.data['erro'] : null;
      throw Exception(erro ?? 'Não foi possível revogar o link.');
    }
  }
}
