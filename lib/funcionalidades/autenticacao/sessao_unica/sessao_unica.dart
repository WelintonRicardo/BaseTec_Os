// lib/funcionalidades/autenticacao/sessao_unica/sessao_unica.dart
//
// Um aparelho por perfil. Ao entrar (ou reabrir com o login salvo), registra
// este aparelho; a cada 30 s confere se ainda é o dono do perfil. Se outra
// pessoa entrou com o mesmo login, guarda o que falta enviar e sai.
//
// Sem internet, ou se o SQL 69 ainda não foi rodado, nunca bloqueia o acesso.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../compartilhado/alerta/aviso_sonoro.dart';
import '../../../compartilhado/alerta/push_notificacoes.dart';
import '../../../compartilhado/tema_cores.dart';
import '../../../compartilhado/upgrade/upgrade_global.dart';
import '../../almoco/almoco_service.dart';
import '../../equipe/sessao_trabalho_service.dart';
import '../../execucao_os/controle/services/execucao_os_service.dart';
import '../../rota/servicos/rastreamento_deslocamento_service.dart';

enum SituacaoSessao { ok, emUso, encerrada }

class RespostaSessao {
  const RespostaSessao(this.situacao, {this.aparelho, this.segundos});

  final SituacaoSessao situacao;

  /// Aparelho que está com o perfil aberto.
  final String? aparelho;

  /// Há quantos segundos ele deu sinal.
  final int? segundos;
}

class SessaoUnica with WidgetsBindingObserver {
  SessaoUnica._();

  static final SessaoUnica instancia = SessaoUnica._();

  static const _intervalo = Duration(seconds: 30);
  static const _chaveAparelho = 'basetec_aparelho_id';

  SupabaseClient get _db => Supabase.instance.client;

  Timer? _timer;
  bool _registrada = false;
  bool _conferindo = false;
  bool _saindo = false;

  static Future<String> _aparelhoId() async {
    final p = await SharedPreferences.getInstance();
    final salvo = p.getString(_chaveAparelho);

    if (salvo != null && salvo.isNotEmpty) return salvo;

    final novo = const Uuid().v4();
    await p.setString(_chaveAparelho, novo);
    return novo;
  }

  static String get _nomeAparelho {
    final sistema = switch (defaultTargetPlatform) {
      TargetPlatform.android => 'Android',
      TargetPlatform.iOS => 'iPhone ou iPad',
      TargetPlatform.windows => 'Windows',
      TargetPlatform.macOS => 'Mac',
      TargetPlatform.linux => 'Linux',
      TargetPlatform.fuchsia => 'outro sistema',
    };

    return kIsWeb ? 'Navegador no $sistema' : 'Aplicativo no $sistema';
  }

  /// Registra este aparelho como dono do perfil.
  Future<RespostaSessao> entrar({bool forcar = false}) async {
    RespostaSessao resposta;

    try {
      final r = await _db.rpc('sessao_entrar', params: {
        'p_aparelho_id': await _aparelhoId(),
        'p_aparelho': _nomeAparelho,
        'p_forcar': forcar,
      }).timeout(const Duration(seconds: 6));

      final m = Map<String, dynamic>.from(r as Map);

      resposta = RespostaSessao(
        switch (m['situacao']) {
          'em_uso' => SituacaoSessao.emUso,
          'encerrada' => SituacaoSessao.encerrada,
          _ => SituacaoSessao.ok,
        },
        aparelho: m['aparelho']?.toString(),
        segundos: (m['segundos'] as num?)?.toInt(),
      );

      _registrada = resposta.situacao == SituacaoSessao.ok;

      // Cancela também os logins antigos que ainda não conhecem esta regra.
      if (m['novo'] == true) {
        unawaited(
          _db.auth.signOut(scope: SignOutScope.others).catchError(
                (Object e) => debugPrint('SESSÃO ÚNICA (outros): $e'),
              ),
        );
      }
    } catch (e) {
      debugPrint('SESSÃO ÚNICA: não foi possível conferir: $e');
      _registrada = false;
      resposta = const RespostaSessao(SituacaoSessao.ok);
    }

    if (resposta.situacao == SituacaoSessao.ok) {
      _acompanhar();
    } else {
      parar();
    }

    return resposta;
  }

  void _acompanhar() {
    if (_timer != null) return;

    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(_intervalo, (_) => _conferir());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _conferir();
  }

  Future<void> _conferir() async {
    if (_conferindo || _saindo || _db.auth.currentSession == null) return;

    _conferindo = true;

    try {
      // Entrou sem internet: registra assim que ela voltar.
      if (!_registrada) {
        final r = await entrar();

        // Outro aparelho pegou o perfil nesse meio tempo: vale o outro.
        if (r.situacao != SituacaoSessao.ok) await desconectar(r.aparelho);
        return;
      }

      final minha = await _db
          .rpc('sessao_sinal')
          .timeout(const Duration(seconds: 10));

      if (minha == false) await desconectar();
    } catch (e) {
      debugPrint('SESSÃO ÚNICA: sinal não enviado: $e');
    } finally {
      _conferindo = false;
    }
  }

  /// Chame ANTES do signOut quando a pessoa toca em Sair.
  Future<void> liberar() async {
    parar();

    try {
      await _db.rpc('sessao_sair').timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('SESSÃO ÚNICA: perfil não liberado: $e');
    }
  }

  void parar() {
    if (_timer != null) WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _timer = null;
    _registrada = false;
  }

  /// Este login foi substituído por outro: envia o que estava pendente, sai e
  /// explica o motivo.
  Future<void> desconectar([String? aparelho]) async {
    if (_saindo) return;

    _saindo = true;
    parar();

    Future<void> tentar(String nome, Future<void> Function() acao) async {
      try {
        await acao().timeout(const Duration(seconds: 12));
      } catch (e) {
        debugPrint('SESSÃO ÚNICA ($nome): $e');
      }
    }

    try {
      // O que não for enviado agora continua guardado neste aparelho.
      await tentar('km', () async {
        final gps = RastreamentoDeslocamentoService.instancia;
        final estado = await gps.obterEstadoAtual();
        if (estado?['ativo'] == true) await gps.finalizar();
      });
      await tentar('atendimentos', () async {
        await ExecucaoOSService().sincronizarPendentes();
      });
      await tentar('push', PushNotificacoes.cancelarDesteAparelho);

      // A jornada continua no outro aparelho: aqui só para os sinais.
      SessaoTrabalhoService.instancia.parar();
      AvisoSonoro.definirUsuario(null);
      AlmocoMonitor.instancia.parar();
      AlmocoService.esquecer();

      UpgradeGlobal.navigatorKey.currentState
          ?.popUntil((rota) => rota.isFirst);

      await tentar('sair', () => _db.auth.signOut());

      _avisar(aparelho);
    } finally {
      _saindo = false;
    }
  }

  void _avisar(String? aparelho) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = UpgradeGlobal.navigatorKey.currentContext;
      if (context == null) return;

      showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          backgroundColor: AppCores.cardEscuro,
          icon: const Icon(Icons.devices_rounded,
              color: AppCores.alerta, size: 40),
          title: const Text(
            'Você foi desconectado',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppCores.textoBranco),
          ),
          content: Text(
            'Seu perfil foi aberto em outro aparelho'
            '${aparelho == null ? '' : ' ($aparelho)'}. '
            'Cada perfil funciona em um aparelho por vez.\n\n'
            'Se não foi você, entre de novo e troque a senha.',
            style: const TextStyle(color: AppCores.textoSecundario),
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppCores.primaria,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(d),
              child: const Text('Entendi'),
            ),
          ],
        ),
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }
}
