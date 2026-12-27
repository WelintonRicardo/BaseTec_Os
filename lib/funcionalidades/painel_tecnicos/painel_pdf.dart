import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'painel_modelos.dart';

/// Relatório em PDF do técnico ou da base completa (para imprimir/compartilhar).
class PainelPdf {
  static const _azul = PdfColor.fromInt(0xFF1D4ED8);
  static const _cinza = PdfColor.fromInt(0xFF64748B);
  static const _claro = PdfColor.fromInt(0xFFF1F5F9);
  static const _borda = PdfColor.fromInt(0xFFCBD5E1);

  static Future<Uint8List> gerar({
    required PainelDados dados,
    String? tecnicoId,
    required bool financeiro,
    required bool gastos,
  }) async {
    final m = dados.calcular(tecnicoId: tecnicoId);
    final media = dados.mediaPorTecnico();
    final tecnico = tecnicoId == null ? null : dados.tecnico(tecnicoId);
    final mostrarGastos = gastos && dados.gastosDisponiveis;
    final titulo = tecnico == null
        ? 'Relatório da base completa'
        : 'Relatório do técnico';

    final doc = pw.Document(
      title: '$titulo - ${m.nome}',
      author: dados.empresaNome,
    );

    pw.Widget secao(String t) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
          child: pw.Text(t,
              style: pw.TextStyle(
                  fontSize: 12, fontWeight: pw.FontWeight.bold, color: _azul)),
        );

