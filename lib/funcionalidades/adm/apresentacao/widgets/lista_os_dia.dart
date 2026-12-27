import '../../../../compartilhado/utils/dados_servico_os.dart';
import 'package:basetec_os/compartilhado/regras/status_os_empresa.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../../../compartilhado/utils/vinculo_os.dart';
import '../../../../compartilhado/pdf/servicos/pdf_menu_service.dart';
import '../../../../compartilhado/pdf/servicos/servico_compartilhamento_os.dart';
import '../../../../compartilhado/storage/evidencias_storage_service.dart';
import '../../../../web/os_visualizador_page.dart';

import '../../../ordens_servico/services/os_admin_service.dart';
import '../../../ordens_servico/apresentacao/dialogs/editar_os_dialog.dart';
import '../../../ordens_servico/apresentacao/dialogs/reagendar_os_dialog.dart';

import 'format_hora.dart';

/// Lista de OS.
///
/// - Padrão: mostra só as OS agendadas para [dataSelecionada].
/// - [todasAsDatas]: modo busca. Mostra as OS recebidas de qualquer data
///   (a ordem já vem da busca) e exibe a data em cada cartão.
/// - [limite]: máximo de cartões exibidos (0 = sem limite).
Widget buildListaOSDia(
  List<Map<String, dynamic>> ordensServico,
  DateTime dataSelecionada, {
  bool todasAsDatas = false,
  int limite = 0,
}) {
  final pdfMenuService = PdfMenuService();
  final servicoCompartilhamento = ServicoCompartilhamentoOS();

  final osDoDia = todasAsDatas
      ? List<Map<String, dynamic>>.from(ordensServico)
      : ordensServico.where((os) {
          final valor = os['janela_inicio_agendada'];

          if (valor == null) return false;

          try {
            final data = DateTime.parse(valor.toString()).toLocal();

            return data.year == dataSelecionada.year &&
                data.month == dataSelecionada.month &&
                data.day == dataSelecionada.day;
          } catch (_) {
            return false;
          }
        }).toList();

  if (osDoDia.isEmpty) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          todasAsDatas
              ? 'Nenhuma OS encontrada com esses critérios.'
              : 'Nenhuma OS agendada para este dia.',
          style: const TextStyle(color: AppCores.textoSecundario),
        ),
      ),
    );
  }

  final truncado = limite > 0 && osDoDia.length > limite;
  final osExibidas = truncado ? osDoDia.sublist(0, limite) : osDoDia;

  final lista = ListView.builder(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.all(12),
    itemCount: osExibidas.length,
    itemBuilder: (context, index) {
      final os = osExibidas[index];

      final numeroOs =
          os['numero_os']?.toString() ??
          os['numero_assistencia']?.toString() ??
          os['id']?.toString() ??
          '-';

      final cliente =
          os['nome_segurado']?.toString() ??
          os['cliente']?.toString() ??
          'Cliente não informado';

      final status = _statusPadrao(os['status']);

      // CHEGADA PREVISTA
      final chegada = os['previsao_chegada'] ??
          os['janela_inicio_agendada'];

      // FINAL PREVISTO
      final finalPrevisto = os['previsao_fim_atendimento'];

      // CIDADE DO ATENDIMENTO
      final cidade = _primeiroValor(os, [
        'cidade',
        'cidade_atendimento',
        'municipio',
      ]);

      // EQUIPAMENTO, O QUE FAZER E OBSERVAÇÕES
      final dadosServico = DadosServicoOS.de(os);

      return Card(
        color: AppCores.fundoEscuro,
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(
            color: AppCores.bordaEscura,
          ),
        ),
        // SelectionArea: permite selecionar e copiar (Ctrl+C) os dados do card.
        // Tocar em qualquer parte do card abre a OS completa.
        child: SelectionArea(
          child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _abrirOsNoApp(context, os),
          child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // HORÁRIO PRINCIPAL: CHEGADA PREVISTA
              Container(
                width: 70,
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 6,
                ),
                decoration: BoxDecoration(
                  color: AppCores.superficie,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 20,
                      color: AppCores.primaria,
                    ),
                    const SizedBox(height: 5),

                    // Na busca, mostra a data porque a lista mistura dias.
                    if (todasAsDatas) ...[
                      Text(
                        _dataCurta(os['janela_inicio_agendada']),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppCores.primaria,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],

                    Text(
                      formatHora(chegada?.toString()),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Chegada',
                      style: TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 12),

              // DADOS DA OS
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'OS $numeroOs',
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      cliente,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                      ),
                    ),

                    const SizedBox(height: 8),

                    _chipComVinculo(os, status),

                    const SizedBox(height: 14),

                    // CHEGADA E FINAL PREVISTO
                    Row(
                      children: [
                        Expanded(
                          child: _cardHorario(
                            titulo: 'Chegada prevista',
                            valor: chegada,
                            icone: Icons.location_on_outlined,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _cardHorario(
                            titulo: 'Final previsto',
                            valor: finalPrevisto,
                            icone: Icons.flag_outlined,
                          ),
                        ),
                      ],
                    ),

                    // CIDADE DO ATENDIMENTO
                    if (cidade != null) ...[
                      const SizedBox(height: 12),
                      _informacaoAtendimento(
                        icone: Icons.location_city,
                        titulo: 'CIDADE DO ATENDIMENTO',
                        descricao: cidade,
                      ),
                    ],

                    // EQUIPAMENTO / O QUE FAZER / OBSERVAÇÕES
                    for (final b in dadosServico.blocos) ...[
                      const SizedBox(height: 10),
                      _informacaoAtendimento(
                        icone: b.icone,
                        titulo: b.titulo,
                        descricao: b.texto,
                      ),
                    ],

                    // INFORMAÇÕES DA ROTA
                    if (os['ordem_rota'] != null ||
                        os['minutos_trecho'] != null) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          if (os['ordem_rota'] != null)
                            _infoRota(
                              Icons.alt_route,
                              'Parada ${os['ordem_rota']}',
                            ),

                          if (os['minutos_trecho'] != null)
                            _infoRota(
                              Icons.directions_car_outlined,
                              '${os['minutos_trecho']} min de trajeto',
                            ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 10),
                    SelectionContainer.disabled(
                      child: TextButton.icon(
                        onPressed: () => _abrirOsNoApp(context, os),
                        style: TextButton.styleFrom(
                          foregroundColor: AppCores.primaria,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        icon: const Icon(Icons.open_in_new_rounded, size: 17),
                        label: const Text('Ver OS completa'),
                      ),
                    ),
                  ],
                ),
              ),

              // MENU DE AÇÕES
              _BotaoMenuOs(
                os: os,
                aoSelecionar: (acao, fotos) => _executarAcao(
                  context,
                  acao,
                  os,
                  fotos,
                  pdfMenuService,
                  servicoCompartilhamento,
                ),
              ),
            ],
          ),
        ),
        ),
        ),
      );
    },
  );

  if (!truncado) return lista;

  return Column(
    children: [
      lista,
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          'Mostrando $limite de ${osDoDia.length} OS. '
          'Refine a busca ou os filtros para ver as demais.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppCores.textoSecundario,
            fontSize: 12,
          ),
        ),
      ),
    ],
  );
}

