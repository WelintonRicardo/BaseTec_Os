// lib/funcionalidades/nfse/apresentacao/widgets/nfse_portal.dart
//
// Emissão assistida: painel com os dados da nota prontos para copiar no
// Emissor Nacional (gratuito) e importação do XML da nota emitida.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/nfse_controller.dart';
import '../../dados/nfse_modelos.dart';
import '../../dados/nfse_xml.dart';
import 'nfse_acoes.dart';
import 'nfse_widgets.dart';

const String kNfsePortalUrl = 'https://www.nfse.gov.br/EmissorNacional';

/// Resultado da importação do XML, já conferido com a nota.
class NfseImportacao {
  final String numero;
  final String chave;
  final DateTime? dataEmissao;
  final List<String> avisos;

  const NfseImportacao({
    required this.numero,
    required this.chave,
    this.dataEmissao,
    this.avisos = const [],
  });
}

class NfsePortal {
  NfsePortal._();

  // ----------------------------------------------------------
  // PAINEL "EMITIR NO PORTAL"
  // ----------------------------------------------------------

  static Future<void> abrir(
    BuildContext context,
    NfseController controller,
    NfseNota nota,
  ) {
    final tela = MediaQuery.of(context).size;

    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppCores.cardEscuro,
        insetPadding: const EdgeInsets.all(12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 640,
            maxHeight: tela.height * 0.92,
          ),
          child: _PainelPortal(controller: controller, nota: nota),
        ),
      ),
    );
  }

  static Future<void> abrirSite(BuildContext context) async {
    try {
      final ok = await launchUrl(
        Uri.parse(kNfsePortalUrl),
        mode: LaunchMode.externalApplication,
      );

      if (!ok && context.mounted) {
        nfseAviso(context, 'Não foi possível abrir o portal.', erro: true);
      }
    } catch (_) {
      if (context.mounted) {
        nfseAviso(context, 'Não foi possível abrir o portal.', erro: true);
      }
    }
  }

  // ----------------------------------------------------------
  // IMPORTAR XML
  // ----------------------------------------------------------

  /// Pede o XML (colado), lê e confere com a nota. Null se cancelado.
  static Future<NfseImportacao?> pedirEImportar(
    BuildContext context,
    NfseNota nota,
    NfseConfig config,
  ) async {
    final campo = TextEditingController();
    String? erro;

    final xml = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppCores.cardEscuro,
          scrollable: true,
          title: const Text(
            'Importar XML da nota',
            style: TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'No Emissor Nacional, baixe o XML da nota emitida, abra o '
                  'arquivo, copie todo o texto (Ctrl+A, Ctrl+C) e cole aqui. '
                  'O sistema lê número, chave de acesso e data sozinho.',
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 12),
                NfseCampo(
                  rotulo: 'Conteúdo do XML',
                  controller: campo,
                  linhas: 8,
                  dica: '<NFSe ...> ... </NFSe>',
                  erro: erro,
                  sufixo: IconButton(
                    tooltip: 'Colar',
                    icon: const Icon(Icons.content_paste_rounded),
                    onPressed: () async {
                      final d = await Clipboard.getData(Clipboard.kTextPlain);

                      if (d?.text != null) {
                        setLocal(() => campo.text = d!.text!);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                if (NfseXml.ler(campo.text) == null) {
                  setLocal(() => erro =
                      'Isso não parece o XML de uma NFS-e. Copie o arquivo '
                      'inteiro, começando em "<".');
                  return;
                }

                Navigator.pop(ctx, campo.text);
              },
              style: FilledButton.styleFrom(backgroundColor: kNfseVerdeEscuro),
              child: const Text('Ler XML'),
            ),
          ],
        ),
      ),
    );

    campo.dispose();

    if (xml == null) return null;

    final lida = NfseXml.ler(xml);

    if (lida == null) return null;

    final avisos = <String>[];
    final cnpjConfig = NfseFmt.digitos(config.cnpj);

    if (lida.prestadorCnpj.isNotEmpty &&
        cnpjConfig.isNotEmpty &&
        lida.prestadorCnpj != cnpjConfig) {
      avisos.add(
        'Atenção: o CNPJ do prestador no XML '
        '(${NfseFmt.cpfCnpj(lida.prestadorCnpj)}) é diferente do CNPJ '
        'configurado. Confira se é a nota certa.',
      );
    }

    if (lida.valorServico != null &&
        (lida.valorServico! - nota.valorServicos).abs() > 0.009) {
      avisos.add(
        'O valor no XML (${NfseFmt.moeda(lida.valorServico)}) é diferente do '
        'valor da nota (${NfseFmt.moeda(nota.valorServicos)}).',
      );
    }

    final docNota = NfseFmt.digitos(nota.tomadorDocumento);

    if (lida.tomadorDocumento.isNotEmpty &&
        docNota.isNotEmpty &&
        lida.tomadorDocumento != docNota) {
      avisos.add('O CPF/CNPJ do cliente no XML não bate com o da nota.');
    }

    if (lida.numero.isEmpty) {
      avisos.add('O número da nota não veio no XML: digite-o manualmente.');
    }

    return NfseImportacao(
      numero: lida.numero,
      chave: lida.chave,
      dataEmissao: lida.dataEmissao,
      avisos: avisos,
    );
  }
}

