import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../compartilhado/assinatura_util.dart';

/// Página pública (somente leitura) aberta pelo link de compartilhamento da OS.
/// Mostra a identidade da empresa, os dados do atendimento e as evidências.
///
/// Também é usada dentro do app, pela equipe da empresa (menu da OS):
/// - [osId] informado: abre a OS direto (sem criar link), com botão voltar;
/// - [baixarAoAbrir]: já gera o PDF assim que a página termina de carregar.
class OsVisualizadorPage extends StatefulWidget {
  final String? token;
  final int? osId;
  final bool baixarAoAbrir;

  const OsVisualizadorPage({
    super.key,
    this.token,
    this.osId,
    this.baixarAoAbrir = false,
  });

  bool get embutida => osId != null;

  @override
  State<OsVisualizadorPage> createState() => _OsVisualizadorPageState();
}

class _OsVisualizadorPageState extends State<OsVisualizadorPage> {
  static const _corPadrao = Color(0xFF123D62);

  final GlobalKey _chaveCaptura = GlobalKey();

  Map<String, dynamic>? _dados;
  bool _carregando = true;
  bool _gerandoPdf = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final resposta = await Supabase.instance.client.functions.invoke(
        'visualizar-os-compartilhado',
        body: widget.osId != null
            ? {'os_id': widget.osId}
            : {'token': widget.token},
      );
      if (resposta.status != 200 || resposta.data is! Map) {
        throw Exception(resposta.data is Map
            ? resposta.data['erro'] ?? 'Link inválido ou expirado.'
            : 'Link inválido ou expirado.');
      }
      if (!mounted) return;
      setState(() {
        _dados = Map<String, dynamic>.from(resposta.data);
        _carregando = false;
      });

