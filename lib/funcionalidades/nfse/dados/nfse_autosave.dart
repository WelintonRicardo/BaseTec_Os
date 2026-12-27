// lib/funcionalidades/nfse/dados/nfse_autosave.dart
//
// Salvamento em tempo real do que o usuário está preenchendo.
//
// A cada alteração: grava NA HORA neste aparelho (sobrevive a queda de
// energia ou fechar o navegador) e, em seguida (~1 s), envia para o banco
// (assim também aparece em outro computador). Ao reabrir, oferece continuar.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'nfse_repositorio.dart';

class NfseAutosave {
  final NfseRepositorio repositorio;

  /// Ex.: "cliente:novo", "seguradora:<id da nota>".
  final String chave;

  NfseAutosave({required this.repositorio, required this.chave});

  /// Texto curto para mostrar na tela ("Salvo automaticamente às 10:32").
  final ValueNotifier<String> estado = ValueNotifier<String>('');

  Timer? _timer;
  Map<String, dynamic>? _pendente;
  bool _fechado = false;

  String get _chaveLocal => 'nfse_rascunho_$chave';

  static String _hora(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  // ----------------------------------------------------------
  // GRAVAR
  // ----------------------------------------------------------

  void agendar(Map<String, dynamic> dados) {
    if (_fechado) return;

    final agora = DateTime.now();

    final completo = {...dados, '_salvo_em': agora.toIso8601String()};

    _pendente = completo;

    estado.value = 'Salvando...';

    _gravarLocal(completo);

    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 900), _enviar);
  }

  Future<void> _gravarLocal(Map<String, dynamic> dados) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setString(_chaveLocal, jsonEncode(dados));
    } catch (_) {
      // Sem armazenamento local: ainda tenta o banco.
    }
  }

  Future<void> _enviar() async {
    final dados = _pendente;

    if (dados == null) return;

    try {
      final db = Supabase.instance.client;
      final user = db.auth.currentUser;

      if (user == null) throw Exception('sem login');

      final empresa = await repositorio.empresaId();

      await db.from('nfse_rascunhos').upsert(
        {
          'usuario_id': user.id,
          'empresa_id': empresa,
          'chave': chave,
          'dados': dados,
          'atualizado_em': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'usuario_id,chave',
      );

      if (identical(dados, _pendente)) _pendente = null;

      estado.value = 'Salvo automaticamente às ${_hora(DateTime.now())}';
    } catch (_) {
      estado.value =
          'Sem conexão: salvo neste aparelho às ${_hora(DateTime.now())}';

      // Tenta de novo em instantes.
      _timer?.cancel();

      if (!_fechado) {
        _timer = Timer(const Duration(seconds: 15), _enviar);
      }
    }
  }

  /// Envia agora o que estiver pendente (usar ao sair da tela).
  Future<void> descarregar() async {
    _timer?.cancel();

    if (_pendente != null) await _enviar();
  }

  // ----------------------------------------------------------
  // LER
  // ----------------------------------------------------------

  /// O rascunho mais recente (do aparelho ou do banco), ou null.
  Future<Map<String, dynamic>?> carregar() async {
    Map<String, dynamic>? local;
    Map<String, dynamic>? remoto;

    try {
      final prefs = await SharedPreferences.getInstance();
      final txt = prefs.getString(_chaveLocal);

      if (txt != null && txt.isNotEmpty) {
        local = Map<String, dynamic>.from(jsonDecode(txt) as Map);
      }
    } catch (_) {}

    try {
      final db = Supabase.instance.client;
      final user = db.auth.currentUser;

      if (user != null) {
        final r = await db
            .from('nfse_rascunhos')
            .select('dados')
            .eq('usuario_id', user.id)
            .eq('chave', chave)
            .maybeSingle();

        if (r != null && r['dados'] is Map) {
          remoto = Map<String, dynamic>.from(r['dados'] as Map);
        }
      }
    } catch (_) {}

    if (local == null) return remoto;
    if (remoto == null) return local;

    final dl = DateTime.tryParse('${local['_salvo_em']}');
    final dr = DateTime.tryParse('${remoto['_salvo_em']}');

    if (dl == null) return remoto;
    if (dr == null) return local;

    return dl.isAfter(dr) ? local : remoto;
  }

  static DateTime? quando(Map<String, dynamic> dados) =>
      DateTime.tryParse('${dados['_salvo_em']}')?.toLocal();

  // ----------------------------------------------------------
  // LIMPAR (nota concluída ou descartada de propósito)
  // ----------------------------------------------------------

  /// [encerrar] = true quando a nota foi concluída; false ao só descartar
  /// o rascunho e continuar preenchendo.
  Future<void> limpar({bool encerrar = true}) async {
    if (encerrar) _fechado = true;
    _timer?.cancel();
    _pendente = null;

    try {
      final prefs = await SharedPreferences.getInstance();

      await prefs.remove(_chaveLocal);
    } catch (_) {}

    try {
      final db = Supabase.instance.client;
      final user = db.auth.currentUser;

      if (user != null) {
        await db
            .from('nfse_rascunhos')
            .delete()
            .eq('usuario_id', user.id)
            .eq('chave', chave);
      }
    } catch (_) {}
  }

  void fechar() {
    _fechado = true;
    _timer?.cancel();
  }
}
