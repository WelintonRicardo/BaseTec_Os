// lib/funcionalidades/nfse/dados/nfse_seguradora_modelos.dart
//
// Modelos da nota de seguradora: OS disponíveis para faturar e o que foi
// escolhido (mão de obra, deslocamento e/ou peças) de cada uma.

class OsFaturavel {
  final int id;
  final String numeroOs;
  final String numeroAssistencia;
  final String nomeSegurado;
  final String seguradora;
  final String status;
  final DateTime? dataAgendada;

  final double maoObra;
  final double deslocamento;
  final double pecas;

  // Já cobrado em OUTRAS notas ativas.
  final double fatMaoObra;
  final double fatDeslocamento;
  final double fatPecas;

  const OsFaturavel({
    required this.id,
    required this.numeroOs,
    required this.numeroAssistencia,
    required this.nomeSegurado,
    required this.seguradora,
    required this.status,
    required this.dataAgendada,
    required this.maoObra,
    required this.deslocamento,
    required this.pecas,
    required this.fatMaoObra,
    required this.fatDeslocamento,
    required this.fatPecas,
  });

  static double _n(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

  static String _t(dynamic v) {
    final s = (v ?? '').toString().trim();

    return s == 'null' ? '' : s;
  }

  factory OsFaturavel.fromMap(Map<String, dynamic> m) {
    return OsFaturavel(
      id: (m['os_id'] as num).toInt(),
      numeroOs: _t(m['numero_os']),
      numeroAssistencia: _t(m['numero_assistencia']),
      nomeSegurado: _t(m['nome_segurado']),
      seguradora: _t(m['seguradora']),
      status: _t(m['status']),
      dataAgendada: DateTime.tryParse(_t(m['data_agendada']))?.toLocal(),
      maoObra: _n(m['valor_mao_obra']),
      deslocamento: _n(m['valor_deslocamento']),
      pecas: _n(m['valor_pecas']),
      fatMaoObra: _n(m['faturado_mao_obra']),
      fatDeslocamento: _n(m['faturado_deslocamento']),
      fatPecas: _n(m['faturado_pecas']),
    );
  }

  String get rotulo => numeroOs.isNotEmpty ? numeroOs : numeroAssistencia;

  bool get concluida =>
      status == 'concluido' || status == 'concluida' || status == 'finalizado';

  bool get maoObraLivre => maoObra > 0 && fatMaoObra <= 0;
  bool get deslocamentoLivre => deslocamento > 0 && fatDeslocamento <= 0;
  bool get pecasLivre => pecas > 0 && fatPecas <= 0;

  bool get algoLivre => maoObraLivre || deslocamentoLivre || pecasLivre;
}

/// O que foi marcado para entrar na nota, por OS.
class EscolhaOs {
  bool maoObra;
  bool deslocamento;
  bool pecas;

  EscolhaOs({
    this.maoObra = false,
    this.deslocamento = false,
    this.pecas = false,
  });

  bool get vazia => !maoObra && !deslocamento && !pecas;

  Map<String, dynamic> toMap(int osId) => {
        'os_id': osId,
        'mao_obra': maoObra,
        'deslocamento': deslocamento,
        'pecas': pecas,
      };

  factory EscolhaOs.fromMap(Map<String, dynamic> m) => EscolhaOs(
        maoObra: m['mao_obra'] == true,
        deslocamento: m['deslocamento'] == true,
        pecas: m['pecas'] == true,
      );

  double valorDe(OsFaturavel o) =>
      (maoObra ? o.maoObra : 0) +
      (deslocamento ? o.deslocamento : 0) +
      (pecas ? o.pecas : 0);
}
