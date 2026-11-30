import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../compartilhado/dados/supabase_notifier.dart';
import '../../rota/planejamento/planejador_rota_service.dart';
import '../../rota/servicos/rastreamento_deslocamento_service.dart';
import '../dados/repositorios/tecnico_repository.dart';

class TecnicoController extends ChangeNotifier {
  final SupabaseNotifier notifier = SupabaseNotifier();

  final TecnicoRepository repository = TecnicoRepository();

  late final PlanejadorRotaService planejador;

  final SupabaseClient supabase = Supabase.instance.client;

  String? erroInicializacao;

  StreamSubscription? _osSubscription;
  StreamSubscription? _execucaoSubscription;

  Timer? _realtimeTimer;

  bool _realtimeIniciado = false;
  bool _disposed = false;

  bool _carregandoOS = false;
  bool _recarregarPendente = false;

  DateTime? _dataPendente;

  bool loading = true;

  DateTime selectedDate = DateTime.now();

  DateTime? dataCadastro;

  Map<String, dynamic>? dadosTecnico;

  List<Map<String, dynamic>> osList = [];

  int totalAtendimentosDia = 0;

  double kmEstimadosDia = 0;
  double kmRetornoResidencia = 0;

  double kmIdaDia = 0;
  double kmVoltaDia = 0;

  int minutosEstimadosDia = 0;
  int tempoDeslocamentoDia = 0;
  int tempoServicoDia = 0;

  int minutosIdaDia = 0;
  int minutosVoltaDia = 0;

  bool rotaOtimizada = true;

  TecnicoController() {
    planejador = PlanejadorRotaService();
  }

  // =====================================================
  // INIT
  // =====================================================

  Future<void> inicializar() async {
    loading = true;
    erroInicializacao = null;
    _safeNotify();

    try {
      await carregarTecnico();

      if (dadosTecnico == null) {
        throw Exception(
          'Cadastro do técnico não encontrado para este usuário.',
        );
      }

      await carregarOS(selectedDate);

      if (!_realtimeIniciado) {
        iniciarRealtime();
        _realtimeIniciado = true;
      }
    } catch (e) {
      erroInicializacao = e.toString();
      debugPrint('ERRO INIT TECNICO: $e');
    } finally {
      loading = false;
      _safeNotify();
    }
  }

  // =====================================================
  // CARREGAR TÉCNICO
  // =====================================================

  Future<void> carregarTecnico() async {
    final user = supabase.auth.currentUser;

    if (user == null) {
      throw Exception('Sessão do usuário não encontrada.');
    }

    final tecnico = await repository.buscarTecnicoLogado();

    if (tecnico == null) {
      throw Exception('Nenhum técnico está vinculado ao usuário ${user.id}.');
    }

    dadosTecnico = tecnico;

    dataCadastro = DateTime.tryParse(
      tecnico['data_cadastro']?.toString() ?? '',
    );

    _safeNotify();

    debugPrint(
      'TÉCNICO IDENTIFICADO: '
      '${tecnico['nome']} | ID: ${tecnico['id']}',
    );
  }

  // =====================================================
  // CARREGAR OS
  // =====================================================

  Future<void> carregarOS(DateTime date) async {
    if (_disposed || dadosTecnico == null) return;

    if (_carregandoOS) {
      _recarregarPendente = true;
      _dataPendente = date;
      return;
    }

    _carregandoOS = true;

    DateTime dataAtual = date;

    try {
      do {
        _recarregarPendente = false;
        _dataPendente = null;

        final tecnicoId = dadosTecnico!['id'].toString();

        final ordens = await repository.buscarOSDoTecnico(
          tecnicoId: tecnicoId,
          data: dataAtual,
        );

        debugPrint('========== DIAGNÓSTICO DA AGENDA ==========');
        debugPrint('DATA CONSULTADA: $dataAtual');
        debugPrint('QUANTIDADE DE OS: ${ordens.length}');

        for (final os in ordens) {
          debugPrint(
            'OS ${os['id']} | '
            'JANELA: ${os['janela_inicio_agendada']} até '
            '${os['janela_fim_agendada']} | '
            'CHEGADA: ${os['previsao_chegada']} | '
            'INÍCIO: ${os['inicio_cronometro']} | '
            'FINAL: ${os['previsao_fim_atendimento']} | '
            'ROTA LOCAL: ${os['rota_calculo_local']} | '
            'APÓS EXPEDIENTE: ${os['apos_expediente']}',
          );
        }

        debugPrint('===========================================');

        if (_disposed) return;

        osList = ordens;

        await _planejarRota();

        if (_disposed) return;

        _safeNotify();

        if (_recarregarPendente) {
          dataAtual = _dataPendente ?? selectedDate;
        }
      } while (_recarregarPendente && !_disposed);
    } catch (e) {
      debugPrint('ERRO CARREGAR OS: $e');
    } finally {
      _carregandoOS = false;
    }
  }

