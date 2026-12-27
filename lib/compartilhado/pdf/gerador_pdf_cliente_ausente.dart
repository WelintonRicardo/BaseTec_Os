// lib/compartilhado/pdf/gerador_pdf_cliente_ausente.dart
//
// Relatório da visita sem atendimento (cliente ausente ou residência não
// localizada). Usa o mesmo cabeçalho, rodapé e cores do relatório de serviço.

import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../funcionalidades/cliente_ausente/dados/repositorios/cliente_ausente_repository.dart';
import '../../funcionalidades/cliente_ausente/dominio/modelos/cliente_ausente_model.dart';
import 'enums/pdf_template_type.dart';
import 'repositorios/pdf_empresa_repository.dart';
import 'widgets/pdf_footer.dart';
import 'widgets/pdf_header.dart';

class GeradorPdfClienteAusente {
  const GeradorPdfClienteAusente._();

  /// True quando a OS está encerrada como visita sem atendimento.
  static bool aplica(Map<String, dynamic> os) {
    final s = (os['status'] ?? '')
        .toString()
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\s_]+'), '_');
    return s == 'cliente_ausente';
  }

  /// Gera o PDF da visita. Devolve null quando a OS não é de visita sem
  /// atendimento ou quando não há registro (aí vale o PDF comum).
  static Future<Uint8List?> tentar({
    required Map<String, dynamic> os,
    required Map<String, dynamic> tecnico,
  }) async {
    if (!aplica(os)) return null;

    final repo = ClienteAusenteRepository();

    ClienteAusenteModel? registro;
    try {
      registro = await repo.buscarUltimo(os['id']);
    } catch (_) {
      return null;
    }
    if (registro == null) return null;

    return _gerar(os: os, tecnico: tecnico, r: registro, repo: repo);
  }

  static Future<Uint8List> _gerar({
    required Map<String, dynamic> os,
    required Map<String, dynamic> tecnico,
    required ClienteAusenteModel r,
    required ClienteAusenteRepository repo,
  }) async {
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
    );
    final negrito = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
    );

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: negrito),
    );

    final empresaConfig = await PdfEmpresaRepository().buscarConfiguracoes();

    final template = empresaConfig?['pdf_template']?.toString() == 'dark'
        ? PdfTemplateType.dark
        : PdfTemplateType.clean;

    String texto(dynamic v) => v == null ? '' : v.toString().trim();

    // ---- imagens (logo e fotos)
    pw.MemoryImage? logo;
    try {
      final url = texto(empresaConfig?['logo_url']);
      if (url.isNotEmpty) {
        final resp = await http.get(Uri.parse(url));
        if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
          logo = pw.MemoryImage(resp.bodyBytes);
        }
      }
    } catch (_) {}

    final fotos = await Future.wait([
      repo.baixarFoto(r.fotoUrl),
      repo.baixarFoto(r.fotoCasaUrl),
    ]);
    final fotoLocal = fotos[0] == null ? null : pw.MemoryImage(fotos[0]!);
    final fotoCasa = fotos[1] == null ? null : pw.MemoryImage(fotos[1]!);

    // ---- cores (as mesmas do relatório de serviço)
    final escuro = template == PdfTemplateType.dark;
    final corTexto = escuro ? PdfColors.white : PdfColors.grey900;
    final corSecundaria = escuro ? PdfColors.grey300 : PdfColors.grey700;
    final corBorda = escuro ? PdfColors.grey700 : PdfColors.grey300;
    final corFundo = escuro ? PdfColors.grey900 : PdfColors.grey100;

    // ---- dados
    final empresa = texto(empresaConfig?['nome']).isNotEmpty
        ? texto(empresaConfig?['nome'])
        : (texto(r.empresaNome).isNotEmpty ? texto(r.empresaNome) : 'Empresa');

    final numeroOs =
        texto(os['numero_os']).isNotEmpty ? texto(os['numero_os']) : '---';

    final tecnicoNome =
        texto(tecnico['nome']).isNotEmpty ? texto(tecnico['nome']) : 'Técnico';

    final cliente = texto(os['nome_segurado']).isNotEmpty
        ? texto(os['nome_segurado'])
        : texto(os['cliente']);

    final enderecoLinha1 = [
      texto(os['rua']),
      texto(os['numero']),
      texto(os['complemento']),
    ].where((e) => e.isNotEmpty).join(', ');

    final cidadeUf = [
      texto(os['cidade']),
      texto(os['estado']),
    ].where((e) => e.isNotEmpty).join('/');

    final enderecoLinha2 = [
      texto(os['bairro']),
      cidadeUf,
      if (texto(os['cep']).isNotEmpty) 'CEP ${texto(os['cep'])}',
    ].where((e) => e.isNotEmpty).join(' - ');

    final equipamento = [
      texto(os['equipamento']),
      texto(os['marca']),
      texto(os['modelo']),
    ].where((e) => e.isNotEmpty).join(' · ');

    final quando = r.chegadaEm ?? r.dataRegistro;
    final dataHora = DateFormat('dd/MM/yyyy HH:mm');
    final naoLocalizada = r.motivo == MotivoVisita.naoLocalizada;

    // ---- blocos
    pw.Widget secao(String titulo, List<pw.Widget> conteudo) {
      return pw.Container(
        width: double.infinity,
        margin: const pw.EdgeInsets.only(bottom: 7),
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          color: corFundo,
          borderRadius: pw.BorderRadius.circular(6),
          border: pw.Border.all(color: corBorda, width: 0.5),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              titulo.toUpperCase(),
              style: pw.TextStyle(
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
                color: corTexto,
              ),
            ),
            pw.SizedBox(height: 4),
            ...conteudo,
          ],
        ),
      );
    }

    pw.Widget campo(String titulo, String valor) {
      if (valor.trim().isEmpty) return pw.SizedBox();

      return pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 3),
        child: pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: '$titulo: ',
                style: pw.TextStyle(
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                  color: corTexto,
                ),
              ),
              pw.TextSpan(
                text: valor,
                style: pw.TextStyle(fontSize: 8.5, color: corSecundaria),
              ),
            ],
          ),
        ),
      );
    }

    pw.Widget celulaTabela(String t, {bool cabecalho = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          child: pw.Text(
            t,
            style: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: cabecalho ? pw.FontWeight.bold : null,
              color: cabecalho ? corTexto : corSecundaria,
            ),
          ),
        );

    pw.Widget foto(String legenda, pw.MemoryImage? img) {
      return pw.Expanded(
        child: pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 3),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                legenda,
                style: pw.TextStyle(
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                  color: corTexto,
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Container(
                height: 190,
                width: double.infinity,
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: corBorda, width: 0.5),
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: img == null
                    ? pw.Center(
                        child: pw.Text(
                          'Foto não disponível',
                          style: pw.TextStyle(
                            fontSize: 8,
                            color: corSecundaria,
                          ),
                        ),
                      )
                    : pw.Image(img, fit: pw.BoxFit.contain),
              ),
            ],
          ),
        ),
      );
    }

    final conteudo = <pw.Widget>[
      // Cliente e endereço cadastrado
      secao('Dados do cliente', [
        campo('Cliente', cliente),
        campo('Telefone', texto(os['telefone'])),
        campo('Endereço cadastrado', enderecoLinha1),
        campo('Bairro / cidade', enderecoLinha2),
        campo('Seguradora', texto(os['seguradora'])),
        campo('Nº da assistência', texto(os['numero_assistencia'])),
      ]),

      // Serviço pedido
      if (equipamento.isNotEmpty || texto(os['servico']).isNotEmpty)
        secao('Serviço solicitado', [
          campo('Equipamento', equipamento),
          campo('Serviço', texto(os['servico'])),
        ]),

      // O que aconteceu
      secao('Resultado da visita', [
        campo('Motivo', r.motivo.rotulo),
        campo('Situação encontrada', r.situacaoLocal),
        campo('Chegada ao local', dataHora.format(quando)),
        campo(
          'Tempo aguardado no local',
          r.esperaMin == null
              ? ''
              : (r.esperaMin! >= 60
                  ? '1 hora ou mais'
                  : '${r.esperaMin} minutos'),
        ),
        if (naoLocalizada)
          campo('Endereço correto informado', r.enderecoCorreto),
      ]),
    ];

    // Tentativas de contato
    if (r.tentativas.isNotEmpty) {
      conteudo.add(
        secao('Tentativas de contato', [
          pw.Table(
            border: pw.TableBorder(
              horizontalInside: pw.BorderSide(color: corBorda, width: 0.4),
              bottom: pw.BorderSide(color: corBorda, width: 0.4),
              top: pw.BorderSide(color: corBorda, width: 0.4),
            ),
            columnWidths: const {
              0: pw.FixedColumnWidth(24),
              1: pw.FixedColumnWidth(42),
              2: pw.FlexColumnWidth(3),
              3: pw.FlexColumnWidth(3),
            },
            children: [
              pw.TableRow(
                children: [
                  celulaTabela('Nº', cabecalho: true),
                  celulaTabela('Hora', cabecalho: true),
                  celulaTabela('O que foi feito', cabecalho: true),
                  celulaTabela('Resultado', cabecalho: true),
                ],
              ),
              for (var i = 0; i < r.tentativas.length; i++)
                pw.TableRow(
                  children: [
                    celulaTabela('${i + 1}'),
                    celulaTabela(
                      r.tentativas[i].hora.isEmpty ? '--' : r.tentativas[i].hora,
                    ),
                    celulaTabela(r.tentativas[i].tipo),
                    celulaTabela(r.tentativas[i].resultado),
                  ],
                ),
            ],
          ),
        ]),
      );
    }

    // Observações
    if (r.observacoes.trim().isNotEmpty) {
      conteudo.add(
        secao('Observações do técnico', [
          pw.Text(
            r.observacoes.trim(),
            style: pw.TextStyle(fontSize: 8.5, color: corSecundaria),
          ),
        ]),
      );
    }

    // Fotos
    conteudo.add(
      secao('Registro fotográfico', [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            foto(
              naoLocalizada ? 'Foto do local' : 'Técnico no local',
              fotoLocal,
            ),
            foto(
              naoLocalizada ? 'Casa mais próxima' : 'Foto da casa',
              fotoCasa,
            ),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Fotos registradas em ${dataHora.format(r.dataRegistro)}.',
          style: pw.TextStyle(fontSize: 7.5, color: corSecundaria),
        ),
      ]),
    );

    // Localização
    if (r.temGps) {
      final lat = r.latitude!.toStringAsFixed(6);
      final lng = r.longitude!.toStringAsFixed(6);
      final link = 'https://www.google.com/maps?q=$lat,$lng';

      conteudo.add(
        secao('Localização do registro', [
          campo('Coordenadas', '$lat, $lng'),
          if (r.precisaoGps != null)
            campo('Precisão do GPS', '${r.precisaoGps!.round()} metros'),
          pw.UrlLink(
            destination: link,
            child: pw.Text(
              'Ver no mapa: $link',
              style: pw.TextStyle(
                fontSize: 8,
                color: PdfColors.blue700,
                decoration: pw.TextDecoration.underline,
              ),
            ),
          ),
        ]),
      );
    } else {
      conteudo.add(
        secao('Localização do registro', [
          pw.Text(
            'O GPS do aparelho não estava disponível no momento do registro.',
            style: pw.TextStyle(fontSize: 8.5, color: corSecundaria),
          ),
        ]),
      );
    }

    // Declaração
    conteudo.add(
      pw.Container(
        margin: const pw.EdgeInsets.only(top: 4),
        child: pw.Text(
          'Registro feito pelo técnico $tecnicoNome no aplicativo, em '
          '${dataHora.format(r.dataRegistro)}, com fotos e localização '
          'tiradas no momento da visita.',
          style: pw.TextStyle(fontSize: 8, color: corSecundaria),
        ),
      ),
    );

    final dataGeracao = DateTime.now();

    pdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(25, 18, 25, 24),
        ),
        footer: (context) => PdfFooter.build(
          template: template,
          page: context.pageNumber,
          totalPages: context.pagesCount,
          generatedAt: dataGeracao,
        ),
        build: (context) => [
          PdfHeader.build(
            template: template,
            empresa: empresa,
            numeroOs: numeroOs,
            status: r.motivo.caixaAlta,
            tecnico: tecnicoNome,
            data: quando,
            subtitulo: 'Relatório de visita sem atendimento',
            logo: logo,
          ),
          pw.SizedBox(height: 8),
          ...conteudo,
        ],
      ),
    );

    return pdf.save();
  }
}
