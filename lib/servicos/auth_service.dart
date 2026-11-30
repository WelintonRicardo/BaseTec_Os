
import 'package:supabase_flutter/supabase_flutter.dart';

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

    switch (acesso) {
      case 'ADM':
      case 'ADMIN':
      case 'ADMINISTRADOR':
        return 'admin';

      case 'GESTOR':
        return 'gestor';

      case 'TECNICO':
        return 'tecnico';

      default:
        return null;
    }
  }
}