  // =====================================================
  // ALTERAR DATA
  // =====================================================

  Future<void> alterarData(DateTime date) async {
    selectedDate = date;

    _safeNotify();

    await carregarOS(date);
  }

  // =====================================================
  // INICIAR DESLOCAMENTO
  // =====================================================

  // O fluxo principal utiliza a função SQL
  // iniciar_deslocamento_os, chamada pela tela de detalhes
  // com as coordenadas GPS do técnico.

  Future<void> iniciarDeslocamento(Map<String, dynamic> os) async {
    debugPrint(
      'INICIAR DESLOCAMENTO: utilize a chamada RPC com GPS '
      'da tela de detalhes da OS.',
    );
  }

  // =====================================================
  // NORMALIZAR STATUS
  // =====================================================

  String _normalizarStatus(dynamic valor) {
    return (valor ?? '')
        .toString()
        .trim()
        .toUpperCase()
        .replaceAll('_', ' ')
        .replaceAll('-', ' ');
  }

  // =====================================================
  // IDENTIFICAR OS QUE NÃO PARTICIPAM DA ROTA
  // =====================================================

  bool _foraDaRota(Map<String, dynamic> os) {
    if (os['deletado'] == true) {
      return true;
    }

    final status = _normalizarStatus(os['status']);

    const statusFinais = {
      'CANCELADA',
      'CANCELADO',
      'CONCLUIDA',
      'CONCLUIDO',
      'CLIENTE AUSENTE',
      'EXCLUIDA',
      'EXCLUIDO',
      'DELETADA',
      'DELETADO',
    };

    return statusFinais.contains(status);
  }

  // =====================================================
  // OS ELEGÍVEIS PARA PLANEJAMENTO
  // =====================================================

  List<Map<String, dynamic>> _obterOrdensDaRota() {
    return osList
        .where((os) => !_foraDaRota(os))
        .map((os) => Map<String, dynamic>.from(os))
        .toList();
  }

  // =====================================================
  // IDENTIFICAR ROTA COMPLETA PERSISTIDA NO SUPABASE
  // =====================================================

  bool _possuiRotaCalculadaNoBanco(List<Map<String, dynamic>> ordens) {
    if (ordens.isEmpty) return false;

    final possuiMarcacaoDeRota = ordens.any((os) {
      final valor = os['rota_calculo_local'];

      return valor == true || valor.toString().toLowerCase() == 'true';
    });

    if (!possuiMarcacaoDeRota) return false;

    // Uma rota só pode ser preservada se suas previsões
    // estiverem completas.
    //
    // OS após expediente são uma exceção válida:
    // elas não possuem horários previstos naquele dia.
    for (final os in ordens) {
      final aposExpediente =
          os['apos_expediente'] == true ||
          os['apos_expediente'].toString().toLowerCase() == 'true';

      if (aposExpediente) continue;

      final chegada = os['previsao_chegada'];
      final inicio = os['inicio_cronometro'];
      final fim = os['previsao_fim_atendimento'];

      if (chegada == null ||
          chegada.toString().trim().isEmpty ||
          inicio == null ||
          inicio.toString().trim().isEmpty ||
          fim == null ||
          fim.toString().trim().isEmpty) {
        debugPrint(
          'ROTA PERSISTIDA INCOMPLETA. '
          'OS ${os['id']} SEM PREVISÕES. '
          'NOVO PLANEJAMENTO SERÁ EXECUTADO.',
        );

        return false;
      }
    }

    return true;
  }

