// lib/funcionalidades/nfse/apresentacao/widgets/nfse_acoes.dart
//
// Ações sobre uma nota: ver detalhes, editar, duplicar, registrar emissão,
// copiar dados, cancelar, excluir rascunho e abrir o link da nota.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/nfse_controller.dart';
import '../../dados/nfse_modelos.dart';
import 'nfse_portal.dart';
import 'nfse_widgets.dart';

enum NfseAcao {
  detalhes,
  editar,
  duplicar,
  portal,
  registrar,
  copiar,
  abrirLink,
  cancelar,
  excluir,
}

class NfseAcoes {
  final NfseController controller;
  final void Function(NfseNota nota) aoEditar;
  final void Function(NfseNota nota) aoDuplicar;

  const NfseAcoes({
    required this.controller,
    required this.aoEditar,
    required this.aoDuplicar,
  });

  // ----------------------------------------------------------
  // MENU ⋯
  // ----------------------------------------------------------

  List<PopupMenuEntry<NfseAcao>> itensMenu(NfseNota n) {
    PopupMenuItem<NfseAcao> item(
      NfseAcao acao,
      IconData icone,
      String texto, {
      Color cor = AppCores.textoPrincipal,
    }) {
      return PopupMenuItem<NfseAcao>(
        value: acao,
        child: Row(
          children: [
            Icon(icone, size: 19, color: cor),
            const SizedBox(width: 12),
            Text(texto, style: TextStyle(color: cor)),
          ],
        ),
      );
    }

    return [
      item(NfseAcao.detalhes, Icons.visibility_outlined, 'Ver detalhes'),
      if (n.podeRegistrarEmissao)
        item(
          NfseAcao.portal,
          Icons.open_in_new_rounded,
          'Emitir no portal (grátis)',
          cor: kNfseVerde,
        ),
      if (n.podeRegistrarEmissao)
        item(
          NfseAcao.registrar,
          Icons.task_alt_rounded,
          'Registrar emissão',
          cor: kNfseVerde,
        ),
      if (n.podeEditar)
        item(NfseAcao.editar, Icons.edit_outlined, 'Editar nota'),
      item(NfseAcao.duplicar, Icons.copy_all_outlined, 'Duplicar'),
      item(NfseAcao.copiar, Icons.content_copy_rounded, 'Copiar dados'),
      if (n.linkNota.isNotEmpty)
        item(NfseAcao.abrirLink, Icons.open_in_new_rounded, 'Abrir nota'),
      if (n.podeCancelar)
        item(
          NfseAcao.cancelar,
          Icons.block_rounded,
          'Cancelar nota',
          cor: AppCores.alerta,
        ),
      if (n.podeExcluir)
        item(
          NfseAcao.excluir,
          Icons.delete_outline_rounded,
          'Excluir rascunho',
          cor: AppCores.despesa,
        ),
    ];
  }

  Future<void> executar(
    BuildContext context,
    NfseAcao acao,
    NfseNota nota,
  ) async {
    switch (acao) {
      case NfseAcao.detalhes:
        await detalhes(context, nota);
        break;
      case NfseAcao.editar:
        aoEditar(nota);
        break;
      case NfseAcao.duplicar:
        aoDuplicar(nota);
        break;
      case NfseAcao.portal:
        await NfsePortal.abrir(context, controller, nota);
        break;
      case NfseAcao.registrar:
        await registrarEmissao(context, nota);
        break;
      case NfseAcao.copiar:
        await copiar(context, nota);
        break;
      case NfseAcao.abrirLink:
        await abrirLink(context, nota);
        break;
      case NfseAcao.cancelar:
        await cancelar(context, nota);
        break;
      case NfseAcao.excluir:
        await excluir(context, nota);
        break;
    }
  }

  // ----------------------------------------------------------
  // DETALHES
  // ----------------------------------------------------------