// =============================================================
// AÇÕES DO MENU
// =============================================================

Future<void> _executarAcao(
  BuildContext context,
  String acao,
  Map<String, dynamic> os,
  List<_FotoOs> fotos,
  PdfMenuService pdfMenuService,
  ServicoCompartilhamentoOS servicoCompartilhamento,
) async {
  switch (acao) {
    case 'editar':
      await showDialog(
        context: context,
        builder: (_) => EditarOsDialog(os: os),
      );
      break;

    case 'reagendar':
      await showDialog(
        context: context,
        builder: (_) => ReagendarOsDialog(os: os),
      );
      break;

    case 'cancelar':
      await _dialogCancelar(context, os);
      break;

    case 'status':
      await _dialogAlterarStatus(context, os);
      break;

    case 'excluir':
      await _dialogExcluir(context, os);
      break;

    case 'visualizar_pdf':
      await _abrirOsNoApp(context, os);
      break;

    case 'baixar_pdf':
      await _abrirOsNoApp(context, os, baixar: true);
      break;

    case 'compartilhar_pdf':
      await _compartilharPdf(context, os, servicoCompartilhamento);
      break;

    case 'ver_fotos':
      await _dialogFotos(context, os, fotos);
      break;

    case 'baixar_fotos':
      await _baixarFotos(context, os, fotos);
      break;

    case 'copiar_dados':
      await _copiarDados(context, os);
      break;
  }
}

// =============================================================
// VISUALIZAR / BAIXAR PDF (modelo novo da OS, igual ao do link)
// =============================================================

