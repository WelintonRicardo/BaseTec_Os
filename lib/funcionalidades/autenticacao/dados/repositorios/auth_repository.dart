
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthRepository {
  final SupabaseClient _supabase = Supabase.instance.client;

  Future<AuthResponse> login(String email, String password) async {
    final response = await _supabase.auth.signInWithPassword(
      email: email,
      password: password,
    );

    // A localização é atualizada em segundo plano.
    // Ela não deve bloquear o redirecionamento após o login.
    unawaited(_atualizarLocalizacaoTecnicoAoLogar());

    return response;
  }

  Future<void> logout() async {
    await _supabase.auth.signOut();
  }

  Future<void> _atualizarLocalizacaoTecnicoAoLogar() async {
    try {
      final user = _supabase.auth.currentUser;

      if (user == null) return;

      final tecnico = await _supabase
          .from('tecnicos')
          .select('id')
          .eq('user_id', user.id)
          .maybeSingle();

      if (tecnico == null) return;

      final servicoHabilitado =
          await Geolocator.isLocationServiceEnabled();

      if (!servicoHabilitado) return;

      var permissao = await Geolocator.checkPermission();

      if (permissao == LocationPermission.denied) {
        permissao = await Geolocator.requestPermission();
      }

      if (permissao == LocationPermission.denied ||
          permissao == LocationPermission.deniedForever) {
        return;
      }

      final posicao = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );

      await _supabase
          .from('tecnicos')
          .update({
            'latitude_residencia': posicao.latitude,
            'longitude_residencia': posicao.longitude,
          })
          .eq('id', tecnico['id']);
    } catch (e, stackTrace) {
      debugPrint('Erro ao atualizar localização no login: $e');
      debugPrintStack(stackTrace: stackTrace);
    }
  }
}