  // =====================================================
  // PLANEJAR ROTA
  // =====================================================

  Future<void> _planejarRota() async {
    if (dadosTecnico == null || _disposed) return;

    final ordensParaRota = _obterOrdensDaRota();

    if (ordensParaRota.isEmpty) {
      _zerarResumoRota();
      return;
    }

    final tecnicoId = dadosTecnico!['id'].toString();

    // Consulta o deslocamento e a execução ativos.
    // Essas informações definem o ponto correto de partida.
    final deslocamentoAtivo = await repository.buscarDeslocamentoAtivo(
      tecnicoId: tecnicoId,
    );

    if (_disposed) return;

    final execucaoAtiva = await repository.buscarExecucaoAtiva(
      tecnicoId: tecnicoId,
    );

    debugPrint('========== EXECUÇÃO ATIVA ==========');
    debugPrint('DADOS: $execucaoAtiva');
    debugPrint(
      'ID DA OS EM EXECUÇÃO: '
      '${execucaoAtiva?['ordem_servico_id']}',
    );
    debugPrint(
      'IDS DAS OS NA AGENDA: '
      '${ordensParaRota.map((os) => os['id']).toList()}',
    );
    debugPrint('====================================');

    if (_disposed) return;

    // =====================================================
    // CASO 1: ATENDIMENTO EM EXECUÇÃO
    // =====================================================

    if (execucaoAtiva != null) {
      final osIdExecucao = execucaoAtiva['ordem_servico_id'];

      final possuiOSNaAgenda = ordensParaRota.any(
        (os) => os['id'].toString() == osIdExecucao.toString(),
      );

      if (possuiOSNaAgenda) {
        await _replanejarComExecucaoAtiva(
          execucaoAtiva: execucaoAtiva,
          ordens: ordensParaRota,
        );

        return;
      }

      debugPrint(
        'EXECUÇÃO ATIVA DE OUTRA OS: $osIdExecucao. '
        'ELA NÃO PERTENCE À AGENDA ATUAL. '
        'PLANEJAMENTO DA AGENDA SERÁ LIBERADO.',
      );
    }

    // =====================================================
    // CASO 2: DESLOCAMENTO EM ANDAMENTO
    // =====================================================

    if (deslocamentoAtivo != null) {
      await _replanejarComDeslocamentoAtivo(
        deslocamentoAtivo: deslocamentoAtivo,
        ordens: ordensParaRota,
      );

      return;
    }

    // =====================================================
    // CASO 3: NENHUMA ATIVIDADE EM ANDAMENTO
    // =====================================================

    // Se o Supabase já possui uma rota calculada,
    // preserva a sequência recebida do banco.
    //
    // Isso impede que o carregamento da agenda substitua
    // a rota real baseada no GPS pela rota da residência.
    if (_possuiRotaCalculadaNoBanco(ordensParaRota)) {
      _preservarRotaCalculadaPeloBanco(ordensParaRota);
      return;
    }

    // Somente quando ainda não existe rota persistida
    // utiliza o planejador local como prévia.
    final resultado = await planejador.organizar(
      tecnico: dadosTecnico!,
      ordens: ordensParaRota,
    );

    debugPrint('========== RESULTADO DO PLANEJADOR ==========');

    for (final os in resultado.ordens) {
      debugPrint(
        'OS ${os['id']} | '
        'CHEGADA: ${os['previsao_chegada']} | '
        'INÍCIO: ${os['inicio_cronometro']} | '
        'FINAL: ${os['previsao_fim_atendimento']} | '
        'APÓS EXPEDIENTE: ${os['apos_expediente']}',
      );
    }

    debugPrint('=============================================');

    if (_disposed) return;

    _aplicarResultadoRota(resultado.ordens, resultado);
  }

  // =====================================================
  // REPLANEJAR COM ATENDIMENTO EM EXECUÇÃO
  // =====================================================

