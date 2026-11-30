
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;

import '../enums/pdf_template_type.dart';
import '../theme/pdf_theme.dart';

class PdfFooter {
  static pw.Widget build({
    required PdfTemplateType template,
    required int page,
    required int totalPages,
    required DateTime generatedAt,
  }) {
    final isDark = template == PdfTemplateType.dark;

    final border = isDark
        ? PdfThemeConfig.darkBorder
        : PdfThemeConfig.cleanBorder;

    final text = isDark
        ? PdfThemeConfig.darkTextLight
        : PdfThemeConfig.cleanTextLight;

    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 8),
      padding: const pw.EdgeInsets.only(top: 5),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: border, width: 0.5),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Emitido em ${DateFormat('dd/MM/yyyy HH:mm').format(generatedAt)}',
            style: pw.TextStyle(fontSize: 7, color: text),
          ),
          pw.Text(
            'Página $page de $totalPages',
            style: pw.TextStyle(
              fontSize: 7,
              color: text,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
