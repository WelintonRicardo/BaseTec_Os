// lib/funcionalidades/nfse/dados/nfse_modelos.dart
//
// Modelos, formatadores e validadores da NFS-e (Nota Fiscal de Serviços).

import 'package:flutter/material.dart';

import '../../../compartilhado/tema_cores.dart';

// ============================================================
// STATUS DA NOTA
// ============================================================

enum NfseStatus { rascunho, pronta, enviando, emitida, rejeitada, cancelada }

NfseStatus nfseStatusDe(String? valor) {
  for (final s in NfseStatus.values) {
    if (s.name == valor) return s;
  }

  return NfseStatus.rascunho;
}

extension NfseStatusX on NfseStatus {
  String get rotulo {
    switch (this) {
      case NfseStatus.rascunho:
        return 'Rascunho';
      case NfseStatus.pronta:
        return 'Pronta para emitir';
      case NfseStatus.enviando:
        return 'Enviando';
      case NfseStatus.emitida:
        return 'Emitida';
      case NfseStatus.rejeitada:
        return 'Rejeitada';
      case NfseStatus.cancelada:
        return 'Cancelada';
    }
  }

  String get rotuloCurto {
    switch (this) {
      case NfseStatus.pronta:
        return 'Pronta';
      default:
        return rotulo;
    }
  }

  Color get cor {
    switch (this) {
      case NfseStatus.rascunho:
        return AppCores.textoSecundario;
      case NfseStatus.pronta:
        return AppCores.alerta;
      case NfseStatus.enviando:
        return AppCores.graficoAzul;
      case NfseStatus.emitida:
        return AppCores.receita;
      case NfseStatus.rejeitada:
        return AppCores.despesa;
      case NfseStatus.cancelada:
        return AppCores.textoCinza;
    }
  }

  IconData get icone {
    switch (this) {
      case NfseStatus.rascunho:
        return Icons.edit_note_rounded;
      case NfseStatus.pronta:
        return Icons.outbox_rounded;
      case NfseStatus.enviando:
        return Icons.sync_rounded;
      case NfseStatus.emitida:
        return Icons.check_circle_outline_rounded;
      case NfseStatus.rejeitada:
        return Icons.error_outline_rounded;
      case NfseStatus.cancelada:
        return Icons.block_rounded;
    }
  }
}

// ============================================================
// FORMATADORES
// ============================================================

class NfseFmt {
  static String moeda(num? valor) {
    final v = (valor ?? 0).toDouble();
    final negativo = v < 0;
    final centavos = (v.abs() * 100).round();
    final inteiro = (centavos ~/ 100).toString();
    final dec = (centavos % 100).toString().padLeft(2, '0');

    final buf = StringBuffer();

    for (var i = 0; i < inteiro.length; i++) {
      if (i > 0 && (inteiro.length - i) % 3 == 0) buf.write('.');
      buf.write(inteiro[i]);
    }

    return '${negativo ? '-' : ''}R\$ $buf,$dec';
  }

  static String data(DateTime? d) {
    if (d == null) return '—';

    final l = d.toLocal();

    return '${l.day.toString().padLeft(2, '0')}/'
        '${l.month.toString().padLeft(2, '0')}/'
        '${l.year}';
  }

