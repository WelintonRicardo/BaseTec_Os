import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'equipe_modelos.dart';

/// Relatório de jornada e desempenho para imprimir ou guardar.
/// Os dados de jornada ficam no sistema por 90 dias; o PDF é a forma de
/// manter o registro depois disso.
class EquipePdf {
  static const _azul = PdfColor.fromInt(0xFF1D4ED8);
  static const _cinza = PdfColor.fromInt(0xFF64748B);
  static const _claro = PdfColor.fromInt(0xFFF1F5F9);
  static const _borda = PdfColor.fromInt(0xFFCBD5E1);

  static String _data(DateTime d) {
    String p(int n) => n.toString().padLeft(2, '0');
    return '${p(d.day)}/${p(d.month)}/${d.year}';
  }

  static pw.Widget _tabela(List<String> cab, List<List<String>> linhas) {
    return pw.TableHelper.fromTextArray(
      headers: cab,
      data: linhas,
      headerStyle: pw.TextStyle(
          fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
      headerDecoration: const pw.BoxDecoration(color: _azul),
      cellStyle: const pw.TextStyle(fontSize: 8),
      border: pw.TableBorder.all(color: _borda, width: 0.4),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      oddRowDecoration: const pw.BoxDecoration(color: _claro),
    );
  }

  /// [linhas] com 1 item = relatório do funcionário (com os dias);
  /// vários = resumo da equipe.
  static Future<Uint8List> gerar({
    required String empresaNome,
    required DateTime inicio,
    required DateTime fim,
    required List<LinhaEquipe> linhas,
  }) async {
    final individual = linhas.length == 1;
    final titulo = individual
        ? 'Jornada do funcionário'
        : 'Jornada e desempenho da equipe';

    final doc = pw.Document(title: titulo, author: empresaNome);

    pw.Widget secao(String t) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
          child: pw.Text(t,
              style: pw.TextStyle(
                  fontSize: 12, fontWeight: pw.FontWeight.bold, color: _azul)),
        );

    final corpo = <pw.Widget>[
      pw.Text('Período: ${_data(inicio)} a ${_data(fim)}',
          style: const pw.TextStyle(fontSize: 9, color: _cinza)),
      pw.SizedBox(height: 4),
    ];

    if (!individual) {
      corpo.add(secao('Resumo por funcionário'));
      corpo.add(_tabela(
        const [
          'Funcionário',
          'Tipo',
          'Dias',
          'Entrada média',
          'Saída média',
          'Uso médio/dia',
          'OS concl.',
          'OS/dia',
          'Tempo médio OS',
        ],
        [
          for (final l in linhas)
            [
              l.funcionario.nome + (l.funcionario.desligado ? ' (desligado)' : ''),
              l.funcionario.rotuloTipo,
              '${l.jornada.diasTrabalhados}',
              fmtHoraDoDia(l.jornada.entradaMediaMin),
              fmtHoraDoDia(l.jornada.saidaMediaMin),
              fmtDuracao(l.jornada.usoMedioMin),
              '${l.desempenho.concluidas}',
              l.desempenho.osPorDia.toStringAsFixed(1).replaceAll('.', ','),
              fmtDuracao(l.desempenho.tempoAtendimentoMin),
            ],
        ],
      ));
    } else {
      final l = linhas.first;
      final j = l.jornada;

      corpo.add(secao('${l.funcionario.nome} - ${l.funcionario.rotuloTipo}'));
      corpo.add(_tabela(
        const ['Indicador', 'Valor'],
        [
          ['Dias com acesso', '${j.diasTrabalhados}'],
          ['Entrada média', fmtHoraDoDia(j.entradaMediaMin)],
          ['Saída média', fmtHoraDoDia(j.saidaMediaMin)],
          ['Jornada média (entrada à saída)', fmtDuracao(j.jornadaMediaMin)],
          ['Tempo médio de uso por dia', fmtDuracao(j.usoMedioMin)],
          ['OS concluídas', '${l.desempenho.concluidas}'],
          [
            'Média de OS concluídas por dia',
            l.desempenho.osPorDia.toStringAsFixed(1).replaceAll('.', ',')
          ],
          ['Tempo médio de atendimento', fmtDuracao(l.desempenho.tempoAtendimentoMin)],
          if (l.desempenho.pontualidade != null)
            ['Pontualidade', '${(l.desempenho.pontualidade! * 100).round()}%'],
        ],
      ));

      corpo.add(secao('Entradas e saídas por dia'));
      corpo.add(_tabela(
        const [
          'Dia',
          'Entrada',
          'Local da entrada',
          'Saída',
          'Local da saída',
          'Uso',
          'Sessões',
        ],
        [
          for (final d in j.dias)
            [
              fmtDia(d.dia),
              fmtHora(d.entrada),
              fmtLocal(d.primeira.loginLat, d.primeira.loginLng),
              fmtHora(d.saida) + (d.ultima.saiuSemSair ? '*' : ''),
              fmtLocal(d.ultima.fimLat, d.ultima.fimLng),
              fmtDuracao(d.minutosUso),
              '${d.sessoes}',
            ],
        ],
      ));

      corpo.add(pw.SizedBox(height: 4));
      corpo.add(pw.Text(
        '* Saída estimada pelo último sinal do aplicativo (o funcionário '
        'não tocou em Sair).',
        style: const pw.TextStyle(fontSize: 7.5, color: _cinza),
      ));
    }

    corpo.add(pw.SizedBox(height: 10));
    corpo.add(pw.Text(
      'Locais em latitude e longitude aproximadas. Os registros de jornada '
      'são mantidos no sistema por 90 dias.',
      style: const pw.TextStyle(fontSize: 7.5, color: _cinza),
    ));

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
              pw.Text(empresaNome,
                  style: pw.TextStyle(
                      fontSize: 11, fontWeight: pw.FontWeight.bold, color: _azul)),
              pw.Text(titulo, style: const pw.TextStyle(fontSize: 9, color: _cinza)),
            ],
          ),
        ),
        footer: (c) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('Gerado em ${_data(DateTime.now())} - BaseTec OS',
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
