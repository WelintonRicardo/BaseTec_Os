import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Distâncias reais por estrada (OpenRouteService), obtidas pela Edge Function
/// `matriz-rotas`. A chave do serviço fica só no Supabase (ORS_API_KEY).
///
/// Se a função não estiver publicada, a chave não existir ou a internet falhar,
/// [km] devolve null e o planejamento volta ao cálculo antigo
/// (linha reta x 1,4), sem quebrar nada.
class DistanciasReais {
  DistanciasReais._();

  static final DistanciasReais instancia = DistanciasReais._();

  final Map<String, double> _km = {};

  // Se o servidor falhar, não insiste por alguns minutos (evita deixar
  // o painel esperando a cada recarga).
  DateTime? _falhouEm;

  static const int _maxPontos = 25;

  String _chave(double lat1, double lng1, double lat2, double lng2) =>
      '${lat1.toStringAsFixed(4)},${lng1.toStringAsFixed(4)}>'
      '${lat2.toStringAsFixed(4)},${lng2.toStringAsFixed(4)}';

  /// Km real entre dois pontos, se já foi carregado. Null se desconhecido.
  double? km(double lat1, double lng1, double lat2, double lng2) {
    final chave = _chave(lat1, lng1, lat2, lng2);

    final partes = chave.split('>');
    if (partes.length == 2 && partes[0] == partes[1]) return 0;

    return _km[chave];
  }

  /// Carrega (uma única chamada) a matriz de distâncias entre os pontos.
  Future<void> carregar(List<({double lat, double lng})> pontos) async {
    try {
      // Remove repetidos (4 casas decimais ≈ 11 m).
      final vistos = <String>{};
      final unicos = <({double lat, double lng})>[];

      for (final p in pontos) {
        if (!p.lat.isFinite || !p.lng.isFinite) continue;

        final k = '${p.lat.toStringAsFixed(4)},${p.lng.toStringAsFixed(4)}';

        if (vistos.add(k)) unicos.add(p);
      }

      if (unicos.length < 2 || unicos.length > _maxPontos) return;

      // Já temos todos os pares? Então não chama o servidor.
      var completo = true;

      for (var i = 0; i < unicos.length && completo; i++) {
        for (var j = 0; j < unicos.length; j++) {
          if (i == j) continue;

          if (km(unicos[i].lat, unicos[i].lng, unicos[j].lat, unicos[j].lng) ==
              null) {
            completo = false;
            break;
          }
        }
      }

      if (completo) return;

      final falha = _falhouEm;

      if (falha != null &&
          DateTime.now().difference(falha) < const Duration(minutes: 5)) {
        return;
      }

      final resposta = await Supabase.instance.client.functions
          .invoke(
            'matriz-rotas',
            body: {
              'pontos': [
                for (final p in unicos) {'lat': p.lat, 'lng': p.lng},
              ],
            },
          )
          .timeout(const Duration(seconds: 6));

      final dados = resposta.data;

      if (dados is Map) {
        debugPrint('DISTÂNCIAS REAIS: fonte ${dados['fonte']}');
      }

      if (dados is! Map || dados['km'] is! List) {
        _falhouEm = DateTime.now();
        return;
      }

      final matriz = dados['km'] as List;

      for (var i = 0; i < unicos.length && i < matriz.length; i++) {
        final linha = matriz[i];

        if (linha is! List) continue;

        for (var j = 0; j < unicos.length && j < linha.length; j++) {
          if (i == j) continue;

          final valor = linha[j];

          if (valor is num && valor.isFinite && valor >= 0) {
            _km[_chave(
                  unicos[i].lat,
                  unicos[i].lng,
                  unicos[j].lat,
                  unicos[j].lng,
                )] =
                valor.toDouble();
          }
        }
      }
    } catch (e) {
      _falhouEm = DateTime.now();
      debugPrint('DISTÂNCIAS REAIS INDISPONÍVEIS (usando estimativa): $e');
    }
  }
}
