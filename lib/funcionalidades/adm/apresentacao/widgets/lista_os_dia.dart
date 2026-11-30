
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../../../compartilhado/pdf/servicos/pdf_menu_service.dart';
import '../../../../compartilhado/pdf/servicos/servico_compartilhamento_os.dart';

import '../../../ordens_servico/services/os_admin_service.dart';
import '../../../ordens_servico/apresentacao/dialogs/editar_os_dialog.dart';
import '../../../ordens_servico/apresentacao/dialogs/reagendar_os_dialog.dart';

import 'format_hora.dart';

Widget buildListaOSDia(
  List<Map<String, dynamic>> ordensServico,
  DateTime dataSelecionada,
) {
  final pdfMenuService = PdfMenuService();
  final servicoCompartilhamento = ServicoCompartilhamentoOS();

  final osDoDia = ordensServico.where((os) {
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
    return const Center(
      child: Text(
        'Nenhuma OS agendada para este dia.',
        style: TextStyle(
          color: AppCores.textoSecundario,
        ),
      ),
    );
  }

  return ListView.builder(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.all(12),
    itemCount: osDoDia.length,
    itemBuilder: (context, index) {
      final os = osDoDia[index];

      final numeroOs =
          os['numero_os']?.toString() ??
          os['numero_assistencia']?.toString() ??
          os['id']?.toString() ??
          '-';

      final cliente =
          os['nome_segurado']?.toString() ??
          os['cliente']?.toString() ??
          'Cliente não informado';

      final status = os['status']?.toString() ?? 'pendente';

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

      // SERVIÇO QUE SERÁ REALIZADO
      final servico = _primeiroValor(os, [
        'solicitacao',
        'servico_solicitado',
        'descricao_servico',
        'servico',
        'tipo_servico',
      ]);

      return Card(
        color: AppCores.fundoEscuro,
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(
            color: AppCores.bordaEscura,
          ),
        ),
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

                    _chip(status),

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

                    // SERVIÇO SOLICITADO
                    if (servico != null) ...[
                      const SizedBox(height: 10),
                      _informacaoAtendimento(
                        icone: Icons.build_outlined,
                        titulo: 'SERVIÇO SOLICITADO',
                        descricao: servico,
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
                  ],
                ),
              ),

              // MENU DE AÇÕES
              PopupMenuButton<String>(
                icon: const Icon(
                  Icons.more_vert,
                  color: AppCores.textoSecundario,
                ),
                onSelected: (value) async {
                  switch (value) {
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
                      await pdfMenuService.visualizarPdf(
                        context: context,
                        os: os,
                      );
                      break;

                    case 'baixar_pdf':
                      await pdfMenuService.baixarPdf(
                        context: context,
                        os: os,
                      );
                      break;

                    case 'compartilhar_pdf':
                      await _compartilharPdf(
                        context,
                        os,
                        servicoCompartilhamento,
                      );
                      break;
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem<String>(
                    value: 'editar',
                    child: Row(
                      children: [
                        Icon(Icons.edit, color: AppCores.textoBranco),
                        SizedBox(width: 10),
                        Text('Editar OS'),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'reagendar',
                    child: Row(
                      children: [
                        Icon(Icons.calendar_month, color: AppCores.textoBranco),
                        SizedBox(width: 10),
                        Text('Reagendar atendimento'),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'cancelar',
                    child: Row(
                      children: [
                        Icon(Icons.cancel, color: AppCores.textoBranco),
                        SizedBox(width: 10),
                        Text('Cancelar OS'),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'status',
                    child: Row(
                      children: [
                        Icon(Icons.sync, color: AppCores.textoBranco),
                        SizedBox(width: 10),
                        Text('Alterar status'),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'excluir',
                    child: Row(
                      children: [
                        Icon(Icons.delete, color: AppCores.textoBranco),
                        SizedBox(width: 10),
                        Text('Excluir OS'),
                      ],
                    ),
                  ),
                  PopupMenuDivider(),
                  PopupMenuItem<String>(
                    value: 'visualizar_pdf',
                    child: Row(
                      children: [
                        Icon(Icons.picture_as_pdf, color: AppCores.textoBranco),
                        SizedBox(width: 10),
                        Text('Visualizar PDF'),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'baixar_pdf',
                    child: Row(
                      children: [
                        Icon(Icons.download, color: AppCores.textoBranco),
                        SizedBox(width: 10),
                        Text('Baixar PDF'),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'compartilhar_pdf',
                    child: Row(
                      children: [
                        Icon(Icons.share, color: AppCores.textoBranco),
                        SizedBox(width: 10),
                        Text('Copiar link do PDF'),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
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
      const SnackBar(
        content: Text('Link do PDF copiado com sucesso!'),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;

    Navigator.pop(context);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Erro ao compartilhar PDF: $e'),
      ),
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
  final statusAtual = os['status']?.toString() ?? 'pendente';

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