Future<void> _abrirOsNoApp(
  BuildContext context,
  Map<String, dynamic> os, {
  bool baixar = false,
}) async {
  final osId = int.tryParse(os['id'].toString());

  if (osId == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('ID da OS inválido.')),
    );
    return;
  }

  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => OsVisualizadorPage(osId: osId, baixarAoAbrir: baixar),
    ),
  );
}

// =============================================================
// COPIAR DADOS DA OS
// =============================================================

Future<void> _copiarDados(
  BuildContext context,
  Map<String, dynamic> os,
) async {
  String? v(List<String> campos) => _primeiroValor(os, campos);

  final linhas = <String>[
    'OS ${v(['numero_os', 'numero_assistencia', 'id']) ?? '-'}',
    'Cliente: ${v(['nome_segurado', 'cliente']) ?? '-'}',
    'Status: ${_nomeStatus(_statusPadrao(os['status']))}',
  ];

  void add(String rotulo, String? valor) {
    if (valor != null && valor.isNotEmpty) linhas.add('$rotulo: $valor');
  }

  add('Telefone', v(['telefone', 'celular', 'telefone_cliente', 'whatsapp']));
  add('Endereço', v(['endereco', 'rua']));
  add('Cidade', v(['cidade', 'cidade_atendimento', 'municipio']));
  add(
    'Serviço',
    v([
      'solicitacao',
      'servico_solicitado',
      'descricao_servico',
      'servico',
      'tipo_servico',
    ]),
  );

  final chegada = os['previsao_chegada'] ?? os['janela_inicio_agendada'];

  if (chegada != null) {
    add('Chegada prevista', formatHora(chegada.toString()));
  }

  if (os['previsao_fim_atendimento'] != null) {
    add(
      'Final previsto',
      formatHora(os['previsao_fim_atendimento'].toString()),
    );
  }

  await Clipboard.setData(ClipboardData(text: linhas.join('\n')));

  if (!context.mounted) return;

  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('Dados da OS copiados.')),
  );
}

// =============================================================
// FOTOS DA OS
// =============================================================

class _FotoOs {
  final String titulo;
  final String chave;
  final String url;

  const _FotoOs(this.titulo, this.chave, this.url);
}

/// Fotos de início e fim do atendimento (execucoes_os).
Future<List<_FotoOs>> _buscarFotos(Map<String, dynamic> os) async {
  final fotos = <_FotoOs>[];

  try {
    final id = os['id'];

    if (id == null) return fotos;

    final resposta = await Supabase.instance.client
        .from('execucoes_os')
        .select('foto_inicio, foto_fim, criado_em')
        .eq('ordem_servico_id', id)
        .order('criado_em', ascending: false);

    String? primeira(String coluna) {
      for (final item in resposta) {
        final valor = item[coluna]?.toString().trim();

        if (valor != null && valor.isNotEmpty && valor != 'null') {
          return valor;
        }
      }

      return null;
    }

    final inicio = await EvidenciasStorageService.urlAssinada(
      primeira('foto_inicio'),
    );
    final fim = await EvidenciasStorageService.urlAssinada(
      primeira('foto_fim'),
    );

    if (inicio != null) fotos.add(_FotoOs('Foto inicial', 'inicio', inicio));
    if (fim != null) fotos.add(_FotoOs('Foto final', 'fim', fim));
  } catch (e) {
    debugPrint('ERRO AO BUSCAR FOTOS DA OS: $e');
  }

  return fotos;
}

// Cache curto das fotos por OS: o menu abre na hora e a consulta ao banco
// acontece em segundo plano (antes o menu esperava a internet para abrir).
final Map<String, ({DateTime quando, List<_FotoOs> fotos})> _cacheFotosOs = {};

List<_FotoOs>? _fotosEmCache(Map<String, dynamic> os) {
  final item = _cacheFotosOs[os['id'].toString()];
  if (item == null) return null;
  if (DateTime.now().difference(item.quando).inSeconds > 120) return null;
  return item.fotos;
}

Future<List<_FotoOs>> _buscarFotosComCache(Map<String, dynamic> os) async {
  final fotos = await _buscarFotos(os);
  _cacheFotosOs[os['id'].toString()] =
      (quando: DateTime.now(), fotos: fotos);
  return fotos;
}

String _numeroOsSeguro(Map<String, dynamic> os) {
  final bruto =
      (os['numero_os'] ?? os['numero_assistencia'] ?? os['id'] ?? 'OS')
          .toString();

  return bruto.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
}