  static String dataIso(DateTime d) {
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  static String digitos(String? texto) =>
      (texto ?? '').replaceAll(RegExp(r'\D'), '');

  static String cpfCnpj(String? texto) {
    final d = digitos(texto);

    if (d.length == 11) {
      return '${d.substring(0, 3)}.${d.substring(3, 6)}.'
          '${d.substring(6, 9)}-${d.substring(9)}';
    }

    if (d.length == 14) {
      return '${d.substring(0, 2)}.${d.substring(2, 5)}.'
          '${d.substring(5, 8)}/${d.substring(8, 12)}-${d.substring(12)}';
    }

    return texto ?? '';
  }

  static String telefone(String? texto) {
    var d = digitos(texto);

    if (d.startsWith('55') && d.length > 11) d = d.substring(2);

    if (d.length == 11) {
      return '(${d.substring(0, 2)}) ${d.substring(2, 7)}-${d.substring(7)}';
    }

    if (d.length == 10) {
      return '(${d.substring(0, 2)}) ${d.substring(2, 6)}-${d.substring(6)}';
    }

    return texto ?? '';
  }

  static String cep(String? texto) {
    final d = digitos(texto);

    if (d.length == 8) return '${d.substring(0, 5)}-${d.substring(5)}';

    return texto ?? '';
  }

  /// Lê "1.234,56", "1234,56" ou "1234.56". Devolve null se não for número.
  static double? numero(String? texto) {
    var t = (texto ?? '').trim().replaceAll('R\$', '').replaceAll(' ', '');

    if (t.isEmpty) return null;

    if (t.contains(',')) {
      t = t.replaceAll('.', '').replaceAll(',', '.');
    }

    return double.tryParse(t);
  }

  static String numeroTexto(double? valor) {
    if (valor == null) return '';

    return valor.toStringAsFixed(2).replaceAll('.', ',');
  }
}

// ============================================================
// VALIDADORES
// ============================================================

class NfseValidar {
  static bool cpf(String? texto) {
    final d = NfseFmt.digitos(texto);

    if (d.length != 11 || RegExp(r'^(\d)\1{10}$').hasMatch(d)) return false;

    int digito(int tamanho) {
      var soma = 0;

      for (var i = 0; i < tamanho; i++) {
        soma += int.parse(d[i]) * (tamanho + 1 - i);
      }

      final resto = (soma * 10) % 11;

      return resto == 10 ? 0 : resto;
    }

    return digito(9) == int.parse(d[9]) && digito(10) == int.parse(d[10]);
  }

  static bool cnpj(String? texto) {
    final d = NfseFmt.digitos(texto);

    if (d.length != 14 || RegExp(r'^(\d)\1{13}$').hasMatch(d)) return false;

    int digito(int tamanho) {
      final pesos = tamanho == 12
          ? [5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]
          : [6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2];

      var soma = 0;

      for (var i = 0; i < tamanho; i++) {
        soma += int.parse(d[i]) * pesos[i];
      }

      final resto = soma % 11;

      return resto < 2 ? 0 : 11 - resto;
    }

    return digito(12) == int.parse(d[12]) && digito(13) == int.parse(d[13]);
  }

  static bool email(String? texto) {
    final t = (texto ?? '').trim();

    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t);
  }
}

// ============================================================
// CÁLCULO DOS VALORES (igual ao do banco)
// ============================================================

class NfseTotais {
  final double baseCalculo;
  final double iss;
  final double liquido;

  const NfseTotais(this.baseCalculo, this.iss, this.liquido);

  static double _arred(double v) => (v * 100).round() / 100;

  static NfseTotais calcular({
    required double valorServicos,
    double desconto = 0,
    double deducoes = 0,
    required double aliquotaIss,
    required bool issRetido,
  }) {
    final base = _arred(
      (valorServicos - desconto - deducoes).clamp(0.0, double.infinity).toDouble(),
    );

    final iss = _arred(base * aliquotaIss / 100);

    final liquido = _arred(issRetido ? base - iss : base);

    return NfseTotais(base, iss, liquido);
  }
}

// ============================================================
// CONFIGURAÇÃO FISCAL DA EMPRESA
// ============================================================

String _texto(dynamic v) {
  final t = (v ?? '').toString().trim();

  return t == 'null' ? '' : t;
}

double _numero(dynamic v, [double padrao = 0]) {
  if (v is num) return v.toDouble();

  return double.tryParse(_texto(v)) ?? padrao;
}

DateTime? _dataOuNulo(dynamic v) {
  final t = _texto(v);

  if (t.isEmpty) return null;

  return DateTime.tryParse(t);
}

class NfseConfig {
  final String razaoSocial;
  final String nomeFantasia;
  final String cnpj;
  final String inscricaoMunicipal;
  final String regimeTributario;
  final String municipio;
  final String uf;
  final String codigoMunicipioIbge;
  final String codigoServico;
  final String codigoTributacaoMunicipal;
  final String cnae;
  final String descricaoPadrao;
  final double aliquotaIss;
  final bool issRetidoPadrao;
  final String serie;
  final String ambiente;
  final String emissor;
  final String emailCopia;