  Future<void> detalhes(BuildContext context, NfseNota n) {
    final tela = MediaQuery.of(context).size;

    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        scrollable: true,
        title: Row(
          children: [
            Expanded(
              child: Text(
                'NFS-e ${n.rotuloNumero}',
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            NfseSelo(n.status),
          ],
        ),
        content: SizedBox(
          width: (tela.width - 80).clamp(260.0, 560.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (n.ehSeguradora) ...[
                NfseLinhaInfo('Tipo', 'Nota de seguradora (várias OS)'),
                NfseLinhaInfo('Seguradora', n.seguradoraNome),
                NfseLinhaInfo(
                  'Período',
                  n.periodoInicio == null || n.periodoFim == null
                      ? ''
                      : '${NfseFmt.data(n.periodoInicio)} a '
                          '${NfseFmt.data(n.periodoFim)}',
                ),
                NfseLinhaInfo(
                  'Vencimento do pagamento',
                  NfseFmt.data(n.vencimento),
                ),
              ],
              NfseLinhaInfo('Cliente', n.tomadorNome),
              NfseLinhaInfo(
                n.tomadorTipo == 'pj' ? 'CNPJ' : 'CPF',
                NfseFmt.cpfCnpj(n.tomadorDocumento),
              ),
              NfseLinhaInfo('E-mail', n.tomadorEmail),
              NfseLinhaInfo('Telefone', NfseFmt.telefone(n.tomadorTelefone)),
              NfseLinhaInfo('Endereço', n.enderecoTomador),
              const Divider(color: AppCores.bordaEscura),
              NfseLinhaInfo('Serviço', n.descricaoServico),
              NfseLinhaInfo('Código (LC 116)', n.codigoServico),
              NfseLinhaInfo('Competência', NfseFmt.data(n.competencia)),
              NfseLinhaInfo('OS vinculada', n.numeroOs ?? ''),
              const Divider(color: AppCores.bordaEscura),
              NfseLinhaInfo('Valor do serviço', NfseFmt.moeda(n.valorServicos)),
              if (n.valorDesconto > 0)
                NfseLinhaInfo('Desconto', NfseFmt.moeda(n.valorDesconto)),
              if (n.valorDeducoes > 0)
                NfseLinhaInfo('Deduções', NfseFmt.moeda(n.valorDeducoes)),
              NfseLinhaInfo(
                'ISS',
                '${NfseFmt.moeda(n.valorIss)} '
                    '(${NfseFmt.numeroTexto(n.aliquotaIss)}%'
                    '${n.issRetido ? ', retido' : ''})',
              ),
              NfseLinhaInfo(
                'Valor líquido',
                NfseFmt.moeda(n.valorLiquido),
                destaque: true,
              ),
              if (n.numeroNfse.isNotEmpty ||
                  n.codigoVerificacao.isNotEmpty ||
                  n.dataEmissao != null) ...[
                const Divider(color: AppCores.bordaEscura),
                NfseLinhaInfo('Nº da NFS-e', n.numeroNfse),
                NfseLinhaInfo('Cód. verificação', n.codigoVerificacao),
                NfseLinhaInfo('Emitida em', NfseFmt.data(n.dataEmissao)),
              ],
              NfseLinhaInfo('Link', n.linkNota),
              NfseLinhaInfo('Motivo da rejeição', n.motivoRejeicao),
              NfseLinhaInfo('Motivo do cancelamento', n.motivoCancelamento),
              NfseLinhaInfo('Observações', n.observacoes),
            ],
          ),
        ),
        actions: [
          if (n.podeRegistrarEmissao)
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                registrarEmissao(context, n);
              },
              child: const Text('Registrar emissão'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------
  // REGISTRAR EMISSÃO
  // ----------------------------------------------------------

  Future<void> registrarEmissao(BuildContext context, NfseNota n) async {
    final id = n.id;

    if (id == null) return;

    final numero = TextEditingController();
    final codigo = TextEditingController();
    final link = TextEditingController();
    var data = DateTime.now();
    String? erro;
    String? aviso;

    final confirmou = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppCores.cardEscuro,
          scrollable: true,
          title: const Text(
            'Registrar emissão',
            style: TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Use depois de emitir a nota no portal da prefeitura. '
                  'Os dados ficam guardados aqui para consulta e relatórios.',
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
                if (n.ehSeguradora && n.vencimento != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Ao salvar, ${NfseFmt.moeda(n.valorLiquido)} entra no fluxo '
                    'de caixa em ${NfseFmt.data(n.vencimento)} (recebimento '
                    'pendente) e deixa de contar nas OS desta nota.',
                    style: const TextStyle(
                      color: AppCores.graficoAzul,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                NfseBotao(
                  texto: 'Importar do XML da nota',
                  icone: Icons.upload_file_rounded,
                  primario: false,
                  aoPressionar: () async {
                    final r = await NfsePortal.pedirEImportar(
                      ctx,
                      n,
                      controller.configAtual,
                    );

                    if (r == null) return;

                    setLocal(() {
                      if (r.numero.isNotEmpty) numero.text = r.numero;
                      if (r.chave.isNotEmpty) codigo.text = r.chave;
                      if (r.dataEmissao != null) data = r.dataEmissao!;
                      erro = null;
                      aviso = r.avisos.isEmpty ? null : r.avisos.join('\n');
                    });
                  },
                ),
                if (aviso != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      aviso!,
                      style: const TextStyle(
                        color: AppCores.alerta,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                NfseCampo(
                  rotulo: 'Número da NFS-e',
                  obrigatorio: true,
                  controller: numero,
                  erro: erro,
                ),
                const SizedBox(height: 12),
                NfseCampo(
                  rotulo: 'Chave de acesso / cód. de verificação',
                  controller: codigo,
                ),
                const SizedBox(height: 12),
                NfseCampo(
                  rotulo: 'Data de emissão',
                  controller: TextEditingController(text: NfseFmt.data(data)),
                  leitura: true,
                  icone: Icons.event_outlined,
                  aoTocar: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: data,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 1)),
                    );

                    if (d != null) setLocal(() => data = d);
                  },
                ),
                const SizedBox(height: 12),
                NfseCampo(
                  rotulo: 'Link da nota (PDF ou consulta)',
                  controller: link,
                  dica: 'https://...',
                  teclado: TextInputType.url,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                if (numero.text.trim().isEmpty) {
                  setLocal(() => erro = 'Informe o número da NFS-e.');
                  return;
                }

                Navigator.pop(ctx, true);
              },
              style: FilledButton.styleFrom(backgroundColor: kNfseVerdeEscuro),
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );

    final numeroTxt = numero.text;
    final codigoTxt = codigo.text;
    final linkTxt = link.text;

    numero.dispose();
    codigo.dispose();
    link.dispose();

    if (confirmou != true || !context.mounted) return;

    try {
      await controller.registrarEmissao(
        id: id,
        numeroNfse: numeroTxt,
        dataEmissao: data,
        codigoVerificacao: codigoTxt,
        link: linkTxt,
      );

      if (context.mounted) nfseAviso(context, 'Emissão registrada.');
    } catch (e) {
      if (context.mounted) {
        nfseAviso(context, controller.mensagemDe(e), erro: true);
      }
    }
  }

  // ----------------------------------------------------------
  // CANCELAR
  // ----------------------------------------------------------

  Future<void> cancelar(BuildContext context, NfseNota n) async {
    final id = n.id;

    if (id == null) return;

    final motivo = TextEditingController();
    String? erro;

    final confirmou = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppCores.cardEscuro,
          scrollable: true,
          title: const Text(
            'Cancelar nota',
            style: TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'A nota ${n.rotuloNumero} será marcada como cancelada aqui '
                  'e deixa de entrar nos relatórios. Lembre-se de cancelar '
                  'também no portal da prefeitura, dentro do prazo permitido.'
                  '${n.ehSeguradora ? '\n\nO recebimento agendado no fluxo de caixa será removido e o valor volta a contar nas OS.' : ''}',
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 14),
                NfseCampo(
                  rotulo: 'Motivo do cancelamento',
                  obrigatorio: true,
                  controller: motivo,
                  linhas: 3,
                  erro: erro,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Voltar'),
            ),
            FilledButton(
              onPressed: () {
                if (motivo.text.trim().length < 5) {
                  setLocal(() => erro = 'Explique o motivo (mín. 5 letras).');
                  return;
                }

                Navigator.pop(ctx, true);
              },
              style: FilledButton.styleFrom(backgroundColor: AppCores.alerta),
              child: const Text('Cancelar nota'),
            ),
          ],
        ),
      ),
    );

