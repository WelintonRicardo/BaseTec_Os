
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../theme/pdf_theme.dart';
import '../enums/pdf_template_type.dart';

class PdfHeader {
  static pw.Widget build({
    required PdfTemplateType template,
    required String empresa,
    required String numeroOs,
    required String status,
    required String tecnico,
    required DateTime data,
    String subtitulo = 'Relatório técnico de serviço',
    pw.MemoryImage? logo,
    Uint8List? logoBytes,
  }) {
    final isDark = template == PdfTemplateType.dark;

    final background =
        isDark ? PdfThemeConfig.darkCard : PdfThemeConfig.cleanCard;
    final primary =
        isDark ? PdfThemeConfig.darkPrimary : PdfThemeConfig.cleanPrimary;
    final accent =
        isDark ? PdfThemeConfig.darkAccent : PdfThemeConfig.cleanAccent;
    final text =
        isDark ? PdfThemeConfig.darkText : PdfThemeConfig.cleanText;
    final textLight =
        isDark ? PdfThemeConfig.darkTextLight : PdfThemeConfig.cleanTextLight;
    final border =
        isDark ? PdfThemeConfig.darkBorder : PdfThemeConfig.cleanBorder;

    final pw.MemoryImage? imagemLogo =
        logo ?? (logoBytes != null ? pw.MemoryImage(logoBytes) : null);

    final statusFormatado = status
        .replaceAll('_', ' ')
        .toUpperCase();

    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: pw.BoxDecoration(
        color: background,
        borderRadius: pw.BorderRadius.circular(9),
        border: pw.Border.all(color: border, width: 0.7),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          // LOGO
          // Logo se adapta à proporção (não fica espremida num quadrado).
          pw.Container(
            width: imagemLogo != null ? null : 43,
            height: 46,
            constraints: const pw.BoxConstraints(maxWidth: 130),
            margin: const pw.EdgeInsets.only(right: 10),
            padding: const pw.EdgeInsets.all(3),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              borderRadius: pw.BorderRadius.circular(7),
            ),
            child: imagemLogo != null
                ? pw.Image(imagemLogo, height: 40, fit: pw.BoxFit.contain)
                : pw.Center(
                    child: pw.Text(
                      empresa.isNotEmpty ? empresa[0].toUpperCase() : 'E',
                      style: pw.TextStyle(
                        fontSize: 21,
                        fontWeight: pw.FontWeight.bold,
                        color: primary,
                      ),
                    ),
                  ),
          ),

          // EMPRESA E STATUS
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Text(
                  empresa,
                  maxLines: 1,
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: primary,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  subtitulo,
                  style: pw.TextStyle(
                    fontSize: 8,
                    color: textLight,
                  ),
                ),
                pw.SizedBox(height: 5),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: pw.BoxDecoration(
                    color: accent,
                    borderRadius: pw.BorderRadius.circular(12),
                  ),
                  child: pw.Text(
                    statusFormatado.isEmpty ? 'SEM STATUS' : statusFormatado,
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 7,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          pw.SizedBox(width: 10),

          // IDENTIFICAÇÃO DA OS
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              pw.Text(
                'ORDEM DE SERVIÇO',
                style: pw.TextStyle(
                  fontSize: 7,
                  color: textLight,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                '#$numeroOs',
                style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                  color: text,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                tecnico,
                style: pw.TextStyle(
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                  color: text,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                DateFormat('dd/MM/yyyy HH:mm').format(data),
                style: pw.TextStyle(
                  fontSize: 7,
                  color: textLight,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