      if (widget.baixarAoAbrir) {
        // Dá tempo das fotos e assinaturas carregarem antes de gerar o PDF.
        Future.delayed(const Duration(milliseconds: 2500), () {
          if (mounted) _baixarPdf();
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.toString().replaceFirst('Exception: ', '');
        _carregando = false;
      });
    }
  }

  // ------------------------------------------------------------------
  // Utilidades
  // ------------------------------------------------------------------

  String _texto(dynamic v) =>
      v == null || v.toString().trim().isEmpty || v.toString() == 'null'
          ? ''
          : v.toString().trim();

  Color _cor(dynamic hex) {
    final h = _texto(hex).replaceAll('#', '');
    if (h.length == 6) {
      final n = int.tryParse(h, radix: 16);
      if (n != null) return Color(0xFF000000 | n);
    }
    return _corPadrao;
  }

  String _dois(int n) => n.toString().padLeft(2, '0');

  String _dataHora(dynamic v) {
    final d = DateTime.tryParse(_texto(v))?.toLocal();
    if (d == null) return '';
    return '${_dois(d.day)}/${_dois(d.month)}/${d.year} '
        '${_dois(d.hour)}:${_dois(d.minute)}';
  }

  String _data(dynamic v) {
    final d = DateTime.tryParse(_texto(v))?.toLocal();
    if (d == null) return '';
    return '${_dois(d.day)}/${_dois(d.month)}/${d.year}';
  }

  /// "EM_EXECUCAO" -> "Em execução"; "concluida" -> "Concluída".
  String _status(dynamic v) {
    final t = _texto(v).replaceAll('_', ' ').toLowerCase();
    if (t.isEmpty) return '';
    const mapa = {
      'em execucao': 'Em execução',
      'em deslocamento': 'Em deslocamento',
      'aguardando peca': 'Aguardando peça',
      'concluida': 'Concluída',
      'concluido': 'Concluída',
      'cliente ausente': 'Cliente ausente',
      'pendente': 'Pendente',
      'cancelada': 'Cancelada',
      'finalizado': 'Finalizada',
    };
    return mapa[t] ?? t[0].toUpperCase() + t.substring(1);
  }

  Color _corStatus(String s) {
    final t = s.toLowerCase();
    if (t.contains('conclu') || t.contains('finaliz')) return const Color(0xFF16A34A);
    if (t.contains('cancel') || t.contains('ausente')) return const Color(0xFFDC2626);
    if (t.contains('execu') || t.contains('desloc')) return const Color(0xFF2563EB);
    return const Color(0xFFD97706);
  }

  String _duracao(dynamic ini, dynamic fim) {
    final a = DateTime.tryParse(_texto(ini));
    final b = DateTime.tryParse(_texto(fim));
    if (a == null || b == null || !b.isAfter(a)) return '';
    final m = b.difference(a).inMinutes;
    if (m < 60) return '$m min';
    return '${m ~/ 60} h ${_dois(m % 60)} min';
  }

  String _juntar(List<dynamic> itens, [String sep = ', ']) =>
      itens.map(_texto).where((e) => e.isNotEmpty).join(sep);

  // ------------------------------------------------------------------
  // Copiar campo ao tocar
  // ------------------------------------------------------------------

  Future<void> _copiar(String rotulo, String valor) async {
    if (valor.trim().isEmpty) return;

    await Clipboard.setData(ClipboardData(text: valor.trim()));

    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          content: Text('$rotulo copiado'),
        ),
      );
  }

  /// Envolve um trecho para copiar o valor com um toque.
  Widget _copiavel(String rotulo, String valor, Widget filho) {
    if (valor.trim().isEmpty) return filho;

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _copiar(rotulo, valor),
      child: filho,
    );
  }

  // ------------------------------------------------------------------
  // PDF (gerado a partir da própria página, igual ao que se vê na tela)
  // ------------------------------------------------------------------

  Future<void> _baixarPdf() async {
    if (_gerandoPdf || _dados == null) return;

    setState(() => _gerandoPdf = true);

    try {
      await WidgetsBinding.instance.endOfFrame;

      final alvo = _chaveCaptura.currentContext?.findRenderObject();

      if (alvo is! RenderRepaintBoundary) {
        throw Exception('A página ainda não está pronta.');
      }

      final largura = alvo.size.width;
      final escala = (1400 / largura).clamp(1.0, 3.0).toDouble();

      final imagem = await alvo.toImage(pixelRatio: escala);
      final dados = await imagem.toByteData(format: ui.ImageByteFormat.png);

      if (dados == null) throw Exception('Não foi possível gerar a imagem.');

      const larguraPdf = 595.0;
      final alturaPdf = larguraPdf * imagem.height / imagem.width;

      final figura = pw.MemoryImage(dados.buffer.asUint8List());

      final documento = pw.Document();

      documento.addPage(
        pw.Page(
          pageFormat: PdfPageFormat(larguraPdf, alturaPdf),
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Image(
            figura,
            width: larguraPdf,
            height: alturaPdf,
            fit: pw.BoxFit.fill,
          ),
        ),
      );

      final os = Map<String, dynamic>.from(_dados!['os'] as Map? ?? {});

      final numero = (_texto(os['numero_os']).isNotEmpty
              ? _texto(os['numero_os'])
              : _texto(os['numero_assistencia']))
          .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-');

      await Printing.sharePdf(
        bytes: await documento.save(),
        filename: 'OS_${numero.isEmpty ? 'atendimento' : numero}.pdf',
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível gerar o PDF: $e')),
      );
    } finally {
      if (mounted) setState(() => _gerandoPdf = false);
    }
  }

  PreferredSizeWidget? _barraEmbutida([String titulo = 'Ordem de Serviço']) {
    if (!widget.embutida) return null;

    return AppBar(
      backgroundColor: _navy,
      foregroundColor: Colors.white,
      title: Text(titulo),
    );
  }

  // ------------------------------------------------------------------
  // Tela
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (_carregando) {
      return Scaffold(
        backgroundColor: const Color(0xFFF4F6F8),
        appBar: _barraEmbutida(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_dados == null) return _telaErro();

    final os = Map<String, dynamic>.from(_dados!['os'] as Map? ?? {});
    final execucao = Map<String, dynamic>.from(_dados!['execucao'] as Map? ?? {});
    final midias = Map<String, dynamic>.from(_dados!['evidencias'] as Map? ?? {});
    final empresa = Map<String, dynamic>.from(_dados!['empresa'] as Map? ?? {});

    final cor = _cor(empresa['cor']);
    final numero = _texto(os['numero_os']).isNotEmpty
        ? _texto(os['numero_os'])
        : _texto(os['numero_assistencia']);
    final status = _status(execucao['status_final'] ?? os['status']);

    final endereco = _juntar([
      _texto(os['endereco']).isNotEmpty
          ? os['endereco']
          : os['rua'] ?? os['logradouro'],
      os['numero'],
      os['complemento'],
      os['bairro'],
      os['cidade'],
      os['uf'],
      os['cep'],
    ]);

    final equipamento = _juntar(
        [
          _texto(os['tipo_equipamento']).isNotEmpty
              ? os['tipo_equipamento']
              : os['equipamento'],
          os['marca'],
          os['modelo'],
        ], ' ');

    final agendamento = _juntar([
      _data(os['data_agendamento']),
      _texto(os['hora_inicio']),
      _texto(os['hora_fim']),
    ], ' · ');

    final inicio = _dataHora(execucao['inicio_execucao']);
    final fim = _dataHora(execucao['fim_execucao']);
    final duracao = _duracao(execucao['inicio_execucao'], execucao['fim_execucao']);

    final fotos = <MapEntry<String, String>>[
      for (final e in {
        'Foto inicial': midias['foto_inicio'],
        'Foto final': midias['foto_fim'],
      }.entries)
        if (_texto(e.value).isNotEmpty) MapEntry(e.key, _texto(e.value)),
    ];
    // Título + nome de quem assinou (técnico vem do cadastro no Supabase;
    // cliente é o nome digitado pelo técnico no atendimento).
    final nomeCliente = _texto(execucao['assinante_cliente_nome']).isNotEmpty
        ? _texto(execucao['assinante_cliente_nome'])
        : _texto(os['nome_segurado'] ?? os['cliente']);
    final nomeTecnico = _texto(_dados!['tecnico_nome']);

    final assinaturas = <MapEntry<String, String>>[
      if (_texto(midias['assinatura_cliente']).isNotEmpty)
        MapEntry(
          nomeCliente.isEmpty
              ? 'Assinatura do cliente'
              : 'Assinatura do cliente|$nomeCliente',
          _texto(midias['assinatura_cliente']),
        ),
      if (_texto(midias['assinatura_tecnico']).isNotEmpty)
        MapEntry(
          nomeTecnico.isEmpty
              ? 'Assinatura do técnico'
              : 'Assinatura do técnico|$nomeTecnico',
          _texto(midias['assinatura_tecnico']),
        ),
    ];

    final relato = <MapEntry<String, String>>[
      MapEntry('Solicitação do cliente', _texto(execucao['solicitacao_cliente'])),
      MapEntry('Defeito constatado', _texto(execucao['defeito_constatado'])),
      MapEntry('Solução aplicada', _texto(execucao['solucao_aplicada'])),
      MapEntry('Observações',
          _texto(execucao['observacao_final'] ?? os['informacoes_adicionais'])),
      // Só vem preenchido quando a empresa escolheu mostrar a garantia em
      // todas as OS (Configurações > Informações comerciais).
      MapEntry('Garantia', _texto(_dados!['garantia'])),
    ].where((e) => e.value.isNotEmpty).toList();

    final cliente = _texto(os['nome_segurado'] ?? os['cliente']);
    final agenda = agendamento;

    final atendimentoEsq = <MapEntry<String, MapEntry<IconData, String>>>[
      MapEntry('Serviço', MapEntry(Icons.build_outlined, _texto(os['servico'] ?? os['tipo_servico']))),
      MapEntry('Equipamento', MapEntry(Icons.layers_outlined, equipamento)),
      MapEntry('Telefone', MapEntry(Icons.phone_outlined, _texto(os['telefone']))),
      MapEntry('Endereço', MapEntry(Icons.location_on_outlined, endereco)),
      MapEntry('Agendamento', MapEntry(Icons.event_outlined, agenda)),
      MapEntry('Atendimento', MapEntry(Icons.schedule_outlined,
          _juntar([inicio, fim.isEmpty ? '' : 'até $fim', duracao.isEmpty ? '' : '($duracao)'], ' '))),
    ].where((e) => e.value.value.isNotEmpty).toList();

    final iconesRelato = <String, IconData>{
      'Solicitação do cliente': Icons.event_note_outlined,
      'Defeito constatado': Icons.warning_amber_rounded,
      'Solução aplicada': Icons.settings_outlined,
      'Observações': Icons.notes_rounded,
      'Garantia': Icons.verified_user_outlined,
    };

    return Scaffold(
      backgroundColor: const Color(0xFFEAF0F5),
      appBar: _barraEmbutida(numero.isEmpty ? 'Ordem de Serviço' : 'OS $numero'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _gerandoPdf ? null : _baixarPdf,
        backgroundColor: _gerandoPdf ? Colors.grey : _navy2,
        foregroundColor: Colors.white,
        icon: _gerandoPdf
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.picture_as_pdf_rounded),
        label: Text(_gerandoPdf ? 'Gerando PDF...' : 'Baixar PDF'),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 80),
          child: RepaintBoundary(
            key: _chaveCaptura,
            child: ColoredBox(
              color: const Color(0xFFEAF0F5),
              child: Column(
            children: [
              _cabecalho(empresa),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 980),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
                    child: LayoutBuilder(builder: (context, c) {
                      final larga = c.maxWidth >= 700;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _resumo(numero, cliente, _texto(os['seguradora']), status, larga),
                          if (widget.embutida)
                            const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Text(
                                'Toque em qualquer campo para copiar.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 12, color: Color(0xFF6B7280)),
                              ),
                            ),
                          const SizedBox(height: 14),
                          if (atendimentoEsq.isNotEmpty || relato.isNotEmpty)
                            _painel(
                              'Atendimento',
                              Icons.headset_mic_outlined,
                              Padding(
                                padding: const EdgeInsets.all(18),
                                child: larga
                                    ? Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Expanded(child: _colunaItens([
                                            for (final e in atendimentoEsq)
                                              _item(e.value.key, e.key, e.value.value),
                                          ])),
                                          Container(
                                              width: 1,
                                              height: 220,
                                              margin: const EdgeInsets.symmetric(horizontal: 16),
                                              color: const Color(0xFFD7DEE6)),
                                          Expanded(child: _colunaItens([
                                            for (final e in relato)
                                              _item(iconesRelato[e.key] ?? Icons.notes_rounded,
                                                  e.key, e.value),
                                          ])),
                                        ],
                                      )
                                    : _colunaItens([
                                        for (final e in atendimentoEsq)
                                          _item(e.value.key, e.key, e.value.value),
                                        for (final e in relato)
                                          _item(iconesRelato[e.key] ?? Icons.notes_rounded,
                                              e.key, e.value),
                                      ]),
                              ),
                            ),
                          if (fotos.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            _painel(
                              'Evidências',
                              Icons.photo_camera_outlined,
                              Padding(
                                padding: const EdgeInsets.all(18),
                                child: Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 18,
                                  runSpacing: 18,
                                  children: [
                                    for (final f in fotos)
                                      SizedBox(
                                        width: larga ? 360 : c.maxWidth - 36,
                                        child: _foto(f.key, f.value),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          if (assinaturas.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 14,
                              runSpacing: 14,
                              children: [
                                for (final a in assinaturas)
                                  SizedBox(
                                    width: larga
                                        ? (c.maxWidth - 14) / 2
                                        : c.maxWidth,
                                    child: _cartaoAssinatura(a.key, a.value),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      );
                    }),
                  ),
                ),
              ),
              _rodape(empresa),
            ],
          ),
            ),
          ),
        ),
      ),
    );
  }

  // ---- identidade visual (segue o modelo aprovado) ----------------------

  static const _navy = Color(0xFF0B2239);
  static const _navy2 = Color(0xFF123D62);
  static const _verde = Color(0xFF16A34A);

  Widget _logoEmpresa(Map<String, dynamic> empresa, {double altura = 56}) {
    final nome = _texto(empresa['nome']);
    final logo = _texto(empresa['logo_url']);

    return Container(
      constraints: BoxConstraints(minWidth: altura, maxWidth: 170, minHeight: altura),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8)],
      ),
      child: logo.isEmpty
          ? SizedBox(width: altura - 12, height: altura - 12, child: _inicialEmpresa(nome, _navy2))
          : Image.network(
              logo,
              height: altura - 12,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) =>
                  SizedBox(width: altura - 12, height: altura - 12, child: _inicialEmpresa(nome, _navy2)),
            ),
    );
  }

  Widget _cabecalho(Map<String, dynamic> empresa) {
    final nome = _texto(empresa['nome']);

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [_navy, _navy2],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -60,
            top: -70,
            child: Container(
              width: 190,
              height: 190,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                    colors: [Color(0xFF3B82F6), Color(0xFF7C3AED)]),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 980),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16,
                    runSpacing: 12,
                    children: [
                      _logoEmpresa(empresa),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 380),
                        child: Text(
                          nome.isEmpty ? 'Ordem de Serviço' : nome,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              height: 1.1),
                        ),
                      ),
                      Container(width: 1, height: 44, color: Colors.white30),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Ordem de Serviço',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800)),
                          Text('Compartilhamento Seguro',
                              style: TextStyle(color: Colors.white70, fontSize: 14)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _resumo(String numero, String cliente, String seguradora,
      String status, bool larga) {
    Widget bloco(IconData icone, String rotulo, String valor, {Widget? extra}) {
      return _copiavel(rotulo, valor, Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, color: _verde, size: 30),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(rotulo,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: Color(0xFF111827))),
                if (extra != null) extra else Text(valor,
                    style: const TextStyle(fontSize: 14, color: Color(0xFF374151))),
              ],
            ),
          ),
        ],
      ));
    }

    final destaque = _copiavel('Número da OS', numero, Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [Color(0xFF2563EB), Color(0xFF7C3AED)]),
        borderRadius: BorderRadius.only(
            topLeft: Radius.circular(18), bottomLeft: Radius.circular(18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.assignment_turned_in_outlined,
              color: Colors.white, size: 46),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Ordem de Serviço',
                  style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
              Text(numero.isEmpty ? '—' : 'Nº $numero',
                  style: const TextStyle(
                      color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
            ],
          ),
        ],
      ),
    ));

    final itens = [
      if (cliente.isNotEmpty) bloco(Icons.verified_user_outlined, 'Segurado', cliente),
      if (seguradora.isNotEmpty) bloco(Icons.beach_access_outlined, 'Seguradora', seguradora),
      if (status.isNotEmpty)
        bloco(Icons.check_circle_outline, 'Status', '',
            extra: Container(
              margin: const EdgeInsets.only(top: 3),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              decoration: BoxDecoration(
                  color: _corStatus(status), borderRadius: BorderRadius.circular(20)),
              child: Text(status,
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
            )),
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFD7DEE6)),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10)],
      ),
      child: larga
          ? Row(children: [
              destaque,
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  child: Wrap(
                    spacing: 28,
                    runSpacing: 12,
                    children: itens,
                  ),
                ),
              ),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                      colors: [Color(0xFF2563EB), Color(0xFF7C3AED)]),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                ),
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  const Icon(Icons.assignment_turned_in_outlined,
                      color: Colors.white, size: 38),
                  const SizedBox(width: 12),
                  Text(numero.isEmpty ? 'Ordem de Serviço' : 'OS Nº $numero',
                      style: const TextStyle(
                          color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(spacing: 24, runSpacing: 12, children: itens),
              ),
            ]),
    );
  }

  Widget _painel(String titulo, IconData icone, Widget filho) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFD7DEE6)),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [_navy, _navy2]),
            ),
            child: Row(children: [
              Icon(icone, color: Colors.white, size: 22),
              const SizedBox(width: 10),
              Text(titulo,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
            ]),
          ),
          filho,
        ],
      ),
    );
  }

  Widget _colunaItens(List<Widget> itens) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < itens.length; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            itens[i],
          ],
        ],
      );

  Widget _item(IconData icone, String rotulo, String valor) {
    return _copiavel(
      rotulo,
      valor,
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icone, color: _navy2, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: '$rotulo: ',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  TextSpan(text: valor),
                ]),
                style: const TextStyle(
                    fontSize: 15, color: Color(0xFF111827), height: 1.35),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _foto(String titulo, String url) {
    return Stack(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _ampliar(titulo, url),
          child: Container(
            height: 300,
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xFFF3F6F9),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFD7DEE6)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.network(
              url,
              fit: BoxFit.contain,
              loadingBuilder: (_, filho, p) => p == null
                  ? filho
                  : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
              errorBuilder: (_, __, ___) => const Center(
                  child: Text('Evidência indisponível.',
                      style: TextStyle(color: Color(0xFF6B7280)))),
            ),
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: const BoxDecoration(
              color: _verde,
              borderRadius:
                  BorderRadius.only(topLeft: Radius.circular(14), bottomRight: Radius.circular(14)),
            ),
            child: Text(titulo,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
          ),
        ),
      ],
    );
  }

  Widget _cartaoAssinatura(String tituloCompleto, String url) {
    final partes = tituloCompleto.split('|');
    final titulo = partes.first;
    final nome = partes.length > 1 ? partes.sublist(1).join('|') : '';
    final cliente = titulo.contains('cliente');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFD7DEE6)),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: _verde,
              child: Icon(cliente ? Icons.person_outline : Icons.build,
                  color: Colors.white, size: 19),
            ),
            const SizedBox(width: 10),
            Text(titulo,
                style: const TextStyle(
                    color: Color(0xFF111827),
                    fontSize: 17,
                    fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 10),
          Container(
            height: 130,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            padding: const EdgeInsets.all(6),
            child: _AssinaturaImagem(url: url),
          ),
          if (nome.isNotEmpty) ...[
            const SizedBox(height: 10),
            Center(
              child: Text(nome,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF111827))),
            ),
          ],
        ],
      ),
    );
  }

  Widget _inicialEmpresa(String nome, Color cor) => Center(
        child: Text(
          nome.isEmpty ? 'OS' : nome.substring(0, 1).toUpperCase(),
          style: TextStyle(
            color: cor,
            fontSize: 38,
            fontWeight: FontWeight.w900,
          ),
        ),
      );


  void _ampliar(String titulo, String url) {
    showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(titulo,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              trailing: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(c),
              ),
            ),
            Flexible(
              child: InteractiveViewer(
                child: Image.network(url, fit: BoxFit.contain),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _rodape(Map<String, dynamic> empresa) {
    final contato = _juntar([empresa['telefone'], empresa['email']], '  ·  ');
    final expira = _data(_dados?['expira_em']);
    final nome = _texto(empresa['nome']);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [_navy, _navy2]),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 18,
            runSpacing: 12,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                _logoEmpresa(empresa, altura: 46),
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 300),
                  child: Text(nome,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                ),
              ]),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (contato.isNotEmpty)
                    Text(contato,
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w700)),
                  Text(
                    expira.isEmpty
                        ? 'Acesso temporário e somente leitura'
                        : 'Acesso temporário e somente leitura · válido até $expira',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const Text('Documento gerado pelo BaseTec OS',
                      style: TextStyle(color: Colors.white54, fontSize: 11)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _telaErro() {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: _barraEmbutida(),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Card(
            margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.link_off, size: 48, color: Colors.blueGrey),
                const SizedBox(height: 16),
                const Text('Compartilhamento indisponível',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(_erro ?? 'Este link expirou ou foi revogado.',
                    textAlign: TextAlign.center),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Mostra a assinatura sempre PRETA sobre branco (corrige as antigas, que
/// foram salvas com traço branco transparente).
class _AssinaturaImagem extends StatefulWidget {
  final String url;
  const _AssinaturaImagem({required this.url});

  @override
  State<_AssinaturaImagem> createState() => _AssinaturaImagemState();
}

class _AssinaturaImagemState extends State<_AssinaturaImagem> {
  late final Future<Uint8List?> _bytes = _baixar();

  Future<Uint8List?> _baixar() async {
    try {
      final r = await http.get(Uri.parse(widget.url));
      if (r.statusCode != 200 || r.bodyBytes.isEmpty) return null;
      return await assinaturaPreta(r.bodyBytes);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        }
        final b = snap.data;
        if (b == null) {
          return Image.network(widget.url, fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Center(
                  child: Text('Assinatura indisponível.')));
        }
        return Image.memory(b, fit: BoxFit.contain);
      },
    );
  }
}
