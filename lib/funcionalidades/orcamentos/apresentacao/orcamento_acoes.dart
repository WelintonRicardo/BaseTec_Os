// lib/funcionalidades/orcamentos/apresentacao/orcamento_acoes.dart
//
// Tudo o que dá para fazer com um orçamento: enviar, PDF, responder pela
// base, reabrir, duplicar, excluir e transformar em OS.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../compartilhado/alerta/aviso_sonoro.dart';
import '../../../compartilhado/pdf/services/pdf_print_service.dart';
import '../../../compartilhado/whatsapp/whatsapp_cliente.dart';
import '../../cadastro/apresentacao/telas/cadastro_os/tela_cadastro_os.dart';
import '../dados/orcamento_mensagem.dart';
import '../dados/orcamento_modelos.dart';
import '../dados/orcamento_pdf.dart';
import '../dados/orcamento_repositorio.dart';
import 'widgets/orcamento_widgets.dart';

class OrcamentoAcoes {
  OrcamentoAcoes(this.repositorio);

  final OrcamentoRepositorio repositorio;

  EmpresaOrcamento? _empresa;

  /// OS já criadas cuja ligação com o orçamento falhou (sem internet, por
  /// exemplo). A próxima tentativa só refaz a ligação, sem criar outra OS.
  static final Map<String, int> _osSemVinculo = {};

  static String link(Orcamento o) {
    final base = kIsWeb ? Uri.base.origin : 'https://basetec-os.web.app';
    return '$base/?orcamento=${o.token}';
  }

  Future<EmpresaOrcamento> _dadosEmpresa() async =>
      _empresa ??= await repositorio.empresa();

  // ----------------------------------------------------------
  // ENVIO
  // ----------------------------------------------------------

  /// O link só abre para o cliente depois que o orçamento sai do rascunho.
  Future<bool> _liberarLink(BuildContext context, Orcamento o) async {
    if (o.status == StatusOrcamento.vencido) {
      orcAviso(
        context,
        'Este orçamento venceu. Edite e escolha uma nova validade para reenviar.',
        erro: true,
      );
      return false;
    }

    if (o.status == StatusOrcamento.rascunho) {
      await repositorio.salvar({'status': 'aguardando'}, id: o.id);
    }
    return true;
  }

  Future<void> whatsapp(BuildContext context, Orcamento o) async {
    if (WhatsappCliente.normalizarTelefone(o.telefone) == null) {
      orcAviso(
        context,
        'Coloque um telefone com DDD no orçamento para enviar por WhatsApp.',
        erro: true,
      );
      return;
    }

    try {
      if (!await _liberarLink(context, o)) return;

      final empresa = await _dadosEmpresa();
      final padroes = await repositorio.padroes();

      final modelo = padroes.msgWhatsapp.trim().isEmpty
          ? MensagemOrcamento.modeloPadrao
          : padroes.msgWhatsapp;

      final sugestao = MensagemOrcamento.montar(
        modelo,
        o,
        empresa.nome,
        link: link(o),
      );

      if (!context.mounted) return;

      // A base revê (e pode ajustar) o texto deste envio antes de mandar.
      final texto = await showDialog<String>(
        context: context,
        builder: (_) => _DialogoMensagem(inicial: sugestao, para: o.cliente),
      );
      if (texto == null || texto.trim().isEmpty || !context.mounted) return;

      await WhatsappCliente.abrirTexto(context, o.telefone, texto);
    } catch (e) {
      if (context.mounted) {
        orcAviso(context, OrcamentoRepositorio.erro(e), erro: true);
      }
    }
  }

  Future<void> copiarLink(BuildContext context, Orcamento o) async {
    try {
      if (!await _liberarLink(context, o)) return;
      await Clipboard.setData(ClipboardData(text: link(o)));
      if (context.mounted) {
        orcAviso(context, 'Link copiado. É só colar na conversa do cliente.');
      }
    } catch (e) {
      if (context.mounted) {
        orcAviso(context, OrcamentoRepositorio.erro(e), erro: true);
      }
    }
  }

