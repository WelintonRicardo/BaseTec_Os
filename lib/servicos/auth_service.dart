
import 'package:supabase_flutter/supabase_flutter.dart';

import '../compartilhado/permissoes/permissoes_usuario.dart';

class AuthService {
  static final SupabaseClient _client = Supabase.instance.client;

  /// Identifica o nível de acesso do usuário autenticado.
  ///
  /// Prioridade:
  /// 1. Registro do técnico vinculado ao user_id.
  /// 2. Perfil administrativo em perfis.acesso.
  static Future<String?> getUserRole() async {
    final user = _client.auth.currentUser;

    if (user == null) {
      return null;
    }

    // =====================================================
    // 1. VERIFICAR SE É TÉCNICO
    // =====================================================

    final tecnico = await _client
        .from('tecnicos')
        .select('id, acesso')
        .eq('user_id', user.id)
        .maybeSingle();

    if (tecnico != null) {
      final acesso = (tecnico['acesso'] ?? '')
          .toString()
          .trim()
          .toUpperCase();

      if (acesso == 'TECNICO') {
        return 'tecnico';
      }
    }

    // =====================================================
    // 2. VERIFICAR PERFIL ADMINISTRATIVO
    // =====================================================

    final perfil = await _client
        .from('perfis')
        .select('acesso')
        .eq('id', user.id)
        .maybeSingle();

    if (perfil == null) {
      return null;
    }

    final acesso = (perfil['acesso'] ?? '')
        .toString()
        .trim()
        .toUpperCase();

    final permissoes = PermissoesUsuario.instancia;

    switch (acesso) {
      case 'ADMINISTRADOR':
        await permissoes.carregar(administrador: true);
        return 'administrador';

      case 'ADM':
      case 'ADMIN':
        await permissoes.carregar(administrador: false);
        return 'admin';

      case 'GESTOR':
        await permissoes.carregar(administrador: false);
        return 'gestor';

      case 'TECNICO':
        return 'tecnico';

      default:
        return null;
    }
  }
}
