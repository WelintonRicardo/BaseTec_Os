import 'package:flutter/foundation.dart';

import 'aviso_config.dart';
import 'aviso_plataforma.dart';
import 'push_notificacoes.dart';

/// Uma OS que mudou e ainda não foi vista pela base.
class AvisoOS {
  const AvisoOS({
    required this.id,
    required this.numero,
    required this.cliente,
    required this.mudanca,
    required this.tipo,
    required this.nova,
    required this.quando,
  });

  final String id;
  final String numero;
  final String cliente;

  /// O que mudou, em texto (ex.: "Status: pendente → concluído").
  final String mudanca;

  /// Tipo do som: nova, status, reagendada, concluida, alerta, cancelada
  /// ou excluida (os dois últimos tocam mais forte).
  final String tipo;
  final bool nova;
  final DateTime quando;

  String get titulo {
    final n = numero.isEmpty ? '' : ' #$numero';
    if (nova) return 'Nova OS$n';
    return switch (tipo) {
      'cancelada' => 'OS$n cancelada',
      'excluida' => 'OS$n excluída',
      'reagendada' => 'OS$n reagendada',
      'concluida' => 'OS$n concluída',
      'almoco' => 'Técnico em almoço',
      'fim_almoco' => 'Fim do almoço',
      'orcamento_aprovado' => 'Orçamento$n aprovado',
      'orcamento_recusado' => 'Orçamento$n recusado',
      _ => 'OS$n atualizada',
    };
  }
}

/// Aviso sonoro quando uma OS muda. O som se repete até a base tocar no
/// aviso na tela. Não avisa das ações do próprio gestor.
class AvisoSonoro {
  static DateTime _silencioAte = DateTime.fromMillisecondsSinceEpoch(0);
  static int _cadastrando = 0;

  /// Avisos que ainda não foram vistos (o mais novo primeiro).
  static final ValueNotifier<List<AvisoOS>> pendentes =
      ValueNotifier<List<AvisoOS>>(const []);

  static bool get suportado => AvisoPlataforma.suportado;
  static bool get ligado => AvisoPlataforma.ligado;
  static bool get liberado => AvisoPlataforma.liberado;
  static String get permissao => AvisoPlataforma.permissao;

  /// Chamar quando alguém entra ou sai: cada usuário tem os seus ajustes,
  /// histórico e avisos. Os avisos pendentes de quem saiu somem.
  static void definirUsuario(String? uid) {
    if (AvisoConfig.instancia.carregarPara(uid)) {
      reconhecerTodos();
    }
  }

  /// Toca só o som de um tipo de aviso (teste).
  static bool tocarTeste(String tipo) {
    AvisoPlataforma.ativar();
    return AvisoPlataforma.tocar(tipo);
  }

  static String _tipoMaisUrgente() {
    var tipo = 'status';
    var peso = 0;

    for (final a in pendentes.value) {
      final p = AvisoConfig.prioridade(a.tipo);
      if (p > peso) {
        peso = p;
        tipo = a.tipo;
      }
    }

    return tipo;
  }

  static void definirLigado(bool valor) {
    AvisoPlataforma.definirLigado(valor);
    if (!valor) reconhecerTodos();
  }

  /// Chamar a partir de um clique: libera o som, pede permissão de
  /// notificação e toca um som de teste.
  static void ativar() {
    AvisoPlataforma.ativar();
    PushNotificacoes.registrar();
  }

  /// Não avisa durante [duracao] (ações feitas pelo próprio gestor).
  static void silenciarPor(Duration duracao) {
    final ate = DateTime.now().add(duracao);
    if (ate.isAfter(_silencioAte)) _silencioAte = ate;
  }

  /// Envolve a abertura da tela de cadastro de OS: OS criadas pelo próprio
  /// gestor não geram aviso de "nova OS".
  static Future<T?> durante<T>(Future<T?> tela) {
    _cadastrando++;
    return tela.whenComplete(() {
      if (_cadastrando > 0) _cadastrando--;
      silenciarPor(const Duration(seconds: 8));
    });
  }

  /// Registra um aviso: toca o som, mostra a notificação do navegador e
  /// mantém o som repetindo até alguém tocar no aviso.
  static bool registrar(AvisoOS aviso) {
    // Avisos de almoço são obrigatórios: não dependem do botão de aviso
    // ligado/desligado nem dos tipos escolhidos na tela Avisos sonoros.
    final deAlmoco = aviso.tipo == 'almoco' || aviso.tipo == 'fim_almoco';

    if (!suportado || (!ligado && !deAlmoco)) return false;

    final agora = DateTime.now();
    if (!deAlmoco && agora.isBefore(_silencioAte)) return false;
    if (aviso.nova && _cadastrando > 0) return false;

    // O usuário pode desligar tipos de aviso na tela Avisos sonoros.
    if (!deAlmoco && !AvisoConfig.instancia.eventoAtivo(aviso.tipo)) {
      return false;
    }

    // A mesma OS mudando de novo substitui o aviso anterior.
    pendentes.value = [
      aviso,
      ...pendentes.value.where((a) => a.id != aviso.id),
    ];

    final texto = aviso.cliente.isEmpty
        ? aviso.mudanca
        : '${aviso.cliente} · ${aviso.mudanca}';

    AvisoConfig.instancia.registrarHistorico(
      RegistroAviso(
        numero: aviso.numero,
        cliente: aviso.cliente,
        mudanca: aviso.mudanca,
        tipo: aviso.tipo,
        quando: aviso.quando,
      ),
    );

    AvisoPlataforma.alertar(aviso.tipo, aviso.titulo, texto);
    AvisoPlataforma.repetir(true, _tipoMaisUrgente());
    return true;
  }

  /// A base viu o aviso desta OS.
  static void reconhecer(String id) {
    pendentes.value = pendentes.value.where((a) => a.id != id).toList();
    if (pendentes.value.isEmpty) {
      AvisoPlataforma.repetir(false, 'status');
    } else {
      AvisoPlataforma.repetir(true, _tipoMaisUrgente());
    }
  }

  static void reconhecerTodos() {
    pendentes.value = const [];
    AvisoPlataforma.repetir(false, 'status');
  }
}
