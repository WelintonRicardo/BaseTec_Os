import 'package:flutter/foundation.dart';

import '../modelos/resultado_rota.dart';
import '../services/routes_api_service.dart';

class PlanejadorRotaTecnico {
  final RoutesApiService routesApi;

  PlanejadorRotaTecnico(this.routesApi);

  Future<ResultadoRota> organizar({
    required Map<String, dynamic> tecnico,
    required List<Map<String, dynamic>> ordens,
  }) async {
    debugPrint("Planejando rota do técnico...");

    return const ResultadoRota(
      ordens: [],
      kmIda: 0,
      kmVolta: 0,
      minutosIda: 0,
      minutosVolta: 0,
      tempoServico: 0,
    );
  }
}