    pw.Widget tabela(List<String> cab, List<List<String>> linhas,
        {Map<int, pw.Alignment>? alinh}) {
      return pw.TableHelper.fromTextArray(
        headers: cab,
        data: linhas,
        headerStyle: pw.TextStyle(
            fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
        headerDecoration: const pw.BoxDecoration(color: _azul),
        cellStyle: const pw.TextStyle(fontSize: 8.5),
        cellAlignments: alinh ?? {},
        border: pw.TableBorder.all(color: _borda, width: 0.4),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        oddRowDecoration: const pw.BoxDecoration(color: _claro),
      );
    }

    pw.Widget kpis(List<List<String>> itens) {
      return pw.Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final i in itens)
            pw.Container(
              width: 120,
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(
                color: _claro,
                border: pw.Border.all(color: _borda, width: 0.4),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(i[0],
                      style: const pw.TextStyle(fontSize: 7.5, color: _cinza)),
                  pw.SizedBox(height: 3),
                  pw.Text(i[1],
                      style: pw.TextStyle(
                          fontSize: 13, fontWeight: pw.FontWeight.bold)),
                ],
              ),
            ),
        ],
      );
    }

    String pct(int q) => m.total == 0 ? '0%' : fmtPct(q / m.total);

    final dir = {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight};

    final corpo = <pw.Widget>[
      // Identificação
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _borda, width: 0.5),
          borderRadius: pw.BorderRadius.circular(4),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(m.nome,
                style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 3),
            pw.Text(
                'Período: ${fmtData(dados.inicio)} a ${fmtData(dados.fim)}',
                style: const pw.TextStyle(fontSize: 9, color: _cinza)),
            if (tecnico != null) ...[
              if ((tecnico.email ?? '').isNotEmpty)
                pw.Text('E-mail: ${tecnico.email}',
                    style: const pw.TextStyle(fontSize: 9, color: _cinza)),
              if ((tecnico.telefone ?? '').isNotEmpty)
                pw.Text('Telefone: ${tecnico.telefone}',
                    style: const pw.TextStyle(fontSize: 9, color: _cinza)),
              if ((tecnico.cidade ?? '').isNotEmpty)
                pw.Text('Cidade: ${tecnico.cidade}',
                    style: const pw.TextStyle(fontSize: 9, color: _cinza)),
            ] else
              pw.Text(
                  '${dados.tecnicos.length} técnico(s) cadastrado(s)  |  ${media.quantidade} com OS no período',
                  style: const pw.TextStyle(fontSize: 9, color: _cinza)),
          ],
        ),
      ),

      secao('Resumo do período'),
      kpis([
        ['Total de OS', '${m.total}'],
        ['Concluídas', '${m.concluidas}'],
        ['Taxa de conclusão', fmtPct(m.taxaConclusao)],
        ['Cliente ausente', fmtPct(m.taxaAusente)],
        ['Km rodados', fmtKm(m.km)],
        ['Tempo médio', fmtMinutos(m.tempoMedioMin)],
        [
          'Pontualidade',
          m.comJanela == 0 ? '-' : fmtPct(m.pontualidade),
        ],
        ['OS por dia ativo', m.osPorDia.toStringAsFixed(1).replaceAll('.', ',')],
      ]),

      secao('Situação das ordens de serviço'),
      tabela(
        ['Situação', 'Qtd.', '%'],
        [
          ['Concluídas', '${m.concluidas}', pct(m.concluidas)],
          ['Em andamento', '${m.andamento}', pct(m.andamento)],
          ['Pendentes', '${m.pendentes}', pct(m.pendentes)],
          ['Canceladas', '${m.canceladas}', pct(m.canceladas)],
          ['Cliente ausente', '${m.ausentes}', pct(m.ausentes)],
        ],
        alinh: dir,
      ),

      if (financeiro) ...[
        secao('Financeiro (OS concluídas)'),
        tabela(
          ['Item', 'Valor'],
          [
            ['Total faturado', fmtMoeda(m.faturado)],
            ['  Mão de obra', fmtMoeda(m.maoObra)],
            ['  Peças', fmtMoeda(m.pecas)],
            ['  Deslocamento', fmtMoeda(m.deslocamento)],
            ['Já recebido', fmtMoeda(m.recebido)],
            ['A receber', fmtMoeda(m.aReceber)],
            ['Ticket médio por OS', fmtMoeda(m.ticketMedio)],
            if (mostrarGastos) ['Gastos aprovados', fmtMoeda(m.gastosAprovados)],
            if (mostrarGastos)
              ['Resultado (faturado - gastos aprovados)', fmtMoeda(m.resultado)],
          ],
          alinh: {1: pw.Alignment.centerRight},
        ),
      ],

      if (mostrarGastos) ...[
        secao('Gastos dos técnicos'),
        tabela(
          ['Situação', 'Valor'],
          [
            ['Aprovados', fmtMoeda(m.gastosAprovados)],
            ['Pendentes de revisão', fmtMoeda(m.gastosPendentes)],
            ['Rejeitados', fmtMoeda(m.gastosRejeitados)],
            ['Total lançado', fmtMoeda(m.gastosTotal)],
          ],
          alinh: {1: pw.Alignment.centerRight},
        ),
        if (m.gastosPorCategoria.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          tabela(
            ['Categoria (sem rejeitados)', 'Valor'],
            [
              for (final e in (m.gastosPorCategoria.entries.toList()
                    ..sort((a, b) => b.value.compareTo(a.value))))
                [e.key, fmtMoeda(e.value)],
            ],
            alinh: {1: pw.Alignment.centerRight},
          ),
        ],
      ],

      if (tecnico != null && media.quantidade > 0) ...[
        secao('Comparativo com a média da base (por técnico)'),
        tabela(
          ['Indicador', tecnico.nome, 'Média da base'],
          [
            ['Total de OS', '${m.total}', media.total.toStringAsFixed(1).replaceAll('.', ',')],
            ['OS concluídas', '${m.concluidas}', media.concluidas.toStringAsFixed(1).replaceAll('.', ',')],
            ['Taxa de conclusão', fmtPct(m.taxaConclusao), fmtPct(media.taxaConclusao)],
            ['Cliente ausente', fmtPct(m.taxaAusente), fmtPct(media.taxaAusente)],
            ['Km rodados', fmtKm(m.km), fmtKm(media.km)],
            ['Tempo médio', fmtMinutos(m.tempoMedioMin), fmtMinutos(media.tempoMedioMin)],
            if (financeiro) ['Faturado', fmtMoeda(m.faturado), fmtMoeda(media.faturado)],
            if (financeiro) ['Ticket médio', fmtMoeda(m.ticketMedio), fmtMoeda(media.ticketMedio)],
          ],
          alinh: {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight},
        ),
      ],

      if (tecnico == null) ...[
        secao('Ranking dos técnicos'),
        () {
          final r = dados.rankingTecnicos();
          return tabela(
            [
              'Técnico', 'OS', 'Conc.', 'Taxa', 'Ausente', 'Km', 'Tempo médio',
              if (financeiro) 'Faturado',
              if (mostrarGastos) 'Gastos',
            ],
            [
              for (final x in r)
                [
                  x.nome, '${x.total}', '${x.concluidas}', fmtPct(x.taxaConclusao),
                  fmtPct(x.taxaAusente), fmtKm(x.km), fmtMinutos(x.tempoMedioMin),
                  if (financeiro) fmtMoeda(x.faturado),
                  if (mostrarGastos) fmtMoeda(x.gastosAprovados),
                ],
              [
                'MÉDIA POR TÉCNICO',
                media.total.toStringAsFixed(1).replaceAll('.', ','),
                media.concluidas.toStringAsFixed(1).replaceAll('.', ','),
                fmtPct(media.taxaConclusao),
                fmtPct(media.taxaAusente),
                fmtKm(media.km),
                fmtMinutos(media.tempoMedioMin),
                if (financeiro) fmtMoeda(media.faturado),
                if (mostrarGastos) fmtMoeda(media.gastos),
              ],
              [
                'TOTAL DA BASE',
                '${m.total}', '${m.concluidas}', fmtPct(m.taxaConclusao),
                fmtPct(m.taxaAusente), fmtKm(m.km), fmtMinutos(m.tempoMedioMin),
                if (financeiro) fmtMoeda(m.faturado),
                if (mostrarGastos) fmtMoeda(m.gastosAprovados),
              ],
            ],
            alinh: {
              for (var i = 1; i < 9; i++) i: pw.Alignment.centerRight,
            },
          );
        }(),
      ],

      secao('Serviços mais realizados'),
      tabela(['Serviço', 'OS'],
          [for (final i in m.servicos) [i.rotulo, '${i.valor}']],
          alinh: {1: pw.Alignment.centerRight}),
      secao('Cidades atendidas'),
      tabela(['Cidade', 'OS'],
          [for (final i in m.cidades) [i.rotulo, '${i.valor}']],
          alinh: {1: pw.Alignment.centerRight}),
      secao('Seguradoras / origem'),
      tabela(['Origem', 'OS'],
          [for (final i in m.seguradoras) [i.rotulo, '${i.valor}']],
          alinh: {1: pw.Alignment.centerRight}),
      secao('Distribuição por dia da semana'),
      tabela(['Dia', 'OS'],
          [for (final i in m.diasSemana) [i.rotulo, '${i.valor}']],
          alinh: {1: pw.Alignment.centerRight}),

      if (m.serie.isNotEmpty) ...[
        secao('Evolução no período'),
        tabela(['Período', 'OS', 'Concluídas'],
            [for (final i in m.serie) [i.rotulo, '${i.total}', '${i.concluidas}']],
            alinh: dir),
      ],

      if (tecnico != null) ...[
        secao('Ordens de serviço do período'),
        () {
          final lista = dados.osDoTecnico(tecnico.id);
          final limite = lista.length > 400 ? 400 : lista.length;
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              tabela(
                [
                  'Data', 'Nº OS', 'Cliente', 'Serviço', 'Cidade', 'Situação',
                  if (financeiro) 'Valor',
                ],
                [
                  for (final o in lista.take(limite))
                    [
                      fmtData(o.data), o.numero, o.cliente, o.servico, o.cidade,
                      nomeCategoria(o.status),
                      if (financeiro) fmtMoeda(o.faturado),
                    ],
                ],
                alinh: {if (financeiro) 6: pw.Alignment.centerRight},
              ),
              if (lista.length > limite)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 4),
                  child: pw.Text(
                      'Exibindo $limite de ${lista.length} OS.',
                      style: const pw.TextStyle(fontSize: 8, color: _cinza)),
                ),
            ],
          );
        }(),
      ],
    ];

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 36),
        header: (c) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 6),
          margin: const pw.EdgeInsets.only(bottom: 10),
          decoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _azul, width: 1.2))),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(dados.empresaNome,
                  style: pw.TextStyle(
                      fontSize: 11, fontWeight: pw.FontWeight.bold, color: _azul)),
              pw.Text(titulo,
                  style: const pw.TextStyle(fontSize: 9, color: _cinza)),
            ],
          ),
        ),
        footer: (c) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('Gerado em ${fmtDataHora(DateTime.now())} - BaseTec OS',
                style: const pw.TextStyle(fontSize: 7.5, color: _cinza)),
            pw.Text('Página ${c.pageNumber} de ${c.pagesCount}',
                style: const pw.TextStyle(fontSize: 7.5, color: _cinza)),
          ],
        ),
        build: (c) => corpo,
      ),
    );

    return doc.save();
  }

  static Future<void> imprimir(Uint8List bytes, String nome) =>
      Printing.layoutPdf(name: nome, onLayout: (_) async => bytes);

  static Future<void> compartilhar(Uint8List bytes, String nome) =>
      Printing.sharePdf(bytes: bytes, filename: '$nome.pdf');
}
