/// Situação da oferta de lançamento (primeiros assinantes pagam menos).
/// Vem do banco (RPC vagas_lancamento); se a leitura falhar, fica inativa.
class Lancamento {
  final bool ativo;
  final int limite;
  final int ocupadas;
  final int restantes;

  /// Preço que cada plano terá depois das vagas, por código do plano.
  final Map<String, double> precosDepois;

  const Lancamento({
    required this.ativo,
    required this.limite,
    required this.ocupadas,
    required this.restantes,
    required this.precosDepois,
  });

  static const inativo = Lancamento(
    ativo: false,
    limite: 0,
    ocupadas: 0,
    restantes: 0,
    precosDepois: {},
  );

  factory Lancamento.fromMap(Map<String, dynamic> mapa) {
    if (mapa['ativo'] != true) return inativo;

    final precos = <String, double>{};
    final bruto = mapa['precos_depois'];

    if (bruto is Map) {
      bruto.forEach((k, v) {
        final n = v is num ? v.toDouble() : double.tryParse('$v');
        if (n != null) precos['$k'] = n;
      });
    }

    return Lancamento(
      ativo: true,
      limite: (mapa['limite'] as num?)?.toInt() ?? 0,
      ocupadas: (mapa['ocupadas'] as num?)?.toInt() ?? 0,
      restantes: (mapa['restantes'] as num?)?.toInt() ?? 0,
      precosDepois: precos,
    );
  }

  /// Só mostra a oferta enquanto ainda há vaga.
  bool get emPromocao => ativo && restantes > 0;

  double? precoDepois(String codigoPlano) => precosDepois[codigoPlano];

  String get textoVagas {
    if (restantes == 1) return 'Resta apenas 1 vaga';
    return 'Restam $restantes de $limite vagas';
  }
}
