import 'dart:math';

import '../modelos/resultado_rota.dart';

class PlanejadorRotaService {
  // =====================================================
  // CONFIGURAÇÕES DO PLANEJAMENTO
  // =====================================================

  static const double _fatorDesvioRota = 1.25;
  static const double _velocidadeMediaKmH = 30.0;

  static const int _minutosToleranciaChegada = 10;

  static const int _inicioExpediente = 8;
  static const int _fimExpediente = 17;

  // =====================================================
  // PLANEJAR ROTA
  // =====================================================

  Future<ResultadoRota> organizar({
    required Map<String, dynamic> tecnico,
    required List<Map<String, dynamic>> ordens,
  }) async {
    final origemLat = _parseDouble(tecnico['latitude_residencia']);
    final origemLng = _parseDouble(tecnico['longitude_residencia']);

    if (ordens.isEmpty) {
      return const ResultadoRota(
        ordens: [],
        kmIda: 0,
        kmVolta: 0,
        minutosIda: 0,
        minutosVolta: 0,
        tempoServico: 0,
      );
    }

    if (origemLat == null || origemLng == null) {
      return ResultadoRota(
        ordens: List<Map<String, dynamic>>.from(ordens),
        kmIda: 0,
        kmVolta: 0,
        minutosIda: 0,
        minutosVolta: 0,
        tempoServico: _somarTempoServico(ordens),
      );
    }

    // Não reorganiza uma rota que já possui atendimento
    // em execução ou deslocamento iniciado.
    if (_possuiOSProtegida(ordens)) {
      return ResultadoRota(
        ordens: List<Map<String, dynamic>>.from(ordens),
        kmIda: 0,
        kmVolta: 0,
        minutosIda: 0,
        minutosVolta: 0,
        tempoServico: _somarTempoServico(ordens),
      );
    }

    try {
      return _calcularRota(
        origemLat: origemLat,
        origemLng: origemLng,
        ordens: ordens,
      );
    } catch (_) {
      return ResultadoRota(
        ordens: List<Map<String, dynamic>>.from(ordens),
        kmIda: 0,
        kmVolta: 0,
        minutosIda: 0,
        minutosVolta: 0,
        tempoServico: _somarTempoServico(ordens),
      );
    }
  }

  // =====================================================
  // CÁLCULO PRINCIPAL
  // =====================================================

  ResultadoRota _calcularRota({
    required double origemLat,
    required double origemLng,
    required List<Map<String, dynamic>> ordens,
  }) {
    final pendentes = ordens
        .map((os) => Map<String, dynamic>.from(os))
        .toList();

    return _planejarSequencia(
      latitudeInicial: origemLat,
      longitudeInicial: origemLng,

      // A montagem antecipada da agenda sempre começa
      // às 08:00 da data agendada, não no horário atual.
      horarioInicial: _horarioInicialAgenda(pendentes),

      pendentes: pendentes,
      considerarRetornoResidencia: true,
      residenciaLat: origemLat,
      residenciaLng: origemLng,
    );
  }

  // =====================================================
  // INÍCIO DO PLANEJAMENTO DA AGENDA
  // =====================================================

  DateTime _horarioInicialAgenda(List<Map<String, dynamic>> ordens) {
    final datas = ordens.map(_horarioOS).whereType<DateTime>().toList()
      ..sort((a, b) => a.compareTo(b));

    final dataReferencia = datas.isNotEmpty ? datas.first : DateTime.now();

    return DateTime(
      dataReferencia.year,
      dataReferencia.month,
      dataReferencia.day,
      _inicioExpediente,
    );
  }

  // =====================================================
  // AJUSTE DO INÍCIO DA JORNADA REAL
  // =====================================================

  DateTime _ajustarInicioJornada(DateTime horario) {
    final inicio = DateTime(
      horario.year,
      horario.month,
      horario.day,
      _inicioExpediente,
    );

    if (horario.isBefore(inicio)) {
      return inicio;
    }

    return horario;
  }

