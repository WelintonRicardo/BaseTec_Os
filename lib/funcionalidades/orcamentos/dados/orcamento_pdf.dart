// lib/funcionalidades/orcamentos/dados/orcamento_pdf.dart
//
// PDF do orçamento, usado pela base e pela página do cliente.

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'orcamento_modelos.dart';

class OrcamentoPdf {
  const OrcamentoPdf._();

  static const PdfColor _verde = PdfColor.fromInt(0xFF6D28D9);
  static const PdfColor _claro = PdfColor.fromInt(0xFFF1F5F9);
  static const PdfColor _cinza = PdfColor.fromInt(0xFF64748B);
  static const PdfColor _linha = PdfColor.fromInt(0xFFCBD5E1);

  static Future<Uint8List> gerar(
    Orcamento o,
    EmpresaOrcamento e, {
    String termosGarantia = '',
  }) async {
    final base = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    final negrito = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Bold.ttf'));

    pw.MemoryImage? logo;
    try {
      if (e.logoUrl.isNotEmpty) {
        final r = await http
            .get(Uri.parse(e.logoUrl))
            .timeout(const Duration(seconds: 8));
        if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) {
          logo = pw.MemoryImage(r.bodyBytes);
        }
      }
    } catch (_) {
      // Sem o logo, o documento sai só com o nome da empresa.
    }

    final pdf = pw.Document(
      title: '${o.codigo} - ${e.nome}',
      theme: pw.ThemeData.withFont(base: base, bold: negrito),
    );

