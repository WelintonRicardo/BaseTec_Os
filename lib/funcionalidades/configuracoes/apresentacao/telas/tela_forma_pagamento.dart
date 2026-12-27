import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../compartilhado/upgrade/upgrade_global.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../../assinatura/dados/contratacao_modelos.dart';
import '../../assinatura/dados/contratacao_repositorio.dart';
import '../../assinatura/dados/plano_assinatura.dart';
import 'tela_acompanhar_pagamento.dart';

/// ======================================================
/// FORMA DE PAGAMENTO (etapa 2 de 3)
/// Plano -> Pagamento -> Confirmação
/// ======================================================

class TelaFormaPagamento extends StatefulWidget {
  final PlanoAssinatura plano;
  final int tecnicos;
  final bool anual;

  const TelaFormaPagamento({
    super.key,
    required this.plano,
    required this.tecnicos,
    this.anual = false,
  });

  @override
  State<TelaFormaPagamento> createState() => _TelaFormaPagamentoState();
}

class _TelaFormaPagamentoState extends State<TelaFormaPagamento> {
  final _repo = ContratacaoRepositorio();
  final _formCartao = GlobalKey<FormState>();

  final _numeroCtrl = TextEditingController();
  final _nomeCtrl = TextEditingController();
  final _validadeCtrl = TextEditingController();
  final _cvvCtrl = TextEditingController();
  final _docTitularCtrl = TextEditingController();
  final _cepCtrl = TextEditingController();
  final _numEnderecoCtrl = TextEditingController();
  final _telefoneCtrl = TextEditingController();

  MetodoPagamento _metodo = MetodoPagamento.cartao;
  bool _processando = false;
  String? _erro;
  String? _codigoErro;

  @override
  void dispose() {
    _numeroCtrl.dispose();
    _nomeCtrl.dispose();
    _validadeCtrl.dispose();
    _cvvCtrl.dispose();
    _docTitularCtrl.dispose();
    _cepCtrl.dispose();
    _numEnderecoCtrl.dispose();
    _telefoneCtrl.dispose();
    super.dispose();
  }

  // ------------------------------------------------------
  // Validações do cartão
  // ------------------------------------------------------

  String _digitos(String v) => v.replaceAll(RegExp(r'\D'), '');

  bool _luhnValido(String numero) {
    var soma = 0;
    var dobrar = false;

    for (var i = numero.length - 1; i >= 0; i--) {
      var d = int.parse(numero[i]);

      if (dobrar) {
        d *= 2;
        if (d > 9) d -= 9;
      }

      soma += d;
      dobrar = !dobrar;
    }

    return soma % 10 == 0;
  }

  String? _validaNumero(String? v) {
    final d = _digitos(v ?? '');
    if (d.length < 13 || d.length > 19 || !_luhnValido(d)) {
      return 'Número de cartão inválido';
    }
    return null;
  }

  String? _validaNome(String? v) {
    if ((v ?? '').trim().length < 3) return 'Informe o nome como no cartão';
    return null;
  }

  String? _validaValidade(String? v) {
    final d = _digitos(v ?? '');
    if (d.length != 4) return 'Use MM/AA';

    final mes = int.parse(d.substring(0, 2));
    final ano = 2000 + int.parse(d.substring(2));

    if (mes < 1 || mes > 12) return 'Mês inválido';

    final agora = DateTime.now();
    if (ano < agora.year || (ano == agora.year && mes < agora.month)) {
      return 'Cartão vencido';
    }
    return null;
  }

  String? _validaCvv(String? v) {
    final d = _digitos(v ?? '');
    if (d.length < 3 || d.length > 4) return 'CVV inválido';
    return null;
  }

  String? _validaDocTitular(String? v) {
    final d = _digitos(v ?? '');
    if (d.isEmpty) return null; // vazio = usa o documento da empresa
    if (d.length != 11 && d.length != 14) return 'CPF ou CNPJ inválido';
    return null;
  }

  String? _validaCep(String? v) {
    if (_digitos(v ?? '').length != 8) return 'CEP inválido';
    return null;
  }

  String? _validaNumEndereco(String? v) {
    if ((v ?? '').trim().isEmpty) return 'Informe o número';
    return null;
  }