  Future<void> pdf(BuildContext context, Orcamento o) async {
    orcAviso(context, 'Preparando o PDF...');
    try {
      final padroes = await repositorio.padroes();
      final bytes = await OrcamentoPdf.gerar(
        o,
        await _dadosEmpresa(),
        termosGarantia: padroes.garantiaTermos,
      );
      await PdfPrintService.compartilhar(
        bytes,
        nomeArquivo: 'orcamento_${o.codigo}',
      );
    } catch (e) {
      debugPrint('ORÇAMENTO PDF: $e');
      if (context.mounted) {
        orcAviso(context, 'Não foi possível gerar o PDF.', erro: true);
      }
    }
  }

  // ----------------------------------------------------------
  // RESPOSTA REGISTRADA PELA BASE
  // ----------------------------------------------------------

  Future<bool> aprovar(BuildContext context, Orcamento o) async {
    final ok = await _confirmar(
      context,
      titulo: 'Marcar como aprovado?',
      texto: 'Use quando o cliente aprovou por telefone, mensagem ou '
          'pessoalmente. Fica registrado que a base marcou.',
      botao: 'Aprovado',
    );
    if (!ok) return false;

    return _executar(
      context.mounted ? context : null,
      () => repositorio.salvar({'status': 'aprovado'}, id: o.id),
      'Orçamento ${o.codigo} aprovado. Agora você pode transformar em OS.',
    );
  }

  Future<bool> recusar(BuildContext context, Orcamento o) async {
    final motivo = await showDialog<String>(
      context: context,
      builder: (_) => const _DialogoMotivo(),
    );
    if (motivo == null) return false;

    return _executar(
      context.mounted ? context : null,
      () => repositorio.salvar(
        {'status': 'recusado', 'motivo_recusa': motivo},
        id: o.id,
      ),
      'Orçamento ${o.codigo} marcado como recusado.',
    );
  }

  Future<bool> reabrir(BuildContext context, Orcamento o) async {
    final ok = await _confirmar(
      context,
      titulo: 'Reabrir o orçamento?',
      texto: 'Ele volta para rascunho, a resposta atual é apagada e o link do '
          'cliente para de abrir até você enviar de novo.',
      botao: 'Reabrir',
    );
    if (!ok) return false;

    return _executar(
      context.mounted ? context : null,
      () => repositorio.salvar({'status': 'rascunho'}, id: o.id),
      'Orçamento ${o.codigo} reaberto.',
    );
  }

  Future<bool> excluir(BuildContext context, Orcamento o) async {
    final ok = await _confirmar(
      context,
      titulo: 'Excluir ${o.codigo}?',
      texto: 'O orçamento de ${o.cliente} será apagado e não dá para '
          'recuperar. O link enviado ao cliente deixa de abrir.',
      botao: 'Excluir',
      perigo: true,
    );
    if (!ok) return false;

    return _executar(
      context.mounted ? context : null,
      () => repositorio.excluir(o.id),
      'Orçamento ${o.codigo} excluído.',
    );
  }

  // ----------------------------------------------------------
  // VIRAR OS
  // ----------------------------------------------------------

  Future<bool> converterEmOs(BuildContext context, Orcamento o) async {
    var osId = _osSemVinculo[o.id];

    if (osId == null) {
      final v = o.valoresOs;

      osId = await AvisoSonoro.durante<int>(
        Navigator.of(context).push<int>(
          MaterialPageRoute<int>(
            builder: (_) => TelaCadastroOS(
              iniciais: {
                'numero_os': o.codigo,
                'seguradora': 'Particular',
                'cliente': o.cliente,
                'telefone': o.telefone,
                'cep': o.t('cep'),
                'estado': o.t('estado'),
                'cidade': o.t('cidade'),
                'bairro': o.t('bairro'),
                'rua': o.t('rua'),
                'numero': o.t('numero_casa'),
                'complemento': o.t('complemento'),
                'servico': [
                  o.servico,
                  o.t('descricao'),
                ].where((e) => e.isNotEmpty).join('\n'),
                'equipamento': o.t('equipamento'),
                'marca': o.t('marca'),
                'modelo': o.t('modelo'),
                'tecnico_id': o.tecnicoId,
                'observacoes': _itensParaTecnico(o),
                'mao_obra': _valorCampo(v.maoObra),
                'deslocamento': _valorCampo(v.deslocamento),
                'pecas': _valorCampo(v.pecas),
              },
            ),
          ),
        ),
      );

      if (osId == null) return false;
      _osSemVinculo[o.id] = osId;
    }

    final criada = osId;
    return _executar(
      context.mounted ? context : null,
      () async {
        await repositorio.vincularOs(o.id, criada);
        _osSemVinculo.remove(o.id);
      },
      'Pronto! ${o.codigo} virou OS.',
      prefixoErro: 'A OS foi criada, mas não ficou ligada ao orçamento. '
          'Toque em "Transformar em OS" de novo para ligar. ',
    );
  }