    pw.Widget rotulo(String texto) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 14, bottom: 5),
          child: pw.Text(
            texto.toUpperCase(),
            style: pw.TextStyle(
              fontSize: 9,
              color: _verde,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        );

    pw.Widget celula(String texto, {bool titulo = false, bool direita = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: pw.Text(
            texto,
            textAlign: direita ? pw.TextAlign.right : pw.TextAlign.left,
            style: pw.TextStyle(
              fontSize: titulo ? 9 : 10,
              color: titulo ? PdfColors.white : PdfColors.black,
              fontWeight: titulo ? pw.FontWeight.bold : null,
            ),
          ),
        );

    pw.Widget linhaTotal(String nome, String valor, {bool forte = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                nome,
                style: pw.TextStyle(
                  fontSize: forte ? 13 : 10,
                  fontWeight: forte ? pw.FontWeight.bold : null,
                ),
              ),
              pw.Text(
                valor,
                style: pw.TextStyle(
                  fontSize: forte ? 15 : 10,
                  color: forte ? _verde : PdfColors.black,
                  fontWeight: forte ? pw.FontWeight.bold : null,
                ),
              ),
            ],
          ),
        );

    final contatoEmpresa = [
      if (e.t('documento').isNotEmpty) 'CNPJ/CPF: ${e.t('documento')}',
      e.telefone,
      e.t('email'),
      e.cidade,
    ].where((x) => x.isNotEmpty).join('  ·  ');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        footer: (c) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10),
          child: pw.Text(
            '${o.codigo}  ·  Página ${c.pageNumber} de ${c.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: _cinza),
          ),
        ),
        build: (_) => [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (logo != null) ...[
                pw.SizedBox(width: 62, height: 62, child: pw.Image(logo)),
                pw.SizedBox(width: 14),
              ],
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      e.nome,
                      style: pw.TextStyle(
                        fontSize: 17,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      contatoEmpresa,
                      style: const pw.TextStyle(fontSize: 9, color: _cinza),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'ORÇAMENTO',
                    style: pw.TextStyle(
                      fontSize: 12,
                      color: _verde,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    o.codigo,
                    style: pw.TextStyle(
                      fontSize: 17,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'Emitido em ${OrcFmt.data(o.criadoEm)}',
                    style: const pw.TextStyle(fontSize: 9, color: _cinza),
                  ),
                  if (o.validade != null)
                    pw.Text(
                      'Válido até ${OrcFmt.data(o.validade)}',
                      style: const pw.TextStyle(fontSize: 9, color: _cinza),
                    ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Container(height: 2, color: _verde),
          rotulo('Cliente'),
          pw.Text(
            o.cliente,
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          if (o.telefone.isNotEmpty)
            pw.Text(o.telefone, style: const pw.TextStyle(fontSize: 10)),
          if (o.endereco.isNotEmpty)
            pw.Text(o.endereco, style: const pw.TextStyle(fontSize: 10)),
          rotulo('Serviço'),
          pw.Text(
            o.servico,
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          if (o.equipamentoCompleto.isNotEmpty)
            pw.Text(
              o.equipamentoCompleto,
              style: const pw.TextStyle(fontSize: 10),
            ),
          if (o.t('descricao').isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 4),
              child: pw.Text(
                o.t('descricao'),
                style: const pw.TextStyle(fontSize: 10),
              ),
            ),
          rotulo('Itens'),
          pw.Table(
            border: const pw.TableBorder(
              horizontalInside: pw.BorderSide(color: _linha, width: 0.5),
              bottom: pw.BorderSide(color: _linha, width: 0.5),
            ),
            columnWidths: const {
              0: pw.FlexColumnWidth(5),
              1: pw.FlexColumnWidth(1.1),
              2: pw.FlexColumnWidth(2),
              3: pw.FlexColumnWidth(2),
            },
            children: [
              pw.TableRow(
                repeat: true,
                decoration: const pw.BoxDecoration(color: _verde),
                children: [
                  celula('Descrição', titulo: true),
                  celula('Qtd.', titulo: true, direita: true),
                  celula('Valor unit.', titulo: true, direita: true),
                  celula('Total', titulo: true, direita: true),
                ],
              ),
              for (final i in o.itens)
                pw.TableRow(
                  children: [
                    celula(
                      i.descricao.trim().isEmpty
                          ? i.tipo.rotulo
                          : '${i.titulo} (${i.tipo.rotulo.toLowerCase()})',
                    ),
                    celula(OrcFmt.quantidade(i.quantidade), direita: true),
                    celula(OrcFmt.moeda(i.valor), direita: true),
                    celula(OrcFmt.moeda(i.total), direita: true),
                  ],
                ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.end,
            children: [
              pw.Container(
                width: 230,
                padding: const pw.EdgeInsets.all(12),
                decoration: const pw.BoxDecoration(color: _claro),
                child: pw.Column(
                  children: [
                    if (o.desconto > 0) ...[
                      linhaTotal('Subtotal', OrcFmt.moeda(o.subtotal)),
                      linhaTotal('Desconto', '- ${OrcFmt.moeda(o.desconto)}'),
                    ],
                    linhaTotal('Total', OrcFmt.moeda(o.total), forte: true),
                  ],
                ),
              ),
            ],
          ),
          if (o.garantiaDias > 0) ...[
            rotulo('Garantia'),
            pw.Text(
              '${o.garantiaDias} dias sobre o serviço realizado.',
              style: const pw.TextStyle(fontSize: 10),
            ),
            if (termosGarantia.trim().isNotEmpty) ...[
              pw.SizedBox(height: 3),
              pw.Text(
                termosGarantia.trim(),
                style: const pw.TextStyle(fontSize: 9, color: _cinza),
              ),
            ],
          ],
          if (o.t('condicoes_pagamento').isNotEmpty) ...[
            rotulo('Condições de pagamento'),
            pw.Text(
              o.t('condicoes_pagamento'),
              style: const pw.TextStyle(fontSize: 10),
            ),
          ],
          if (o.t('observacoes').isNotEmpty) ...[
            rotulo('Observações'),
            pw.Text(
              o.t('observacoes'),
              style: const pw.TextStyle(fontSize: 10),
            ),
          ],
          if (o.status == StatusOrcamento.aprovado)
            pw.Container(
              margin: const pw.EdgeInsets.only(top: 18),
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: _verde)),
              child: pw.Text(
                'Aprovado por ${o.t('respondido_por')} em '
                '${OrcFmt.dataHora(o.respondidoEm)}.',
                style: pw.TextStyle(
                  fontSize: 10,
                  color: _verde,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );

    return pdf.save();
  }
}
