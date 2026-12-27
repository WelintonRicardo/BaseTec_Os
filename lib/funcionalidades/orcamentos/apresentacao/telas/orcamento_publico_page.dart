// lib/funcionalidades/orcamentos/apresentacao/telas/orcamento_publico_page.dart
//
// Página que o cliente abre pelo link, sem login. O banco só entrega o
// orçamento de quem tem o link completo. O visual segue a cor e o logo da
// empresa (Configurações > Informações comerciais).

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../compartilhado/pdf/services/pdf_print_service.dart';
import '../../../../compartilhado/tema/filtro_modo_claro.dart';
import '../../../../compartilhado/whatsapp/whatsapp_cliente.dart';
import '../../dados/orcamento_mensagem.dart';
import '../../dados/orcamento_modelos.dart';
import '../../dados/orcamento_pdf.dart';
import '../../dados/orcamento_repositorio.dart';

class OrcamentoPublicoPage extends StatefulWidget {
  const OrcamentoPublicoPage({super.key, required this.token});

  final String token;

  @override
  State<OrcamentoPublicoPage> createState() => _OrcamentoPublicoPageState();
}

class _OrcamentoPublicoPageState extends State<OrcamentoPublicoPage> {
  static const _escuro = Color(0xFF0F172A);
  static const _cinza = Color(0xFF475569);
  static const _vermelho = Color(0xFFB91C1C);
  static const _verdePadrao = Color(0xFF6D28D9);

  static const _destaquesPadrao = [
    'Serviço com qualidade',
    'Técnicos especializados',
    'Agilidade no atendimento',
    'Suporte direto pelo WhatsApp',
  ];

  static const _iconesDestaque = [
    Icons.verified_user_outlined,
    Icons.workspace_premium_outlined,
    Icons.schedule_rounded,
    Icons.headset_mic_outlined,
  ];

  final _repo = OrcamentoRepositorio();
  final _nome = TextEditingController();

  Map<String, dynamic>? _dados;
  Orcamento? _o;
  EmpresaOrcamento _empresa = const EmpresaOrcamento({});
  Map<String, dynamic> _config = const {};

  bool _carregando = true;
  String? _erro;
  bool _enviando = false;
  bool _gerandoPdf = false;
  String? _aviso;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  // ----------------------------------------------------------
  // CORES DA EMPRESA
  // ----------------------------------------------------------

  Color get _marca {
    final hex = (_config['cor'] ?? '').toString();
    if (RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(hex)) {
      return Color(int.parse('FF${hex.substring(1)}', radix: 16));
    }
    return _verdePadrao;
  }

  Color get _marcaEscura {
    final h = HSLColor.fromColor(_marca);
    return h.withLightness((h.lightness * 0.45).clamp(0.08, 0.28)).toColor();
  }

  Color get _marcaClara {
    final h = HSLColor.fromColor(_marca);
    return h.withLightness(0.9).withSaturation(h.saturation.clamp(0.3, 0.9))
        .toColor();
  }

  // ----------------------------------------------------------
  // DADOS
  // ----------------------------------------------------------