  DateTime _limiteInicioAtendimento(DateTime horario) {
    return DateTime(horario.year, horario.month, horario.day, _fimExpediente);
  }

  // =====================================================
  // PLANEJAMENTO POR JANELAS E EXPEDIENTE
  // =====================================================

  ResultadoRota _planejarSequencia({
    required double latitudeInicial,
    required double longitudeInicial,
    required DateTime horarioInicial,
    required List<Map<String, dynamic>> pendentes,
    required bool considerarRetornoResidencia,
    double? residenciaLat,
    double? residenciaLng,
  }) {
    final restantes = List<Map<String, dynamic>>.from(pendentes);

    final ordenadas = <Map<String, dynamic>>[];
    final aposExpediente = <Map<String, dynamic>>[];

    double latAtual = latitudeInicial;
    double lngAtual = longitudeInicial;

    double kmTotal = 0;
    double kmVolta = 0;

    int minutosTotal = 0;
    int minutosVolta = 0;
    int tempoServicoTotal = 0;

    DateTime horarioDisponivel = horarioInicial;

    final limiteInicio = _limiteInicioAtendimento(horarioInicial);

    while (restantes.isNotEmpty) {
      Map<String, dynamic>? melhorOS;
      DateTime? melhorChegada;

      double melhorDistancia = double.infinity;
      double menorCusto = double.infinity;

      Map<String, dynamic>? melhorAlternativa;
      DateTime? chegadaAlternativa;

      double distanciaAlternativa = 0;
      DateTime? menorFimJanela;

      // -------------------------------------------------
      // AVALIA TODAS AS OS PENDENTES
      // -------------------------------------------------

      for (final candidata in restantes) {
        final latDestino = _parseDouble(candidata['latitude_local']);
        final lngDestino = _parseDouble(candidata['longitude_local']);

        final possuiCoordenadas = latDestino != null && lngDestino != null;

        double distancia = 0;
        int minutosDeslocamento = 0;

        if (possuiCoordenadas) {
          distancia = _distanciaEstimada(
            latAtual,
            lngAtual,
            latDestino,
            lngDestino,
          );

          minutosDeslocamento = _calcularMinutos(distancia);
        }

        // A chegada considera o horário disponível após
        // o atendimento anterior e o deslocamento.
        final chegadaCalculada = horarioDisponivel.add(
          Duration(minutes: minutosDeslocamento),
        );

        final inicioJanela = _horarioOS(candidata);

        final previsaoChegada =
            inicioJanela != null && inicioJanela.isAfter(chegadaCalculada)
            ? inicioJanela
            : chegadaCalculada;

        // O cronômetro inicia após a tolerância de chegada.
        final inicioCronometro = previsaoChegada.add(
          const Duration(minutes: _minutosToleranciaChegada),
        );

        // O atendimento não pode começar depois das 17h.
        if (inicioCronometro.isAfter(limiteInicio)) {
          continue;
        }

        final fimJanela = _fimJanelaOS(candidata);

        final janelaViavel =
            fimJanela == null || !previsaoChegada.isAfter(fimJanela);

        // -------------------------------------------------
        // GUARDA A MELHOR ALTERNATIVA
        // -------------------------------------------------

        if (melhorAlternativa == null) {
          melhorAlternativa = candidata;
          chegadaAlternativa = previsaoChegada;
          distanciaAlternativa = distancia;
          menorFimJanela = fimJanela;
        } else if (fimJanela != null &&
            (menorFimJanela == null || fimJanela.isBefore(menorFimJanela))) {
          melhorAlternativa = candidata;
          chegadaAlternativa = previsaoChegada;
          distanciaAlternativa = distancia;
          menorFimJanela = fimJanela;
        }

        // -------------------------------------------------
        // PRIORIZA OS QUE RESPEITAM A JANELA DO CLIENTE
        // -------------------------------------------------

        if (janelaViavel) {
          final custo = possuiCoordenadas ? distancia : double.infinity;

          if (melhorOS == null || custo < menorCusto) {
            melhorOS = candidata;
            melhorChegada = previsaoChegada;
            melhorDistancia = distancia;
            menorCusto = custo;
          }
        }
      }

      // -------------------------------------------------
      // SE NÃO HOUVER JANELA VIÁVEL, USA A ALTERNATIVA
      // -------------------------------------------------

      if (melhorOS == null && melhorAlternativa != null) {
        melhorOS = melhorAlternativa;
        melhorChegada = chegadaAlternativa;
        melhorDistancia = distanciaAlternativa;
      }

      // -------------------------------------------------
      // NENHUMA OS PODE COMEÇAR ATÉ AS 17H
      // -------------------------------------------------

      if (melhorOS == null || melhorChegada == null) {
        for (final os in restantes) {
          _marcarAposExpediente(os);
          aposExpediente.add(os);
        }

        restantes.clear();
        break;
      }

      restantes.remove(melhorOS);

      // -------------------------------------------------
      // DADOS DO TRECHO
      // -------------------------------------------------

      final latDestino = _parseDouble(melhorOS['latitude_local']);
      final lngDestino = _parseDouble(melhorOS['longitude_local']);

      final kmTrecho = melhorDistancia;
      final minutosTrecho = _calcularMinutos(kmTrecho);

      kmTotal += kmTrecho;
      minutosTotal += minutosTrecho;

      if (latDestino != null && lngDestino != null) {
        latAtual = latDestino;
        lngAtual = lngDestino;
      }

      // -------------------------------------------------
      // VALIDAÇÃO DA JANELA DO CLIENTE
      // -------------------------------------------------

      _registrarValidacaoJanela(melhorOS, melhorChegada);

      // -------------------------------------------------
      // PREVISÃO DO ATENDIMENTO
      // -------------------------------------------------

      final inicioCronometro = melhorChegada.add(
        const Duration(minutes: _minutosToleranciaChegada),
      );

      final tempoOS = _tempoServico(melhorOS);

      final previsaoFimAtendimento = inicioCronometro.add(
        Duration(minutes: tempoOS),
      );

      // O término pode ultrapassar as 17h.
      // O início do atendimento é que precisa respeitar o limite.
      final ultrapassaExpediente = previsaoFimAtendimento.isAfter(limiteInicio);

      // IMPORTANTE:
      // A próxima OS começa a ser calculada somente depois
      // do término previsto do atendimento atual.
      // O deslocamento até a próxima OS será acrescentado
      // na próxima iteração.
      horarioDisponivel = previsaoFimAtendimento;

      tempoServicoTotal += tempoOS;

      // -------------------------------------------------
      // INFORMAÇÕES DA OS
      // -------------------------------------------------

      melhorOS['apos_expediente'] = false;
      melhorOS['ultrapassa_expediente'] = ultrapassaExpediente;

      melhorOS['ordem_rota'] = ordenadas.length + 1;

      melhorOS['km_trecho'] = kmTrecho;
      melhorOS['minutos_trecho'] = minutosTrecho;

      melhorOS['tempo_servico'] = tempoOS;

      melhorOS['km_acumulado'] = kmTotal;

      melhorOS['previsao_chegada'] = melhorChegada.toUtc().toIso8601String();

      melhorOS['inicio_cronometro'] = inicioCronometro
          .toUtc()
          .toIso8601String();

      melhorOS['previsao_fim_atendimento'] = previsaoFimAtendimento
          .toUtc()
          .toIso8601String();

      melhorOS['minutos_tolerancia_chegada'] = _minutosToleranciaChegada;

      melhorOS['rota_calculo_local'] = true;

      ordenadas.add(melhorOS);
    }

    // =====================================================
    // RETORNO PARA A RESIDÊNCIA
    // =====================================================

    if (considerarRetornoResidencia &&
        ordenadas.isNotEmpty &&
        residenciaLat != null &&
        residenciaLng != null) {
      kmVolta = _distanciaEstimada(
        latAtual,
        lngAtual,
        residenciaLat,
        residenciaLng,
      );

      minutosVolta = _calcularMinutos(kmVolta);
    }

    // As OS após expediente continuam na agenda,
    // mas não recebem parada ou horário previsto.
    ordenadas.addAll(aposExpediente);

    return ResultadoRota(
      ordens: ordenadas,
      kmIda: kmTotal,
      kmVolta: kmVolta,
      minutosIda: minutosTotal,
      minutosVolta: minutosVolta,
      tempoServico: tempoServicoTotal,
    );
  }

