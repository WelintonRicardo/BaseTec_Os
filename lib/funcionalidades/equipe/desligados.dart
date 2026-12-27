import 'package:supabase_flutter/supabase_flutter.dart';

/// Identifica funcionários desligados (para esconder de listas e escolhas).
class Desligados {
  /// user_id de quem foi desligado. Se a tabela ainda não existe, vazio.
  // Guarda a lista por alguns segundos: a tela da base consultava isto a cada
  // recarga (várias vezes por minuto) e a lista quase nunca muda.
  static Set<String>? _cache;
  static DateTime _cacheEm = DateTime.fromMillisecondsSinceEpoch(0);

  /// Chamar logo após desligar/reativar alguém.
  static void limparCache() => _cache = null;

  static Future<Set<String>> userIds() async {
    final guardado = _cache;
    if (guardado != null &&
        DateTime.now().difference(_cacheEm) < const Duration(seconds: 10)) {
      return guardado;
    }

    try {
      final r = await Supabase.instance.client
          .from('funcionarios_desligados')
          .select('user_id');

      final ids = {for (final l in r) '${l['user_id']}'};
      _cache = ids;
      _cacheEm = DateTime.now();
      return ids;
    } catch (_) {
      return <String>{};
    }
  }

  /// Remove da lista os técnicos desligados (usa a coluna user_id).
  static Future<List<Map<String, dynamic>>> semDesligados(
    List<Map<String, dynamic>> tecnicos,
  ) async {
    final ids = await userIds();

    if (ids.isEmpty) return tecnicos;

    return tecnicos
        .where((t) => !ids.contains(t['user_id']?.toString()))
        .toList();
  }
}
