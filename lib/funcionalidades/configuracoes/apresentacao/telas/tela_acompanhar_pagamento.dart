import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../compartilhado/upgrade/upgrade_global.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../../assinatura/dados/contratacao_modelos.dart';
import '../../assinatura/dados/contratacao_repositorio.dart';
import '../../assinatura/dados/plano_assinatura.dart';

/// ======================================================
/// ACOMPANHAR PAGAMENTO (etapa 3 de 3)
/// Mostra o Pix / boleto / link do cartão e fica consultando o
/// servidor até o Asaas confirmar (o webhook ativa o plano).
/// ======================================================

class TelaAcompanharPagamento extends StatefulWidget {
  final ResultadoContratacao resultado;

  const TelaAcompanharPagamento({super.key, required this.resultado});

  @override
  State<TelaAcompanharPagamento> createState() =>
      _TelaAcompanharPagamentoState();
}

class _TelaAcompanharPagamentoState extends State<TelaAcompanharPagamento>
    with WidgetsBindingObserver {
  static const _intervalo = Duration(seconds: 5);
  static const _limiteEspera = Duration(minutes: 30);

  final _repo = ContratacaoRepositorio();

  Timer? _timer;
  bool _consultando = false;
  bool _pago = false;
  bool _esgotouEspera = false;
  String? _statusFalha; // vencido / recusado / cancelado
  DateTime _inicio = DateTime.now();

  // Pix buscado depois (quando não veio na primeira resposta).
  PixDados? _pixAtualizado;
  bool _gerandoPix = false;
  String? _erroPix;

  ResultadoContratacao get _r => widget.resultado;

  PixDados? get _pix => _pixAtualizado ?? _r.pagamento?.pix;

  bool get _ehCartao => _r.metodo == MetodoPagamento.cartao;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _iniciarConsulta();

    // Pix sem QR Code na resposta: busca de novo sem a pessoa pedir.
    final pix = _r.pagamento?.pix;
    if (_r.metodo == MetodoPagamento.pix &&
        (pix == null || pix.copiaECola.isEmpty)) {
      _gerarPix();
    }
  }

  Future<void> _gerarPix() async {
    if (_gerandoPix) return;

    setState(() {
      _gerandoPix = true;
      _erroPix = null;
    });

    try {
      final pix = await _repo.atualizarPix();
      if (!mounted) return;
      setState(() => _pixAtualizado = pix);
    } on ErroContratacao catch (e) {
      if (!mounted) return;
      setState(() => _erroPix = e.mensagem);
    } finally {
      if (mounted) setState(() => _gerandoPix = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Voltou do navegador / app do banco: confere na hora.
    if (state == AppLifecycleState.resumed && !_pago) {
      _consultar();
    }
  }

  void _iniciarConsulta() {
    _inicio = DateTime.now();
    _esgotouEspera = false;
    _timer?.cancel();
    _timer = Timer.periodic(_intervalo, (_) => _consultar());
  }

  Future<void> _consultar() async {
    if (_consultando || _pago || !mounted) return;

    if (DateTime.now().difference(_inicio) > _limiteEspera) {
      _timer?.cancel();
      setState(() => _esgotouEspera = true);
      return;
    }

    _consultando = true;
    try {
      String? status;

      if (_ehCartao) {
        status = await _repo.statusDaAssinatura();
        if (status == 'ativa') status = 'confirmado';
      } else if (_r.pagamento != null) {
        status = await _repo.statusDoPagamento(_r.pagamento!.id);
      }

      if (!mounted) return;

      if (statusPago(status)) {
        _timer?.cancel();
        setState(() => _pago = true);
      } else if (status == 'recusado' ||
          status == 'cancelado' ||
          status == 'estornado') {
        _timer?.cancel();
        setState(() => _statusFalha = status);
      }
    } finally {
      _consultando = false;
    }
  }

  Future<void> _abrir(String? url) async {
    if (url == null || url.isEmpty) return;
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      _aviso('Não foi possível abrir o link.');
    }
  }

  Future<void> _copiar(String texto, String mensagem) async {
    await Clipboard.setData(ClipboardData(text: texto));
    if (mounted) _aviso(mensagem);
  }

  void _aviso(String texto) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(texto),
          backgroundColor: AppCores.cardEscuro,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _concluir() {
    Navigator.of(context).popUntil((rota) => rota.isFirst);
  }

  Uint8List? _decodificarQr(String? base64Texto) {
    if (base64Texto == null || base64Texto.isEmpty) return null;
    try {
      final limpo = base64Texto.contains(',')
          ? base64Texto.split(',').last
          : base64Texto;
      return base64Decode(limpo);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_pago,
      child: OcultarUpgrade(child: Scaffold(
        backgroundColor: AppCores.fundoEscuro,
        appBar: AppBar(
          backgroundColor: AppCores.navbar,
          elevation: 0,
          automaticallyImplyLeading: !_pago,
          iconTheme: const IconThemeData(color: AppCores.textoPrincipal),
          title: Text(
            _pago ? 'Pagamento confirmado' : 'Finalizar pagamento',
            style: const TextStyle(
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
                child: _pago ? _sucesso() : _pendente(),
              ),
            ),
          ),
        ),
      )),
    );
  }

  // -------------------------------------------------------
  // SUCESSO
  // -------------------------------------------------------
  Widget _sucesso() {
    return Column(
      children: [
        const SizedBox(height: 30),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppCores.concluido.withOpacity(0.15),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.check_rounded,
              color: AppCores.concluido, size: 54),
        ),
        const SizedBox(height: 22),
        Text(
          _r.trocaPlano
              ? 'Plano ${_r.planoNome} ativado!'
              : _r.tecnicoAdicional
                  ? 'Técnicos liberados!'
                  : 'Plano ${_r.planoNome} ativado!',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppCores.textoPrincipal,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _r.trocaPlano
              ? 'Recebemos seu pagamento de ${formatarMoeda(_r.valor)}. '
                  'O novo plano já está valendo e a mensalidade será '
                  'atualizada na próxima renovação.'
              : _r.tecnicoAdicional
              ? 'Recebemos seu pagamento de ${formatarMoeda(_r.valor)}. '
                  'Os técnicos adicionais já podem ser cadastrados e a '
                  'mensalidade será atualizada na próxima renovação.'
              : 'Recebemos seu pagamento de ${formatarMoeda(_r.valor)}. '
                  'Sua assinatura já está ativa e será renovada todo mês.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppCores.textoSecundario,
            fontSize: 13,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 30),
        ElevatedButton(
          onPressed: _concluir,
          style: _estiloPrimario(),
          child: const Text(
            'Voltar para o sistema',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------
  // AGUARDANDO
  // -------------------------------------------------------
  Widget _pendente() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _resumoTopo(),
        const SizedBox(height: 18),
        if (_statusFalha != null) _avisoFalha(),
        if (_ehCartao) _blocoCartao(),
        if (_r.metodo == MetodoPagamento.pix) _blocoPix(),
        if (_r.metodo == MetodoPagamento.boleto) _blocoBoleto(),
        const SizedBox(height: 18),
        _rodapeStatus(),
        const SizedBox(height: 12),
        TextButton(
          onPressed: _concluir,
          child: const Text(
            'Pagar depois e voltar ao sistema',
            style: TextStyle(color: AppCores.textoSecundario),
          ),
        ),
      ],
    );
  }

  Widget _resumoTopo() {
    final venc = _r.vencimento;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_r.trocaPlano ? 'Troca para o plano ${_r.planoNome}' : _r.tecnicoAdicional ? 'Técnicos adicionais' : 'Plano ${_r.planoNome}'} · ${_r.metodo.rotulo}',
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                if (venc != null && !_ehCartao)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Vencimento: ${_data(venc)}',
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Text(
            formatarMoeda(_r.valor),
            style: const TextStyle(
              color: AppCores.textoPrincipal,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        ],
      ),
    );
  }

  Widget _blocoCartao() {
    // Cartão digitado no próprio app: só aguardamos a confirmação.
    if (_r.checkoutUrl == null) {
      return const _CartaoInfo(
        titulo: 'Confirmando seu pagamento',
        texto: 'Recebemos o seu cartão e estamos confirmando a cobrança com '
            'o banco. Isso leva alguns segundos. Esta tela atualiza sozinha.',
        children: [],
      );
    }

    return _CartaoInfo(
      titulo: 'Pague com cartão na página segura',
      texto: 'Você será levado ao ambiente do Asaas para informar os dados '
          'do cartão. Quando o pagamento for aprovado, esta tela '
          'atualiza sozinha.',
      children: [
        ElevatedButton.icon(
          onPressed: () => _abrir(_r.checkoutUrl),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: const Text(
            'Abrir pagamento seguro',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          style: _estiloPrimario(),
        ),
      ],
    );
  }

  Widget _blocoPix() {
    final pix = _pix;
    final qr = _decodificarQr(pix?.qrBase64);

    if (pix == null || pix.copiaECola.isEmpty) {
      return _CartaoInfo(
        titulo: 'Gerando o QR Code Pix',
        texto: _gerandoPix
            ? 'Buscando o QR Code no Asaas...'
            : 'Não foi possível gerar o QR Code agora.',
        children: [
          if (_gerandoPix)
            const Center(
              child: SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          if (!_gerandoPix && _erroPix != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _erroPix!,
                style: const TextStyle(
                  color: Colors.orangeAccent,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ),
          if (!_gerandoPix)
            ElevatedButton.icon(
              onPressed: _gerarPix,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text(
                'Tentar gerar de novo',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: _estiloPrimario(),
            ),
        ],
      );
    }

    return _CartaoInfo(
      titulo: 'Pague com Pix',
      texto: 'No app do seu banco, escolha Pix e leia o QR Code (ou copie o '
          'código abaixo e use "Pix copia e cola"). Esta tela atualiza '
          'sozinha quando o pagamento for confirmado.',
      children: [
        if (qr != null)
          Center(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Image.memory(qr, width: 200, height: 200),
            ),
          ),
        const SizedBox(height: 14),
        _CaixaCodigo(texto: pix.copiaECola),
        const SizedBox(height: 10),
        ElevatedButton.icon(
          onPressed: () => _copiar(pix.copiaECola, 'Código Pix copiado.'),
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text(
            'Copiar código Pix',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          style: _estiloPrimario(),
        ),
        if (pix.expiraEm != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Válido até ${_data(pix.expiraEm!)}.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 11,
              ),
            ),
          ),
      ],
    );
  }

  Widget _blocoBoleto() {
    final pag = _r.pagamento;
    final linha = pag?.linhaDigitavel;

    return _CartaoInfo(
      titulo: 'Pague com boleto',
      texto: 'A compensação pode levar até 3 dias úteis. Seu plano é '
          'ativado assim que o banco confirmar.',
      children: [
        if (linha != null && linha.isNotEmpty) ...[
          _CaixaCodigo(texto: linha),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _copiar(linha, 'Linha digitável copiada.'),
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copiar linha digitável'),
            style: _estiloSecundario(),
          ),
          const SizedBox(height: 10),
        ],
        ElevatedButton.icon(
          onPressed: (pag?.boletoUrl ?? pag?.faturaUrl) == null
              ? null
              : () => _abrir(pag?.boletoUrl ?? pag?.faturaUrl),
          icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
          label: const Text(
            'Abrir boleto (PDF)',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          style: _estiloPrimario(),
        ),
      ],
    );
  }

  Widget _avisoFalha() {
    final texto = _statusFalha == 'recusado'
        ? 'O cartão foi recusado. Tente outro cartão ou outra forma de '
            'pagamento.'
        : 'Esta cobrança foi cancelada. Volte e gere uma nova.';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.redAccent.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.redAccent.withOpacity(0.5)),
      ),
      child: Text(
        texto,
        style: const TextStyle(
          color: AppCores.textoPrincipal,
          fontSize: 12,
          height: 1.4,
        ),
      ),
    );
  }

  Widget _rodapeStatus() {
    if (_esgotouEspera) {
      return Column(
        children: [
          const Text(
            'Ainda não recebemos a confirmação. Se você já pagou, ela pode '
            'levar alguns minutos.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () {
              setState(_iniciarConsulta);
              _consultar();
            },
            style: _estiloSecundario(),
            child: const Text('Verificar novamente'),
          ),
        ],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: const [
        SizedBox(
          height: 14,
          width: 14,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppCores.primaria,
          ),
        ),
        SizedBox(width: 10),
        Text(
          'Aguardando a confirmação do pagamento...',
          style: TextStyle(color: AppCores.textoSecundario, fontSize: 12),
        ),
      ],
    );
  }

  ButtonStyle _estiloPrimario() => ElevatedButton.styleFrom(
        backgroundColor: AppCores.primaria,
        foregroundColor: AppCores.textoBranco,
        elevation: 0,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      );

  ButtonStyle _estiloSecundario() => OutlinedButton.styleFrom(
        foregroundColor: AppCores.textoPrincipal,
        side: const BorderSide(color: AppCores.bordaEscura),
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      );

  String _data(DateTime d) {
    String dois(int n) => n.toString().padLeft(2, '0');
    return '${dois(d.day)}/${dois(d.month)}/${d.year}';
  }
}

class _CartaoInfo extends StatelessWidget {
  final String titulo;
  final String texto;
  final List<Widget> children;

  const _CartaoInfo({
    required this.titulo,
    required this.texto,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            titulo,
            style: const TextStyle(
              color: AppCores.textoPrincipal,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            texto,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}

class _CaixaCodigo extends StatelessWidget {
  final String texto;

  const _CaixaCodigo({required this.texto});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: SelectableText(
        texto,
        maxLines: 4,
        style: const TextStyle(
          color: AppCores.textoSecundario,
          fontSize: 11,
          height: 1.4,
        ),
      ),
    );
  }
}