  const NfseConfig({
    this.razaoSocial = '',
    this.nomeFantasia = '',
    this.cnpj = '',
    this.inscricaoMunicipal = '',
    this.regimeTributario = 'simples_nacional',
    this.municipio = '',
    this.uf = '',
    this.codigoMunicipioIbge = '',
    this.codigoServico = '14.01',
    this.codigoTributacaoMunicipal = '',
    this.cnae = '',
    this.descricaoPadrao = '',
    this.aliquotaIss = 2,
    this.issRetidoPadrao = false,
    this.serie = '1',
    this.ambiente = 'homologacao',
    this.emissor = 'nenhum',
    this.emailCopia = '',
  });

  factory NfseConfig.fromMap(Map<String, dynamic> m) {
    return NfseConfig(
      razaoSocial: _texto(m['razao_social']),
      nomeFantasia: _texto(m['nome_fantasia']),
      cnpj: _texto(m['cnpj']),
      inscricaoMunicipal: _texto(m['inscricao_municipal']),
      regimeTributario: _texto(m['regime_tributario']).isEmpty
          ? 'simples_nacional'
          : _texto(m['regime_tributario']),
      municipio: _texto(m['municipio']),
      uf: _texto(m['uf']),
      codigoMunicipioIbge: _texto(m['codigo_municipio_ibge']),
      codigoServico: _texto(m['codigo_servico']),
      codigoTributacaoMunicipal: _texto(m['codigo_tributacao_municipal']),
      cnae: _texto(m['cnae']),
      descricaoPadrao: _texto(m['descricao_padrao']),
      aliquotaIss: _numero(m['aliquota_iss'], 2),
      issRetidoPadrao: m['iss_retido_padrao'] == true,
      serie: _texto(m['serie']).isEmpty ? '1' : _texto(m['serie']),
      ambiente: _texto(m['ambiente']).isEmpty
          ? 'homologacao'
          : _texto(m['ambiente']),
      emissor:
          _texto(m['emissor']).isEmpty ? 'nenhum' : _texto(m['emissor']),
      emailCopia: _texto(m['email_copia']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'razao_social': razaoSocial,
      'nome_fantasia': nomeFantasia,
      'cnpj': NfseFmt.digitos(cnpj),
      'inscricao_municipal': inscricaoMunicipal,
      'regime_tributario': regimeTributario,
      'municipio': municipio,
      'uf': uf.toUpperCase(),
      'codigo_municipio_ibge': NfseFmt.digitos(codigoMunicipioIbge),
      'codigo_servico': codigoServico,
      'codigo_tributacao_municipal': codigoTributacaoMunicipal,
      'cnae': cnae,
      'descricao_padrao': descricaoPadrao,
      'aliquota_iss': aliquotaIss,
      'iss_retido_padrao': issRetidoPadrao,
      'serie': serie,
      'ambiente': ambiente,
      'emissor': emissor,
      'email_copia': emailCopia,
    };
  }

  /// O que ainda falta preencher para poder emitir notas.
  List<String> get pendencias {
    return [
      if (razaoSocial.trim().isEmpty) 'Razão social',
      if (!NfseValidar.cnpj(cnpj)) 'CNPJ válido',
      if (inscricaoMunicipal.trim().isEmpty) 'Inscrição municipal',
      if (municipio.trim().isEmpty || uf.trim().length != 2)
        'Município e UF',
      if (codigoServico.trim().isEmpty) 'Código do serviço',
    ];
  }

  bool get completa => pendencias.isEmpty;

  bool get emissorConectado => emissor != 'nenhum';

  String get rotuloRegime {
    switch (regimeTributario) {
      case 'mei':
        return 'MEI';
      case 'lucro_presumido':
        return 'Lucro presumido';
      case 'lucro_real':
        return 'Lucro real';
      default:
        return 'Simples Nacional';
    }
  }
}

// ============================================================
// NOTA
// ============================================================

class NfseNota {
  final String? id;
  final int? numeroInterno;
  final NfseStatus status;

