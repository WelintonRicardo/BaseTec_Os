import 'package:flutter/foundation.dart';

import 'geocoding_service.dart';

class GeocodingRetryService {
  final GeocodingService geocodingService;

  GeocodingRetryService({
    required this.geocodingService,
  });

  Future<GeocodingResult?> buscarCoordenadas({
    required String rua,
    required String numero,
    required String cidade,
    required String estado,
    required String cep,
    String? bairro,
  }) async {
    GeocodingResult? resultado;

    // =====================================================
    // TENTATIVA 1
    // ENDEREÇO COMPLETO
    // =====================================================

    resultado = await geocodingService.buscarCoordenadas(
      rua: rua,
      numero: numero,
      cidade: cidade,
      estado: estado,
      cep: cep,
    );

    if (resultado != null) {
      debugPrint(
        'GEOLOCALIZAÇÃO ENCONTRADA (Tentativa 1 - Endereço Completo)',
      );

      return resultado;
    }

    // =====================================================
    // TENTATIVA 2
    // SEM CEP
    // =====================================================

    resultado = await geocodingService.buscarCoordenadas(
      rua: rua,
      numero: numero,
      cidade: cidade,
      estado: estado,
      cep: '',
    );

    if (resultado != null) {
      debugPrint(
        'GEOLOCALIZAÇÃO ENCONTRADA (Tentativa 2 - Sem CEP)',
      );

      return resultado;
    }

    // =====================================================
    // TENTATIVA 3
    // USANDO SOMENTE CEP
    // =====================================================

    resultado = await geocodingService.buscarCoordenadas(
      rua: '',
      numero: '',
      cidade: '',
      estado: '',
      cep: cep,
    );

    if (resultado != null) {
      debugPrint(
        'GEOLOCALIZAÇÃO ENCONTRADA (Tentativa 3 - CEP)',
      );

      return resultado;
    }

    // =====================================================
    // TENTATIVA 4
    // RUA + CIDADE + ESTADO
    // =====================================================

    resultado = await geocodingService.buscarCoordenadas(
      rua: rua,
      numero: '',
      cidade: cidade,
      estado: estado,
      cep: '',
    );

    if (resultado != null) {
      debugPrint(
        'GEOLOCALIZAÇÃO ENCONTRADA (Tentativa 4 - Rua/Cidade)',
      );

      return resultado;
    }

    // =====================================================
    // TENTATIVA 5
    // RUA + BAIRRO + CIDADE
    // =====================================================

    if (bairro != null && bairro.trim().isNotEmpty) {
      resultado = await geocodingService.buscarCoordenadas(
        rua: '$rua, $bairro',
        numero: numero,
        cidade: cidade,
        estado: estado,
        cep: '',
      );

      if (resultado != null) {
        debugPrint(
          'GEOLOCALIZAÇÃO ENCONTRADA (Tentativa 5 - Bairro)',
        );

        return resultado;
      }
    }

    // =====================================================
    // FALHA TOTAL
    // =====================================================

    debugPrint(
      'NÃO FOI POSSÍVEL OBTER LATITUDE/LONGITUDE PARA O ENDEREÇO INFORMADO',
    );

    return null;
  }
}