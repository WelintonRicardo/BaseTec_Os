
import 'package:flutter/foundation.dart';

import '../../dados/servicos/execucao_local_service.dart';

class CronometroAtendimentoService extends ChangeNotifier {
  CronometroAtendimentoService({
    required this.execucaoId,
    required this.ordemServico,
    ExecucaoLocalService? localService,
  }) : _localService = localService ?? ExecucaoLocalService();

  final String execucaoId;
  final Map<String, dynamic> ordemServico;
  final ExecucaoLocalService _localService;

  static const int minutosProrrogacao = 10;

  DateTime? previsaoChegada;
  DateTime? inicioCronometro;
  DateTime? fimPrazoAtual;
  DateTime? previsaoConclusaoEm;

  int duracaoInicialMinutos = 60;
  int prorrogacoes = 0;
  int? previsaoConclusaoMinutos;

  bool finalizado = false;
  bool inicializado = false;

  String estado = 'carregando';

  // =========================================================
  // INICIALIZAÇÃO
  // =========================================================

  Future<void> inicializar() async {
    if (inicializado) return;

    final dados = await _localService.carregar(execucaoId);

    final cronometroSalvo = dados?['cronometro_atendimento'];

    if (cronometroSalvo is Map) {
      _restaurar(Map<String, dynamic>.from(cronometroSalvo));
    }

    // Sem cronômetro salvo, ou salvo na regra antiga (que começava só no
    // horário previsto da rota): conta a partir do início real.
    final comecaNoFuturo =
        inicioCronometro?.isAfter(DateTime.now()) ?? true;

    if (cronometroSalvo is! Map || (!finalizado && comecaNoFuturo)) {
      _criarCronometroInicial(_lerData(dados?['inicio_execucao']));
      await _salvar();
    }

    inicializado = true;
    atualizarEstado();
  }

  // =========================================================
  // CRIAR CRONÔMETRO INICIAL
  // =========================================================

  void _criarCronometroInicial(DateTime? inicioReal) {
    final agora = DateTime.now();

    previsaoChegada = _lerData(ordemServico['previsao_chegada']) ?? agora;

    // O tempo conta de quando o técnico tocou em "Iniciar execução".
    inicioCronometro =
        inicioReal == null || inicioReal.isAfter(agora) ? agora : inicioReal;

    duracaoInicialMinutos = _obterDuracaoServico();

    fimPrazoAtual = inicioCronometro!.add(
      Duration(minutes: duracaoInicialMinutos),
    );

    prorrogacoes = 0;
    finalizado = false;
  }

  // =========================================================
  // RESTAURAR ESTADO LOCAL
  // =========================================================

  void _restaurar(Map<String, dynamic> dados) {
    previsaoChegada = _lerData(dados['previsao_chegada']);
    inicioCronometro = _lerData(dados['inicio_cronometro']);
    fimPrazoAtual = _lerData(dados['fim_prazo_atual']);
    previsaoConclusaoEm = _lerData(
      dados['previsao_conclusao_em'],
    );

    duracaoInicialMinutos =
        (dados['duracao_inicial_minutos'] as num?)?.toInt() ?? 60;

    prorrogacoes =
        (dados['prorrogacoes'] as num?)?.toInt() ?? 0;

    previsaoConclusaoMinutos =
        (dados['previsao_conclusao_minutos'] as num?)?.toInt();

    finalizado = dados['finalizado'] == true;
  }

  // =========================================================
  // DURAÇÃO POR TIPO DE ATENDIMENTO
  // =========================================================

  int _obterDuracaoServico() {
    final tempoRota = ordemServico['tempo_servico'];

    if (tempoRota is num && tempoRota > 0) {
      return tempoRota.toInt();
    }

    final tempoEstimado = ordemServico['tempo_estimado_minutos'];

    if (tempoEstimado is num && tempoEstimado > 0) {
      return tempoEstimado.toInt();
    }

    final tipo = [
      ordemServico['tipo_atendimento'],
      ordemServico['tipo_servico'],
      ordemServico['tipo_os'],
      ordemServico['categoria'],
    ].whereType<Object>().join(' ').toLowerCase();

    if (tipo.contains('garantia')) return 90;

    if (tipo.contains('emergencial')) return 40;

    if (tipo.contains('retorno') ||
        tipo.contains('conclusão') ||
        tipo.contains('conclusao')) {
      return 60;
    }

    if (tipo.contains('serviço novo') ||
        tipo.contains('servico novo')) {
      return 40;
    }

    return 60;
  }

