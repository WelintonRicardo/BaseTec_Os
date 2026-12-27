// lib/funcionalidades/cliente_ausente/dominio/modelos/cliente_ausente_model.dart

/// Por que a visita não virou atendimento.
enum MotivoVisita {
  ausente('ausente', 'Cliente ausente', 'CLIENTE AUSENTE'),
  naoLocalizada(
    'nao_localizada',
    'Residência não localizada',
    'RESIDÊNCIA NÃO LOCALIZADA',
  );

  const MotivoVisita(this.codigo, this.rotulo, this.caixaAlta);

  final String codigo;
  final String rotulo;
  final String caixaAlta;

  static MotivoVisita de(dynamic v) => values.firstWhere(
        (m) => m.codigo == v?.toString(),
        orElse: () => MotivoVisita.ausente,
      );
}

/// Uma tentativa de falar com o cliente ou de achar o endereço.
class TentativaContato {
  const TentativaContato({
    required this.tipo,
    required this.resultado,
    required this.hora,
  });

  final String tipo;
  final String resultado;

  /// "HH:mm"
  final String hora;

  Map<String, dynamic> toMap() => {
        'tipo': tipo,
        'resultado': resultado,
        'hora': hora,
      };

  static TentativaContato fromMap(Map<String, dynamic> m) => TentativaContato(
        tipo: (m['tipo'] ?? '').toString(),
        resultado: (m['resultado'] ?? '').toString(),
        hora: (m['hora'] ?? '').toString(),
      );

  static List<TentativaContato> lista(dynamic v) => v is List
      ? [
          for (final e in v)
            if (e is Map) fromMap(Map<String, dynamic>.from(e)),
        ]
      : const [];
}

class ClienteAusenteModel {
  final String ordemServicoId;
  final String tecnicoId;
  final String observacoes;

  final MotivoVisita motivo;

  /// Situação encontrada no local (lista fixa, depende do motivo).
  final String situacaoLocal;

  /// Quanto tempo o técnico esperou no local, em minutos.
  final int? esperaMin;

  /// Só para "residência não localizada": endereço certo, se o cliente passou.
  final String enderecoCorreto;

  final List<TentativaContato> tentativas;

  // Compatibilidade com o formato antigo (duas tentativas).
  final String? contato1;
  final String? resultadoContato1;
  final String? contato2;
  final String? resultadoContato2;

  /// Foto 1: o técnico no local (porta, portão, interfone, placa).
  final String? fotoUrl;

  /// Foto 2: a casa (fachada).
  final String? fotoCasaUrl;

  final double? latitude;
  final double? longitude;
  final double? precisaoGps;

  final String? empresaNome;
  final String? empresaLogoUrl;

  final String? pdfUrl;
  final String? linkPublico;

  /// Quando a visita começou (tela aberta).
  final DateTime? chegadaEm;

  /// Quando o registro foi enviado.
  final DateTime dataRegistro;

  const ClienteAusenteModel({
    required this.ordemServicoId,
    required this.tecnicoId,
    required this.observacoes,
    required this.dataRegistro,
    this.motivo = MotivoVisita.ausente,
    this.situacaoLocal = '',
    this.esperaMin,
    this.enderecoCorreto = '',
    this.tentativas = const [],
    this.contato1,
    this.resultadoContato1,
    this.contato2,
    this.resultadoContato2,
    this.fotoUrl,
    this.fotoCasaUrl,
    this.latitude,
    this.longitude,
    this.precisaoGps,
    this.empresaNome,
    this.empresaLogoUrl,
    this.pdfUrl,
    this.linkPublico,
    this.chegadaEm,
  });

  bool get temGps => latitude != null && longitude != null;

  Map<String, dynamic> toMap() {
    final t1 = tentativas.isNotEmpty ? tentativas[0] : null;
    final t2 = tentativas.length > 1 ? tentativas[1] : null;

    return {
      'ordem_servico_id': ordemServicoId,
      'tecnico_id': tecnicoId,
      'observacoes': observacoes,
      'motivo': motivo.codigo,
      'situacao_local': situacaoLocal,
      'espera_min': esperaMin,
      'endereco_correto': enderecoCorreto,
      'tentativas': [for (final t in tentativas) t.toMap()],
      // Colunas antigas continuam preenchidas (relatórios que já leem delas).
      'contato_1': t1?.tipo ?? contato1,
      'resultado_contato_1': t1?.resultado ?? resultadoContato1,
      'contato_2': t2?.tipo ?? contato2,
      'resultado_contato_2': t2?.resultado ?? resultadoContato2,
      'foto_url': fotoUrl,
      'foto_casa_url': fotoCasaUrl,
      'latitude': latitude,
      'longitude': longitude,
      'precisao_gps': precisaoGps,
      'empresa_nome': empresaNome,
      'empresa_logo_url': empresaLogoUrl,
      'pdf_url': pdfUrl,
      'link_publico': linkPublico,
      'chegada_em': chegadaEm?.toUtc().toIso8601String(),
      'criado_em': dataRegistro.toUtc().toIso8601String(),
    };
  }

  factory ClienteAusenteModel.fromMap(Map<String, dynamic> map) {
    double? d(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v');
    DateTime? dt(dynamic v) => DateTime.tryParse('${v ?? ''}')?.toLocal();

    var tentativas = TentativaContato.lista(map['tentativas']);

    // Registros antigos só têm as duas colunas de contato.
    if (tentativas.isEmpty) {
      tentativas = [
        if ((map['contato_1'] ?? '').toString().isNotEmpty)
          TentativaContato(
            tipo: map['contato_1'].toString(),
            resultado: (map['resultado_contato_1'] ?? '').toString(),
            hora: '',
          ),
        if ((map['contato_2'] ?? '').toString().isNotEmpty)
          TentativaContato(
            tipo: map['contato_2'].toString(),
            resultado: (map['resultado_contato_2'] ?? '').toString(),
            hora: '',
          ),
      ];
    }

    return ClienteAusenteModel(
      ordemServicoId: (map['ordem_servico_id'] ?? '').toString(),
      tecnicoId: (map['tecnico_id'] ?? '').toString(),
      observacoes: (map['observacoes'] ?? '').toString(),
      motivo: MotivoVisita.de(map['motivo']),
      situacaoLocal: (map['situacao_local'] ?? '').toString(),
      esperaMin: map['espera_min'] is num
          ? (map['espera_min'] as num).toInt()
          : int.tryParse('${map['espera_min'] ?? ''}'),
      enderecoCorreto: (map['endereco_correto'] ?? '').toString(),
      tentativas: tentativas,
      contato1: map['contato_1']?.toString(),
      resultadoContato1: map['resultado_contato_1']?.toString(),
      contato2: map['contato_2']?.toString(),
      resultadoContato2: map['resultado_contato_2']?.toString(),
      fotoUrl: map['foto_url']?.toString(),
      fotoCasaUrl: map['foto_casa_url']?.toString(),
      latitude: d(map['latitude']),
      longitude: d(map['longitude']),
      precisaoGps: d(map['precisao_gps']),
      empresaNome: map['empresa_nome']?.toString(),
      empresaLogoUrl: map['empresa_logo_url']?.toString(),
      pdfUrl: map['pdf_url']?.toString(),
      linkPublico: map['link_publico']?.toString(),
      chegadaEm: dt(map['chegada_em']),
      dataRegistro: dt(map['criado_em']) ?? DateTime.now(),
    );
  }
}
