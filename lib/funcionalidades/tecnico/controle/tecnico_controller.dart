import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../compartilhado/dados/supabase_notifier.dart';
import '../../../compartilhado/alerta/aviso_sonoro.dart';
import '../../../compartilhado/alerta/painel_avisos_os.dart';
import '../../rota/config_rotas.dart';
import '../../rota/planejamento/planejador_rota_service.dart';
import '../../rota/servicos/distancias_reais.dart';
import '../../rota/servicos/rastreamento_deslocamento_service.dart';
import '../../execucao_os/controle/services/execucao_os_service.dart';
import '../dados/repositorios/tecnico_repository.dart';

class TecnicoController extends ChangeNotifier with WidgetsBindingObserver {
  final SupabaseNotifier notifier = SupabaseNotifier();

  final TecnicoRepository repository = TecnicoRepository();

  late final PlanejadorRotaService planejador;

  final SupabaseClient supabase = Supabase.instance.client;

  String? erroInicializacao;

  StreamSubscription? _osSubscription;
  StreamSubscription? _execucaoSubscription;

  Timer? _realtimeTimer;

  // Quando a agenda foi recarregada pela última vez.
  DateTime _ultimaCargaAgenda = DateTime.fromMillisecondsSinceEpoch(0);

  // Último aviso dado por OS (evita repetir o mesmo aviso).
  final Map<String, String> _ultimoAvisoOS = {};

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

  // Deslocamento REAL do dia (GPS), diferente das estimativas acima.
  double kmRodadoDia = 0;

  /// Parte do km rodado que é ESTIMADA (GPS incompleto num trecho ou
  /// retorno para casa/base, que não é rastreado).
  double kmEstimadoNoRealizadoDia = 0;

  /// Trechos do dia sem rota real por estrada (serviço de rotas fora do ar):
  /// o km deles NÃO é somado nem inventado; o card pede conferência.
  int trechosSemRotaRealDia = 0;
  int minutosDeslocadosDia = 0;
  bool deslocamentoEmAndamento = false;

  Timer? _deslocamentoTimer;

  Timer? _conferenciaTimer;
  Timer? _sincronizacaoExecucaoTimer;
  final ExecucaoOSService _execucaoOSService = ExecucaoOSService();

