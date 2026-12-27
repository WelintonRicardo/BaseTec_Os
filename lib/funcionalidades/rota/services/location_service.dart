
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../repository/geocoding_cache_repository.dart';
import 'geocoding_provider.dart';
import 'geocoding_service.dart';

class LocationService {
  late final GeocodingCacheRepository _cache;
  late final GeocodingProvider _provider;

  LocationService() {
    _cache = GeocodingCacheRepository(
      Supabase.instance.client,
    );

    _provider = GeocodingProvider();
  }

  /// Usada pela tela de nova OS: procura o ponto da casa (rua e número).
  /// Não usa o cache antigo (ele guarda pontos aproximados do CEP).
  /// Se só achar a rua ou o CEP, devolve com exato = false.
  Future<GeocodingResult?> obterCoordenadasExatas({
    required String rua,
    required String numero,
    required String cidade,
    required String estado,
    required String cep,
    String? bairro,
  }) {
    return _provider.buscarEnderecoExato(
      rua: rua,
      numero: numero,
      cidade: cidade,
      estado: estado,
      cep: cep.replaceAll(RegExp(r'\D'), ''),
      bairro: bairro,
    );
  }

  Future<GeocodingResult?> obterCoordenadas({
    required String rua,
    required String numero,
    required String cidade,
    required String estado,
    required String cep,
    String? bairro,
  }) async {
    final cepLimpo = cep.replaceAll(RegExp(r'\D'), '');

    // Com rua e cidade, procura o ENDEREÇO (Google -> mapa livre -> CEP).
    // O cache por CEP abaixo dava o mesmo ponto (centro da cidade) a todos
    // os endereços do CEP e distorcia o km das rotas.
    if (rua.trim().length >= 3 &&
        cidade.trim().isNotEmpty &&
        estado.trim().isNotEmpty) {
      final endereco = await _provider.buscarEnderecoExato(
        rua: rua,
        numero: numero,
        cidade: cidade,
        estado: estado,
        cep: cepLimpo,
        bairro: bairro,
      );

      if (endereco != null) return endereco;
    }

    // 1. Verifica o cache pelo CEP.
    if (cepLimpo.isNotEmpty) {
      try {
        final cacheCep = await _cache.buscarPorCep(cepLimpo);

        if (cacheCep != null) {
          debugPrint(
            'LOCATION: Coordenadas encontradas no cache do CEP.',
          );
          return cacheCep;
        }
      } catch (e) {
        debugPrint('LOCATION: Erro consultando cache do CEP: $e');
      }
    }

    // 2. Verifica o cache pelo endereço completo.
    try {
      final cacheEndereco = await _cache.buscarEndereco(
        cidade: cidade,
        estado: estado,
        rua: rua,
        numero: numero,
      );

      if (cacheEndereco != null) {
        debugPrint(
          'LOCATION: Coordenadas encontradas no cache do endereço.',
        );
        return cacheEndereco;
      }
    } catch (e) {
      debugPrint('LOCATION: Erro consultando cache do endereço: $e');
    }

    // 3. Consulta o fornecedor selecionado.
    final resultado = await _provider.buscarCoordenadas(
      rua: rua,
      numero: numero,
      cidade: cidade,
      estado: estado,
      cep: cepLimpo,
      bairro: bairro,
    );

    if (resultado == null) {
      debugPrint('LOCATION: Não foi possível obter coordenadas.');
      return null;
    }

    // 4. Salva o resultado no cache para evitar nova consulta.
    if (cepLimpo.length == 8) {
      try {
        await _cache.salvar(
          cep: cepLimpo,
          estado: estado,
          cidade: cidade,
          bairro: bairro ?? '',
          rua: rua,
          numero: numero,
          latitude: resultado.latitude,
          longitude: resultado.longitude,
        );
      } catch (e) {
        debugPrint('LOCATION: Erro salvando cache: $e');
      }
    }

    debugPrint(
      'LOCATION: Coordenadas obtidas pelo provedor ativo.',
    );

    return resultado;
  }
}
