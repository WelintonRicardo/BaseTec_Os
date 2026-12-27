// lib/funcionalidades/nfse/dados/nfse_xml.dart
//
// Lê o XML de uma NFS-e do padrão nacional (baixado do Emissor Nacional) e
// extrai o que o sistema precisa para registrar a emissão.
//
// Sem dependências: procura as tags pelo nome local, ignorando prefixo e
// namespace, então tolera pequenas variações do leiaute.

class NfseXmlLida {
  final String chave; // 50 dígitos (atributo Id de infNFSe, sem o "NFS")
  final String numero; // nNFSe
  final DateTime? dataEmissao;
  final double? valorServico;
  final String prestadorCnpj;
  final String tomadorDocumento;
  final String tomadorNome;

  const NfseXmlLida({
    required this.chave,
    required this.numero,
    this.dataEmissao,
    this.valorServico,
    this.prestadorCnpj = '',
    this.tomadorDocumento = '',
    this.tomadorNome = '',
  });
}

class NfseXml {
  NfseXml._();

  /// Retorna null se o texto não parece uma NFS-e (sem chave e sem número).
  static NfseXmlLida? ler(String xml) {
    final texto = xml.trim();

    if (texto.isEmpty || !texto.contains('<')) return null;

    final chave = _chave(texto);

    final numero = _valorTag(texto, 'nNFSe') ?? '';

    if (chave.isEmpty && numero.isEmpty) return null;

    final emit = _bloco(texto, 'emit');
    final toma = _bloco(texto, 'toma');

    return NfseXmlLida(
      chave: chave,
      numero: numero,
      dataEmissao: _data(_valorTag(texto, 'dhEmi') ?? _valorTag(texto, 'dhProc')),
      valorServico: _numero(_valorTag(_bloco(texto, 'vServPrest') ?? texto, 'vServ')),
      prestadorCnpj: _digitos(_valorTag(emit ?? '', 'CNPJ') ?? ''),
      tomadorDocumento: _digitos(
        _valorTag(toma ?? '', 'CNPJ') ?? _valorTag(toma ?? '', 'CPF') ?? '',
      ),
      tomadorNome: _valorTag(toma ?? '', 'xNome') ?? '',
    );
  }

  // ----------------------------------------------------------

  static String _chave(String xml) {
    final r = RegExp(
      r'<(?:\w+:)?infNFSe\b[^>]*\bId\s*=\s*"(?:NFS)?(\d{40,60})"',
      caseSensitive: false,
    ).firstMatch(xml);

    return r?.group(1) ?? '';
  }

  /// Conteúdo interno do primeiro bloco <tag ...>...</tag>.
  static String? _bloco(String xml, String tag) {
    final r = RegExp(
      '<(?:\\w+:)?$tag\\b[^>]*>(.*?)</(?:\\w+:)?$tag>',
      dotAll: true,
    ).firstMatch(xml);

    return r?.group(1);
  }

  /// Texto da primeira tag simples <tag>valor</tag>.
  static String? _valorTag(String? xml, String tag) {
    if (xml == null) return null;

    final r = RegExp(
      '<(?:\\w+:)?$tag\\b[^>]*>\\s*([^<]*?)\\s*</(?:\\w+:)?$tag>',
    ).firstMatch(xml);

    final v = r?.group(1)?.trim();

    return (v == null || v.isEmpty) ? null : v;
  }

  static String _digitos(String s) => s.replaceAll(RegExp(r'\D'), '');

  static DateTime? _data(String? s) {
    if (s == null) return null;

    final d = DateTime.tryParse(s);

    return d?.toLocal();
  }

  static double? _numero(String? s) {
    if (s == null) return null;

    return double.tryParse(s.replaceAll(',', '.'));
  }
}