/// Baixa pelo navegador/aparelho: o Storage do Supabase força o download
/// quando a URL leva o parâmetro `download`.
Future<bool> _baixarUmaFoto(Map<String, dynamic> os, _FotoOs foto) async {
  try {
    final uri = Uri.parse(foto.url);

    final ultimo = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    final ext = ultimo.contains('.')
        ? ultimo.split('.').last.toLowerCase()
        : 'jpg';

    final nome = 'OS_${_numeroOsSeguro(os)}_${foto.chave}.$ext';

    final destino = uri.replace(
      queryParameters: {...uri.queryParameters, 'download': nome},
    );

    return await launchUrl(destino, mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('ERRO AO BAIXAR FOTO: $e');
    return false;
  }
}

Future<void> _baixarFotos(
  BuildContext context,
  Map<String, dynamic> os,
  List<_FotoOs> fotos,
) async {
  if (fotos.isEmpty) return;

  var falhas = 0;

  for (final foto in fotos) {
    final ok = await _baixarUmaFoto(os, foto);

    if (!ok) falhas++;

    // Pequena pausa para o navegador aceitar vários downloads seguidos.
    await Future.delayed(const Duration(milliseconds: 400));
  }

  if (!context.mounted) return;

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        falhas == 0
            ? 'Download das fotos iniciado.'
            : 'Não foi possível baixar todas as fotos. '
                  'Se o navegador bloqueou, permita downloads múltiplos.',
      ),
    ),
  );
}

Future<void> _dialogFotos(
  BuildContext context,
  Map<String, dynamic> os,
  List<_FotoOs> fotos,
) async {
  await showDialog(
    context: context,
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: AppCores.cardEscuro,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: AppCores.bordaEscura),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.photo_library_outlined,
                      color: AppCores.primaria,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Fotos da OS ${_numeroOsSeguro(os)}',
                        style: const TextStyle(
                          color: AppCores.textoBranco,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppCores.textoSecundario,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        for (final foto in fotos)
                          _blocoFoto(dialogContext, os, foto),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Widget _blocoFoto(
  BuildContext context,
  Map<String, dynamic> os,
  _FotoOs foto,
) {
  return Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppCores.superficie,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                foto.titulo,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () async {
                final ok = await _baixarUmaFoto(os, foto);

                if (!context.mounted) return;

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? 'Download iniciado.'
                          : 'Não foi possível baixar a foto.',
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text('Baixar'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: () => _ampliarFoto(context, foto),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              foto.url,
              height: 240,
              width: double.infinity,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progresso) {
                if (progresso == null) return child;

                return const SizedBox(
                  height: 240,
                  child: Center(child: CircularProgressIndicator()),
                );
              },
              errorBuilder: (_, __, ___) => const SizedBox(
                height: 120,
                child: Center(
                  child: Text(
                    'Não foi possível carregar a imagem.',
                    style: TextStyle(color: AppCores.textoSecundario),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Toque na foto para ampliar',
          style: TextStyle(color: AppCores.textoCinza, fontSize: 11),
        ),
      ],
    ),
  );
}

Future<void> _ampliarFoto(BuildContext context, _FotoOs foto) {
  return showDialog(
    context: context,
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 6,
                child: Center(
                  child: Image.network(foto.url, fit: BoxFit.contain),
                ),
              ),
            ),
            Positioned(
              top: 6,
              right: 6,
              child: IconButton(
                onPressed: () => Navigator.pop(dialogContext),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
          ],
        ),
      );
    },
  );
}

// =============================================================
// BOTÃO DOS 3 PONTINHOS (menu moderno)
// =============================================================

class _BotaoMenuOs extends StatelessWidget {
  final Map<String, dynamic> os;
  final void Function(String acao, List<_FotoOs> fotos) aoSelecionar;

  const _BotaoMenuOs({required this.os, required this.aoSelecionar});

  PopupMenuEntry<String> _titulo(String texto) {
    return PopupMenuItem<String>(
      enabled: false,
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Text(
        texto,
        style: const TextStyle(
          color: AppCores.textoCinza,
          fontSize: 10,
          fontWeight: FontWeight.bold,
          letterSpacing: 1,
        ),
      ),
    );
  }