  TecnicoController() {
    planejador = PlanejadorRotaService();

    // Para atualizar a agenda quando o técnico volta ao aplicativo.
    WidgetsBinding.instance.addObserver(this);
    unawaited(_sincronizarExecucoesPendentes());
    _sincronizacaoExecucaoTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _sincronizarExecucoesPendentes(),
    );
  }

  Future<void> _sincronizarExecucoesPendentes() async {
    if (_disposed) return;
    try {
      await _execucaoOSService.sincronizarPendentes();
    } catch (e) {
      debugPrint('SINCRONIZAÇÃO OFFLINE DE EXECUÇÕES PENDENTE: $e');
    }
  }

  /// Ao voltar para o app (celular desbloqueado, aba reaberta), a conexão em
  /// tempo real pode ter caído: atualiza a agenda na hora.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;

    // No navegador, trocar de janela/aba dispara "saiu" e "voltou" a toda
    // hora. Guardamos quando saiu e só recarregamos se ficou fora um tempo
    // que justifique (a conexão em tempo real pode ter caído).
    if (state != AppLifecycleState.resumed) {
      _saiuDoApp ??= DateTime.now();
      return;
    }

    unawaited(_sincronizarExecucoesPendentes());

    final saiu = _saiuDoApp;
    _saiuDoApp = null;

    final fora = saiu == null ? Duration.zero : DateTime.now().difference(saiu);

    if (fora < const Duration(seconds: 30)) return;

    // Já recarregou há pouco: não repete.
    if (DateTime.now().difference(_ultimaCargaAgenda) <
        const Duration(seconds: 15)) {
      return;
    }

    _agendarAtualizacaoAgenda('volta ao app');
  }

  DateTime? _saiuDoApp;

  /// Rede de segurança: a cada 60 s confere se alguma OS do dia foi criada,
  /// cancelada ou excluída e só recarrega se algo mudou.
  Future<void> _conferirMudancas() async {
    if (_disposed || dadosTecnico == null || _carregandoOS) return;

    try {
      final ordens = await repository.buscarOSDoTecnico(
        tecnicoId: dadosTecnico!['id'].toString(),
        data: selectedDate,
      );

      String assinatura(List<dynamic> lista) {
        final itens = lista.map((o) => '${o['id']}:${o['status']}').toList()
          ..sort();
        return itens.join('|');
      }

      if (_disposed) return;

      if (assinatura(ordens) != assinatura(osList)) {
        debugPrint(
          'AGENDA: conferência de 60 s achou diferença '
          '(banco: ${assinatura(ordens)} | tela: ${assinatura(osList)})',
        );
        await carregarOS(selectedDate);
      }
    } catch (e) {
      debugPrint('ERRO AO CONFERIR MUDANÇAS DA AGENDA: $e');
    }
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
    _ultimaCargaAgenda = DateTime.now();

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

        // O previsto passa a ser o do dia inteiro (inclui as OS já concluídas).
        await _incluirConcluidasNoPrevisto();

        if (_disposed) return;

        await _carregarDeslocamentosDoDia();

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
  // KM RODADO E TEMPO DE DESLOCAMENTO REAIS DO DIA
  // =====================================================

  Future<void> _carregarDeslocamentosDoDia() async {
    if (_disposed || dadosTecnico == null) return;

    try {
      final registros = await repository.buscarDeslocamentosDoDia(
        tecnicoId: dadosTecnico!['id'].toString(),
        data: selectedDate,
      );

      if (_disposed) return;

      final agora = DateTime.now();

      double km = 0;
      int minutos = 0;
      bool emAndamento = false;
      double kmEstimado = 0;
      int semRotaReal = 0;

      // Km previsto de cada trecho (até a OS), para detectar GPS incompleto.
      final kmPrevistoPorOs = <String, double>{};

      for (final os in osList) {
        final prev = _numero(os['km_trecho']);

        if (os['id'] != null && prev != null && prev > 0) {
          kmPrevistoPorOs[os['id'].toString()] = prev;
        }
      }

      // Vários registros da MESMA OS (deslocamento interrompido e retomado,
      // testes...) somam o km rodado dela; a comparação com o previsto é
      // feita uma vez por OS, não por registro.
      final kmPorOs = <String, double>{};
      final ordem = <String>[]; // OS na ordem em que o técnico foi atendê-las
      final idsEmCurso = <String>{};

      for (final r in registros) {
        final status = _normalizarStatus(r['status']);
        final kmRegistro = _numero(r['km_percorrido']) ?? 0;

        final idOsReg = r['os_id']?.toString() ?? '';

        if (idOsReg.isNotEmpty && !ordem.contains(idOsReg)) ordem.add(idOsReg);

        final inicio = DateTime.tryParse(r['inicio_em']?.toString() ?? '');

        if (status == 'EM ANDAMENTO') {
          emAndamento = true;

          if (idOsReg.isNotEmpty) idsEmCurso.add(idOsReg);

          // O km do GPS em memória é mais recente que o checkpoint do banco.
          final kmGps = RastreamentoDeslocamentoService.instancia.kmPercorrido;
          km += kmGps > kmRegistro ? kmGps : kmRegistro;

          if (inicio != null) {
            minutos += agora.difference(inicio).inMinutes;
          }

          continue;
        }

        final idOs = r['os_id']?.toString() ?? '';

        if (idOs.isEmpty) {
          km += kmRegistro;
        } else {
          kmPorOs[idOs] = (kmPorOs[idOs] ?? 0) + kmRegistro;
        }

        final fim = DateTime.tryParse(
          (r['fim_em'] ?? r['finalizado_em'] ?? r['atualizado_em'] ?? '')
              .toString(),
        );

        if (inicio != null && fim != null && fim.isAfter(inicio)) {
          minutos += fim.difference(inicio).inMinutes;
        }
      }

      // Rota do dia, trecho a trecho: partida -> OS 1 -> OS 2 -> ... Em cada
      // trecho vale o km do GPS; se o GPS gravou menos de 70% do que a
      // estrada pede (o técnico iniciou o deslocamento tarde, o navegador
      // parou em segundo plano, o registro durou segundos...), usa a
      // distância por estrada daquele trecho. O que for estimado é separado.
      final config = ConfigRotaEmpresa.atual;
      final velocidade = config.velocidadeKmh > 0 ? config.velocidadeKmh : 30.0;
      var origem = config.partidaPara(dadosTecnico!);

      final osPorId = <String, Map<String, dynamic>>{
        for (final os in osList)
          if (os['id'] != null) os['id'].toString(): os,
      };

      final pontosDoDia = <({double lat, double lng})>[
        if (origem != null) origem,
      ];

      for (final id in ordem) {
        final os = osPorId[id];
        final ponto = os == null ? null : _pontoDaOs(os);
        if (ponto != null) pontosDoDia.add(ponto);
      }

      final pontoRetorno = planejador.retornoDoTecnico(dadosTecnico!);
      if (pontoRetorno != null) pontosDoDia.add(pontoRetorno);

      if (pontosDoDia.length >= 2) {
        await DistanciasReais.instancia.carregar(pontosDoDia);
      }

      if (_disposed) return;

      var kmEstimadoTrechos = 0.0;

      for (final idOs in ordem) {
        final os = osPorId[idOs];
        final destino = os == null ? null : _pontoDaOs(os);
        final kmGps = kmPorOs[idOs] ?? 0;

        var usado = kmGps;
        double? referencia;

        if (!idsEmCurso.contains(idOs)) {
          if (origem != null && destino != null) {
            referencia = _kmEstrada(origem, destino);
          }

          if (referencia == null) {
            // Sem rota real: não inventa km. Fica só o que o GPS gravou.
            semRotaReal++;
          } else if (referencia > kmGps) {
            // Nunca paga menos que a rota real; se o técnico rodou mais
            // (desvio), vale o GPS.
            usado = referencia;
          }
        }

        km += usado;
        kmEstimado += usado - kmGps;
        kmEstimadoTrechos += usado - kmGps;

        debugPrint(
          'KM DO DIA: OS $idOs · GPS ${kmGps.toStringAsFixed(1)} km · '
          'rota real ${referencia?.toStringAsFixed(1) ?? 'INDISPONÍVEL'} km · '
          'usado ${usado.toStringAsFixed(1)} km',
        );

        if (destino != null) origem = destino;
      }

      if (kmEstimadoTrechos > 0) {
        minutos += (kmEstimadoTrechos / velocidade * 60).round();
      }

      // Retorno para a residência/base: não é rastreado. Quando todas as OS
      // do dia já terminaram, soma uma estimativa do trajeto de volta.
      final hoje = DateTime(agora.year, agora.month, agora.day);
      final diaSel = DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day,
      );

      if (!emAndamento &&
          registros.isNotEmpty &&
          !diaSel.isAfter(hoje) &&
          osList.isNotEmpty &&
          osList.every(_foraDaRota)) {
        final kmVolta = await _kmRetornoEstimado(registros.last['os_id']);

        debugPrint(
          'KM DO DIA: retorno rota real ${kmVolta?.toStringAsFixed(1) ?? 'INDISPONÍVEL'} km',
        );

        if (kmVolta == null) {
          semRotaReal++;
        } else if (kmVolta > 0) {
          km += kmVolta;
          kmEstimado += kmVolta;
          // Mesma velocidade média usada no planejamento da empresa.
          minutos += (kmVolta / velocidade * 60).round();
        }
      }

      kmRodadoDia = km;
      kmEstimadoNoRealizadoDia = kmEstimado;
      trechosSemRotaRealDia = semRotaReal;
      minutosDeslocadosDia = minutos < 0 ? 0 : minutos;
      deslocamentoEmAndamento = emAndamento;

      _controlarAtualizacaoDeslocamento();
    } catch (e) {
      debugPrint('ERRO AO CARREGAR DESLOCAMENTOS DO DIA: $e');
    }
  }

  ({double lat, double lng})? _pontoDaOs(Map<String, dynamic> os) {
    final lat = _numero(os['latitude_local']);
    final lng = _numero(os['longitude_local']);

    if (lat == null || lng == null || (lat == 0 && lng == 0)) return null;

    return (lat: lat, lng: lng);
  }

  /// Km REAL por estrada entre dois pontos (serviço de rotas). Null quando
  /// não foi possível obter: nunca estima por linha reta.
  double? _kmEstrada(
    ({double lat, double lng}) a,
    ({double lat, double lng}) b,
  ) {
    return DistanciasReais.instancia.km(a.lat, a.lng, b.lat, b.lng);
  }

  // Km da última OS até a residência/base do técnico. Usa a distância real
  // por estrada; sem ela devolve null (não estima por linha reta).
  Future<double?> _kmRetornoEstimado(dynamic ultimaOsId) async {
    if (ultimaOsId == null || dadosTecnico == null) return 0;

    Map<String, dynamic>? ultima;

    for (final os in osList) {
      if (os['id']?.toString() == ultimaOsId.toString()) {
        ultima = os;
        break;
      }
    }

    if (ultima == null) return 0;

    return _kmRetornoDaOs(ultima);
  }

  Future<double?> _kmRetornoDaOs(Map<String, dynamic> ultima) async {
    if (dadosTecnico == null) return 0;

    final latOs = _numero(ultima['latitude_local']);
    final lngOs = _numero(ultima['longitude_local']);

    if (latOs == null || lngOs == null) return 0;

    final retorno = planejador.retornoDoTecnico(dadosTecnico!);
    final double? latRet = retorno?.lat;
    final double? lngRet = retorno?.lng;

    if (latRet == null || lngRet == null) return 0;

    await DistanciasReais.instancia.carregar([
      (lat: latOs, lng: lngOs),
      (lat: latRet, lng: lngRet),
    ]);

    return DistanciasReais.instancia.km(latOs, lngOs, latRet, lngRet);
  }

  // =====================================================
  // PREVISTO DO DIA INTEIRO
  // =====================================================
  //
  // O planejador só considera as OS ainda pendentes; por isso o previsto
  // diminuía a cada OS concluída e zerava no fim do dia. Aqui somamos o
  // trecho já planejado das OS finalizadas (e o retorno, quando não há mais
  // nenhuma pendente), para o previsto ser comparável ao realizado.

  Future<void> _incluirConcluidasNoPrevisto() async {
    if (_disposed || dadosTecnico == null) return;

    if (await _previstoPelaRotaDoDia()) return;
    if (_disposed) return;

    final finalizadas = osList.where((os) {
      if (os['deletado'] == true) return false;

      final status = _normalizarStatus(os['status']);

      // Conta os atendimentos em que o técnico foi até o local.
      return status == 'CONCLUIDA' ||
          status == 'CONCLUIDO' ||
          status == 'FINALIZADA' ||
          status == 'FINALIZADO' ||
          status == 'AGUARDANDO PECA' ||
          status == 'CLIENTE AUSENTE' ||
          status.contains('IMPROCEDENTE');
    }).toList()
      ..sort(
        (a, b) => '${a['janela_inicio_agendada']}'.compareTo(
          '${b['janela_inicio_agendada']}',
        ),
      );

    if (finalizadas.isEmpty) return;

    final config = ConfigRotaEmpresa.atual;
    final velocidade = config.velocidadeKmh > 0 ? config.velocidadeKmh : 30.0;
    var origemPrevisto = config.partidaPara(dadosTecnico!);

    final pontosPrevisto = <({double lat, double lng})>[
      if (origemPrevisto != null) origemPrevisto,
      for (final os in finalizadas)
        if (_pontoDaOs(os) != null) _pontoDaOs(os)!,
    ];

    if (pontosPrevisto.length >= 2) {
      await DistanciasReais.instancia.carregar(pontosPrevisto);
    }

    if (_disposed) return;

    double km = 0;
    int minutosDesloc = 0;
    int minutosServ = 0;

    for (final os in finalizadas) {
      // Trecho gravado pelo planejador; se não houver (OS já concluída),
      // estima pela estrada a partir do ponto anterior da rota do dia.
      var kmOs = _numero(os['km_trecho']) ?? 0;
      var minOs = (_numero(os['minutos_trecho']) ?? 0).round();
      final destinoOs = _pontoDaOs(os);

      if (kmOs <= 0 && origemPrevisto != null && destinoOs != null) {
        kmOs = _kmEstrada(origemPrevisto, destinoOs) ?? 0;
        minOs = (kmOs / velocidade * 60).round();
      }

      if (destinoOs != null) origemPrevisto = destinoOs;

      km += kmOs;
      minutosDesloc += minOs;
      minutosServ +=
          (_numero(os['tempo_estimado_minutos']) ??
                  _numero(os['tempo_servico']) ??
                  0)
              .round();
    }

    kmEstimadosDia += km;
    kmIdaDia += km;
    tempoDeslocamentoDia += minutosDesloc;
    minutosIdaDia += minutosDesloc;
    tempoServicoDia += minutosServ;
    minutosEstimadosDia += minutosDesloc + minutosServ;

    // Sem nenhuma OS pendente: o único trecho que falta é a volta para casa.
    if (osList.every(_foraDaRota) && kmVoltaDia <= 0) {
      Map<String, dynamic>? ultima;

      for (final os in finalizadas) {
        if (_numero(os['latitude_local']) != null &&
            _numero(os['longitude_local']) != null) {
          ultima = os;
        }
      }

      if (ultima != null) {
        final kmVolta = await _kmRetornoDaOs(ultima);

        if (_disposed) return;

        if (kmVolta != null && kmVolta > 0) {
          final minVolta = (kmVolta / 30 * 60).round();

          kmEstimadosDia += kmVolta;
          kmVoltaDia += kmVolta;
          kmRetornoResidencia += kmVolta;
          minutosVoltaDia += minVolta;
          minutosEstimadosDia += minVolta;
        }
      }
    }

    _safeNotify();
  }

  /// Depois que o dia começou, calcula o previsto pela rota inteira: partida ->
  /// atendidas -> em andamento -> pendentes -> retorno. Assim o número não cai
  /// durante a execução nem conta duas saídas de casa.
  ///
  /// Devolve false (e não altera nada) se o dia ainda não começou ou se faltar
  /// alguma coordenada ou distância real.
  Future<bool> _previstoPelaRotaDoDia() async {
    bool emAndamento(Map<String, dynamic> os) {
      final s = _normalizarStatus(os['status']);
      return s == 'EM EXECUCAO' || s == 'EM DESLOCAMENTO';
    }

    bool atendida(Map<String, dynamic> os) {
      final s = _normalizarStatus(os['status']);
      return s.startsWith('CONCLUID') ||
          s.startsWith('FINALIZAD') ||
          s == 'AGUARDANDO PECA' ||
          s == 'CLIENTE AUSENTE' ||
          s.contains('IMPROCEDENTE');
    }

    final ativas = osList.where((os) => os['deletado'] != true).toList();

    final atendidas = ativas.where(atendida).toList()
      ..sort((a, b) {
        final c = '${a['janela_inicio_agendada']}'
            .compareTo('${b['janela_inicio_agendada']}');
        return c != 0 ? c : '${a['id']}'.compareTo('${b['id']}');
      });
    final andamento = ativas.where(emAndamento).toList();

    if (atendidas.isEmpty && andamento.isEmpty) return false;

    final rota = [
      ...atendidas,
      ...andamento,
      // Na ordem do planejador; as que ficaram para depois do expediente não
      // entram na rota de hoje.
      ...ativas.where(
        (os) =>
            !_foraDaRota(os) &&
            !emAndamento(os) &&
            os['apos_expediente'] != true,
      ),
    ];

    final config = ConfigRotaEmpresa.atual;
    final partida = config.partidaPara(dadosTecnico!);
    if (partida == null) return false;

    final pontos = [partida];
    for (final os in rota) {
      final ponto = _pontoDaOs(os);
      if (ponto == null) return false;
      pontos.add(ponto);
    }

    final retorno = config.considerarRetorno
        ? planejador.retornoDoTecnico(dadosTecnico!)
        : null;

    await DistanciasReais.instancia.carregar([
      ...pontos,
      if (retorno != null) retorno,
    ]);
    if (_disposed) return true;

    // Mesmo endereço em seguida (duas OS do mesmo cliente): não roda nada.
    double? trecho(({double lat, double lng}) a, ({double lat, double lng}) b) =>
        a == b ? 0 : _kmEstrada(a, b);

    var kmIda = 0.0;
    for (var i = 1; i < pontos.length; i++) {
      final km = trecho(pontos[i - 1], pontos[i]);
      if (km == null) return false;
      kmIda += km;
    }

    final kmVolta = retorno == null ? 0.0 : trecho(pontos.last, retorno);
    if (kmVolta == null) return false;

    final velocidade = config.velocidadeKmh > 0 ? config.velocidadeKmh : 40.0;
    int minutos(double km) =>
        (km / velocidade * 60 * (1 + config.margemTransitoPct / 100)).ceil();

    kmIdaDia = kmIda;
    kmVoltaDia = kmVolta;
    kmRetornoResidencia = kmVolta;
    kmEstimadosDia = kmIda + kmVolta;

    minutosIdaDia = minutos(kmIda);
    minutosVoltaDia = minutos(kmVolta);
    tempoDeslocamentoDia = minutosIdaDia;
    tempoServicoDia = rota.fold<int>(
      0,
      (total, os) =>
          total +
          (_numero(os['tempo_servico']) ??
                  _numero(os['tempo_estimado_minutos']) ??
                  config.tempoServicoPadraoMin)
              .round(),
    );
    minutosEstimadosDia = minutosIdaDia + minutosVoltaDia + tempoServicoDia;

    _safeNotify();
    return true;
  }

  // Enquanto há deslocamento em andamento, atualiza km e tempo na tela.
  void _controlarAtualizacaoDeslocamento() {
    if (!deslocamentoEmAndamento) {
      _deslocamentoTimer?.cancel();
      _deslocamentoTimer = null;
      return;
    }

    _deslocamentoTimer ??= Timer.periodic(
      const Duration(seconds: 15),
      (_) async {
        if (_disposed) return;
        await _carregarDeslocamentosDoDia();
        _safeNotify();
      },
    );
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
      'FINALIZADA',
      'FINALIZADO',
      'AGUARDANDO PECA',
      'CLIENTE AUSENTE',
      'EXCLUIDA',
      'EXCLUIDO',
      'DELETADA',
      'DELETADO',
    };

    // "Retorno improcedente" (e variações) também encerra o atendimento.
    return statusFinais.contains(status) || status.contains('IMPROCEDENTE');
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
    // Ponto de retorno escolhido pelo gestor (casa do técnico ou base).
    final retorno = dadosTecnico == null
        ? null
        : planejador.retornoDoTecnico(dadosTecnico!);

    // Distâncias reais por estrada a partir do ponto atual (uma chamada).
    await planejador.carregarDistanciasReais(
      planejador.pontosDaRota(
        origemLat: latitude,
        origemLng: longitude,
        retornoLat: retorno?.lat,
        retornoLng: retorno?.lng,
        ordens: ordens,
      ),
    );

    if (_disposed) return null;

    final resultado = planejador.recalcularApartirDoPonto(
      latitudeAtual: latitude,
      longitudeAtual: longitude,
      horarioAtual: horario,
      ordens: ordens,
      retornoLat: retorno?.lat,
      retornoLng: retorno?.lng,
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

    _conferenciaTimer?.cancel();
    _conferenciaTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => _conferirMudancas(),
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

      _agendarAtualizacaoAgenda('execução da OS $osId');
      return;
    }

    if (tabela != 'ordens_servico') return;

    // OS excluída: o banco só informa o id (sem técnico nem empresa), então
    // confere se ela estava na agenda e recarrega.
    if (event['event'] == 'delete') {
      final idExcluida = antigo['id'];

      Map<String, dynamic>? osExcluida;

      if (idExcluida != null) {
        for (final os in osList) {
          if (os['id'].toString() == idExcluida.toString()) {
            osExcluida = os;
            break;
          }
        }
      }

      if (osExcluida != null) {
        // Aviso forte: a OS sumiu da agenda do técnico.
        if (_ultimoAvisoOS[idExcluida.toString()] != 'excluida') {
          _ultimoAvisoOS[idExcluida.toString()] = 'excluida';

          AvisoSonoro.registrar(
            AvisoOS(
              id: idExcluida.toString(),
              numero: (osExcluida['numero_assistencia'] ??
                      osExcluida['numero_os'] ??
                      '')
                  .toString(),
              cliente: (osExcluida['nome_segurado'] ??
                      osExcluida['cliente'] ??
                      '')
                  .toString(),
              mudanca: 'Esta OS foi excluída da sua agenda.',
              tipo: 'excluida',
              nova: false,
              quando: DateTime.now(),
            ),
          );
        }

        _agendarAtualizacaoAgenda('OS $idExcluida excluída');
      }

      return;
    }

    final tecnicoId = dadosTecnico!['id'].toString();

    final tecnicoEvento = novo['tecnico_id'] ?? antigo['tecnico_id'];

    if (tecnicoEvento?.toString() != tecnicoId) {
      return;
    }

    _avisarAlteracaoDaBase(event['event']?.toString() ?? '', novo);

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

    // Compara com o que a tela já mostra (o "antigo" do tempo real só traz
    // o id). Se nada mudou de verdade, não recarrega a agenda.
    final idEvento = novo['id']?.toString();
    Map<String, dynamic>? atual;

    if (idEvento != null) {
      for (final os in osList) {
        if (os['id'].toString() == idEvento) {
          atual = os;
          break;
        }
      }
    }

    String? campoAlterado;

    if (atual == null) {
      campoAlterado = 'OS nova na agenda';
    } else {
      for (final campo in camposMonitorados) {
        if (!novo.containsKey(campo)) continue;

        if ('${novo[campo] ?? ''}' != '${atual[campo] ?? ''}') {
          campoAlterado = campo;
          break;
        }
      }
    }

    if (campoAlterado == null) return;

    _agendarAtualizacaoAgenda('OS $idEvento: $campoAlterado');
  }

  // =====================================================
  // AVISO AO TÉCNICO: A BASE MUDOU ALGO NA OS DELE
  // =====================================================

  String _quandoOS(dynamic valor) {
    final d = DateTime.tryParse(valor?.toString() ?? '')?.toLocal();
    if (d == null) return 'sem horário';
    String dois(int n) => n.toString().padLeft(2, '0');
    return '${dois(d.day)}/${dois(d.month)} ${dois(d.hour)}:${dois(d.minute)}';
  }

  void _avisarAlteracaoDaBase(String evento, Map<String, dynamic> novo) {
    // Só avisa o que a base mexeu (o que o próprio técnico faz não conta).
    if (novo['ultima_alteracao_papel']?.toString() != 'base') return;

    final id = novo['id']?.toString();
    if (id == null) return;

    // Garantia: só avisa de OS que são DESTE técnico (nunca de outro).
    final dono = novo['tecnico_id']?.toString();
    if (dono != null && dono != dadosTecnico?['id']?.toString()) return;

    final status = _normalizarStatus(novo['status']);
    final janela = novo['janela_inicio_agendada']?.toString() ?? '';

    final sig = '$status|$janela|${novo['deletado']}';
    if (_ultimoAvisoOS[id] == sig) return;

    Map<String, dynamic>? antes;
    for (final os in osList) {
      if (os['id'].toString() == id) {
        antes = os;
        break;
      }
    }

    final partes = <String>[];
    var tipo = 'status';
    var nova = false;

    if (novo['deletado'] == true) {
      partes.add('A base excluiu esta OS.');
      tipo = 'excluida';
    } else if (status == 'CANCELADA' || status == 'CANCELADO') {
      partes.add('A base cancelou esta OS.');
      tipo = 'cancelada';
    } else if (evento == 'insert' || antes == null) {
      partes.add('Nova OS para você · ${_quandoOS(janela)}');
      tipo = 'nova';
      nova = true;
    } else {
      final statusAntes = _normalizarStatus(antes['status']);
      final janelaAntes = antes['janela_inicio_agendada']?.toString() ?? '';

      if (statusAntes != status) {
        partes.add(
          'Status: ${statusAntes.toLowerCase()} → ${status.toLowerCase()}',
        );
      }

      if (janelaAntes != janela) {
        partes.add(
          'Reagendada: ${_quandoOS(janelaAntes)} → ${_quandoOS(janela)}',
        );
        if (statusAntes == status) tipo = 'reagendada';
      }

      if (status.startsWith('CONCLU')) tipo = 'concluida';
    }

    if (partes.isEmpty) return;

    _ultimoAvisoOS[id] = sig;

    AvisoSonoro.registrar(
      AvisoOS(
        id: id,
        numero: (novo['numero_assistencia'] ?? novo['numero_os'] ?? '')
            .toString(),
        cliente: (novo['nome_segurado'] ?? novo['cliente'] ?? '').toString(),
        mudanca: partes.join('\n'),
        tipo: tipo,
        nova: nova,
        quando: DateTime.now(),
      ),
    );
  }

  // =====================================================
  // AGENDAR ATUALIZAÇÃO DA AGENDA
  // =====================================================

  void _agendarAtualizacaoAgenda([String motivo = 'evento']) {
    _realtimeTimer?.cancel();

    // No máximo uma recarga a cada 4 segundos, mesmo que cheguem muitos
    // eventos seguidos (evita a agenda ficar recarregando sem parar).
    final desdeUltima = DateTime.now().difference(_ultimaCargaAgenda);
    final espera = desdeUltima < const Duration(seconds: 4)
        ? const Duration(seconds: 4) - desdeUltima
        : const Duration(milliseconds: 500);

    debugPrint('AGENDA: recarga agendada ($motivo)');

    _realtimeTimer = Timer(espera, () {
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

    WidgetsBinding.instance.removeObserver(this);

    _conferenciaTimer?.cancel();
    _realtimeTimer?.cancel();
    _deslocamentoTimer?.cancel();
    _sincronizacaoExecucaoTimer?.cancel();

    _osSubscription?.cancel();
    _execucaoSubscription?.cancel();

    PainelAvisosOS.remover();

    super.dispose();
  }
}