  Future<void> _replanejarComExecucaoAtiva({
    required Map<String, dynamic> execucaoAtiva,
    required List<Map<String, dynamic>> ordens,
  }) async {
    final osId = execucaoAtiva['ordem_servico_id'];

    if (osId == null) {
      debugPrint(
        'REPLANEJAMENTO: execução ativa sem ordem_servico_id. '
        'Rota atual preservada.',
      );

      _preservarRotaCalculadaPeloBanco(ordens);
      return;
    }

    Map<String, dynamic>? osEmExecucao;

    for (final os in ordens) {
      if (os['id'].toString() == osId.toString()) {
        osEmExecucao = os;
        break;
      }
    }

    if (osEmExecucao == null) {
      debugPrint(
        'REPLANEJAMENTO: OS da execução ativa não encontrada '
        'na agenda carregada. Rota preservada.',
      );

      _preservarRotaCalculadaPeloBanco(ordens);
      return;
    }

    final latitude = _numero(osEmExecucao['latitude_local']);
    final longitude = _numero(osEmExecucao['longitude_local']);

    if (latitude == null || longitude == null) {
      debugPrint(
        'REPLANEJAMENTO: coordenadas da OS em execução '
        'não encontradas. Rota preservada.',
      );

      _preservarRotaCalculadaPeloBanco(ordens);
      return;
    }

    // Anexa a execução à OS apenas na cópia em memória.
    osEmExecucao['execucoes_os'] = [execucaoAtiva];

    final ordensAtualizadas = await _calcularRotaApartirDoPonto(
      latitude: latitude,
      longitude: longitude,
      horario: DateTime.now(),
      ordens: ordens,
    );

    if (_disposed || ordensAtualizadas == null) return;

    debugPrint('ROTA REPLANEJADA A PARTIR DA OS EM EXECUÇÃO: $osId');
  }

  // =====================================================
  // REPLANEJAR COM DESLOCAMENTO ATIVO
  // =====================================================

  Future<void> _replanejarComDeslocamentoAtivo({
    required Map<String, dynamic> deslocamentoAtivo,
    required List<Map<String, dynamic>> ordens,
  }) async {
    final rastreamento = RastreamentoDeslocamentoService.instancia;

    final estadoLocal = await rastreamento.obterEstadoAtual();

    if (estadoLocal == null) {
      debugPrint(
        'ESTADO LOCAL DO RASTREAMENTO NÃO ENCONTRADO. '
        'ROTA PRESERVADA.',
      );

      _preservarRotaCalculadaPeloBanco(ordens);
      return;
    }

    final estadoAtivo = estadoLocal['ativo'] == true;

    final osIdDeslocamento = deslocamentoAtivo['os_id'];
    final osIdLocal = estadoLocal['os_id'];

    final mesmoDeslocamento =
        osIdDeslocamento != null &&
        osIdLocal != null &&
        osIdDeslocamento.toString() == osIdLocal.toString();

    if (!estadoAtivo || !mesmoDeslocamento) {
      debugPrint(
        'DESLOCAMENTO ATIVO SEM RASTREAMENTO LOCAL '
        'CORRESPONDENTE. ROTA PRESERVADA.',
      );

      _preservarRotaCalculadaPeloBanco(ordens);
      return;
    }

    final latitude = _numero(estadoLocal['latitude']);
    final longitude = _numero(estadoLocal['longitude']);

    if (latitude == null || longitude == null) {
      debugPrint(
        'DESLOCAMENTO ATIVO SEM COORDENADAS GPS VÁLIDAS. '
        'ROTA PRESERVADA.',
      );

      _preservarRotaCalculadaPeloBanco(ordens);
      return;
    }

    // Identifica a OS em deslocamento na cópia em memória.
    // Não altera o status da OS no banco.
    for (final os in ordens) {
      if (os['id'].toString() == osIdDeslocamento.toString()) {
        os['status'] = 'EM DESLOCAMENTO';
        break;
      }
    }

    await _calcularRotaApartirDoPonto(
      latitude: latitude,
      longitude: longitude,
      horario: DateTime.now(),
      ordens: ordens,
    );

    if (_disposed) return;

    debugPrint('ROTA REPLANEJADA A PARTIR DO GPS ATUAL DO TÉCNICO.');
  }