  String? _validaTelefone(String? v) {
    final d = _digitos(v ?? '');
    if (d.length != 10 && d.length != 11) return 'Telefone inválido';
    return null;
  }

  // ------------------------------------------------------
  // Envio
  // ------------------------------------------------------

  void _limparDadosSensiveis() {
    _numeroCtrl.clear();
    _cvvCtrl.clear();
    _validadeCtrl.clear();
  }

  Future<void> _confirmar() async {
    if (_processando) return;

    DadosCartao? cartao;

    if (_metodo == MetodoPagamento.cartao) {
      if (!(_formCartao.currentState?.validate() ?? false)) return;

      final validade = _digitos(_validadeCtrl.text);

      cartao = DadosCartao(
        numero: _digitos(_numeroCtrl.text),
        nome: _nomeCtrl.text.trim(),
        mes: validade.substring(0, 2),
        ano: '20${validade.substring(2)}',
        cvv: _digitos(_cvvCtrl.text),
        documentoTitular: _digitos(_docTitularCtrl.text),
        cep: _digitos(_cepCtrl.text),
        numeroEndereco: _numEnderecoCtrl.text.trim(),
        telefone: _digitos(_telefoneCtrl.text),
      );
    }

    setState(() {
      _processando = true;
      _erro = null;
      _codigoErro = null;
    });

    try {
      final resultado = await _repo.contratar(
        planoCodigo: widget.plano.codigo,
        tecnicos: widget.tecnicos,
        metodo: _metodo,
        anual: widget.anual,
        cartao: cartao,
      );

      // O cartão não fica na tela depois de enviado.
      _limparDadosSensiveis();

      if (!mounted) return;

      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => TelaAcompanharPagamento(resultado: resultado),
        ),
      );
    } on ErroContratacao catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.mensagem;
        _codigoErro = e.codigo;
      });
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.anual
        ? widget.plano.totalAnual(widget.tecnicos)
        : widget.plano.totalMensal(widget.tecnicos);

    return OcultarUpgrade(
      child: Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.navbar,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppCores.textoPrincipal),
        title: const Text(
          'Forma de pagamento',
          style: TextStyle(
            color: AppCores.textoPrincipal,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Etapas(atual: 1),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppCores.cardEscuro,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppCores.bordaEscura),
                    ),
                    child: Row(
                      children: [
                        Icon(widget.plano.iconeData,
                            color: AppCores.primaria, size: 26),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Plano ${widget.plano.nome}',
                                style: const TextStyle(
                                  color: AppCores.textoPrincipal,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                '${widget.tecnicos} técnico(s) · ${widget.anual ? 'anual (12 meses)' : 'mensal'}',
                                style: const TextStyle(
                                  color: AppCores.textoSecundario,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          formatarMoeda(total),
                          style: const TextStyle(
                            color: AppCores.textoPrincipal,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'Como você prefere pagar?',
                    style: TextStyle(
                      color: AppCores.textoPrincipal,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _OpcaoMetodo(
                    icone: Icons.credit_card_rounded,
                    titulo: 'Cartão de crédito',
                    descricao:
                        widget.anual
                            ? 'Cobrança agora e renovação automática daqui a 1 ano.'
                            : 'Cobrança agora e renovação automática todo mês.',
                    selo: 'RECOMENDADO',
                    selecionado: _metodo == MetodoPagamento.cartao,
                    onTap: () =>
                        setState(() => _metodo = MetodoPagamento.cartao),
                  ),
                  if (_metodo == MetodoPagamento.cartao) ...[
                    const SizedBox(height: 10),
                    _formularioCartao(),
                  ],
                  const SizedBox(height: 10),
                  _OpcaoMetodo(
                    icone: Icons.pix_rounded,
                    titulo: 'Pix',
                    descricao:
                        'QR Code na hora. A cada mês você recebe uma nova '
                        'cobrança para pagar.',
                    selecionado: _metodo == MetodoPagamento.pix,
                    onTap: () => setState(() => _metodo = MetodoPagamento.pix),
                  ),
                  const SizedBox(height: 10),
                  _OpcaoMetodo(
                    icone: Icons.receipt_long_rounded,
                    titulo: 'Boleto bancário',
                    descricao: 'A compensação pode levar até 3 dias úteis.',
                    selecionado: _metodo == MetodoPagamento.boleto,
                    onTap: () =>
                        setState(() => _metodo = MetodoPagamento.boleto),
                  ),
                  if (_erro != null) ...[
                    const SizedBox(height: 16),
                    _CaixaErro(mensagem: _erro!, codigo: _codigoErro),
                  ],
                  const SizedBox(height: 22),
                  const Row(
                    children: [
                      Icon(Icons.lock_outline_rounded,
                          size: 14, color: AppCores.textoSecundario),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Pagamento processado pelo Asaas. O BaseTec OS '
                          'não guarda os dados do seu cartão.',
                          style: TextStyle(
                            color: AppCores.textoSecundario,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _processando ? null : _confirmar,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppCores.primaria,
                      foregroundColor: AppCores.textoBranco,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _processando
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppCores.textoBranco,
                            ),
                          )
                        : Text(
                            _metodo == MetodoPagamento.cartao
                                ? 'Pagar ${formatarMoeda(total)} no cartão'
                                : _metodo == MetodoPagamento.pix
                                    ? 'Gerar QR Code Pix'
                                    : 'Gerar boleto',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed:
                        _processando ? null : () => Navigator.of(context).pop(),
                    child: const Text(
                      'Voltar',
                      style: TextStyle(color: AppCores.textoSecundario),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ));
  }

  // ------------------------------------------------------
  // Formulário do cartão
  // ------------------------------------------------------

  Widget _formularioCartao() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Form(
        key: _formCartao,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _campo(
              controller: _numeroCtrl,
              rotulo: 'Número do cartão',
              icone: Icons.credit_card_rounded,
              teclado: TextInputType.number,
              formatter: _Mascara((d) => '#### #### #### #### ###'),
              validator: _validaNumero,
              dica: 'autofill',
            ),
            const SizedBox(height: 12),
            _campo(
              controller: _nomeCtrl,
              rotulo: 'Nome impresso no cartão',
              icone: Icons.person_outline_rounded,
              capitalizacao: TextCapitalization.characters,
              validator: _validaNome,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _campo(
                    controller: _validadeCtrl,
                    rotulo: 'Validade (MM/AA)',
                    icone: Icons.event_rounded,
                    teclado: TextInputType.number,
                    formatter: _Mascara((d) => '##/##'),
                    validator: _validaValidade,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _campo(
                    controller: _cvvCtrl,
                    rotulo: 'CVV',
                    icone: Icons.lock_outline_rounded,
                    teclado: TextInputType.number,
                    formatter: _Mascara((d) => '####'),
                    validator: _validaCvv,
                    oculto: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Dados do titular',
              style: TextStyle(
                color: AppCores.textoPrincipal,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'O banco usa estes dados para aprovar a compra.',
              style: TextStyle(color: AppCores.textoSecundario, fontSize: 11),
            ),
            const SizedBox(height: 12),
            _campo(
              controller: _docTitularCtrl,
              rotulo: 'CPF/CNPJ do titular (vazio = da empresa)',
              icone: Icons.badge_outlined,
              teclado: TextInputType.number,
              formatter: _Mascara(
                (d) => d.length > 11 ? '##.###.###/####-##' : '###.###.###-##',
              ),
              validator: _validaDocTitular,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _campo(
                    controller: _cepCtrl,
                    rotulo: 'CEP',
                    icone: Icons.pin_drop_outlined,
                    teclado: TextInputType.number,
                    formatter: _Mascara((d) => '#####-###'),
                    validator: _validaCep,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _campo(
                    controller: _numEnderecoCtrl,
                    rotulo: 'Número',
                    icone: Icons.home_outlined,
                    validator: _validaNumEndereco,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _campo(
              controller: _telefoneCtrl,
              rotulo: 'Telefone com DDD',
              icone: Icons.phone_outlined,
              teclado: TextInputType.phone,
              formatter: _Mascara(
                (d) => d.length > 10 ? '(##) #####-####' : '(##) ####-####',
              ),
              validator: _validaTelefone,
            ),
          ],
        ),
      ),
    );
  }

  Widget _campo({
    required TextEditingController controller,
    required String rotulo,
    required IconData icone,
    required String? Function(String?) validator,
    TextInputType? teclado,
    TextInputFormatter? formatter,
    TextCapitalization capitalizacao = TextCapitalization.none,
    bool oculto = false,
    String? dica,
  }) {
    OutlineInputBorder borda(Color cor) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: cor),
        );

    return TextFormField(
      controller: controller,
      keyboardType: teclado,
      obscureText: oculto,
      textCapitalization: capitalizacao,
      inputFormatters: formatter == null ? null : [formatter],
      validator: validator,
      autofillHints: dica == 'autofill'
          ? const [AutofillHints.creditCardNumber]
          : null,
      style: const TextStyle(color: AppCores.textoPrincipal, fontSize: 14),
      decoration: InputDecoration(
        labelText: rotulo,
        labelStyle:
            const TextStyle(color: AppCores.textoSecundario, fontSize: 12),
        prefixIcon: Icon(icone, color: AppCores.primaria, size: 20),
        filled: true,
        fillColor: AppCores.fundoEscuro,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: borda(AppCores.bordaEscura),
        enabledBorder: borda(AppCores.bordaEscura),
        focusedBorder: borda(AppCores.primaria),
        errorBorder: borda(Colors.redAccent),
        focusedErrorBorder: borda(Colors.redAccent),
      ),
    );
  }
}

/// Máscara por dígitos: "#" é um dígito. A máscara pode depender do que já
/// foi digitado (CPF x CNPJ, celular x fixo).
class _Mascara extends TextInputFormatter {
  final String Function(String digitos) escolher;

  _Mascara(this.escolher);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue antigo,
    TextEditingValue novo,
  ) {
    final digitos = novo.text.replaceAll(RegExp(r'\D'), '');
    final mascara = escolher(digitos);

    final saida = StringBuffer();
    var i = 0;

    for (var m = 0; m < mascara.length && i < digitos.length; m++) {
      if (mascara[m] == '#') {
        saida.write(digitos[i]);
        i++;
      } else {
        saida.write(mascara[m]);
      }
    }

    final texto = saida.toString();

    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}

class _OpcaoMetodo extends StatelessWidget {
  final IconData icone;
  final String titulo;
  final String descricao;
  final String? selo;
  final bool selecionado;
  final VoidCallback onTap;

  const _OpcaoMetodo({
    required this.icone,
    required this.titulo,
    required this.descricao,
    required this.selecionado,
    required this.onTap,
    this.selo,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selecionado ? AppCores.primaria : AppCores.bordaEscura,
            width: selecionado ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icone,
                color: selecionado
                    ? AppCores.primaria
                    : AppCores.textoSecundario,
                size: 26),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          titulo,
                          style: const TextStyle(
                            color: AppCores.textoPrincipal,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (selo != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppCores.primaria.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            selo!,
                            style: const TextStyle(
                              color: AppCores.primaria,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    descricao,
                    style: const TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              selecionado
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color:
                  selecionado ? AppCores.primaria : AppCores.textoSecundario,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _CaixaErro extends StatelessWidget {
  final String mensagem;
  final String? codigo;

  const _CaixaErro({required this.mensagem, required this.codigo});

  @override
  Widget build(BuildContext context) {
    final faltamDados = codigo == 'dados_empresa';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.redAccent.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.redAccent.withOpacity(0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.error_outline_rounded,
                  color: Colors.redAccent, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  mensagem,
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          if (faltamDados) ...[
            const SizedBox(height: 8),
            const Text(
              'Abra Configurações > Dados da empresa, complete o CNPJ/CPF '
              'e o e-mail e volte para contratar.',
              style: TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Etapas extends StatelessWidget {
  final int atual;

  const _Etapas({required this.atual});

  @override
  Widget build(BuildContext context) {
    const nomes = ['Resumo', 'Pagamento', 'Confirmação'];

    return Row(
      children: [
        for (var i = 0; i < nomes.length; i++) ...[
          Expanded(
            child: Column(
              children: [
                Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= atual
                        ? AppCores.primaria
                        : AppCores.bordaEscura,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  nomes[i],
                  style: TextStyle(
                    color: i <= atual
                        ? AppCores.textoPrincipal
                        : AppCores.textoSecundario,
                    fontSize: 11,
                    fontWeight:
                        i == atual ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
          if (i < nomes.length - 1) const SizedBox(width: 8),
        ],
      ],
    );
  }
}