  PopupMenuEntry<String> _item(
    String valor,
    IconData icone,
    String texto, {
    Color cor = AppCores.primaria,
    bool habilitado = true,
    bool riscado = false,
    String? dica,
  }) {
    final corTexto = habilitado ? AppCores.textoBranco : AppCores.textoCinza;

    return PopupMenuItem<String>(
      value: valor,
      enabled: habilitado,
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: (habilitado ? cor : AppCores.textoCinza).withValues(
                alpha: habilitado ? 0.16 : 0.08,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icone,
              size: 18,
              color: habilitado ? cor : AppCores.textoCinza,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              texto,
              style: TextStyle(
                color: corTexto,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                decoration: riscado ? TextDecoration.lineThrough : null,
                decorationColor: AppCores.textoCinza,
                decorationThickness: 2,
              ),
            ),
          ),
          if (dica != null)
            Text(
              dica,
              style: const TextStyle(color: AppCores.textoCinza, fontSize: 10),
            ),
        ],
      ),
    );
  }

  Future<void> _abrir(BuildContext botaoContext) async {
    final caixa = botaoContext.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(botaoContext).context.findRenderObject() as RenderBox?;

    if (caixa == null || overlay == null) return;

    final posicao = RelativeRect.fromRect(
      Rect.fromPoints(
        caixa.localToGlobal(Offset.zero, ancestor: overlay),
        caixa.localToGlobal(caixa.size.bottomRight(Offset.zero), ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );

    // O menu abre IMEDIATAMENTE. As fotos são conferidas em segundo plano
    // (e guardadas por 2 min); se ainda não se sabe, os itens ficam liberados
    // e a conferência é feita ao clicar.
    final emCache = _fotosEmCache(os);
    if (emCache == null) {
      _buscarFotosComCache(os); // aquece o cache para a próxima abertura
    }

    final fotosConhecidas = emCache != null;
    final fotos = emCache ?? <_FotoOs>[];
    final temFotos = !fotosConhecidas || fotos.isNotEmpty;

    final escolha = await showMenu<String>(
      context: botaoContext,
      position: posicao,
      color: AppCores.cardEscuro,
      elevation: 14,
      shadowColor: Colors.black,
      surfaceTintColor: Colors.transparent,
      constraints: const BoxConstraints(minWidth: 250),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppCores.bordaEscura),
      ),
      items: [
        _titulo('GERENCIAR'),
        _item('editar', Icons.edit_rounded, 'Editar OS'),
        _item('reagendar', Icons.calendar_month_rounded, 'Reagendar atendimento',
            cor: AppCores.graficoAzul),
        _item('status', Icons.sync_rounded, 'Alterar status',
            cor: AppCores.graficoRoxo),
        _item('cancelar', Icons.cancel_rounded, 'Cancelar OS',
            cor: AppCores.alerta),
        const PopupMenuDivider(height: 12),
        _titulo('FOTOS'),
        _item(
          'ver_fotos',
          Icons.photo_library_rounded,
          'Visualizar fotos',
          cor: AppCores.graficoRosa,
          habilitado: temFotos,
          riscado: !temFotos,
          dica: !fotosConhecidas
              ? null
              : (temFotos ? '${fotos.length}' : 'sem fotos'),
        ),
        _item(
          'baixar_fotos',
          Icons.download_for_offline_rounded,
          'Baixar fotos',
          cor: AppCores.graficoVerde,
          habilitado: temFotos,
          riscado: !temFotos,
        ),
        const PopupMenuDivider(height: 12),
        _titulo('DOCUMENTO'),
        _item('visualizar_pdf', Icons.picture_as_pdf_rounded, 'Visualizar PDF',
            cor: AppCores.despesa),
        _item('baixar_pdf', Icons.download_rounded, 'Baixar PDF',
            cor: AppCores.graficoLaranja),
        _item('compartilhar_pdf', Icons.link_rounded, 'Compartilhar link',
            cor: AppCores.graficoAzul),
        _item('copiar_dados', Icons.copy_rounded, 'Copiar dados da OS',
            cor: AppCores.graficoVerde),
        const PopupMenuDivider(height: 12),
        _item('excluir', Icons.delete_rounded, 'Excluir OS',
            cor: AppCores.despesa),
      ],
    );

    if (escolha == null) return;

    var fotosFinais = fotos;

    if (escolha == 'ver_fotos' || escolha == 'baixar_fotos') {
      fotosFinais = emCache ?? await _buscarFotosComCache(os);

      if (!botaoContext.mounted) return;

      if (fotosFinais.isEmpty) {
        ScaffoldMessenger.of(botaoContext).showSnackBar(
          const SnackBar(content: Text('Esta OS ainda não tem fotos.')),
        );
        return;
      }
    }

    aoSelecionar(escolha, fotosFinais);
  }

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (botaoContext) {
        return Tooltip(
          message: 'Ações da OS',
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _abrir(botaoContext),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppCores.bordaEscura),
              ),
              child: const Icon(
                Icons.more_vert_rounded,
                color: AppCores.textoSecundario,
                size: 20,
              ),
            ),
          ),
        );
      },
    );
  }
}

