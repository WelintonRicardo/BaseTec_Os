import 'package:supabase_flutter/supabase_flutter.dart';

/// Gera links curtos para arquivos privados do atendimento.
/// Os registros antigos guardam URLs públicas; os novos guardam o caminho
/// do objeto. Ambos são aceitos para uma migração sem quebra de dados.
class EvidenciasStorageService {
  static const bucket = 'execucoes-os';
  static final _storage = Supabase.instance.client.storage.from(bucket);

  static Future<String?> urlAssinada(dynamic referencia, {int segundos = 300}) async {
    final valor = referencia?.toString().trim() ?? '';
    if (valor.isEmpty || valor == 'null') return null;

    final caminho = _caminhoDoObjeto(valor);
    if (caminho == null) return valor;

    return _storage.createSignedUrl(caminho, segundos);
  }

  static String? _caminhoDoObjeto(String valor) {
    if (!valor.startsWith('http://') && !valor.startsWith('https://')) {
      return valor.replaceFirst(RegExp(r'^/+'), '');
    }

    final uri = Uri.tryParse(valor);
    if (uri == null) return null;
    final partes = uri.pathSegments;
    final bucketIndex = partes.indexOf(bucket);
    if (bucketIndex < 0 || bucketIndex + 1 >= partes.length) return null;
    return partes.skip(bucketIndex + 1).join('/');
  }
}
