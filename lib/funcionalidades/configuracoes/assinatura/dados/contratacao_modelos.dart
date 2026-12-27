// Modelos da contratação de plano (pagamento com Asaas).

enum MetodoPagamento { cartao, pix, boleto }

extension MetodoPagamentoInfo on MetodoPagamento {
  /// Código enviado ao servidor.
  String get codigo {
    switch (this) {
      case MetodoPagamento.cartao:
        return 'CREDIT_CARD';
      case MetodoPagamento.pix:
        return 'PIX';
      case MetodoPagamento.boleto:
        return 'BOLETO';
    }
  }

  String get rotulo {
    switch (this) {
      case MetodoPagamento.cartao:
        return 'Cartão de crédito';
      case MetodoPagamento.pix:
        return 'Pix';
      case MetodoPagamento.boleto:
        return 'Boleto';
    }
  }

  static MetodoPagamento deCodigo(String? codigo) {
    switch (codigo) {
      case 'PIX':
        return MetodoPagamento.pix;
      case 'BOLETO':
        return MetodoPagamento.boleto;
      default:
        return MetodoPagamento.cartao;
    }
  }
}

/// Dados do cartão digitados no app. Existem só em memória durante o envio:
/// nunca são gravados no aparelho, no banco nem em log.
class DadosCartao {
  final String numero;
  final String nome;
  final String mes;
  final String ano;
  final String cvv;
  final String documentoTitular;
  final String cep;
  final String numeroEndereco;
  final String telefone;

  const DadosCartao({
    required this.numero,
    required this.nome,
    required this.mes,
    required this.ano,
    required this.cvv,
    required this.documentoTitular,
    required this.cep,
    required this.numeroEndereco,
    required this.telefone,
  });

  Map<String, dynamic> paraEnvio() => {
        'numero': numero,
        'nome': nome,
        'mes': mes,
        'ano': ano,
        'cvv': cvv,
        'documento_titular': documentoTitular,
        'cep': cep,
        'numero_endereco': numeroEndereco,
        'telefone': telefone,
      };

  // Evita vazar o cartão se alguém imprimir o objeto por engano.
  @override
  String toString() => 'DadosCartao(***)';
}

/// Erro com mensagem pronta para mostrar à pessoa.
class ErroContratacao implements Exception {
  final String mensagem;

  /// Ex.: 'dados_empresa' (faltam dados cadastrais), 'ja_ativa', 'gateway'.
  final String? codigo;

  const ErroContratacao(this.mensagem, {this.codigo});

  @override
  String toString() => mensagem;
}

class PixDados {
  final String copiaECola;
  final String? qrBase64;
  final DateTime? expiraEm;

  const PixDados({
    required this.copiaECola,
    required this.qrBase64,
    required this.expiraEm,
  });

  factory PixDados.fromMap(Map<String, dynamic> mapa) {
    return PixDados(
      copiaECola: (mapa['copia_cola'] ?? '').toString(),
      qrBase64: mapa['qr_base64']?.toString(),
      expiraEm: DateTime.tryParse(mapa['expira_em']?.toString() ?? '')
          ?.toLocal(),
    );
  }
}

class PagamentoGerado {
  final String id;
  final String status;
  final String? faturaUrl;
  final String? boletoUrl;
  final String? linhaDigitavel;
  final PixDados? pix;

  const PagamentoGerado({
    required this.id,
    required this.status,
    required this.faturaUrl,
    required this.boletoUrl,
    required this.linhaDigitavel,
    required this.pix,
  });

  factory PagamentoGerado.fromMap(Map<String, dynamic> mapa) {
    final pix = mapa['pix'];

    return PagamentoGerado(
      id: (mapa['id'] ?? '').toString(),
      status: (mapa['status'] ?? 'pendente').toString(),
      faturaUrl: mapa['fatura_url']?.toString(),
      boletoUrl: mapa['boleto_url']?.toString(),
      linhaDigitavel: mapa['linha_digitavel']?.toString(),
      pix: pix is Map ? PixDados.fromMap(Map<String, dynamic>.from(pix)) : null,
    );
  }
}

/// Resposta da função contratar-plano.
class ResultadoContratacao {
  final MetodoPagamento metodo;
  final String planoNome;
  final double valor;

  /// Vencimento da primeira cobrança.
  final DateTime? vencimento;

  /// Pix e boleto: dados da primeira cobrança.
  final PagamentoGerado? pagamento;

  /// Cartão: endereço da página segura do Asaas.
  final String? checkoutUrl;

  /// true quando a cobrança é de técnicos adicionais (e não de um plano).
  final bool tecnicoAdicional;

  /// true quando a cobrança é a diferença de uma troca de plano (upgrade).
  final bool trocaPlano;

  const ResultadoContratacao({
    required this.metodo,
    required this.planoNome,
    required this.valor,
    required this.vencimento,
    required this.pagamento,
    required this.checkoutUrl,
    this.tecnicoAdicional = false,
    this.trocaPlano = false,
  });

  factory ResultadoContratacao.fromMap(Map<String, dynamic> mapa) {
    final pagamento = mapa['pagamento'];

    return ResultadoContratacao(
      metodo: MetodoPagamentoInfo.deCodigo(mapa['metodo']?.toString()),
      planoNome: (mapa['plano'] ?? '').toString(),
      valor: (mapa['valor'] as num?)?.toDouble() ?? 0,
      vencimento: DateTime.tryParse(mapa['vencimento']?.toString() ?? ''),
      pagamento: pagamento is Map
          ? PagamentoGerado.fromMap(Map<String, dynamic>.from(pagamento))
          : null,
      checkoutUrl: mapa['checkout_url']?.toString(),
      tecnicoAdicional: mapa['tipo']?.toString() == 'tecnico_adicional',
      trocaPlano: mapa['tipo']?.toString() == 'troca_plano',
    );
  }

  ResultadoContratacao comPagamento(PagamentoGerado novo) {
    return ResultadoContratacao(
      metodo: metodo,
      planoNome: planoNome,
      valor: valor,
      vencimento: vencimento,
      pagamento: novo,
      checkoutUrl: checkoutUrl,
      tecnicoAdicional: tecnicoAdicional,
      trocaPlano: trocaPlano,
    );
  }
}