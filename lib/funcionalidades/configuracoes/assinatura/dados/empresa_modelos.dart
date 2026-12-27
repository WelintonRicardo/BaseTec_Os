import 'validadores_empresa.dart';

// =========================================================
// AUXILIARES
// =========================================================

DateTime? _paraData(dynamic valor) {
  if (valor == null) return null;

  return DateTime.tryParse(valor.toString())?.toLocal();
}

int? _paraInt(dynamic valor) {
  if (valor is num) return valor.toInt();

  return int.tryParse(valor?.toString() ?? '');
}

String? _textoOuNulo(dynamic valor) {
  final texto = valor?.toString().trim();

  return (texto == null || texto.isEmpty) ? null : texto;
}

/// dd/MM/aaaa
String formatarData(DateTime? data) {
  if (data == null) return '--';

  final dia = data.day.toString().padLeft(2, '0');
  final mes = data.month.toString().padLeft(2, '0');

  return '$dia/$mes/${data.year}';
}

// =========================================================
// DADOS CADASTRAIS DA EMPRESA (tabela empresas)
// =========================================================

class DadosEmpresa {
  final String id;
  final Map<String, dynamic> _valores;

  DadosEmpresa._(this.id, this._valores);

  factory DadosEmpresa.fromMap(Map<String, dynamic> mapa) {
    return DadosEmpresa._(
      mapa['id'].toString(),
      Map<String, dynamic>.from(mapa),
    );
  }

  /// Valor de uma coluna como texto (vazio quando não existe).
  String texto(String coluna) => _textoOuNulo(_valores[coluna]) ?? '';

  String? get logoUrl => _textoOuNulo(_valores['logo_url']);

  /// 'cnpj' ou 'cpf'. Se o documento já está salvo, a quantidade de
  /// dígitos manda; senão vale o tipo gravado.
  String get tipoDocumento {
    final digitos = somenteDigitos(texto('documento'));

    if (digitos.length == 11) return 'cpf';
    if (digitos.length == 14) return 'cnpj';

    return texto('tipo_documento') == 'cpf' ? 'cpf' : 'cnpj';
  }
}

// =========================================================
// ASSINATURA DA PRÓPRIA EMPRESA (função obter_minha_assinatura)
// =========================================================

class InfoAssinatura {
  final String? planoCodigo;
  final String? planoNome;
  final String status;
  final bool acessoIlimitado;
  final DateTime? testeInicio;
  final DateTime? testeFim;
  final int? diasRestantesTeste;
  final bool testeExpirado;
  final DateTime? cicloFim;

  /// Plano anual (paga 10 meses, usa 12) e quando termina o ano.
  final bool anual;
  final DateTime? anualFim;
  final int? limiteOs;
  final int? tecnicosIncluidos;
  final int tecnicosAdicionais;
  final int tecnicosCadastrados;

  /// Cancelamento pedido: o acesso vale até esta data.
  final DateTime? cancelaEm;

  /// Mudança de plano/técnicos que só vale na renovação (plano_nome,
  /// plano_codigo, tecnicos_adicionais) ou null.
  final Map<String, dynamic>? mudancaAgendada;

  const InfoAssinatura({
    required this.planoCodigo,
    required this.planoNome,
    required this.status,
    required this.acessoIlimitado,
    required this.testeInicio,
    required this.testeFim,
    required this.diasRestantesTeste,
    required this.testeExpirado,
    required this.cicloFim,
    this.anual = false,
    this.anualFim,
    required this.limiteOs,
    required this.tecnicosIncluidos,
    required this.tecnicosAdicionais,
    required this.tecnicosCadastrados,
    this.cancelaEm,
    this.mudancaAgendada,
  });

  factory InfoAssinatura.fromMap(Map<String, dynamic> mapa) {
    return InfoAssinatura(
      planoCodigo: _textoOuNulo(mapa['plano_codigo']),
      planoNome: _textoOuNulo(mapa['plano_nome']),
      status: (mapa['status'] ?? '').toString(),
      acessoIlimitado: mapa['acesso_ilimitado'] == true,
      testeInicio: _paraData(mapa['teste_inicio']),
      testeFim: _paraData(mapa['teste_fim']),
      diasRestantesTeste: _paraInt(mapa['dias_restantes_teste']),
      testeExpirado: mapa['teste_expirado'] == true,
      cicloFim: _paraData(mapa['ciclo_fim']),
      anual: mapa['periodicidade'] == 'anual',
      anualFim: _paraData(mapa['anual_fim']),
      limiteOs: _paraInt(mapa['limite_os']),
      tecnicosIncluidos: _paraInt(mapa['tecnicos_incluidos']),
      tecnicosAdicionais: _paraInt(mapa['tecnicos_adicionais']) ?? 0,
      tecnicosCadastrados: _paraInt(mapa['tecnicos_cadastrados']) ?? 0,
      cancelaEm: _paraData(mapa['cancela_em']),
      mudancaAgendada: mapa['mudanca_agendada'] is Map
          ? Map<String, dynamic>.from(mapa['mudanca_agendada'] as Map)
          : null,
    );
  }