// =============================================================
// STATUS PADRONIZADO
// "Cliente ausente", "cliente_ausente" e "CLIENTE_AUSENTE" viram
// o mesmo valor, para a cor e o nome saírem certos.
// =============================================================

String _statusPadrao(dynamic valor) {
  final texto =
      valor?.toString().trim().toLowerCase().replaceAll(' ', '_') ?? '';

  return texto.isEmpty ? 'pendente' : texto;
}

// =============================================================
// DATA CURTA (dd/MM)
// =============================================================

String _dataCurta(dynamic valor) {
  final data = DateTime.tryParse(valor?.toString() ?? '')?.toLocal();

  if (data == null) return '--/--';

  final dia = data.day.toString().padLeft(2, '0');
  final mes = data.month.toString().padLeft(2, '0');

  return '$dia/$mes';
}

// =============================================================
// PRIMEIRO VALOR DISPONÍVEL
// =============================================================

String? _primeiroValor(
  Map<String, dynamic> dados,
  List<String> campos,
) {
  for (final campo in campos) {
    final valor = dados[campo]?.toString().trim();

    if (valor != null && valor.isNotEmpty && valor != 'null') {
      return valor;
    }
  }

  return null;
}

// =============================================================
// CARD DE HORÁRIO
// =============================================================

Widget _cardHorario({
  required String titulo,
  required dynamic valor,
  required IconData icone,
}) {
  final horario = valor == null
      ? '--:--'
      : formatHora(valor.toString());

  return Container(
    padding: const EdgeInsets.symmetric(
      horizontal: 9,
      vertical: 10,
    ),
    decoration: BoxDecoration(
      color: AppCores.superficie,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              icone,
              size: 13,
              color: AppCores.primaria,
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                titulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          horario,
          style: const TextStyle(
            color: AppCores.textoBranco,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
}

// =============================================================
// INFORMAÇÕES DO ATENDIMENTO
// =============================================================

Widget _informacaoAtendimento({
  required IconData icone,
  required String titulo,
  required String descricao,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppCores.superficie,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              icone,
              size: 14,
              color: AppCores.primaria,
            ),
            const SizedBox(width: 7),
            Text(
              titulo,
              style: const TextStyle(
                color: AppCores.primaria,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          descricao,
          style: const TextStyle(
            color: AppCores.textoBranco,
            fontSize: 12,
          ),
        ),
      ],
    ),
  );
}

// =============================================================
// INFORMAÇÕES DA ROTA
// =============================================================

Widget _infoRota(IconData icone, String texto) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        icone,
        size: 13,
        color: AppCores.primaria,
      ),
      const SizedBox(width: 4),
      Text(
        texto,
        style: const TextStyle(
          color: AppCores.textoSecundario,
          fontSize: 11,
        ),
      ),
    ],
  );
}

// =============================================================
// COMPARTILHAR PDF
// =============================================================

Future<void> _compartilharPdf(
  BuildContext context,
  Map<String, dynamic> os,
  ServicoCompartilhamentoOS servico,
) async {
  final osId = int.tryParse(os['id'].toString());

  if (osId == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('ID da OS inválido.'),
      ),
    );
    return;
  }

  _showLoading(context);

  try {
    final link = await servico.obterOuCriarLink(osId);

    if (!context.mounted) return;

    Navigator.pop(context);

    await Clipboard.setData(
      ClipboardData(text: link),
    );

    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        action: SnackBarAction(
          label: 'Ver links',
          onPressed: () {
            if (context.mounted) _gerenciarLinks(context, os, servico);
          },
        ),
        content: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppCores.receita.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.link_rounded,
                  color: AppCores.receita, size: 20),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Link seguro copiado',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  Text('Ele expira em 1 mês.',
                      style: TextStyle(
                          fontSize: 12, color: AppCores.textoSecundario)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;

    Navigator.pop(context);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Erro ao compartilhar o link: $e'),
      ),
    );
  }
}

