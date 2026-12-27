import 'dart:math' as math;

import '../rota/config_rotas.dart';
import 'painel_modelos.dart';

/// Quanto a rota seguida economizou em relação à ordem de cadastro das OS.
///
/// Como é calculado (estimativa, sem custo de mapas):
/// * Para cada técnico e dia, pega as OS concluídas que têm endereço
///   localizado e horário real de chegada.
/// * "Rota seguida": a ordem em que o técnico realmente chegou.
/// * "Ordem de cadastro": a ordem em que as OS foram criadas, que é como
///   se trabalha quando ninguém organiza a rota.
/// * Ambas partem do ponto de partida configurado e, se a empresa escolheu
///   considerar o retorno, voltam ao ponto de retorno.
/// * Distância em linha reta x 1,25 (o mesmo fator do planejador).
class EconomiaRota {
  final int dias;
  final int tecnicos;
  final int osAnalisadas;
  final double kmCadastro;
  final double kmSeguida;
  final double minutosEconomizados;
  final double custoEconomizado;
  final double atendimentosExtras;

  const EconomiaRota({
    this.dias = 0,
    this.tecnicos = 0,
    this.osAnalisadas = 0,
    this.kmCadastro = 0,
    this.kmSeguida = 0,
    this.minutosEconomizados = 0,
    this.custoEconomizado = 0,
    this.atendimentosExtras = 0,
  });

  bool get temDados => dias > 0;

  double get kmEconomizados => kmCadastro - kmSeguida;

  double get percentual => kmCadastro <= 0 ? 0 : kmEconomizados / kmCadastro;
}

extension EconomiaPainel on PainelDados {
  /// [tecnicoId] nulo = base completa.
  EconomiaRota economiaDeRota({
    String? tecnicoId,
    required ConfigRotaEmpresa config,
    double? tempoAtendimentoMedioMin,
  }) {
    const fatorDesvio = 1.25;

    double km(
      ({double lat, double lng}) origem,
      List<OsPainel> ordem,
      ({double lat, double lng})? retorno,
    ) {
      var total = 0.0;
      var lat = origem.lat;
      var lng = origem.lng;

      for (final o in ordem) {
        total += _distanciaKm(lat, lng, o.lat!, o.lng!) * fatorDesvio;
        lat = o.lat!;
        lng = o.lng!;
      }

      if (config.considerarRetorno && retorno != null) {
        total += _distanciaKm(lat, lng, retorno.lat, retorno.lng) * fatorDesvio;
      }

      return total;
    }

    final grupos = <String, List<OsPainel>>{};

    for (final o in os) {
      if (tecnicoId != null && o.tecnicoId != tecnicoId) continue;
      if (o.status != CatStatus.concluida) continue;
      if (o.lat == null || o.lng == null || o.chegada == null) continue;
      if (o.tecnicoId.isEmpty) continue;

      final c = o.chegada!;
      final chave = '${o.tecnicoId}|${c.year}-${c.month}-${c.day}';

      grupos.putIfAbsent(chave, () => []).add(o);
    }

    var dias = 0, analisadas = 0;
    var kmCad = 0.0, kmSeg = 0.0;
    final tecs = <String>{};

    for (final e in grupos.entries) {
      final lista = e.value;

      if (lista.length < 2) continue;

      final t = tecnico(lista.first.tecnicoId);

      if (t == null) continue;

      final dadosTecnico = {
        'latitude_residencia': t.latResidencia,
        'longitude_residencia': t.lngResidencia,
      };

      final origem = config.partidaPara(dadosTecnico);

      if (origem == null) continue;

      final retorno = config.retornoPara(dadosTecnico);

      final seguida = [...lista]..sort((a, b) => a.chegada!.compareTo(b.chegada!));
      final cadastro = [...lista]..sort((a, b) => a.idOrdem.compareTo(b.idOrdem));

      kmSeg += km(origem, seguida, retorno);
      kmCad += km(origem, cadastro, retorno);

      dias++;
      analisadas += lista.length;
      tecs.add(t.id);
    }

    if (dias == 0) return const EconomiaRota();

    final kmEcon = kmCad - kmSeg;

    final velocidade = config.velocidadeKmh <= 0 ? 40 : config.velocidadeKmh;

    final minutos = kmEcon <= 0
        ? 0.0
        : kmEcon / velocidade * 60 * (1 + config.margemTransitoPct / 100);

    final cicloMin = (tempoAtendimentoMedioMin ?? config.tempoServicoPadraoMin) +
        config.intervaloEntreOsMin;

    return EconomiaRota(
      dias: dias,
      tecnicos: tecs.length,
      osAnalisadas: analisadas,
      kmCadastro: kmCad,
      kmSeguida: kmSeg,
      minutosEconomizados: minutos,
      custoEconomizado: kmEcon <= 0 ? 0 : kmEcon * config.valorKm,
      atendimentosExtras: cicloMin <= 0 ? 0 : minutos / cicloMin,
    );
  }
}

double _distanciaKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  double rad(double g) => g * math.pi / 180;

  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);

  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLng / 2), 2);

  return 2 * r * math.asin(math.min(1, math.sqrt(a)));
}
