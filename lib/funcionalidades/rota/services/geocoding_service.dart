class GeocodingResult {
  final double latitude;
  final double longitude;

  /// true quando o ponto é a própria casa/prédio; false quando é só a rua
  /// ou a região do CEP (o gestor ajusta tocando no mapa).
  final bool exato;

  const GeocodingResult({
    required this.latitude,
    required this.longitude,
    this.exato = true,
  });
}