Future<void> _gerenciarLinks(
  BuildContext context,
  Map<String, dynamic> os,
  ServicoCompartilhamentoOS servico,
) async {
  final osId = int.tryParse(os['id'].toString());
  if (osId == null) return;

  try {
    var links = await servico.listar(osId);
    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: AppCores.cardEscuro,
          title: const Text('Links compartilhados'),
          content: SizedBox(
            width: 520,
            height: 400,
            child: links.isEmpty
                ? const Text('Ainda não há links para esta OS.')
                : ListView.separated(
                    itemCount: links.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (_, index) {
                      final link = links[index];
                      final expira = link.expiraEm?.toLocal().toString();
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(link.ativo ? 'Ativo' : 'Expirado ou revogado'),
                        subtitle: Text(
                          'Expira: ${expira == null ? '—' : expira.substring(0, 16)}\n'
                          'Acessos: ${link.acessos}',
                        ),
                        trailing: link.ativo
                            ? IconButton(
                                tooltip: 'Revogar acesso',
                                icon: const Icon(Icons.link_off_rounded,
                                    color: AppCores.alerta),
                                onPressed: () async {
                                  try {
                                    await servico.revogar(osId, link.id);
                                    final atualizados = await servico.listar(osId);
                                    if (dialogContext.mounted) {
                                      setDialogState(() => links = atualizados);
                                    }
                                  } catch (e) {
                                    if (!dialogContext.mounted) return;
                                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                                      SnackBar(content: Text('Erro ao revogar link: $e')),
                                    );
                                  }
                                },
                              )
                            : null,
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Fechar'),
            ),
          ],
        ),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Não foi possível consultar os links: $e')),
    );
  }
}

// =============================================================
// DIALOG CANCELAR
// =============================================================

Future<void> _dialogCancelar(
  BuildContext context,
  Map<String, dynamic> os,
) async {
  final confirmar = await showDialog<bool>(
    context: context,
    builder: (context) {
      return AlertDialog(
        backgroundColor: AppCores.fundoEscuro,
        title: const Text(
          'Cancelar OS',
          style: TextStyle(color: AppCores.textoBranco),
        ),
        content: const Text(
          'Deseja realmente cancelar esta Ordem de Serviço?',
          style: TextStyle(color: AppCores.textoSecundario),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Não'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sim, cancelar'),
          ),
        ],
      );
    },
  );

  if (confirmar != true) return;

  _showLoading(context);

  final sucesso = await OsAdminService().cancelarOS(
    osId: os['id'].toString(),
  );

  if (!context.mounted) return;

  Navigator.pop(context);

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        sucesso
            ? 'OS cancelada com sucesso.'
            : 'Não foi possível cancelar a OS.',
      ),
    ),
  );
}

// =============================================================
// DIALOG ALTERAR STATUS
// =============================================================

Future<void> _dialogAlterarStatus(
  BuildContext context,
  Map<String, dynamic> os,
) async {
  final statusAtual = _statusPadrao(os['status']);

  final novoStatus = await showDialog<String>(
    context: context,
    builder: (context) {
      return SimpleDialog(
        backgroundColor: AppCores.fundoEscuro,
        title: const Text(
          'Alterar status',
          style: TextStyle(color: AppCores.textoBranco),
        ),
        children: [
          _statusOption(context, 'pendente', statusAtual),
          _statusOption(context, 'em_execucao', statusAtual),
          _statusOption(context, 'concluido', statusAtual),
          _statusOption(context, 'aguardando_peca', statusAtual),
          _statusOption(context, 'cliente_ausente', statusAtual),
          _statusOption(context, 'garantia', statusAtual),
          _statusOption(context, 'retorno', statusAtual),
          _statusOption(context, 'cancelada', statusAtual),
        ],
      );
    },
  );

  if (novoStatus == null || novoStatus == statusAtual) return;

  _showLoading(context);

  final sucesso = await OsAdminService().alterarStatus(
    osId: os['id'].toString(),
    novoStatus: novoStatus,
  );

  if (!context.mounted) return;

  Navigator.pop(context);

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        sucesso
            ? 'Status alterado com sucesso.'
            : 'Não foi possível alterar o status.',
      ),
    ),
  );
}

Widget _statusOption(
  BuildContext context,
  String status,
  String statusAtual,
) {
  return SimpleDialogOption(
    onPressed: () => Navigator.pop(context, status),
    child: Row(
      children: [
        Icon(
          status == statusAtual
              ? Icons.radio_button_checked
              : Icons.radio_button_unchecked,
          color: status == statusAtual
              ? AppCores.primaria
              : AppCores.textoSecundario,
        ),
        const SizedBox(width: 10),
        Text(
          _nomeStatus(status),
          style: const TextStyle(color: AppCores.textoBranco),
        ),
      ],
    ),
  );
}

