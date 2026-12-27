import 'package:supabase_flutter/supabase_flutter.dart';

import 'empresa_modelos.dart';

/// Acesso ao Supabase para os dados da empresa, a assinatura e o painel
/// da plataforma. Regras de segurança ficam no banco (RLS e funções).
class EmpresaRepositorio {
  EmpresaRepositorio({SupabaseClient? cliente})
      : _cliente = cliente ?? Supabase.instance.client;

  final SupabaseClient _cliente;

  Future<String> _empresaIdDoUsuario() async {
    final usuario = _cliente.auth.currentUser;

    if (usuario == null) {
      throw Exception('Usuário não autenticado.');
    }

    final perfil = await _cliente
        .from('perfis')
        .select('empresa_id')
        .eq('id', usuario.id)
        .maybeSingle();

    final empresaId = perfil?['empresa_id']?.toString();

    if (empresaId == null || empresaId.isEmpty) {
      throw Exception('Nenhuma empresa vinculada a este usuário.');
    }

    return empresaId;
  }

  Future<DadosEmpresa> carregarEmpresa() async {
    final empresaId = await _empresaIdDoUsuario();

    final dados = await _cliente
        .from('empresas')
        .select()
        .eq('id', empresaId)
        .single();

    return DadosEmpresa.fromMap(Map<String, dynamic>.from(dados));
  }

  Future<void> salvarEmpresa(
    String empresaId,
    Map<String, dynamic> valores,
  ) async {
    final atualizados = await _cliente
        .from('empresas')
        .update(valores)
        .eq('id', empresaId)
        .select('id');

    if ((atualizados as List).isEmpty) {
      throw Exception(
        'Não foi possível salvar. Verifique se você tem permissão '
        'para alterar os dados da empresa.',
      );
    }
  }

  /// Assinatura da empresa do usuário (plano, teste, ciclo).
  Future<InfoAssinatura?> obterAssinatura() async {
    final resposta = await _cliente.rpc('obter_minha_assinatura');

    if (resposta is Map) {
      return InfoAssinatura.fromMap(Map<String, dynamic>.from(resposta));
    }

    return null;
  }

  /// true somente para administradores da plataforma (Hidroelétrica360).
  /// A decisão é do banco; aqui só decidimos se mostramos o menu.
  Future<bool> ehAdminPlataforma() async {
    try {
      final resposta = await _cliente.rpc('eh_admin_plataforma');

      return resposta == true;
    } catch (_) {
      return false;
    }
  }

  /// Lista de empresas para o painel. O banco recusa quem não é admin.
  Future<List<ResumoEmpresa>> listarEmpresasPlataforma() async {
    final resposta = await _cliente.rpc('listar_empresas_plataforma');

    if (resposta is! List) return const [];

    return resposta
        .whereType<Map>()
        .map(
          (item) => ResumoEmpresa.fromMap(Map<String, dynamic>.from(item)),
        )
        .toList();
  }
}