  /// Assinatura cancelada, ainda dentro do período já pago.
  bool get cancelamentoAgendado =>
      cancelaEm != null && cancelaEm!.isAfter(DateTime.now());

  bool get emTeste => status == 'em_teste';

  /// Duração total do teste em dias (normalmente 30).
  int get totalDiasTeste {
    final inicio = testeInicio;
    final fim = testeFim;

    if (inicio != null && fim != null) {
      final dias = fim.difference(inicio).inDays;

      if (dias > 0) return dias;
    }

    return 30;
  }

  /// Teste em andamento com 7 dias ou menos restantes.
  bool get testeAcabando {
    final dias = diasRestantesTeste;

    return emTeste && !testeExpirado && dias != null && dias <= 7;
  }

  String get statusTexto => rotuloStatusAssinatura(status);
}

// =========================================================
// RESUMO DE UMA EMPRESA NO PAINEL DA PLATAFORMA
// =========================================================

class ResumoEmpresa {
  final String empresaId;
  final String nome;
  final String? nomeFantasia;
  final String? documento;
  final String? email;
  final String? telefone;
  final String? cidade;
  final String? estado;
  final DateTime? cadastradaEm;
  final bool empresaAtiva;
  final String? planoCodigo;
  final String? planoNome;
  final String status;
  final bool acessoIlimitado;
  final DateTime? testeFim;
  final int? diasRestantesTeste;
  final bool testeExpirado;
  final int tecnicos;
  final int totalOs;
  final int os30Dias;
  final DateTime? ultimaOsEm;

  const ResumoEmpresa({
    required this.empresaId,
    required this.nome,
    required this.nomeFantasia,
    required this.documento,
    required this.email,
    required this.telefone,
    required this.cidade,
    required this.estado,
    required this.cadastradaEm,
    required this.empresaAtiva,
    required this.planoCodigo,
    required this.planoNome,
    required this.status,
    required this.acessoIlimitado,
    required this.testeFim,
    required this.diasRestantesTeste,
    required this.testeExpirado,
    required this.tecnicos,
    required this.totalOs,
    required this.os30Dias,
    required this.ultimaOsEm,
  });

  factory ResumoEmpresa.fromMap(Map<String, dynamic> mapa) {
    return ResumoEmpresa(
      empresaId: (mapa['empresa_id'] ?? '').toString(),
      nome: (mapa['nome'] ?? '').toString(),
      nomeFantasia: _textoOuNulo(mapa['nome_fantasia']),
      documento: _textoOuNulo(mapa['documento']),
      email: _textoOuNulo(mapa['email']),
      telefone: _textoOuNulo(mapa['telefone']),
      cidade: _textoOuNulo(mapa['cidade']),
      estado: _textoOuNulo(mapa['estado']),
      cadastradaEm: _paraData(mapa['cadastrada_em']),
      empresaAtiva: mapa['empresa_ativa'] != false,
      planoCodigo: _textoOuNulo(mapa['plano_codigo']),
      planoNome: _textoOuNulo(mapa['plano_nome']),
      status: (mapa['status'] ?? 'sem_assinatura').toString(),
      acessoIlimitado: mapa['acesso_ilimitado'] == true,
      testeFim: _paraData(mapa['teste_fim']),
      diasRestantesTeste: _paraInt(mapa['dias_restantes_teste']),
      testeExpirado: mapa['teste_expirado'] == true,
      tecnicos: _paraInt(mapa['tecnicos']) ?? 0,
      totalOs: _paraInt(mapa['total_os']) ?? 0,
      os30Dias: _paraInt(mapa['os_30_dias']) ?? 0,
      ultimaOsEm: _paraData(mapa['ultima_os_em']),
    );
  }

  String get nomeExibicao => nomeFantasia ?? nome;

  /// Situação usada nos filtros e nas cores do painel:
  /// ilimitada, teste_expirado, em_teste, ativa, inadimplente,
  /// cancelada, expirada ou sem_assinatura.
  String get situacao {
    if (acessoIlimitado) return 'ilimitada';
    if (status == 'em_teste' && testeExpirado) return 'teste_expirado';

    return status;
  }

  bool get testeVencendo {
    final dias = diasRestantesTeste;

    return situacao == 'em_teste' && dias != null && dias <= 7;
  }

  String get situacaoTexto => rotuloStatusAssinatura(situacao);
}

String rotuloStatusAssinatura(String status) {
  switch (status) {
    case 'em_teste':
      return 'Em teste';
    case 'teste_expirado':
      return 'Teste expirado';
    case 'ativa':
      return 'Ativa';
    case 'inadimplente':
      return 'Inadimplente';
    case 'cancelada':
      return 'Cancelada';
    case 'expirada':
      return 'Expirada';
    case 'ilimitada':
      return 'Acesso ilimitado';
    default:
      return 'Sem assinatura';
  }
}