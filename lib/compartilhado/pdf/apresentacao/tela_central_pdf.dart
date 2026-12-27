import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../tema_cores.dart';

import '../controle/pdf_central_controller.dart';

import 'widgets/pdf_section_title.dart';
import 'widgets/pdf_template_selector.dart';
import 'widgets/pdf_color_selector.dart';
import 'widgets/pdf_preview_card.dart';
import 'widgets/pdf_action_buttons.dart';

import '../../../compartilhado/pdf/gerador_pdf_os.dart';
import '../../../compartilhado/pdf/services/pdf_print_service.dart';
import '../../../compartilhado/pdf/servicos/pdf_preview_service.dart';

import '../dados/repositorios/pdf_os_repository.dart';
import '../dados/repositorios/pdf_tecnico_repository.dart';

class TelaCentralPdf extends StatelessWidget {
  const TelaCentralPdf({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) {
        return PdfCentralController()..inicializar();
      },

      child: const _TelaCentralPdfBody(),
    );
  }
}

class _TelaCentralPdfBody extends StatelessWidget {
  const _TelaCentralPdfBody();

  /// Gera o PDF de uma OS da empresa e entrega para a [acao] escolhida
  /// (visualizar, baixar ou compartilhar). Erros viram aviso na tela.
  Future<void> _comPdf(
    BuildContext context,
    Future<void> Function(Uint8List bytes, String nome) acao,
  ) async {
    void aviso(String texto) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(texto)));
    }

    try {
      final os = await PdfOsRepository().buscarPrimeiraOs();

      if (os == null) {
        aviso('Nenhuma OS encontrada.');
        return;
      }

      final tecnico = await PdfTecnicoRepository().buscarTecnico();

      if (tecnico == null) {
        aviso('Nenhum técnico encontrado.');
        return;
      }

      final bytes = await GeradorPdfOs.gerar(os: os, tecnico: tecnico);

      // O número da OS pode ter "/" (retornos), que não vale em nome de arquivo.
      final numero = (os['numero_os'] ?? 'exemplo').toString().replaceAll(
        RegExp(r'[^A-Za-z0-9_-]'),
        '-',
      );

      await acao(bytes, 'OS_$numero');
    } catch (e) {
      aviso('Erro ao gerar PDF: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PdfCentralController>();

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,

      // ===================================================
      // APP BAR
      // ===================================================
      appBar: AppBar(
        backgroundColor: AppCores.cardEscuro,

        elevation: 0,

        title: const Text(
          'Central PDF',

          style: TextStyle(color: AppCores.textoBranco),
        ),
      ),

      // ===================================================
      // BODY
      // ===================================================
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            // =====================================
            // HEADER
            // =====================================
            const PdfSectionTitle(text: 'Personalização PDF'),

            const SizedBox(height: 8),

            const Text(
              'Configure aparência, cores, templates e identidade visual do relatório.',

              style: TextStyle(color: Colors.white70),
            ),

            const SizedBox(height: 30),

            // =====================================
            // TEMPLATE
            // =====================================
            const PdfSectionTitle(text: 'Template'),

            const SizedBox(height: 14),

            PdfTemplateSelector(
              template: controller.template,

              corPrimaria: controller.corPrimaria,

              onChanged: controller.alterarTemplate,
            ),

            const SizedBox(height: 30),

            // =====================================
            // CORES
            // =====================================
            const PdfSectionTitle(text: 'Cores do PDF'),

            const SizedBox(height: 14),

            PdfColorSelector(
              corPrimaria: controller.corPrimaria,

              corSecundaria: controller.corSecundaria,

              onPrimaryTap: controller.trocarCorPrimaria,

              onSecondaryTap: controller.trocarCorSecundaria,
            ),

            const SizedBox(height: 30),

            // =====================================
            // LOGO
            // =====================================
            const PdfSectionTitle(text: 'Logo da Empresa'),

            const SizedBox(height: 14),

            Container(
              width: double.infinity,

              padding: const EdgeInsets.all(20),

              decoration: BoxDecoration(
                color: AppCores.cardEscuro,

                borderRadius: BorderRadius.circular(18),

                border: Border.all(color: AppCores.bordaEscura),
              ),

              child: Column(
                children: [
                  // =========================================
                  // PREVIEW LOGO
                  // =========================================
                  if (controller.logoUrl != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),

                      child: Image.network(
                        controller.logoUrl!,

                        height: 110,

                        fit: BoxFit.contain,

                        errorBuilder: (context, error, stackTrace) {
                          return const Icon(
                            Icons.broken_image,

                            color: Colors.red,

                            size: 60,
                          );
                        },
                      ),
                    )
                  else
                    const Icon(
                      Icons.image_rounded,

                      color: Colors.white54,

                      size: 60,
                    ),

                  const SizedBox(height: 16),

                  const Text(
                    'Logo da empresa',

                    style: TextStyle(color: AppCores.textoBranco),
                  ),

                  const SizedBox(height: 18),

                  // =====================================
                  // BOTÃO UPLOAD
                  // =====================================
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: controller.corPrimaria,
                    ),

                    onPressed: () async {
                      try {
                        await controller.selecionarLogo();

                        if (!context.mounted) {
                          return;
                        }

                        if (controller.logoUrl != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Logo atualizada com sucesso!'),
                            ),
                          );
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Erro ao enviar logo.'),
                            ),
                          );
                        }
                      } catch (e, stack) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text('Erro: $e')));
                      }
                    },

                    icon: const Icon(Icons.upload_rounded),

                    label: const Text('Enviar Logo'),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 30),

            // =====================================
            // PREVIEW
            // =====================================
            const PdfSectionTitle(text: 'Preview'),

            const SizedBox(height: 14),

            PdfPreviewCard(
              template: controller.template,

              corPrimaria: controller.corPrimaria,

              corSecundaria: controller.corSecundaria,
            ),

            const SizedBox(height: 30),

            // =====================================
            // AÇÕES
            // =====================================
            PdfActionButtons(
              corPrimaria: controller.corPrimaria,

              corSecundaria: controller.corSecundaria,

              salvando: controller.salvando,

              // ===================================
              // VISUALIZAR PDF REAL
              // ===================================
              onVisualizar: () => _comPdf(
                context,
                (bytes, nome) => PdfPreviewService.preview(bytes),
              ),

              // ===================================
              // DOWNLOAD
              // ===================================
              // No navegador baixa o arquivo direto. No aplicativo abre a
              // janela do Android, que tem a opção "Salvar como PDF".
              onBaixar: () => _comPdf(context, (bytes, nome) async {
                if (kIsWeb) {
                  await Printing.sharePdf(bytes: bytes, filename: '$nome.pdf');
                } else {
                  await Printing.layoutPdf(
                    name: nome,
                    onLayout: (_) async => bytes,
                  );
                }
              }),

              // ===================================
              // COMPARTILHAR
              // ===================================
              onCompartilhar: () => _comPdf(
                context,
                (bytes, nome) =>
                    PdfPrintService.compartilhar(bytes, nomeArquivo: nome),
              ),

              // ===================================
              // SALVAR CONFIG
              // ===================================
              onSalvar: () async {
                await controller.salvarConfiguracoes();

                if (!context.mounted) {
                  return;
                }

                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Configurações salvas!')),
                );
              },
            ),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