  // =====================================================
  // EXECUTAR CÁLCULO A PARTIR DO PONTO ATUAL
  // =====================================================

  Future<List<Map<String, dynamic>>?> _calcularRotaApartirDoPonto({
    required double latitude,
    required double longitude,
    required DateTime horario,
    required List<Map<String, dynamic>> ordens,
  }) async {
    final resultado = planejador.recalcularApartirDoPonto(
      latitudeAtual: latitude,
      longitudeAtual: longitude,
      horarioAtual: horario,
      ordens: ordens,
    );

    if (_disposed) return null;

    _aplicarResultadoRota(resultado.ordens, resultado);

    return resultado.ordens;
  }

  // =====================================================
  // APLICAR RESULTADO DO PLANEJAMENTO
  // =====================================================

  void _aplicarResultadoRota(
    List<Map<String, dynamic>> ordensCalculadas,
    dynamic resultado,
  ) {
    _mesclarOrdensCalculadas(ordensCalculadas);

    // Conta todas as OS da agenda, inclusive as que
    // não participam da rota por estarem após expediente.
    totalAtendimentosDia = osList.length;

    kmIdaDia = resultado.kmIda;
    kmVoltaDia = resultado.kmVolta;

    kmEstimadosDia = resultado.kmTotal;
    kmRetornoResidencia = resultado.kmVolta;

    minutosIdaDia = resultado.minutosIda;
    minutosVoltaDia = resultado.minutosVolta;

    tempoDeslocamentoDia = resultado.minutosIda;
    tempoServicoDia = resultado.tempoServico;

    minutosEstimadosDia = resultado.minutosTotais;

    rotaOtimizada = true;

    debugPrint(
      'ROTA ATUALIZADA: '
      '$totalAtendimentosDia OS NA AGENDA | '
      '${resultado.kmTotal.toStringAsFixed(2)} km',
    );

    _safeNotify();
  }

  // =====================================================
  // MESCLAR RESULTADO DO PLANEJADOR NA AGENDA
  // =====================================================

  void _mesclarOrdensCalculadas(List<Map<String, dynamic>> calculadas) {
    final originaisPorId = <String, Map<String, dynamic>>{};

    for (final os in osList) {
      final id = os['id'];

      if (id != null) {
        originaisPorId[id.toString()] = os;
      }
    }

    final novaLista = <Map<String, dynamic>>[];
    final idsProcessados = <String>{};

    // Preserva exatamente a sequência entregue pelo planejador.
    for (final calculada in calculadas) {
      final id = calculada['id'];

      if (id == null) continue;

      final chave = id.toString();
      final original = originaisPorId[chave];

      if (original == null) continue;

      novaLista.add({...original, ...calculada});

      idsProcessados.add(chave);
    }

    // Mantém as OS que não participaram do planejamento.
    for (final original in osList) {
      final id = original['id'];

      if (id == null || !idsProcessados.contains(id.toString())) {
        novaLista.add(original);
      }
    }

    osList = novaLista;
  }

  // =====================================================
  // PRESERVAR ROTA EXISTENTE
  // =====================================================