  // =====================================================
  // MARCAR OS APÓS EXPEDIENTE
  // =====================================================

  void _marcarAposExpediente(Map<String, dynamic> os) {
    os['apos_expediente'] = true;
    os['ultrapassa_expediente'] = false;

    os['ordem_rota'] = null;

    os['previsao_chegada'] = null;
    os['inicio_cronometro'] = null;
    os['previsao_fim_atendimento'] = null;

    os['km_trecho'] = null;
    os['minutos_trecho'] = null;
    os['km_acumulado'] = null;

    os['rota_calculo_local'] = true;

    os.remove('rota_janela_valida');
    os.remove('conflito_janela');
    os.remove('motivo_conflito_rota');
  }

  // =====================================================
  // REPLANEJAMENTO A PARTIR DA LOCALIZAÇÃO ATUAL
  // =====================================================

  ResultadoRota recalcularApartirDoPonto({
    required double latitudeAtual,
    required double longitudeAtual,
    required DateTime horarioAtual,
    required List<Map<String, dynamic>> ordens,
  }) {
    if (ordens.isEmpty) {
      return const ResultadoRota(
        ordens: [],
        kmIda: 0,
        kmVolta: 0,
        minutosIda: 0,
        minutosVolta: 0,
        tempoServico: 0,
      );
    }

    // Preserva as OS que não podem ser movimentadas.
    final protegidas = ordens
        .where(_ehOSProtegida)
        .map((os) => Map<String, dynamic>.from(os))
        .toList();

    // Somente as OS não protegidas entram no planejamento.
    final pendentes = ordens
        .where((os) => !_ehOSProtegida(os))
        .map((os) => Map<String, dynamic>.from(os))
        .toList();

    if (pendentes.isEmpty) {
      return ResultadoRota(
        ordens: protegidas,
        kmIda: 0,
        kmVolta: 0,
        minutosIda: 0,
        minutosVolta: 0,
        tempoServico: _somarTempoServico(protegidas),
      );
    }

    // Diferentemente da montagem antecipada da agenda,
    // o replanejamento usa a hora atual do técnico.
    final resultado = _planejarSequencia(
      latitudeInicial: latitudeAtual,
      longitudeInicial: longitudeAtual,
      horarioInicial: _ajustarInicioJornada(horarioAtual),
      pendentes: pendentes,
      considerarRetornoResidencia: false,
    );

    return ResultadoRota(
      ordens: [...protegidas, ...resultado.ordens],
      kmIda: resultado.kmIda,
      kmVolta: 0,
      minutosIda: resultado.minutosIda,
      minutosVolta: 0,
      tempoServico: resultado.tempoServico + _somarTempoServico(protegidas),
    );
  }

