/// Versão para plataformas sem navegador (celular, desktop): não faz nada.
class AvisoPlataforma {
  static Future<void> iniciar() async {}
  static bool get suportado => false;
  static bool get ligado => false;
  static void definirLigado(bool valor) {}
  static bool get liberado => false;
  static String get permissao => 'indisponivel';
  static void ativar() {}
  static void configurar({
    required double volume,
    required double urgente,
    required double tom,
    required bool repetir,
    required int intervalo,
  }) {}
  static bool tocar(String tipo) => false;
  static String? ler(String chave) => null;
  static void guardar(String chave, String valor) {}
  static bool get pushSuportado => false;
  static Future<String?> pushInscrever(String chavePublica) async => null;
  static Future<String?> pushCancelar() async => null;
  static void repetir(bool ligar, String tipo) {}
  static bool alertar(String tipo, String titulo, String corpo) => false;
}
