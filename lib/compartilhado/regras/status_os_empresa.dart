// lib/compartilhado/regras/status_os_empresa.dart
//
// Nome e cor dos status da OS escolhidos pela empresa em
// Configurações > Operação > Status personalizados.
//
// Se a empresa não personalizou um status, [rotulo] e [cor] devolvem null e
// cada tela continua usando o texto e a cor que já usava.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StatusOsEmpresa {
  StatusOsEmpresa._();

  static final StatusOsEmpresa atual = StatusOsEmpresa._();

  final Map<String, ({String rotulo, Color cor})> _itens = {};

  StreamSubscription<AuthState>? _sub;
  bool _carregando = false;

  /// Chame uma vez ao abrir o app: acompanha o login e o logout.
  void iniciar() {
    if (_sub != null) return;

    try {
      final auth = Supabase.instance.client.auth;

      _sub = auth.onAuthStateChange.listen((estado) {
        if (estado.session == null) {
          _itens.clear();
        } else {
          carregar();
        }
      });

      if (auth.currentUser != null) carregar();
    } catch (e) {
      debugPrint('STATUS OS: $e');
    }
  }

  /// "Em deslocamento", "EM_DESLOCAMENTO" e "em_deslocamento" viram a mesma
  /// chave; concluído/finalizado e cancelado/cancelada também.
  static String chave(String? status) {
    var s = (status ?? '').trim().toLowerCase();

    const de = 'áàâãäéèêëíìîïóòôõöúùûüç';
    const para = 'aaaaaeeeeiiiiooooouuuuc';

    for (var i = 0; i < de.length; i++) {
      s = s.replaceAll(de[i], para[i]);
    }

    s = s.replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');

    switch (s) {
      case 'concluido':
      case 'finalizado':
      case 'finalizada':
        return 'concluida';
      case 'cancelado':
        return 'cancelada';
      default:
        return s;
    }
  }

  Future<void> carregar() async {
    if (_carregando) return;

    _carregando = true;

    try {
      final db = Supabase.instance.client;
      final usuario = db.auth.currentUser;

      if (usuario == null) return;

      final perfil = await db
          .from('perfis')
          .select('empresa_id')
          .eq('id', usuario.id)
          .maybeSingle();

      final empresaId = perfil?['empresa_id']?.toString();

      if (empresaId == null) return;

      final linhas = await db
          .from('empresa_status_os')
          .select('chave, rotulo, cor')
          .eq('empresa_id', empresaId);

      _itens.clear();

      for (final l in linhas as List) {
        final k = chave(l['chave']?.toString());
        final rotulo = (l['rotulo'] ?? '').toString().trim();
        final cor = _corDe((l['cor'] ?? '').toString());

        if (k.isEmpty || rotulo.isEmpty || cor == null) continue;

        _itens[k] = (rotulo: rotulo, cor: cor);
      }
    } catch (e) {
      // Tabela ainda sem uso: as telas seguem com os nomes de sempre.
      debugPrint('STATUS OS: não foi possível carregar: $e');
    } finally {
      _carregando = false;
    }
  }

  static Color? _corDe(String hex) {
    final h = hex.replaceAll('#', '').trim();

    if (!RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(h)) return null;

    return Color(int.parse('FF$h', radix: 16));
  }

  /// Nome escolhido pela empresa, ou null se não personalizou.
  String? rotulo(String? status) => _itens[chave(status)]?.rotulo;

  /// Nome para mostrar na tela: o da empresa ou o padrão, com acentos.
  String nome(String? status) {
    final personalizado = rotulo(status);
    if (personalizado != null) return personalizado;

    final k = chave(status);

    const padrao = {
      '': 'Pendente',
      'em_execucao': 'Em execução',
      'concluida': 'Concluído',
      'aguardando_peca': 'Aguardando peça',
      'retorno_tecnico': 'Retorno técnico',
      'retorno_conclusao': 'Retorno para conclusão',
    };

    if (padrao[k] != null) return padrao[k]!;

    final t = k.replaceAll('_', ' ');
    return t[0].toUpperCase() + t.substring(1);
  }

  /// Cor escolhida pela empresa, ou null se não personalizou.
  Color? cor(String? status) => _itens[chave(status)]?.cor;
}