// ============================================================
// PAINEL
// ============================================================

class _PainelPortal extends StatelessWidget {
  final NfseController controller;
  final NfseNota nota;

  const _PainelPortal({required this.controller, required this.nota});

  List<(String, String, List<(String, String)>)> _grupos() {
    final n = nota;
    final ehPj = n.tomadorTipo == 'pj';

    String v(String s) => s.trim();

    return [
      (
        'Tomador (cliente)',
        'Etapa "Pessoas" do emissor',
        [
          (ehPj ? 'CNPJ' : 'CPF', NfseFmt.digitos(n.tomadorDocumento)),
          ('Nome / Razão social', v(n.tomadorNome)),
          ('E-mail', v(n.tomadorEmail)),
          ('Telefone', NfseFmt.digitos(n.tomadorTelefone)),
          ('CEP', NfseFmt.digitos(n.tomadorCep)),
          ('Logradouro', v(n.tomadorLogradouro)),
          ('Número', v(n.tomadorNumero)),
          ('Complemento', v(n.tomadorComplemento)),
          ('Bairro', v(n.tomadorBairro)),
          ('Cidade / UF', [v(n.tomadorCidade), v(n.tomadorUf)]
              .where((e) => e.isNotEmpty)
              .join(' / ')),
        ],
      ),
      (
        'Serviço',
        'Etapa "Serviço" do emissor',
        [
          ('Código do serviço (LC 116)', v(n.codigoServico)),
          ('Descrição do serviço', v(n.descricaoServico)),
          ('Competência', NfseFmt.data(n.competencia)),
        ],
      ),
      (
        'Valores',
        'Etapa "Valores" do emissor',
        [
          ('Valor do serviço', NfseFmt.numeroTexto(n.valorServicos)),
          if (n.valorDesconto > 0)
            ('Desconto incondicionado', NfseFmt.numeroTexto(n.valorDesconto)),
          ('Alíquota do ISS (%)', NfseFmt.numeroTexto(n.aliquotaIss)),
          ('ISS retido', n.issRetido ? 'Sim' : 'Não'),
        ],
      ),
    ];
  }

  String _tudo() {
    final b = StringBuffer();

    for (final g in _grupos()) {
      b.writeln(g.$1.toUpperCase());

      for (final c in g.$3) {
        if (c.$2.isNotEmpty) b.writeln('${c.$1}: ${c.$2}');
      }

      b.writeln();
    }

    return b.toString().trim();
  }

  @override
  Widget build(BuildContext context) {
    final grupos = _grupos();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 8, 0),
          child: Row(
            children: [
              const Icon(Icons.open_in_new_rounded, color: kNfseVerde),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Emitir no portal · NFS-e ${nota.rotuloNumero}',
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
            children: [
              const Text(
                'Emissor Nacional é gratuito. Entre com o gov.br da empresa, '
                'abra "Nova NFS-e" e copie os dados abaixo em cada etapa. '
                'Depois de emitir, baixe o XML e importe aqui.',
                style: TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  NfseBotao(
                    texto: 'Abrir Emissor Nacional',
                    icone: Icons.open_in_new_rounded,
                    aoPressionar: () => NfsePortal.abrirSite(context),
                  ),
                  NfseBotao(
                    texto: 'Copiar tudo',
                    icone: Icons.copy_all_rounded,
                    primario: false,
                    aoPressionar: () async {
                      await Clipboard.setData(ClipboardData(text: _tudo()));

                      if (context.mounted) {
                        nfseAviso(context, 'Todos os dados copiados.');
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              for (final g in grupos) ...[
                Text(
                  g.$1,
                  style: const TextStyle(
                    color: kNfseVerde,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  g.$2,
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(height: 4),
                for (final c in g.$3) _LinhaCopiar(rotulo: c.$1, valor: c.$2),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.end,
            children: [
              NfseBotao(
                texto: 'Já emiti: registrar',
                icone: Icons.task_alt_rounded,
                aoPressionar: () {
                  Navigator.pop(context);

                  NfseAcoes(
                    controller: controller,
                    aoEditar: (_) {},
                    aoDuplicar: (_) {},
                  ).registrarEmissao(context, nota);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LinhaCopiar extends StatelessWidget {
  final String rotulo;
  final String valor;

  const _LinhaCopiar({required this.rotulo, required this.valor});

  @override
  Widget build(BuildContext context) {
    final vazio = valor.trim().isEmpty;

    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: AppCores.superficie,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rotulo,
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  vazio ? '(não informado)' : valor,
                  style: TextStyle(
                    color: vazio
                        ? AppCores.textoCinza
                        : AppCores.textoBranco,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copiar',
            onPressed: vazio
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: valor));

                    if (context.mounted) {
                      nfseAviso(context, '"$rotulo" copiado.');
                    }
                  },
            icon: const Icon(Icons.copy_rounded, size: 19),
          ),
        ],
      ),
    );
  }
}
