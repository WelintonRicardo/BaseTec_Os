
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'geocoding_service.dart';

/// ===========================================================
/// PROVEDOR DE GEOLOCALIZAÇÃO DA BASETEC
///
/// Para trocar de fornecedor, altere somente:
/// GeocodingProviderType.nominatim
/// para:
/// GeocodingProviderType.google
///
/// O Nominatim utiliza somente CEP, cidade e estado.
/// Não envia nome, rua ou número do segurado.
/// ===========================================================

enum GeocodingProviderType {
  nominatim,
  google,
}

class GeocodingProvider {
  // ALTERE AQUI QUANDO QUISER TROCAR O FORNECEDOR.
  static const GeocodingProviderType ativo =
    GeocodingProviderType.nominatim;

  final String googleApiKey;

  GeocodingProvider({
    required this.googleApiKey,
  });

  static DateTime? _ultimaConsulta;

  // Evita chamadas simultâneas dentro desta instância de aplicativo.
  static Future<void> _fila = Future.value();

  Future<GeocodingResult?> buscarCoordenadas({
    required String rua,
    required String numero,
    required String cidade,
    required String estado,
    required String cep,
    String? bairro,
  }) async {
    switch (ativo) {
      case GeocodingProviderType.google:
        return GeocodingService(
          apiKey: googleApiKey,
        ).buscarCoordenadas(
          rua: rua,
          numero: numero,
          cidade: cidade,
          estado: estado,
          cep: cep,
        );

      case GeocodingProviderType.nominatim:
        return _buscarNominatim(
          cidade: cidade,
          estado: estado,
          cep: cep,
        );
    }
  }

  Future<GeocodingResult?> _buscarNominatim({
    required String cidade,
    required String estado,
    required String cep,
  }) async {
    final cepLimpo = cep.replaceAll(RegExp(r'\D'), '');

    if (cepLimpo.length != 8 ||
        cidade.trim().isEmpty ||
        estado.trim().isEmpty) {
      return null;
    }

    try {
      return await _executarNaFila(() async {
        // Nominatim: uma requisição por segundo, no máximo.
        final ultima = _ultimaConsulta;

        if (ultima != null) {
          final decorrido = DateTime.now().difference(ultima);
          const intervalo = Duration(milliseconds: 1100);

          if (decorrido < intervalo) {
            await Future.delayed(intervalo - decorrido);
          }
        }

        final uri = Uri.https(
          'nominatim.openstreetmap.org',
          '/search',
          {
            'format': 'jsonv2',
            'limit': '1',
            'country': 'Brasil',
            'countrycodes': 'br',
            'postalcode': cepLimpo,
            'city': cidade.trim(),
            'state': estado.trim(),
          },
        );

        final headers = <String, String>{
          'Accept': 'application/json',
          'Accept-Language': 'pt-BR',
        };

        // Em aplicativos nativos, identifica o aplicativo.
        // No Flutter Web, o navegador controla o User-Agent
        // e envia o Referer conforme a política do navegador.
        if (!kIsWeb) {
          headers['User-Agent'] = 'BaseTecOS/1.0';
        }

        final response = await http
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 15));

        _ultimaConsulta = DateTime.now();

        if (response.statusCode == 403 ||
            response.statusCode == 429) {
          debugPrint(
            'NOMINATIM: acesso limitado ou bloqueado '
            '(HTTP ${response.statusCode}).',
          );
          return null;
        }

        if (response.statusCode != 200) {
          debugPrint(
            'NOMINATIM: erro HTTP ${response.statusCode}.',
          );
          return null;
        }

        final lista = jsonDecode(response.body);

        if (lista is! List || lista.isEmpty) {
          debugPrint('NOMINATIM: CEP não localizado.');
          return null;
        }

        final primeiro = lista.first;

        final latitude = double.tryParse(
          primeiro['lat']?.toString() ?? '',
        );

        final longitude = double.tryParse(
          primeiro['lon']?.toString() ?? '',
        );

        if (latitude == null || longitude == null) {
          return null;
        }

        debugPrint('NOMINATIM: coordenadas encontradas.');

        return GeocodingResult(
          latitude: latitude,
          longitude: longitude,
        );
      });
    } catch (e) {
      debugPrint('NOMINATIM: falha na consulta: $e');
      return null;
    }
  }

  Future<T> _executarNaFila<T>(
    Future<T> Function() tarefa,
  ) {
    final resultado = Completer<T>();

    _fila = _fila.then((_) async {
      try {
        resultado.complete(await tarefa());
      } catch (e, stack) {
        resultado.completeError(e, stack);
      }
    });

    return resultado.future;
  }
}
