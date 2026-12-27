import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Versão para o aplicativo (Android e desktop): toca os mesmos avisos do
/// navegador, com o som gerado na hora (sem arquivos de áudio) e os mesmos
/// ajustes de volume, tom e repetição.
///
/// Importante: o som toca enquanto o app está aberto ou rodando em segundo
/// plano (por exemplo durante um deslocamento). Aviso com o app totalmente
/// fechado precisa de notificação push do Android (etapa seguinte).
class AvisoPlataforma {
  static const String _chaveLigado = 'basetec_aviso_ligado';
  static const int _taxa = 22050;

  static final Map<String, String> _mem = {};
  static SharedPreferences? _prefs;

  static AudioPlayer? _player;
  static Timer? _repeticao;

  static double _volume = 0.7;
  static double _urgente = 1.0;
  static double _tom = 1.0;
  static bool _repetir = true;
  static int _intervalo = 8;

  // Sons já gerados (chave: tipo + ajustes). Limpa quando os ajustes mudam.
  static final Map<String, Uint8List> _cache = {};

  /// Carrega os ajustes guardados no aparelho. Chamar uma vez no início do app.
  static Future<void> iniciar() async {
    try {
      final p = await SharedPreferences.getInstance();
      _prefs = p;

      for (final k in p.getKeys()) {
        if (!k.startsWith('basetec_aviso')) continue;

        final v = p.get(k);
        if (v is String) _mem[k] = v;
      }
    } catch (e) {
      debugPrint('AVISO: não foi possível ler os ajustes: $e');
    }
  }

  static bool get suportado => true;

  static bool get ligado => _mem[_chaveLigado] != '0';

  static void definirLigado(bool valor) {
    guardar(_chaveLigado, valor ? '1' : '0');

    if (!valor) repetir(false, 'status');
  }

  /// No app não existe bloqueio de som por falta de toque, como no navegador.
  static bool get liberado => true;

  /// O som não depende de permissão. Mantido "granted" para a tela de ajustes
  /// não mostrar o aviso de navegador bloqueado.
  static String get permissao => 'granted';

  static void ativar() {
    // Toca um teste curto ao ligar.
    Future.delayed(const Duration(milliseconds: 150), () => _som('status'));
  }

  static void configurar({
    required double volume,
    required double urgente,
    required double tom,
    required bool repetir,
    required int intervalo,
  }) {
    final novoVolume = volume.clamp(0.05, 1.0).toDouble();
    final novoUrgente = urgente.clamp(0.3, 1.0).toDouble();
    final novoTom = tom.clamp(0.6, 1.6).toDouble();

    if (novoVolume != _volume || novoUrgente != _urgente || novoTom != _tom) {
      _cache.clear();
    }

    _volume = novoVolume;
    _urgente = novoUrgente;
    _tom = novoTom;
    _repetir = repetir;
    _intervalo = intervalo.clamp(3, 120);
  }

  /// Toca só o som (teste).
  static bool tocar(String tipo) {
    _som(tipo);
    return true;
  }

  static String? ler(String chave) => _mem[chave];

  static void guardar(String chave, String valor) {
    _mem[chave] = valor;

    final p = _prefs;
    if (p != null) {
      p.setString(chave, valor).catchError((_) => false);
    }
  }

  // Push (com o app fechado): etapa seguinte.
  static bool get pushSuportado => false;
  static Future<String?> pushInscrever(String chavePublica) async => null;
  static Future<String?> pushCancelar() async => null;

  /// Repete o som a cada poucos segundos até chamar com [ligar] falso.
  static void repetir(bool ligar, String tipo) {
    _repeticao?.cancel();
    _repeticao = null;

    if (!ligar || !ligado || !_repetir) return;

    // Os urgentes duram ~4 s: nunca repete antes de 6 s.
    final seg = math.max(_ehUrgente(tipo) ? 6 : 3, _intervalo);

    _repeticao = Timer.periodic(Duration(seconds: seg), (t) {
      if (!ligado) {
        t.cancel();
        _repeticao = null;
        return;
      }

      _som(tipo);
    });
  }

  static bool alertar(String tipo, String titulo, String corpo) {
    if (!ligado) return false;

    HapticFeedback.vibrate();
    _som(tipo);
    return true;
  }

  // ---------------------------------------------------------------
  // SOM
  // ---------------------------------------------------------------

  static bool _ehUrgente(String tipo) =>
      tipo == 'cancelada' || tipo == 'excluida' || tipo == 'fim_almoco';

  static Future<void> _som(String tipo) async {
    try {
      final bytes = _cache.putIfAbsent(tipo, () => _gerar(tipo));

      final player = _player ??= AudioPlayer();

      // Urgentes usam o volume de ALARME (toca mesmo com o celular no
      // silencioso); os comuns usam o volume de notificação.
      try {
        await player.setAudioContext(
          AudioContext(
            android: AudioContextAndroid(
              usageType: _ehUrgente(tipo)
                  ? AndroidUsageType.alarm
                  : AndroidUsageType.notification,
              contentType: AndroidContentType.sonification,
              audioFocus: AndroidAudioFocus.gainTransientMayDuck,
            ),
          ),
        );
      } catch (_) {
        // Plataformas sem contexto de áudio (desktop): segue com o padrão.
      }

      await player.stop();
      await player.setVolume(1.0);
      await player.play(BytesSource(bytes, mimeType: 'audio/wav'));
    } catch (e) {
      debugPrint('AVISO: não foi possível tocar: $e');
    }
  }

