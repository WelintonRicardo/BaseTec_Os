// lib/compartilhado/alerta/push_android.dart
//
// Push no APK (Android) com o app fechado, via Firebase Cloud Messaging.
// Com o app fechado ou em segundo plano o próprio Android mostra a
// notificação (canal "avisos_os"). Com o app aberto quem avisa é o aviso
// sonoro em tempo real que já existe, então nada é mostrado em dobro.
//
// Precisa de android/app/google-services.json. Sem ele tudo aqui é ignorado.

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PushAndroid {
  PushAndroid._();

  static bool get suportado =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool _iniciado = false;
  static String? _token;
  static StreamSubscription<String>? _subRenovacao;

  static Future<bool> _iniciar() async {
    if (!suportado) return false;
    if (_iniciado) return true;

    try {
      await Firebase.initializeApp();
      _iniciado = true;
      return true;
    } catch (e) {
      debugPrint('PUSH ANDROID: Firebase indisponível (falta google-services.json?): $e');
      return false;
    }
  }

  /// Pede permissão (o Android só mostra a pergunta se ainda não foi
  /// respondida), pega o código do aparelho e guarda no banco.
  static Future<void> registrar() async {
    if (!await _iniciar()) return;

    try {
      if (Supabase.instance.client.auth.currentUser == null) return;

      final fcm = FirebaseMessaging.instance;

      final permissao = await fcm.requestPermission();
      if (permissao.authorizationStatus == AuthorizationStatus.denied) {
        debugPrint('PUSH ANDROID: notificações negadas pelo usuário.');
        return;
      }

      final token = await fcm.getToken();
      if (token == null || token.isEmpty) return;

      await _salvar(token);

      // O código pode mudar com o tempo: guarda o novo quando isso acontecer.
      _subRenovacao ??= fcm.onTokenRefresh.listen(_salvar);
    } catch (e) {
      debugPrint('PUSH ANDROID: não foi possível registrar: $e');
    }
  }

  static Future<void> _salvar(String token) async {
    try {
      if (Supabase.instance.client.auth.currentUser == null) return;

      await Supabase.instance.client.rpc(
        'registrar_push_fcm',
        params: {'p_token': token},
      );

      _token = token;
      debugPrint('PUSH ANDROID: aparelho registrado.');
    } catch (e) {
      debugPrint('PUSH ANDROID: falha ao guardar o aparelho: $e');
    }
  }

  /// Ao sair da conta: este aparelho para de receber avisos dessa pessoa.
  static Future<void> cancelar() async {
    if (!suportado || !_iniciado) return;

    try {
      final token = _token ?? await FirebaseMessaging.instance.getToken();
      if (token == null) return;

      await Supabase.instance.client.rpc(
        'remover_push_fcm',
        params: {'p_token': token},
      );

      _token = null;
    } catch (e) {
      debugPrint('PUSH ANDROID: não foi possível cancelar: $e');
    }
  }
}