  void _aplicar(Map<String, dynamic>? d) {
    _dados = d;
    _o = d == null ? null : Orcamento.fromMap(d);
    final e = d?['empresa'];
    _empresa = EmpresaOrcamento(
      e is Map ? Map<String, dynamic>.from(e) : const {},
    );
    final c = d?['config'];
    _config = c is Map ? Map<String, dynamic>.from(c) : const {};
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final d = await _repo.publico(widget.token);
      if (!mounted) return;
      setState(() {
        _aplicar(d);
        if (_nome.text.isEmpty) _nome.text = _o?.cliente ?? '';
        _carregando = false;
      });
    } catch (e) {
      debugPrint('ORÇAMENTO PÚBLICO: $e');
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erro = 'Não foi possível abrir o orçamento. Confira a internet.';
      });
    }
  }

  static String _conteudo(Map<String, dynamic>? d) => jsonEncode([
        for (final k in const [
          'servico', 'descricao', 'itens', 'desconto', 'total', //
          'garantia_dias', 'condicoes_pagamento', 'observacoes',
        ])
          d?[k],
      ]);

  // ----------------------------------------------------------
  // AÇÕES
  // ----------------------------------------------------------

  /// Pede o nome (já preenchido) e confirma a aprovação.
  Future<void> _aprovar() async {
    final o = _o;
    if (o == null || _enviando) return;

    final confirmou = await showDialog<bool>(
      context: context,
      builder: (c) {
        String? erro;
        return StatefulBuilder(
          builder: (c, setLocal) => AlertDialog(
            title: const Text('Confirmar aprovação'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Você está aprovando o serviço no valor de '
                    '${OrcFmt.moeda(o.total)}, com as condições do orçamento.',
                    style: const TextStyle(color: _cinza),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _nome,
                    maxLength: 120,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Seu nome completo',
                      border: const OutlineInputBorder(),
                      counterText: '',
                      errorText: erro,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Voltar'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _marca),
                onPressed: () {
                  if (_nome.text.trim().length < 3) {
                    setLocal(() => erro = 'Escreva seu nome completo.');
                    return;
                  }
                  Navigator.pop(c, true);
                },
                child: const Text('Confirmar'),
              ),
            ],
          ),
        );
      },
    );

    if (confirmou == true) await _confirmar();
  }

  Future<void> _confirmar() async {
    if (_enviando) return;

    setState(() {
      _enviando = true;
      _aviso = null;
    });

    try {
      // Se a empresa mudou algo depois que a página abriu, o cliente precisa
      // ver a versão nova antes de responder.
      final atual = await _repo.publico(widget.token);
      if (!mounted) return;

      if (atual == null || _conteudo(atual) != _conteudo(_dados)) {
        setState(() {
          _aplicar(atual);
          _enviando = false;
          _aviso = 'O orçamento foi atualizado. Confira de novo antes de '
              'aprovar.';
        });
        return;
      }

      await _repo.responder(
        widget.token,
        aprovar: true,
        nome: _nome.text.trim(),
      );
      final novo = await _repo.publico(widget.token);
      if (!mounted) return;
      setState(() {
        _aplicar(novo);
        _enviando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _aviso = OrcamentoRepositorio.erro(e);
      });
    }
  }

  Future<void> _pdf() async {
    final o = _o;
    if (o == null || _gerandoPdf) return;
    setState(() => _gerandoPdf = true);
    try {
      await PdfPrintService.compartilhar(
        await OrcamentoPdf.gerar(
          o,
          _empresa,
          termosGarantia: (_config['garantia_termos'] ?? '').toString(),
        ),
        nomeArquivo: 'orcamento_${o.codigo}',
      );
    } catch (e) {
      if (mounted) setState(() => _aviso = 'Não foi possível gerar o PDF.');
    }
    if (mounted) setState(() => _gerandoPdf = false);
  }

  Future<void> _abrirWhatsapp(String texto) async {
    final tel = WhatsappCliente.normalizarTelefone(_empresa.telefone);
    if (tel == null) return;
    await launchUrl(
      Uri.parse('https://wa.me/$tel?text=${Uri.encodeComponent(texto)}'),
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> _falar() => _abrirWhatsapp(
        'Olá! Tenho uma dúvida sobre o orçamento ${_o?.codigo ?? ''}.',
      );

  /// Mensagem pronta de "orçamento aprovado" para a empresa. O cliente só
  /// precisa tocar em enviar no WhatsApp.
  Future<void> _avisarAprovacao() async {
    final o = _o;
    if (o == null) return;

    final modelo = (_config['msg_aprovado'] ?? '').toString().trim().isEmpty
        ? MensagemOrcamento.modeloAprovado
        : _config['msg_aprovado'].toString();

    await _abrirWhatsapp(MensagemOrcamento.montar(modelo, o, _empresa.nome));
  }

  bool get _temWhatsapp =>
      WhatsappCliente.normalizarTelefone(_empresa.telefone) != null;

  // ----------------------------------------------------------
  // TELA
  // ----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return SemInversao(
      child: Theme(
        data: ThemeData(
          brightness: Brightness.light,
          colorSchemeSeed: _marca,
          useMaterial3: true,
        ),
        child: Scaffold(
          backgroundColor: const Color(0xFFF1F5F9),
          body: SafeArea(child: _corpo()),
        ),
      ),
    );
  }

  Widget _corpo() {
    if (_carregando) {
      return Center(child: CircularProgressIndicator(color: _marca));
    }

    final o = _o;
    if (o == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.link_off_rounded, size: 54, color: _cinza),
              const SizedBox(height: 14),
              Text(
                _erro ??
                    'Este orçamento não está mais disponível. Peça um novo '
                        'link para a empresa.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 17, color: _escuro),
              ),
              if (_erro != null) ...[
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _carregar,
                  child: const Text('Tentar de novo'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 30),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  color: Colors.white,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _topo(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _saudacao(o),
                            const SizedBox(height: 16),
                            _chips(o),
                            const SizedBox(height: 16),
                            _tabela(o),
                            _detalhes(o),
                            const SizedBox(height: 14),
                            _situacao(o),
                            _decisao(o),
                            const SizedBox(height: 18),
                            _destaques(),
                          ],
                        ),
                      ),
                      _rodape(),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: TextButton.icon(
                  onPressed: _gerandoPdf ? null : _pdf,
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: Text(_gerandoPdf ? 'Gerando...' : 'Baixar em PDF'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------- faixa de cima ----------------

  Widget _topo() {
    final local = [_empresa.cidade].where((e) => e.isNotEmpty).join();

    return Container(
      color: _marcaEscura,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Row(
        children: [
          if (_empresa.logoUrl.isNotEmpty) ...[
            Container(
              width: 62,
              height: 62,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Image.network(
                _empresa.logoUrl,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _empresa.nome,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  local.isEmpty
                      ? 'Orçamento de serviço'
                      : 'Orçamento de serviço · $local',
                  style: const TextStyle(color: Colors.white70, fontSize: 13.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- saudação ----------------

  Widget _saudacao(Orcamento o) {
    final nome = o.cliente.trim().split(RegExp(r'\s+')).first;
    final primeiro = nome.isEmpty
        ? ''
        : nome[0].toUpperCase() + nome.substring(1).toLowerCase();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.assignment_turned_in_outlined, size: 48, color: _marca),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                primeiro.isEmpty ? 'Olá!' : 'Olá, $primeiro!',
                style: const TextStyle(
                  color: _escuro,
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'Aqui é da '),
                  TextSpan(
                    text: _empresa.nome,
                    style: TextStyle(
                      color: _marca,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const TextSpan(text: '.'),
                ]),
                style: const TextStyle(color: _escuro, fontSize: 16),
              ),
              Text.rich(
                TextSpan(children: [
                  const TextSpan(
                    text: 'Conforme solicitado, segue abaixo o seu ',
                  ),
                  TextSpan(
                    text: 'Orçamento de Serviço.',
                    style: TextStyle(
                      color: _marca,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ]),
                style: const TextStyle(color: _escuro, fontSize: 16),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------- número, validade e serviço ----------------

  Widget _chips(Orcamento o) {
    Widget caixa(Widget filho) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: filho,
        );

    Widget campo(IconData i, String t, String v) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(i, color: _marca, size: 24),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t, style: const TextStyle(color: _cinza, fontSize: 12)),
                  Text(
                    v,
                    style: const TextStyle(
                      color: _escuro,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        caixa(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                decoration: BoxDecoration(
                  color: _marca,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Orçamento nº',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                o.codigo,
                style: const TextStyle(
                  color: _escuro,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
        if (o.validade != null)
          caixa(campo(Icons.event_available_outlined, 'Válido até',
              OrcFmt.data(o.validade))),
        if (o.servico.isNotEmpty)
          caixa(campo(Icons.settings_outlined, 'Serviço', o.servico)),
      ],
    );
  }

  // ---------------- tabela de valores ----------------

  Widget _tabela(Orcamento o) {
    Widget cab(String a, String b) => Container(
          color: _marcaEscura,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  a,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              Text(
                b,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        );

    Widget linhaSimples(String n, String v) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(n, style: const TextStyle(color: _cinza)),
              ),
              Text(
                v,
                style: const TextStyle(
                  color: _escuro,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFFE2E8F0)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            cab('Descrição do serviço', 'Valor'),
            for (final i in o.itens)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: Color(0xFFF1F5F9)),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.check_circle_outline_rounded,
                        color: _marca,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            i.titulo,
                            style: const TextStyle(
                              color: _escuro,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (i.quantidade != 1)
                            Text(
                              '${OrcFmt.quantidade(i.quantidade)} x '
                              '${OrcFmt.moeda(i.valor)}',
                              style: const TextStyle(
                                color: _cinza,
                                fontSize: 13,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      OrcFmt.moeda(i.total),
                      style: const TextStyle(
                        color: _escuro,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            if (o.desconto > 0) ...[
              const SizedBox(height: 6),
              linhaSimples('Subtotal', OrcFmt.moeda(o.subtotal)),
              linhaSimples('Desconto', '- ${OrcFmt.moeda(o.desconto)}'),
              const SizedBox(height: 6),
            ],
            Container(
              color: _marcaClara,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Valor total',
                      style: TextStyle(
                        color: _escuro,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Text(
                    OrcFmt.moeda(o.total),
                    style: const TextStyle(
                      color: _escuro,
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- equipamento, garantia, pagamento ----------------

  Widget _detalhes(Orcamento o) {
    final linhas = <(IconData, String, String)>[
      (Icons.devices_other_rounded, 'Equipamento', o.equipamentoCompleto),
      (Icons.build_circle_outlined, 'O que será feito', o.t('descricao')),
      if (o.garantiaDias > 0)
        (
          Icons.verified_user_outlined,
          'Garantia',
          [
            '${o.garantiaDias} dias',
            (_config['garantia_termos'] ?? '').toString().trim(),
          ].where((t) => t.isNotEmpty).join('\n'),
        ),
      (Icons.payments_outlined, 'Pagamento', o.t('condicoes_pagamento')),
      (Icons.info_outline_rounded, 'Observações', o.t('observacoes')),
    ].where((l) => l.$3.isNotEmpty).toList();

    if (linhas.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            for (final l in linhas)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(l.$1, color: _marca, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.$2,
                            style: const TextStyle(
                              color: _cinza,
                              fontSize: 12.5,
                            ),
                          ),
                          Text(
                            l.$3,
                            style: const TextStyle(
                              color: _escuro,
                              fontSize: 15,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---------------- resposta já dada / vencimento ----------------

  Widget _situacao(Orcamento o) {
    final (Color, IconData, String)? faixa = switch (o.status) {
      StatusOrcamento.aprovado => (
          _marca,
          Icons.check_circle_rounded,
          'Orçamento aprovado em ${OrcFmt.dataHora(o.respondidoEm)}. '
              '${_empresa.nome} vai combinar o atendimento com você.',
        ),
      StatusOrcamento.recusado => (
          _vermelho,
          Icons.cancel_rounded,
          'Este orçamento foi encerrado. Se mudar de ideia, fale com a '
              'empresa.',
        ),
      StatusOrcamento.vencido => (
          const Color(0xFFB45309),
          Icons.event_busy_rounded,
          'Este orçamento venceu em ${OrcFmt.data(o.validade)}. '
              'Peça um novo para a empresa.',
        ),
      _ => null,
    };

    if (faixa == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: faixa.$1.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: faixa.$1),
        ),
        child: Row(
          children: [
            Icon(faixa.$2, color: faixa.$1, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                faixa.$3,
                style: TextStyle(
                  color: faixa.$1,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- botão Aprovar ----------------

  Widget _decisao(Orcamento o) {
    if (o.status == StatusOrcamento.aprovado) {
      if (!_temWhatsapp) return const SizedBox.shrink();

      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: FilledButton.icon(
          onPressed: _avisarAprovacao,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF25D366),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 16),
            textStyle:
                const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          icon: const Icon(Icons.chat_rounded),
          label: const Text('Enviar a confirmação pelo WhatsApp'),
        ),
      );
    }

    if (o.status != StatusOrcamento.aguardando) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_aviso != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _aviso!,
                style: const TextStyle(color: Color(0xFF92400E)),
              ),
            ),
          ),
        const Text(
          'Você pode analisar o orçamento e nos informar sua decisão:',
          textAlign: TextAlign.center,
          style: TextStyle(color: _escuro, fontSize: 15.5),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _enviando ? null : _aprovar,
          style: FilledButton.styleFrom(
            backgroundColor: _marcaEscura,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 18),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textStyle:
                const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          icon: _enviando
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check_circle_rounded, size: 26),
          label: Text(_enviando ? 'Enviando...' : 'Aprovar orçamento'),
        ),
      ],
    );
  }

  // ---------------- destaques e rodapé ----------------

  Widget _destaques() {
    final texto = (_config['destaques'] ?? '').toString();
    final linhas = texto
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .take(4)
        .toList();

    final itens = linhas.isEmpty ? _destaquesPadrao : linhas;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < itens.length; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                children: [
                  Icon(_iconesDestaque[i], color: _marcaEscura, size: 30),
                  const SizedBox(height: 6),
                  Text(
                    itens[i],
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _escuro,
                      fontSize: 12,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _rodape() {
    final conteudo = Container(
      color: _marcaEscura,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Row(
        children: [
          if (_temWhatsapp) ...[
            const Icon(Icons.chat_rounded, color: Color(0xFF25D366), size: 34),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Text(
              _temWhatsapp
                  ? 'Dúvidas? Fale conosco diretamente por aqui.'
                  : 'Obrigado pela preferência!',
              style: const TextStyle(color: Colors.white, fontSize: 14.5),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              _empresa.nome,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );

    if (!_temWhatsapp) return conteudo;

    return InkWell(onTap: _falar, child: conteudo);
  }
}
