import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Registra a jornada do funcionário (técnico ou administrador):
/// quando e de onde entrou, sinais de vida enquanto o app está aberto e
/// quando e de onde saiu. O gestor não é monitorado (o banco ignora).
///
/// O local só é capturado depois que o funcionário vê o aviso
/// (veja [AvisoJornada]) e permite a localização no aparelho.
/// Nada aqui pode travar o login: toda falha é silenciosa.
class SessaoTrabalhoService {
  SessaoTrabalhoService._();

  static final SessaoTrabalhoService instancia = SessaoTrabalhoService._();

  static const Duration _intervalo = Duration(minutes: 1);
  static const int _localACada = 1; // localização a cada sinal (1 min), para o gestor ver ao vivo

  SupabaseClient get _db => Supabase.instance.client;

  String? _sessaoId;
  String? _usuarioId;
  Timer? _timer;
  int _sinais = 0;

  // Já pedimos a localização nesta entrada? Se a pessoa não permitiu, só
  // perguntamos de novo no próximo login (nunca a cada minuto).
  bool _pediuLocalizacao = false;

  static String _chaveAviso(String uid) => 'aviso_jornada_v2_$uid';

  Future<bool> avisoAceito() async {
    final uid = _db.auth.currentUser?.id;

    if (uid == null) return false;

    try {
      final p = await SharedPreferences.getInstance();

      return p.getBool(_chaveAviso(uid)) == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> aceitarAviso() async {
    final uid = _db.auth.currentUser?.id;

    if (uid == null) return;

    try {
      final p = await SharedPreferences.getInstance();

      await p.setBool(_chaveAviso(uid), true);
    } catch (_) {}
  }

  Future<Position?> _posicao() async {
    if (!await avisoAceito()) return null;

    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;

      var permissao = await Geolocator.checkPermission();

      if (permissao == LocationPermission.denied && !_pediuLocalizacao) {
        _pediuLocalizacao = true;
        permissao = await Geolocator.requestPermission();
      }

      if (permissao == LocationPermission.denied ||
          permissao == LocationPermission.deniedForever) {
        return null;
      }

      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 8),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// Chame depois do login. Não faz nada se já houver sessão ativa.
  Future<void> iniciar() async {
    final user = _db.auth.currentUser;

    if (user == null) return;

    if (_sessaoId != null && _usuarioId == user.id) return;

    // Novo login: se a localização não estiver permitida, pode perguntar
    // mais uma vez nesta entrada.
    _pediuLocalizacao = false;

    try {
      final pos = await _posicao();

      final id = await _db.rpc('iniciar_sessao_trabalho', params: {
        'p_lat': pos?.latitude,
        'p_lng': pos?.longitude,
        'p_precisao': pos?.accuracy,
        'p_dispositivo': kIsWeb ? 'web' : defaultTargetPlatform.name,
      });

      _usuarioId = user.id;
      _sessaoId = id?.toString();

      if (_sessaoId != null) _iniciarTimer();
    } catch (e) {
      debugPrint('JORNADA: não foi possível registrar a entrada: $e');
    }
  }

  void _iniciarTimer() {
    _timer?.cancel();
    _sinais = 0;

    _timer = Timer.periodic(_intervalo, (_) => _sinal());
  }

  Future<void> _sinal() async {
    final id = _sessaoId;

    if (id == null) return;

    try {
      _sinais++;

      final Position? pos = _sinais % _localACada == 0 ? await _posicao() : null;

      await _db.rpc('sinal_sessao_trabalho', params: {
        'p_id': id,
        'p_lat': pos?.latitude,
        'p_lng': pos?.longitude,
      });
    } catch (e) {
      debugPrint('JORNADA: sinal não enviado: $e');
    }
  }

  /// Chame ANTES de sair (signOut), enquanto o login ainda vale.
  Future<void> encerrarSessao() async {
    final id = _sessaoId;

    _timer?.cancel();
    _timer = null;

    if (id == null) return;

    try {
      final pos = await _posicao();

      await _db.rpc('encerrar_sessao_trabalho', params: {
        'p_id': id,
        'p_lat': pos?.latitude,
        'p_lng': pos?.longitude,
      }).timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('JORNADA: saída não registrada: $e');
    }

    _sessaoId = null;
    _usuarioId = null;
  }

  /// Quando o login já terminou por outro motivo (ex.: sessão expirada).
  void parar() {
    _timer?.cancel();
    _timer = null;
    _sessaoId = null;
    _usuarioId = null;
  }
}