  final int? ordemServicoId;
  final String? numeroOs;

  final String tomadorNome;
  final String tomadorTipo; // pf | pj
  final String tomadorDocumento;
  final String tomadorEmail;
  final String tomadorTelefone;
  final String tomadorCep;
  final String tomadorLogradouro;
  final String tomadorNumero;
  final String tomadorComplemento;
  final String tomadorBairro;
  final String tomadorCidade;
  final String tomadorUf;

  final String descricaoServico;
  final String codigoServico;

  final double valorServicos;
  final double valorDesconto;
  final double valorDeducoes;
  final double aliquotaIss;
  final bool issRetido;
  final double valorIss;
  final double valorLiquido;

  final DateTime competencia;
  final DateTime? dataEmissao;

  final String numeroNfse;
  final String codigoVerificacao;
  final String linkNota;
  final String motivoRejeicao;
  final String motivoCancelamento;
  final String observacoes;

  final DateTime? criadoEm;

  // Nota de seguradora (várias OS)
  final String tipo; // cliente | seguradora
  final String seguradoraNome;
  final DateTime? periodoInicio;
  final DateTime? periodoFim;
  final DateTime? vencimento;

  const NfseNota({
    this.id,
    this.numeroInterno,
    this.status = NfseStatus.rascunho,
    this.ordemServicoId,
    this.numeroOs,
    required this.tomadorNome,
    this.tomadorTipo = 'pf',
    this.tomadorDocumento = '',
    this.tomadorEmail = '',
    this.tomadorTelefone = '',
    this.tomadorCep = '',
    this.tomadorLogradouro = '',
    this.tomadorNumero = '',
    this.tomadorComplemento = '',
    this.tomadorBairro = '',
    this.tomadorCidade = '',
    this.tomadorUf = '',
    required this.descricaoServico,
    this.codigoServico = '',
    required this.valorServicos,
    this.valorDesconto = 0,
    this.valorDeducoes = 0,
    this.aliquotaIss = 0,
    this.issRetido = false,
    this.valorIss = 0,
    this.valorLiquido = 0,
    required this.competencia,
    this.dataEmissao,
    this.numeroNfse = '',
    this.codigoVerificacao = '',
    this.linkNota = '',
    this.motivoRejeicao = '',
    this.motivoCancelamento = '',
    this.observacoes = '',
    this.criadoEm,
    this.tipo = 'cliente',
    this.seguradoraNome = '',
    this.periodoInicio,
    this.periodoFim,
    this.vencimento,
  });