// =============================================================
// DIALOG EXCLUIR
// =============================================================

Future<void> _dialogExcluir(
  BuildContext context,
  Map<String, dynamic> os,
) async {
  final confirmar = await showDialog<bool>(
    context: context,
    builder: (context) {
      return AlertDialog(
        backgroundColor: AppCores.fundoEscuro,
        title: const Text(
          'Excluir OS',
          style: TextStyle(color: AppCores.textoBranco),
        ),
        content: const Text(
          'Esta ação excluirá definitivamente esta Ordem de Serviço. Deseja continuar?',
          style: TextStyle(color: AppCores.textoSecundario),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir'),
          ),
        ],
      );
    },
  );

  if (confirmar != true) return;

  _showLoading(context);

  final sucesso = await OsAdminService().excluirOS(
    osId: os['id'].toString(),
  );

  if (!context.mounted) return;

  Navigator.pop(context);

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        sucesso
            ? 'OS excluída com sucesso.'
            : 'Não foi possível excluir a OS.',
      ),
    ),
  );
}

// =============================================================
// LOADING
// =============================================================

void _showLoading(BuildContext context) {
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    },
  );
}

// =============================================================
// CHIP DE STATUS
// =============================================================

/// Chip de status com o vínculo entre visitas:
/// - visita "aguardando peça" resolvida por retorno -> "Resolvido no retorno /2"
///   (ou "Retorno /2 agendado");
/// - visita de retorno -> mostra de qual visita ela veio ("Retorno de /1").
Widget _chipComVinculo(Map<String, dynamic> os, String status) {
  final retorno = os['vinculo_retorno']?.toString();
  final origem = os['vinculo_origem']?.toString();

  if (VinculoOS.resolvida(os) && retorno != null) {
    final concluido = VinculoOS.retornoConcluido(os);
    final cor = concluido ? AppCores.concluido : AppCores.graficoAzul;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cor.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(concluido ? Icons.check_circle_rounded : Icons.event_repeat_rounded,
              size: 14, color: cor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              concluido
                  ? 'Resolvido no retorno $retorno'
                  : 'Retorno $retorno agendado',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: cor, fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  if (origem == null) return _chip(status);

  return Wrap(
    spacing: 8,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      _chip(status),
      Text('Retorno de $origem',
          style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 11,
              fontWeight: FontWeight.w600)),
    ],
  );
}

Widget _chip(String status) {
  final cor = _corStatus(status);

  return Container(
    padding: const EdgeInsets.symmetric(
      horizontal: 10,
      vertical: 5,
    ),
    decoration: BoxDecoration(
      color: cor.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: cor.withValues(alpha: 0.45),
      ),
    ),
    child: Text(
      _nomeStatus(status),
      style: TextStyle(
        color: cor,
        fontSize: 11,
        fontWeight: FontWeight.bold,
      ),
    ),
  );
}

Color _corStatus(String status) {
  final personalizada = StatusOsEmpresa.atual.cor(status);
  if (personalizada != null) return personalizada;

  switch (status) {
    case 'pendente':
    case 'garantia':
    case 'retorno':
      return AppCores.pendente;

    case 'em_execucao':
      return AppCores.emAndamento;

    case 'concluido':
      return AppCores.concluido;

    case 'aguardando_peca':
      return AppCores.alerta;

    case 'cliente_ausente':
      return AppCores.ausente;

    case 'cancelada':
    case 'cancelado':
      return AppCores.cancelado;

    default:
      return AppCores.textoSecundario;
  }
}

// =============================================================
// NOME DO STATUS
// =============================================================

String _nomeStatus(String status) {
  final personalizado = StatusOsEmpresa.atual.rotulo(status);
  if (personalizado != null) return personalizado;

  switch (status) {
    case 'pendente':
      return 'Pendente';

    case 'em_execucao':
      return 'Em execução';

    case 'concluido':
      return 'Concluído';

    case 'aguardando_peca':
      return 'Aguardando peça';

    case 'cliente_ausente':
      return 'Cliente ausente';

    case 'garantia':
      return 'Garantia';

    case 'retorno':
      return 'Retorno';

    case 'cancelada':
    case 'cancelado':
      return 'Cancelada';

    default:
      return status;
  }
}
