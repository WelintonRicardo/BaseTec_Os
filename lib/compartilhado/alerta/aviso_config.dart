import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'aviso_plataforma.dart';

/// Um aviso que já foi dado a este usuário (para o histórico).
class RegistroAviso {
  const RegistroAviso({
    required this.numero,
    required this.cliente,
    required this.mudanca,
    required this.tipo,
    required this.quando,
  });

  final String numero;
  final String cliente;
  final String mudanca;
  final String tipo;
  final DateTime quando;

  Map<String, dynamic> toJson() => {
        'n': numero,
        'c': cliente,
        'm': mudanca,
        't': tipo,
        'q': quando.millisecondsSinceEpoch,
      };

  static RegistroAviso? de(dynamic j) {
    if (j is! Map) return null;
    final q = j['q'];
    if (q is! int) return null;

    return RegistroAviso(
      numero: '${j['n'] ?? ''}',
      cliente: '${j['c'] ?? ''}',
      mudanca: '${j['m'] ?? ''}',
      tipo: '${j['t'] ?? 'status'}',
      quando: DateTime.fromMillisecondsSinceEpoch(q),
    );
  }
}

/// Ajustes e histórico dos avisos sonoros. Ficam guardados no aparelho,
/// separados por usuário: cada técnico e cada base tem os seus.
class AvisoConfig extends ChangeNotifier {
  AvisoConfig._();

  static final AvisoConfig instancia = AvisoConfig._();

  /// Tipos de aviso que o usuário pode ligar/desligar.
  static const List<String> eventos = [
    'nova',
    'status',
    'reagendada',
    'concluida',
    'cancelada',
    'excluida',
  ];

  /// Qual opção da tela controla este tipo de som.
  static String categoria(String tipo) =>
      eventos.contains(tipo) ? tipo : 'status';

  /// Cancelamento e exclusão: som mais forte e diferente.
  static bool urgente(String tipo) => tipo == 'cancelada' || tipo == 'excluida';

  /// Prioridade para decidir qual som repetir quando há vários avisos.
  static int prioridade(String tipo) => switch (tipo) {
        'fim_almoco' => 4,
        'excluida' => 3,
        'cancelada' => 2,
        _ => 1,
      };

  static const int _maximoHistorico = 40;

  String? _usuario;
  String? get usuario => _usuario;

  double volume = 0.7;
  double volumeUrgente = 1.0;
  double tom = 1.0;
  bool repetir = true;
  int intervalo = 8;

  final Map<String, bool> _eventosAtivos = {for (final e in eventos) e: true};
  final List<RegistroAviso> _historico = [];

  List<RegistroAviso> get historico => List.unmodifiable(_historico);

  bool eventoAtivo(String tipo) => _eventosAtivos[categoria(tipo)] ?? true;

  void definirEvento(String evento, bool ativo) {
    _eventosAtivos[evento] = ativo;
    salvar();
  }

  String _chave(String parte) => 'basetec_aviso_${parte}_${_usuario ?? 'anon'}';

  /// Carrega os ajustes e o histórico deste usuário. Devolve true se o
  /// usuário mudou (quem chama limpa os avisos pendentes do anterior).
  bool carregarPara(String? uid) {
    if (uid == _usuario) return false;

    _usuario = uid;

    volume = 0.7;
    volumeUrgente = 1.0;
    tom = 1.0;
    repetir = true;
    intervalo = 8;
    for (final e in eventos) {
      _eventosAtivos[e] = true;
    }
    _historico.clear();

    if (uid != null) {
      try {
        final bruto = AvisoPlataforma.ler(_chave('cfg'));
        if (bruto != null && bruto.isNotEmpty) {
          final j = jsonDecode(bruto) as Map<String, dynamic>;
          volume = ((j['volume'] as num?) ?? volume).toDouble().clamp(0.1, 1.0);
          volumeUrgente =
              ((j['urgente'] as num?) ?? volumeUrgente).toDouble().clamp(0.3, 1.0);
          tom = ((j['tom'] as num?) ?? tom).toDouble().clamp(0.7, 1.5);
          repetir = j['repetir'] != false;
          intervalo = ((j['intervalo'] as num?) ?? intervalo).toInt().clamp(5, 60);

          final ev = j['eventos'];
          if (ev is Map) {
            for (final e in eventos) {
              _eventosAtivos[e] = ev[e] != false;
            }
          }
        }
      } catch (_) {}

      try {
        final hist = AvisoPlataforma.ler(_chave('hist'));
        if (hist != null && hist.isNotEmpty) {
          for (final item in (jsonDecode(hist) as List)) {
            final r = RegistroAviso.de(item);
            if (r != null) _historico.add(r);
          }
        }
      } catch (_) {}
    }

    _aplicar();
    notifyListeners();
    return true;
  }

  void _aplicar() {
    AvisoPlataforma.configurar(
      volume: volume,
      urgente: volumeUrgente,
      tom: tom,
      repetir: repetir,
      intervalo: intervalo,
    );
  }

  /// Grava os ajustes e já passa para o som.
  void salvar() {
    _aplicar();

    if (_usuario != null) {
      AvisoPlataforma.guardar(
        _chave('cfg'),
        jsonEncode({
          'volume': volume,
          'urgente': volumeUrgente,
          'tom': tom,
          'repetir': repetir,
          'intervalo': intervalo,
          'eventos': _eventosAtivos,
        }),
      );
    }

    notifyListeners();
  }

  void registrarHistorico(RegistroAviso r) {
    if (_usuario == null) return;

    _historico.insert(0, r);
    if (_historico.length > _maximoHistorico) {
      _historico.removeRange(_maximoHistorico, _historico.length);
    }

    AvisoPlataforma.guardar(
      _chave('hist'),
      jsonEncode(_historico.map((e) => e.toJson()).toList()),
    );

    notifyListeners();
  }

  void limparHistorico() {
    _historico.clear();

    if (_usuario != null) {
      AvisoPlataforma.guardar(_chave('hist'), '[]');
    }

    notifyListeners();
  }
}
