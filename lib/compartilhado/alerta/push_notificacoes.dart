import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'aviso_plataforma.dart';
import 'push_android.dart';
import 'push_config.dart';

/// Notificações push: chegam mesmo com o app fechado e o celular bloqueado.
class PushNotificacoes {
  static bool get disponivel =>
      PushAndroid.suportado ||
      (vapidChavePublica.isNotEmpty && AvisoPlataforma.pushSuportado);

  /// Inscreve este aparelho e guarda a inscrição no banco.
  /// Chamar a partir de um toque do usuário (o navegador pede permissão).
  static Future<void> registrar() async {
    // APK (Android): push pelo Firebase.
    if (PushAndroid.suportado) {
      await PushAndroid.registrar();
      return;
    }

    if (!disponivel) return;

    try {
      final json = await AvisoPlataforma.pushInscrever(vapidChavePublica);
      if (json == null) return;

      final dados = jsonDecode(json) as Map<String, dynamic>;
      final chaves = (dados['keys'] as Map?) ?? const {};

      await Supabase.instance.client.rpc(
        'registrar_push',
        params: {
          'p_endpoint': dados['endpoint'],
          'p_p256dh': chaves['p256dh'],
          'p_auth': chaves['auth'],
        },
      );

      debugPrint('PUSH: aparelho registrado.');
    } catch (e) {
      debugPrint('PUSH: não foi possível registrar: $e');
    }
  }

  /// Ao abrir o app: se o usuário já deu permissão, só atualiza o cadastro.
  static Future<void> sincronizarSePermitido() async {
    if (PushAndroid.suportado) {
      await PushAndroid.registrar();
      return;
    }

    if (!disponivel) return;
    if (AvisoPlataforma.permissao != 'granted') return;

    await registrar();
  }

  /// Ao sair da conta: este aparelho para de receber avisos dessa pessoa.
  static Future<void> cancelarDesteAparelho() async {
    if (PushAndroid.suportado) {
      await PushAndroid.cancelar();
      return;
    }

    if (!disponivel) return;

    try {
      final endpoint = await AvisoPlataforma.pushCancelar();
      if (endpoint == null) return;

      await Supabase.instance.client.rpc(
        'remover_push',
        params: {'p_endpoint': endpoint},
      );
    } catch (e) {
      debugPrint('PUSH: não foi possível cancelar: $e');
    }
  }
}
