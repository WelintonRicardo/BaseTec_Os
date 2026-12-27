import 'package:supabase_flutter/supabase_flutter.dart';

/// Nível de acesso e permissões do usuário logado (gestor ou administrador).
///
/// É carregado uma vez por login (em [AuthService.getUserRole]).
/// Isto só controla o que aparece na tela; a proteção de verdade está no
/// banco (RLS) e nas Edge Functions — veja 13_administracao.sql.
class PermissoesUsuario {
  PermissoesUsuario._();

  static final PermissoesUsuario instancia = PermissoesUsuario._();

  bool _administrador = false;

  final Map<String, bool> _chaves = {
    'gerenciar_tecnicos': true,
    'gerenciar_os': true,
    'central_pdf': true,
    'ver_gastos_tecnicos': true,
    'editar_config_operacional': false,
  };

  bool get ehAdministrador => _administrador;

  /// Dono da empresa (acesso total).
  bool get ehGestor => !_administrador;

  /// Financeiro, planos e dados da empresa: somente o gestor.
  bool get podeFinanceiro => ehGestor;

  bool pode(String chave) {
    if (ehGestor) return true;
    return _chaves[chave] ?? false;
  }

  void limpar() {
    _administrador = false;
  }

  Future<void> carregar({required bool administrador}) async {
    _administrador = administrador;

    if (!administrador) return;

    try {
      final client = Supabase.instance.client;

      final perfil = await client
          .from('perfis')
          .select('empresa_id')
          .eq('id', client.auth.currentUser!.id)
          .maybeSingle();

      final empresaId = perfil?['empresa_id'];

      if (empresaId == null) return;

      final linha = await client
          .from('empresa_permissoes_admin')
          .select()
          .eq('empresa_id', empresaId)
          .maybeSingle();

      if (linha == null) return;

      for (final k in _chaves.keys.toList()) {
        final v = linha[k];
        if (v is bool) _chaves[k] = v;
      }
    } catch (_) {
      // Sem a tabela/linha valem os padrões.
    }
  }
}