  // =====================================================
  // IDENTIFICAÇÃO DE OS PROTEGIDAS
  // =====================================================

  bool _possuiOSProtegida(List<Map<String, dynamic>> ordens) {
    return ordens.any(_ehOSProtegida);
  }

  bool _ehOSProtegida(Map<String, dynamic> os) {
    final status = (os['status'] ?? '').toString().trim().toLowerCase();

    if (status == 'em_execucao' ||
        status == 'em execução' ||
        status == 'em_deslocamento' ||
        status == 'em deslocamento') {
      return true;
    }

    final execucoes = os['execucoes_os'];

    if (execucoes is List) {
      for (final item in execucoes) {
        if (item is! Map) continue;

        final statusExecucao = (item['status_execucao'] ?? item['status'] ?? '')
            .toString()
            .trim()
            .toLowerCase();

        if (statusExecucao == 'em_execucao' ||
            statusExecucao == 'em execução') {
          return true;
        }
      }
    }

    return false;
  }

  // =====================================================
  // JANELA DE AGENDAMENTO
  // =====================================================

  DateTime? _horarioOS(Map<String, dynamic> os) {
    final valor = os['janela_inicio_agendada'];

    if (valor == null) return null;

    return DateTime.tryParse(valor.toString())?.toLocal();
  }

