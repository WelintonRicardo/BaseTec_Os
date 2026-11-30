import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/geocoding_service.dart';

class GeocodingCacheRepository {
  final SupabaseClient client;

  GeocodingCacheRepository(this.client);

  Future<GeocodingResult?> buscarPorCep(String cep) async {
    if (cep.trim().isEmpty) {
      return null;
    }

    final response = await client
        .from('enderecos_geocodificados')
        .select()
        .eq('cep', cep)
        .limit(1);

    if (response.isEmpty) {
      return null;
    }

    return GeocodingResult(
      latitude: (response.first['latitude'] as num).toDouble(),
      longitude: (response.first['longitude'] as num).toDouble(),
    );
  }

  Future<GeocodingResult?> buscarEndereco({
    required String cidade,
    required String estado,
    required String rua,
    required String numero,
  }) async {
    final response = await client
        .from('enderecos_geocodificados')
        .select()
        .eq('cidade', cidade)
        .eq('estado', estado)
        .eq('rua', rua)
        .eq('numero', numero)
        .limit(1);

    if (response.isEmpty) {
      return null;
    }

    return GeocodingResult(
      latitude: (response.first['latitude'] as num).toDouble(),
      longitude: (response.first['longitude'] as num).toDouble(),
    );
  }

  Future<void> salvar({
  required String cep,
  required String estado,
  required String cidade,
  required String bairro,
  required String rua,
  required String numero,
  required double latitude,
  required double longitude,
}) async {
  final existente = await client
      .from('enderecos_geocodificados')
      .select('id')
      .eq('cep', cep)
      .eq('cidade', cidade)
      .eq('estado', estado)
      .eq('rua', rua)
      .eq('numero', numero)
      .limit(1);

  if (existente.isNotEmpty) {
    return;
  }

  await client.from('enderecos_geocodificados').insert({
    'cep': cep,
    'estado': estado,
    'cidade': cidade,
    'bairro': bairro,
    'rua': rua,
    'numero': numero,
    'latitude': latitude,
    'longitude': longitude,
  });
}
}