  // Notas: [frequência, início em segundos].
  static ({List<List<double>> notas, String onda, double dur, double? fim}) _sequencia(
      String tipo) {
    var onda = 'sine';
    var dur = 0.32;
    final seq = <List<double>>[];

    switch (tipo) {
      case 'nova':
        seq.addAll([
          [880, 0], [1175, 0.2], [1568, 0.4],
          [880, 1.0], [1175, 1.2], [1568, 1.4],
        ]);
      case 'concluida':
        seq.addAll([[784, 0], [988, 0.18], [1318, 0.36]]);
      case 'reagendada':
        seq.addAll([[784, 0], [659, 0.2], [784, 0.4], [988, 0.62]]);
        onda = 'triangle';
      case 'alerta':
        seq.addAll([[523, 0], [392, 0.22], [523, 0.6], [392, 0.82]]);
        onda = 'triangle';
      case 'fim_almoco':
        onda = 'square';
        dur = 0.34;
        for (final base in const [0.0, 1.3]) {
          seq.addAll([[784, base], [988, base + 0.4], [1318, base + 0.8]]);
        }
      case 'almoco':
        seq.addAll([[659, 0], [523, 0.25], [659, 0.6], [523, 0.85]]);
        onda = 'triangle';
      case 'cancelada':
        onda = 'square';
        dur = 0.26;
        for (var i = 0; i < 12; i++) {
          seq.add([i.isOdd ? 740 : 988, i * 0.28 + (i >= 6 ? 0.25 : 0)]);
        }
      case 'excluida':
        onda = 'sawtooth';
        dur = 0.3;
        for (final base in const [0.0, 2.2]) {
          seq.addAll([
            [660, base], [494, base + 0.3], [370, base + 0.6], [277, base + 0.9],
            [196, base + 1.3],
          ]);
        }
      default:
        seq.addAll([[1046, 0], [1318, 0.2], [1046, 0.6], [1318, 0.8]]);
    }

    return (notas: seq, onda: onda, dur: dur, fim: null);
  }

  static double _amostraOnda(String onda, double fase) {
    // fase em ciclos (0..1)
    final x = fase - fase.floorToDouble();

    switch (onda) {
      case 'square':
        return (x < 0.5 ? 1.0 : -1.0) * 0.5;
      case 'sawtooth':
        return (2 * x - 1) * 0.5;
      case 'triangle':
        return (x < 0.5 ? 4 * x - 1 : 3 - 4 * x);
      default:
        return math.sin(2 * math.pi * x);
    }
  }

  static Uint8List _gerar(String tipo) {
    final urgente = _ehUrgente(tipo);

    // Comuns: até 60% do volume. Urgentes: até 100%.
    var v = urgente ? math.min(1.0, _urgente) : 0.6 * _volume;
    if (tipo == 'fim_almoco') v = 1.0;

    final s = _sequencia(tipo);
    var fimTotal = 0.0;

    for (final n in s.notas) {
      final d = (tipo == 'excluida' && n[0] == 196) ? 0.7 : s.dur;
      fimTotal = math.max(fimTotal, n[1] + d + 0.05);
    }

    final total = (fimTotal * _taxa).ceil() + 1;
    final mix = Float64List(total);

    for (final n in s.notas) {
      final freq = n[0] * _tom;
      final ini = (n[1] * _taxa).round();
      final d = (tipo == 'excluida' && n[0] == 196) ? 0.7 : s.dur;
      final amostras = (d * _taxa).round();
      final vol = math.max(v, 0.001);

      for (var i = 0; i < amostras && ini + i < total; i++) {
        final t = i / _taxa;

        // Ataque de 20 ms e queda exponencial até o fim da nota.
        final env = t < 0.02
            ? vol * (t / 0.02)
            : vol * math.pow(0.0001 / vol, (t - 0.02) / (d - 0.02));

        mix[ini + i] += env * _amostraOnda(s.onda, freq * t);
      }
    }

    return _wav(mix);
  }

  static Uint8List _wav(Float64List amostras) {
    final n = amostras.length;
    final dados = ByteData(44 + n * 2);

    void texto(int pos, String t) {
      for (var i = 0; i < t.length; i++) {
        dados.setUint8(pos + i, t.codeUnitAt(i));
      }
    }

    texto(0, 'RIFF');
    dados.setUint32(4, 36 + n * 2, Endian.little);
    texto(8, 'WAVE');
    texto(12, 'fmt ');
    dados.setUint32(16, 16, Endian.little);
    dados.setUint16(20, 1, Endian.little); // PCM
    dados.setUint16(22, 1, Endian.little); // mono
    dados.setUint32(24, _taxa, Endian.little);
    dados.setUint32(28, _taxa * 2, Endian.little);
    dados.setUint16(32, 2, Endian.little);
    dados.setUint16(34, 16, Endian.little);
    texto(36, 'data');
    dados.setUint32(40, n * 2, Endian.little);

    for (var i = 0; i < n; i++) {
      final x = amostras[i].clamp(-1.0, 1.0);
      dados.setInt16(44 + i * 2, (x * 32767).round(), Endian.little);
    }

    return dados.buffer.asUint8List();
  }
}