  DateTime? _fimJanelaOS(Map<String, dynamic> os) {
    final valor = os['janela_fim_agendada'];

    if (valor == null) return null;

    return DateTime.tryParse(valor.toString())?.toLocal();
  }

  // =====================================================
  // VALIDAÇÃO DA JANELA DO CLIENTE
  // =====================================================

  void _registrarValidacaoJanela(
    Map<String, dynamic> os,
    DateTime previsaoChegada,
  ) {
    final inicio = _horarioOS(os);
    final fim = _fimJanelaOS(os);

    final chegouAntes = inicio != null && previsaoChegada.isBefore(inicio);

    final chegouDepois = fim != null && previsaoChegada.isAfter(fim);

    final janelaValida = !chegouAntes && !chegouDepois;

    os['rota_janela_valida'] = janelaValida;
    os['conflito_janela'] = !janelaValida;

    if (chegouDepois) {
      os['motivo_conflito_rota'] =
          'Chegada prevista após o fim da janela do cliente. '
          'Avaliar reagendamento ou outro técnico.';
    } else if (chegouAntes) {
      os['motivo_conflito_rota'] =
          'Chegada prevista antes do início da janela do cliente.';
    } else {
      os['motivo_conflito_rota'] = null;
    }
  }

  // =====================================================
  // DISTÂNCIA HAVERSINE
  // =====================================================

  double _distanciaEstimada(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const raioTerra = 6371.0;

    final dLat = _radianos(lat2 - lat1);
    final dLng = _radianos(lng2 - lng1);

    final a =
        pow(sin(dLat / 2), 2) +
        cos(_radianos(lat1)) * cos(_radianos(lat2)) * pow(sin(dLng / 2), 2);

    final distancia = raioTerra * 2 * atan2(sqrt(a), sqrt(1 - a));

    return distancia * _fatorDesvioRota;
  }

  double _radianos(double graus) {
    return graus * pi / 180;
  }

  // =====================================================
  // TEMPO DE DESLOCAMENTO
  // =====================================================

  int _calcularMinutos(double km) {
    return ((km / _velocidadeMediaKmH) * 60).ceil();
  }

  // =====================================================
  // TEMPO DE SERVIÇO POR TIPO DE OS
  // =====================================================

  int _tempoServico(Map<String, dynamic> os) {
    final tipo = os['tipo_servico']?.toString().trim().toLowerCase();

    switch (tipo) {
      case 'serviço novo':
      case 'servico novo':
        return 40;

      case 'retorno':
      case 'conclusão':
      case 'conclusao':
        return 60;

      case 'garantia':
        return 90;

      case 'emergencial':
        return 40;
    }

    final tempo = os['tempo_estimado_minutos'];

    if (tempo is num && tempo > 0) {
      return tempo.toInt();
    }

    if (tempo != null) {
      final convertido = int.tryParse(tempo.toString());

      if (convertido != null && convertido > 0) {
        return convertido;
      }
    }

    return 60;
  }

  int _somarTempoServico(List<Map<String, dynamic>> ordens) {
    return ordens.fold<int>(0, (total, os) => total + _tempoServico(os));
  }

  // =====================================================
  // CONVERSÃO DE COORDENADAS
  // =====================================================

  double? _parseDouble(dynamic value) {
    if (value == null) return null;

    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value.toString().replaceAll(',', '.'));
  }
}