  // =========================================================
  // ATUALIZAR ESTADO COM BASE NO HORÁRIO ATUAL
  // =========================================================

  void atualizarEstado() {
    if (!inicializado) {
      estado = 'carregando';
      return;
    }

    if (finalizado) {
      estado = 'finalizado';
    } else if (DateTime.now().isBefore(inicioCronometro!)) {
      estado = 'aguardando_inicio';
    } else if (DateTime.now().isBefore(fimPrazoAtual!)) {
      estado = prorrogacoes == 0
          ? 'dentro_prazo'
          : 'dentro_prorrogacao';
    } else if (prorrogacoes == 0) {
      estado = 'prazo_inicial_excedido';
    } else if (previsaoConclusaoMinutos == null) {
      estado = 'previsao_pendente';
    } else {
      estado = 'previsao_registrada';
    }

    notifyListeners();
  }

  // =========================================================
  // TEMPO RESTANTE
  // =========================================================

  Duration get tempoRestante {
    if (fimPrazoAtual == null) {
      return Duration.zero;
    }

    final restante = fimPrazoAtual!.difference(DateTime.now());

    return restante.isNegative ? Duration.zero : restante;
  }

  // =========================================================
  // TEMPO DECORRIDO
  // =========================================================

  Duration get tempoDecorrido {
    if (inicioCronometro == null) {
      return Duration.zero;
    }

    final decorrido = DateTime.now().difference(inicioCronometro!);

    return decorrido.isNegative ? Duration.zero : decorrido;
  }

  // =========================================================
  // SOLICITAR MAIS 10 MINUTOS
  // =========================================================

  Future<bool> solicitarProrrogacao() async {
    atualizarEstado();

    if (finalizado ||
        prorrogacoes > 0 ||
        estado != 'prazo_inicial_excedido') {
      return false;
    }

    prorrogacoes = 1;

    fimPrazoAtual = DateTime.now().add(
      const Duration(minutes: minutosProrrogacao),
    );

    await _salvar();
    atualizarEstado();

    return true;
  }

  // =========================================================
  // REGISTRAR PREVISÃO DE CONCLUSÃO
  // =========================================================

  Future<bool> registrarPrevisaoConclusao(int minutos) async {
    atualizarEstado();

    if (finalizado ||
        estado != 'previsao_pendente' ||
        minutos <= 0) {
      return false;
    }

    previsaoConclusaoMinutos = minutos;

    previsaoConclusaoEm = DateTime.now().add(
      Duration(minutes: minutos),
    );

    fimPrazoAtual = previsaoConclusaoEm;

    await _salvar();
    atualizarEstado();

    return true;
  }

  // =========================================================
  // FINALIZAR CRONÔMETRO
  // =========================================================

  Future<void> finalizar() async {
    if (finalizado) return;

    finalizado = true;

    await _salvar();
    atualizarEstado();
  }

  // =========================================================
  // PERSISTÊNCIA LOCAL
  // =========================================================

  Future<void> _salvar() async {
    await _localService.salvar(
      execucaoId: execucaoId,
      dados: {
        'cronometro_atendimento': {
          'previsao_chegada': previsaoChegada?.toIso8601String(),
          'inicio_cronometro': inicioCronometro?.toIso8601String(),
          'fim_prazo_atual': fimPrazoAtual?.toIso8601String(),
          'duracao_inicial_minutos': duracaoInicialMinutos,
          'prorrogacoes': prorrogacoes,
          'previsao_conclusao_minutos': previsaoConclusaoMinutos,
          'previsao_conclusao_em':
              previsaoConclusaoEm?.toIso8601String(),
          'finalizado': finalizado,
          'atualizado_em': DateTime.now().toIso8601String(),
        },
      },
    );
  }

  // =========================================================
  // CONVERTER DATA
  // =========================================================

  DateTime? _lerData(dynamic valor) {
    if (valor == null) return null;

    if (valor is DateTime) return valor;

    return DateTime.tryParse(valor.toString());
  }

  // =========================================================
  // FORMATAR TEMPO
  // =========================================================

  String formatarDuracao(Duration duracao) {
    final horas = duracao.inHours;
    final minutos = duracao.inMinutes.remainder(60);
    final segundos = duracao.inSeconds.remainder(60);

    if (horas > 0) {
      return '${horas.toString().padLeft(2, '0')}:'
          '${minutos.toString().padLeft(2, '0')}:'
          '${segundos.toString().padLeft(2, '0')}';
    }

    return '${minutos.toString().padLeft(2, '0')}:'
        '${segundos.toString().padLeft(2, '0')}';
  }
}
