
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'geocoding_service.dart';

/// ===========================================================
/// PROVEDOR DE GEOLOCALIZAÇÃO DA BASETEC
///
/// Fornecedor atual: Nominatim (OpenStreetMap).
///
/// Busca por CEP: envia só CEP, cidade e estado.
/// Busca do endereço exato (para mostrar o ponto no mapa da OS): envia
/// também rua e número. Nunca envia o nome do cliente.
/// Para desligar a busca exata, mude [buscarEnderecoExatoAtivo] para false.
/// ===========================================================

class GeocodingProvider {
  GeocodingProvider();

  /// Liga/desliga o envio de rua e número ao serviço de mapas.
  static const bool buscarEnderecoExatoAtivo = true;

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
    return _buscarNominatim(
      cidade: cidade,
      estado: estado,
      cep: cep,
    );
  }

  /// Google Geocoding pela Edge Function `geocodificar` (chave só no Supabase;
  /// a função tem cache por endereço e limite diário contra custo inesperado).
  /// Devolve null se a função não estiver publicada, sem chave ou sem saldo.
  Future<GeocodingResult?> _buscarGoogle({
    required String rua,
    required String numero,
    required String cidade,
    required String estado,
    required String cep,
    String? bairro,
  }) async {
    try {
      final resposta = await Supabase.instance.client.functions
          .invoke(
            'geocodificar',
            body: {
              'rua': rua.trim(),
              'numero': numero.trim(),
              'bairro': (bairro ?? '').trim(),
              'cidade': cidade.trim(),
              'estado': estado.trim(),
              'cep': cep,
            },
          )
          .timeout(const Duration(seconds: 10));

      final dados = resposta.data;

      if (dados is! Map || dados['encontrado'] != true) return null;

      final lat = dados['latitude'];
      final lng = dados['longitude'];

      if (lat is! num || lng is! num) return null;

      debugPrint(
        'GEOCODIFICAÇÃO: ${dados['fonte']} · precisão ${dados['precisao']}',
      );

      return GeocodingResult(
        latitude: lat.toDouble(),
        longitude: lng.toDouble(),
        exato: dados['exato'] == true,
      );
    } catch (e) {
      debugPrint('GEOCODIFICAÇÃO (Google) indisponível, usando o mapa livre: $e');
      return null;
    }
  }

  /// Procura o endereço completo (rua e número). Se não achar, cai para a
  /// busca por CEP e marca o resultado como aproximado.
  Future<GeocodingResult?> buscarEnderecoExato({
    required String rua,
    required String numero,
    required String cidade,
    required String estado,
    required String cep,
    String? bairro,
  }) async {
    GeocodingResult? doGoogle;

    if (rua.trim().length >= 3 &&
        cidade.trim().isNotEmpty &&
        estado.trim().isNotEmpty) {
      doGoogle = await _buscarGoogle(
        rua: rua,
        numero: numero,
        cidade: cidade,
        estado: estado,
        cep: cep,
        bairro: bairro,
      );

      if (doGoogle != null && doGoogle.exato) return doGoogle;
    }

    if (buscarEnderecoExatoAtivo &&
        rua.trim().length >= 3 &&
        cidade.trim().isNotEmpty &&
        estado.trim().isNotEmpty) {
      try {
        final achou = await _executarNaFila(() async {
          await _respeitarIntervalo();

          final temNumero = RegExp(r'\d').hasMatch(numero);

          final uri = Uri.https(
            'nominatim.openstreetmap.org',
            '/search',
            {
              'format': 'jsonv2',
              'limit': '1',
              'countrycodes': 'br',
              'country': 'Brasil',
              'street': temNumero
                  ? '${numero.trim()} ${rua.trim()}'
                  : rua.trim(),
              'city': cidade.trim(),
              'state': estado.trim(),
            },
          );

          final response = await http
              .get(uri, headers: _cabecalhos())
              .timeout(const Duration(seconds: 15));

          _ultimaConsulta = DateTime.now();

          if (response.statusCode != 200) {
            debugPrint('NOMINATIM: erro HTTP ${response.statusCode}.');
            return null;
          }

          final lista = jsonDecode(response.body);

          if (lista is! List || lista.isEmpty) {
            return null;
          }

          final primeiro = lista.first;

          final lat = double.tryParse(primeiro['lat']?.toString() ?? '');
          final lon = double.tryParse(primeiro['lon']?.toString() ?? '');

          if (lat == null || lon == null) {
            return null;
          }

          final categoria = primeiro['category']?.toString() ?? '';
          final tipo = primeiro['type']?.toString() ?? '';

          // Casa ou prédio = ponto exato. Rua = aproximado.
          final exato = temNumero &&
              (tipo == 'house' ||
                  tipo == 'building' ||
                  categoria == 'building' ||
                  categoria == 'place' && tipo == 'house');

          return GeocodingResult(
            latitude: lat,
            longitude: lon,
            exato: exato,
          );
        });

        if (achou != null && (achou.exato || doGoogle == null)) {
          return achou;
        }
      } catch (e) {
        debugPrint('NOMINATIM: falha na busca exata: $e');
      }
    }

    // Ponto da rua achado pelo Google vale mais que o centro do CEP.
    if (doGoogle != null) return doGoogle;

    final porCep = await _buscarNominatim(
      cidade: cidade,
      estado: estado,
      cep: cep,
    );

    if (porCep == null) {
      return null;
    }

    return GeocodingResult(
      latitude: porCep.latitude,
      longitude: porCep.longitude,
      exato: false,
    );
  }

  Map<String, String> _cabecalhos() {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Accept-Language': 'pt-BR',
    };

    if (!kIsWeb) {
      headers['User-Agent'] = 'BaseTecOS/1.0';
    }

    return headers;
  }

  /// Nominatim: no máximo uma requisição por segundo.
  Future<void> _respeitarIntervalo() async {
    final ultima = _ultimaConsulta;

    if (ultima != null) {
      final decorrido = DateTime.now().difference(ultima);
      const intervalo = Duration(milliseconds: 1100);

      if (decorrido < intervalo) {
        await Future.delayed(intervalo - decorrido);
      }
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