  void _preservarRotaCalculadaPeloBanco(List<Map<String, dynamic>> ordens) {
    final ordenadas = [...ordens];

    ordenadas.sort((a, b) {
      final ordemA = _numero(a['ordem_rota']);
      final ordemB = _numero(b['ordem_rota']);

      if (ordemA == null && ordemB == null) {
        return 0;
      }

      if (ordemA == null) return 1;
      if (ordemB == null) return -1;

      return ordemA.compareTo(ordemB);
    });

    // Atualiza a agenda com a mesma sequência do banco.
    // As OS fora do planejamento continuam preservadas.
    _mesclarOrdensCalculadas(ordenadas);

    double kmTotal = 0;
    int minutosDeslocamento = 0;
    int minutosServico = 0;

    for (final os in ordenadas) {
      kmTotal += _numero(os['km_trecho']) ?? 0;

      minutosDeslocamento += (_numero(os['minutos_trecho']) ?? 0).round();

      minutosServico +=
          (_numero(os['tempo_estimado_minutos']) ??
                  _numero(os['tempo_servico']) ??
                  0)
              .round();
    }

    // A contagem é da agenda completa, não só das paradas.
    totalAtendimentosDia = osList.length;

    kmIdaDia = kmTotal;
    kmVoltaDia = 0;

    kmEstimadosDia = kmTotal;
    kmRetornoResidencia = 0;

    minutosIdaDia = minutosDeslocamento;
    minutosVoltaDia = 0;

    tempoDeslocamentoDia = minutosDeslocamento;
    tempoServicoDia = minutosServico;

    minutosEstimadosDia = minutosDeslocamento + minutosServico;

    rotaOtimizada = true;

    debugPrint(
      'ROTA EXISTENTE PRESERVADA: '
      '$totalAtendimentosDia OS NA AGENDA | '
      '${kmTotal.toStringAsFixed(2)} km',
    );

    _safeNotify();
  }

  // =====================================================
  // CONTADORES
  // =====================================================

  int contarStatus(String status) {
    final statusFiltro = _normalizarStatus(status);

    return osList.where((os) {
      final statusOs = _normalizarStatus(os['status']);

      switch (statusFiltro) {
        case 'CONCLUIDA':
        case 'CONCLUIDO':
          return statusOs == 'CONCLUIDA' || statusOs == 'CONCLUIDO';

        case 'EM EXECUCAO':
        case 'AGENDADA':
          return statusOs == 'EM EXECUCAO' || statusOs == 'AGENDADA';

        case 'AGUARDANDO PECA':
          return statusOs == 'AGUARDANDO PECA';

        case 'RETORNO':
          return statusOs == 'RETORNO';

        case 'CANCELADA':
        case 'CANCELADO':
          return statusOs == 'CANCELADA' || statusOs == 'CANCELADO';

        case 'PENDENTE':
          return statusOs == 'PENDENTE';

        default:
          return statusOs == statusFiltro;
      }
    }).length;
  }

  // =====================================================
  // REALTIME
  // =====================================================

  void iniciarRealtime() {
    _osSubscription?.cancel();
    _execucaoSubscription?.cancel();

    _osSubscription = notifier.onOrdensServicoChange().listen(
      (event) {
        _processarEvento(event);
      },
      onError: (erro) {
        debugPrint('ERRO REALTIME ORDENS SERVIÇO: $erro');
      },
    );

    _execucaoSubscription = notifier.onExecucoesOSChange().listen(
      (event) {
        _processarEvento(event);
      },
      onError: (erro) {
        debugPrint('ERRO REALTIME EXECUÇÕES OS: $erro');
      },
    );

    debugPrint('REALTIME DO TÉCNICO INICIADO.');
  }

  // =====================================================
  // PROCESSAR EVENTOS REALTIME
  // =====================================================