  static String _valorCampo(double v) =>
      v == 0 ? '' : v.toStringAsFixed(2).replaceAll('.', ',');

  static String _itensParaTecnico(Orcamento o) => [
        'Aprovado no orçamento ${o.codigo}:',
        for (final i in o.itens)
          '- ${OrcFmt.quantidade(i.quantidade)}x ${i.titulo}',
      ].join('\n');

  // ----------------------------------------------------------
  // APOIO
  // ----------------------------------------------------------

  Future<bool> _executar(
    BuildContext? context,
    Future<void> Function() acao,
    String sucesso, {
    String prefixoErro = '',
  }) async {
    try {
      await acao();
      if (context != null && context.mounted) orcAviso(context, sucesso);
      return true;
    } catch (e) {
      debugPrint('ORÇAMENTO: $e');
      if (context != null && context.mounted) {
        orcAviso(
          context,
          '$prefixoErro${OrcamentoRepositorio.erro(e)}',
          erro: true,
        );
      }
      return false;
    }
  }

  static Future<bool> _confirmar(
    BuildContext context, {
    required String titulo,
    required String texto,
    required String botao,
    bool perigo = false,
  }) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: OrcCores.card,
        title: Text(titulo, style: const TextStyle(color: OrcCores.texto)),
        content: Text(texto, style: const TextStyle(color: OrcCores.suave)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text(
              'Cancelar',
              style: TextStyle(color: OrcCores.suave),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(
              botao,
              style: TextStyle(
                color: perigo ? StatusOrcamento.recusado.cor : OrcCores.lima,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    return r == true;
  }
}

class _DialogoMotivo extends StatefulWidget {
  const _DialogoMotivo();

  @override
  State<_DialogoMotivo> createState() => _DialogoMotivoState();
}

class _DialogoMotivoState extends State<_DialogoMotivo> {
  final _motivo = TextEditingController();

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: OrcCores.card,
      scrollable: true,
      title: const Text(
        'Marcar como recusado',
        style: TextStyle(color: OrcCores.texto),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in const [
                'Preço',
                'Fechou com outro',
                'Desistiu do serviço',
                'Sem retorno',
              ])
                ActionChip(
                  label: Text(m),
                  onPressed: () => _motivo.text = m,
                ),
            ],
          ),
          const SizedBox(height: 14),
          OrcCampo(
            rotulo: 'Motivo (opcional)',
            controller: _motivo,
            linhas: 2,
            maximo: 300,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar', style: TextStyle(color: OrcCores.suave)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _motivo.text.trim()),
          child: Text(
            'Recusado',
            style: TextStyle(
              color: StatusOrcamento.recusado.cor,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}

/// Texto do WhatsApp deste envio: a base lê, ajusta se quiser e envia.
class _DialogoMensagem extends StatefulWidget {
  const _DialogoMensagem({required this.inicial, required this.para});

  final String inicial;
  final String para;

  @override
  State<_DialogoMensagem> createState() => _DialogoMensagemState();
}

class _DialogoMensagemState extends State<_DialogoMensagem> {
  late final _texto = TextEditingController(text: widget.inicial);

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: OrcCores.card,
      scrollable: true,
      title: Text(
        'Mensagem para ${widget.para.split(' ').first}',
        style: const TextStyle(color: OrcCores.texto),
      ),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Confira e ajuste o texto deste envio, se quiser. O modelo '
              'padrão fica em Configurações > Informações comerciais.',
              style: TextStyle(color: OrcCores.suave, fontSize: 13),
            ),
            const SizedBox(height: 12),
            OrcCampo(
              rotulo: 'Mensagem',
              controller: _texto,
              linhas: 12,
              maximo: 3000,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar', style: TextStyle(color: OrcCores.suave)),
        ),
        TextButton(
          onPressed: () => setState(() => _texto.text = widget.inicial),
          child: const Text(
            'Restaurar',
            style: TextStyle(color: OrcCores.suave),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _texto.text.trim()),
          child: const Text(
            'Enviar no WhatsApp',
            style: TextStyle(
              color: OrcCores.whatsapp,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}
