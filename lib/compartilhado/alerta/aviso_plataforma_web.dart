import 'dart:js_interop';

// Funções definidas em web/aviso_sonoro.js
@JS('basetecAviso')
external JSAny? get _objeto;

@JS('basetecAviso.alertar')
external JSBoolean _alertar(JSString tipo, JSString titulo, JSString corpo);

@JS('basetecAviso.ligado')
external JSBoolean _ligado();

@JS('basetecAviso.definirLigado')
external void _definirLigado(JSBoolean valor);

@JS('basetecAviso.liberado')
external JSBoolean _liberado();

@JS('basetecAviso.permissao')
external JSString _permissao();

@JS('basetecAviso.ativar')
external void _ativar();

@JS('basetecAviso.repetir')
external void _repetir(JSBoolean ligar, JSString tipo);

@JS('basetecAviso.configurar')
external void _configurar(
  JSNumber volume,
  JSNumber urgente,
  JSNumber tom,
  JSBoolean repetir,
  JSNumber intervalo,
);

@JS('basetecAviso.tocar')
external JSBoolean _tocar(JSString tipo);

@JS('basetecAviso.ler')
external JSString? _ler(JSString chave);

@JS('basetecAviso.guardar')
external void _guardar(JSString chave, JSString valor);

@JS('basetecPush.suportado')
external JSBoolean _pushSuportado();

@JS('basetecPush.inscrever')
external JSPromise<JSString?> _pushInscrever(JSString chave);

@JS('basetecPush.cancelar')
external JSPromise<JSString?> _pushCancelar();

/// Versão para o navegador.
class AvisoPlataforma {
  static Future<void> iniciar() async {}

  static void configurar({
    required double volume,
    required double urgente,
    required double tom,
    required bool repetir,
    required int intervalo,
  }) {
    try {
      if (suportado) {
        _configurar(
          volume.toJS,
          urgente.toJS,
          tom.toJS,
          repetir.toJS,
          intervalo.toJS,
        );
      }
    } catch (_) {}
  }

  /// Toca só o som (teste).
  static bool tocar(String tipo) {
    try {
      return suportado && _tocar(tipo.toJS).toDart;
    } catch (_) {
      return false;
    }
  }

  static String? ler(String chave) {
    try {
      return suportado ? _ler(chave.toJS)?.toDart : null;
    } catch (_) {
      return null;
    }
  }

  static void guardar(String chave, String valor) {
    try {
      if (suportado) _guardar(chave.toJS, valor.toJS);
    } catch (_) {}
  }

  static bool get pushSuportado {
    try {
      return suportado && _pushSuportado().toDart;
    } catch (_) {
      return false;
    }
  }

  /// Inscreve este aparelho no push. Devolve o JSON da inscrição.
  static Future<String?> pushInscrever(String chavePublica) async {
    try {
      final r = await _pushInscrever(chavePublica.toJS).toDart;
      return r?.toDart;
    } catch (_) {
      return null;
    }
  }

  /// Cancela o push neste aparelho. Devolve o endpoint cancelado.
  static Future<String?> pushCancelar() async {
    try {
      final r = await _pushCancelar().toDart;
      return r?.toDart;
    } catch (_) {
      return null;
    }
  }

  static bool get suportado {
    try {
      return _objeto != null;
    } catch (_) {
      return false;
    }
  }

  static bool get ligado {
    try {
      return suportado && _ligado().toDart;
    } catch (_) {
      return false;
    }
  }

  static void definirLigado(bool valor) {
    try {
      if (suportado) _definirLigado(valor.toJS);
    } catch (_) {}
  }

  static bool get liberado {
    try {
      return suportado && _liberado().toDart;
    } catch (_) {
      return false;
    }
  }

  static String get permissao {
    try {
      return suportado ? _permissao().toDart : 'indisponivel';
    } catch (_) {
      return 'indisponivel';
    }
  }

  static void ativar() {
    try {
      if (suportado) _ativar();
    } catch (_) {}
  }

  /// Repete o som a cada poucos segundos até chamar com [ligar] falso.
  static void repetir(bool ligar, String tipo) {
    try {
      if (suportado) _repetir(ligar.toJS, tipo.toJS);
    } catch (_) {}
  }

  static bool alertar(String tipo, String titulo, String corpo) {
    try {
      if (!suportado) return false;
      return _alertar(tipo.toJS, titulo.toJS, corpo.toJS).toDart;
    } catch (_) {
      return false;
    }
  }
}