  Future<void> _processarEvento(Map<String, dynamic> event) async {
    if (_disposed || dadosTecnico == null) return;

    final tabela = event['tabela']?.toString();

    final novo = Map<String, dynamic>.from(event['new'] ?? {});
    final antigo = Map<String, dynamic>.from(event['old'] ?? {});

    if (tabela == 'execucoes_os') {
      final osId = novo['ordem_servico_id'] ?? antigo['ordem_servico_id'];

      if (osId == null) return;

      final pertenceAoTecnico = osList.any(
        (os) => os['id'].toString() == osId.toString(),
      );

      if (!pertenceAoTecnico) return;

      _agendarAtualizacaoAgenda();
      return;
    }

    if (tabela != 'ordens_servico') return;

    final tecnicoId = dadosTecnico!['id'].toString();

    final tecnicoEvento = novo['tecnico_id'] ?? antigo['tecnico_id'];

    if (tecnicoEvento?.toString() != tecnicoId) {
      return;
    }

    // =====================================================
    // CANCELAMENTO DA OS DURANTE O DESLOCAMENTO
    // =====================================================

    final novoStatus = _normalizarStatus(novo['status']);

    if (novoStatus == 'CANCELADA' || novoStatus == 'CANCELADO') {
      final id = novo['id'] ?? antigo['id'];

      if (id != null) {
        await _tratarCancelamentoOS(osId: id, tecnicoId: tecnicoId);
      }
    }

    if (_disposed) return;

    // =====================================================
    // ALTERAÇÕES QUE EXIGEM ATUALIZAÇÃO DA AGENDA
    // =====================================================

    const camposMonitorados = [
      'status',
      'latitude_local',
      'longitude_local',
      'coordenadas',
      'data_agendada',
      'janela_inicio_agendada',
      'janela_fim_agendada',
      'ordem_rota',
      'previsao_chegada',
      'inicio_cronometro',
      'previsao_fim_atendimento',
      'km_trecho',
      'minutos_trecho',
      'tempo_estimado_minutos',
      'rota_calculo_local',
      'apos_expediente',
      'deletado',
    ];

    bool houveAlteracao = false;

    for (final campo in camposMonitorados) {
      if (novo[campo] != antigo[campo]) {
        houveAlteracao = true;
        break;
      }
    }

    if (!houveAlteracao) return;

    _agendarAtualizacaoAgenda();
  }

  // =====================================================
  // AGENDAR ATUALIZAÇÃO DA AGENDA
  // =====================================================

  void _agendarAtualizacaoAgenda() {
    _realtimeTimer?.cancel();

    _realtimeTimer = Timer(const Duration(milliseconds: 500), () {
      if (!_disposed) {
        carregarOS(selectedDate);
      }
    });
  }

  // =====================================================
  // TRATAR CANCELAMENTO DA OS
  // =====================================================

  Future<void> _tratarCancelamentoOS({
    required dynamic osId,
    required String tecnicoId,
  }) async {
    final id = int.tryParse(osId.toString());

    if (id == null) {
      debugPrint('CANCELAMENTO REALTIME: ID DA OS INVÁLIDO: $osId');
      return;
    }

    debugPrint('CANCELAMENTO RECEBIDO EM TEMPO REAL. OS: $id');

    try {
      await RastreamentoDeslocamentoService.instancia.finalizarParaOS(
        osId: id,
        tecnicoId: tecnicoId,
      );

      debugPrint('TRATAMENTO DO DESLOCAMENTO DA OS $id CONCLUÍDO.');
    } catch (e) {
      debugPrint(
        'ATENÇÃO: NÃO FOI POSSÍVEL FINALIZAR '
        'O DESLOCAMENTO DA OS $id: $e',
      );

      debugPrint(
        'O REGISTRO DO DESLOCAMENTO DEVE PERMANECER '
        'PRESERVADO PARA EVITAR PERDA DOS QUILÔMETROS.',
      );
    }
  }

  // =====================================================
  // ZERAR RESUMO DA ROTA
  // =====================================================

  void _zerarResumoRota() {
    // Mesmo sem OS elegíveis para rota, a agenda pode
    // conter OS concluídas, canceladas ou após expediente.
    totalAtendimentosDia = osList.length;

    kmEstimadosDia = 0;
    kmRetornoResidencia = 0;

    kmIdaDia = 0;
    kmVoltaDia = 0;

    minutosEstimadosDia = 0;
    tempoDeslocamentoDia = 0;
    tempoServicoDia = 0;

    minutosIdaDia = 0;
    minutosVoltaDia = 0;

    rotaOtimizada = true;

    _safeNotify();
  }

  // =====================================================
  // CONVERTER VALORES NUMÉRICOS
  // =====================================================

  double? _numero(dynamic valor) {
    if (valor == null) return null;

    if (valor is num) {
      return valor.toDouble();
    }

    return double.tryParse(valor.toString().replaceAll(',', '.'));
  }

  // =====================================================
  // NOTIFY SEGURO
  // =====================================================

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  // =====================================================
  // DISPOSE
  // =====================================================

  @override
  void dispose() {
    _disposed = true;

    _realtimeTimer?.cancel();

    _osSubscription?.cancel();
    _execucaoSubscription?.cancel();

    super.dispose();
  }
}