    final motivoTxt = motivo.text;

    motivo.dispose();

    if (confirmou != true || !context.mounted) return;

    try {
      await controller.cancelar(id, motivoTxt);

      if (context.mounted) nfseAviso(context, 'Nota cancelada.');
    } catch (e) {
      if (context.mounted) {
        nfseAviso(context, controller.mensagemDe(e), erro: true);
      }
    }
  }

  // ----------------------------------------------------------
  // EXCLUIR RASCUNHO
  // ----------------------------------------------------------

  Future<void> excluir(BuildContext context, NfseNota n) async {
    final id = n.id;

    if (id == null) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text(
          'Excluir rascunho?',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          'O rascunho ${n.rotuloNumero} de ${n.tomadorNome} será apagado e '
          'não pode ser recuperado.',
          style: const TextStyle(color: AppCores.textoSecundario),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Voltar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppCores.despesa),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );

    if (ok != true || !context.mounted) return;

    try {
      await controller.excluirRascunho(id);

      if (context.mounted) nfseAviso(context, 'Rascunho excluído.');
    } catch (e) {
      if (context.mounted) {
        nfseAviso(context, controller.mensagemDe(e), erro: true);
      }
    }
  }

  // ----------------------------------------------------------
  // COPIAR / ABRIR
  // ----------------------------------------------------------

  Future<void> copiar(BuildContext context, NfseNota n) async {
    final linhas = <String>[
      'NFS-e ${n.rotuloNumero} · ${n.status.rotulo}',
      'Cliente: ${n.tomadorNome}',
      if (n.tomadorDocumento.isNotEmpty)
        '${n.tomadorTipo == 'pj' ? 'CNPJ' : 'CPF'}: '
            '${NfseFmt.cpfCnpj(n.tomadorDocumento)}',
      'Serviço: ${n.descricaoServico}',
      'Valor: ${NfseFmt.moeda(n.valorServicos)}',
      'ISS: ${NfseFmt.moeda(n.valorIss)}',
      'Líquido: ${NfseFmt.moeda(n.valorLiquido)}',
      if (n.dataEmissao != null) 'Emitida em: ${NfseFmt.data(n.dataEmissao)}',
      if (n.codigoVerificacao.isNotEmpty)
        'Cód. verificação: ${n.codigoVerificacao}',
      if (n.linkNota.isNotEmpty) 'Link: ${n.linkNota}',
    ];

    await Clipboard.setData(ClipboardData(text: linhas.join('\n')));

    if (context.mounted) nfseAviso(context, 'Dados da nota copiados.');
  }

  Future<void> abrirLink(BuildContext context, NfseNota n) async {
    var texto = n.linkNota.trim();

    if (texto.isEmpty) {
      nfseAviso(context, 'Esta nota ainda não tem um link guardado.');
      return;
    }

    if (!texto.startsWith('http')) texto = 'https://$texto';

    final uri = Uri.tryParse(texto);

    if (uri == null) {
      nfseAviso(context, 'O link guardado não é válido.', erro: true);
      return;
    }

    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);

      if (!ok && context.mounted) {
        nfseAviso(context, 'Não foi possível abrir o link.', erro: true);
      }
    } catch (_) {
      if (context.mounted) {
        nfseAviso(context, 'Não foi possível abrir o link.', erro: true);
      }
    }
  }
}