  factory NfseNota.fromMap(Map<String, dynamic> m) {
    return NfseNota(
      id: _texto(m['id']).isEmpty ? null : _texto(m['id']),
      numeroInterno: (m['numero_interno'] as num?)?.toInt(),
      status: nfseStatusDe(_texto(m['status'])),
      ordemServicoId: (m['ordem_servico_id'] as num?)?.toInt(),
      numeroOs: _texto(m['numero_os']).isEmpty ? null : _texto(m['numero_os']),
      tomadorNome: _texto(m['tomador_nome']),
      tomadorTipo: _texto(m['tomador_tipo']).isEmpty
          ? 'pf'
          : _texto(m['tomador_tipo']),
      tomadorDocumento: _texto(m['tomador_documento']),
      tomadorEmail: _texto(m['tomador_email']),
      tomadorTelefone: _texto(m['tomador_telefone']),
      tomadorCep: _texto(m['tomador_cep']),
      tomadorLogradouro: _texto(m['tomador_logradouro']),
      tomadorNumero: _texto(m['tomador_numero']),
      tomadorComplemento: _texto(m['tomador_complemento']),
      tomadorBairro: _texto(m['tomador_bairro']),
      tomadorCidade: _texto(m['tomador_cidade']),
      tomadorUf: _texto(m['tomador_uf']),
      descricaoServico: _texto(m['descricao_servico']),
      codigoServico: _texto(m['codigo_servico']),
      valorServicos: _numero(m['valor_servicos']),
      valorDesconto: _numero(m['valor_desconto']),
      valorDeducoes: _numero(m['valor_deducoes']),
      aliquotaIss: _numero(m['aliquota_iss']),
      issRetido: m['iss_retido'] == true,
      valorIss: _numero(m['valor_iss']),
      valorLiquido: _numero(m['valor_liquido']),
      competencia: _dataOuNulo(m['competencia']) ?? DateTime.now(),
      dataEmissao: _dataOuNulo(m['data_emissao']),
      numeroNfse: _texto(m['numero_nfse']),
      codigoVerificacao: _texto(m['codigo_verificacao']),
      linkNota: _texto(m['link_nota']),
      motivoRejeicao: _texto(m['motivo_rejeicao']),
      motivoCancelamento: _texto(m['motivo_cancelamento']),
      observacoes: _texto(m['observacoes']),
      criadoEm: _dataOuNulo(m['criado_em']),
      tipo: _texto(m['tipo']) == 'seguradora' ? 'seguradora' : 'cliente',
      seguradoraNome: _texto(m['seguradora_nome']),
      periodoInicio: _dataOuNulo(m['periodo_inicio']),
      periodoFim: _dataOuNulo(m['periodo_fim']),
      vencimento: _dataOuNulo(m['vencimento']),
    );
  }

  /// Dados para gravar (o banco calcula ISS, líquido e o número interno).
  Map<String, dynamic> toMap() {
    return {
      'status': status.name,
      'ordem_servico_id': ordemServicoId,
      'numero_os': numeroOs,
      'tomador_nome': tomadorNome.trim(),
      'tomador_tipo': tomadorTipo,
      'tomador_documento': NfseFmt.digitos(tomadorDocumento),
      'tomador_email': tomadorEmail.trim(),
      'tomador_telefone': NfseFmt.digitos(tomadorTelefone),
      'tomador_cep': NfseFmt.digitos(tomadorCep),
      'tomador_logradouro': tomadorLogradouro.trim(),
      'tomador_numero': tomadorNumero.trim(),
      'tomador_complemento': tomadorComplemento.trim(),
      'tomador_bairro': tomadorBairro.trim(),
      'tomador_cidade': tomadorCidade.trim(),
      'tomador_uf': tomadorUf.trim().toUpperCase(),
      'descricao_servico': descricaoServico.trim(),
      'codigo_servico': codigoServico.trim(),
      'valor_servicos': valorServicos,
      'valor_desconto': valorDesconto,
      'valor_deducoes': valorDeducoes,
      'aliquota_iss': aliquotaIss,
      'iss_retido': issRetido,
      'competencia': NfseFmt.dataIso(competencia),
      'observacoes': observacoes.trim(),
    };
  }

  bool get ehSeguradora => tipo == 'seguradora';

  String get rotuloNumero {
    if (numeroNfse.isNotEmpty) return numeroNfse;

    return numeroInterno == null
        ? '—'
        : '#${numeroInterno.toString().padLeft(6, '0')}';
  }

  DateTime? get dataReferencia => dataEmissao ?? criadoEm;

  bool get podeEditar =>
      status == NfseStatus.rascunho ||
      status == NfseStatus.pronta ||
      status == NfseStatus.rejeitada;

  bool get podeRegistrarEmissao => podeEditar;

  bool get podeCancelar => status == NfseStatus.emitida;

  bool get podeExcluir => status == NfseStatus.rascunho;

  String get enderecoTomador {
    final partes = [
      [tomadorLogradouro, tomadorNumero]
          .where((e) => e.isNotEmpty)
          .join(', '),
      tomadorComplemento,
      tomadorBairro,
      [tomadorCidade, tomadorUf].where((e) => e.isNotEmpty).join('/'),
      tomadorCep.isEmpty ? '' : 'CEP ${NfseFmt.cep(tomadorCep)}',
    ];

    return partes.where((e) => e.trim().isNotEmpty).join(' · ');
  }
}
