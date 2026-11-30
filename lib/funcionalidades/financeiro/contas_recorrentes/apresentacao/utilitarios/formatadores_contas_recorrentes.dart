
import 'package:flutter/material.dart';

import '../../dados/modelos/pagamento_recorrente_model.dart';

class FormatadoresContasRecorrentes {
  FormatadoresContasRecorrentes._();

  // ==========================================================
  // MOEDA
  // ==========================================================

  static String formatarMoeda(double valor) {
    final partes = valor.toStringAsFixed(2).split('.');
    final inteiro = partes[0];
    final buffer = StringBuffer();

    for (int i = 0; i < inteiro.length; i++) {
      if (i > 0 && (inteiro.length - i) % 3 == 0) {
        buffer.write('.');
      }

      buffer.write(inteiro[i]);
    }

    return 'R\$ ${buffer.toString()},${partes[1]}';
  }

  // ==========================================================
  // DATA
  // ==========================================================

  static String formatarData(DateTime data) {
    return '${data.day.toString().padLeft(2, '0')}/'
        '${data.month.toString().padLeft(2, '0')}/'
        '${data.year}';
  }

  // ==========================================================
  // TEXTO
  // ==========================================================

  static String capitalizar(String texto) {
    if (texto.isEmpty) return texto;

    return texto[0].toUpperCase() + texto.substring(1);
  }

  // ==========================================================
  // CONVERSÃO DE VALOR
  // ==========================================================

  static double? converterValor(String texto) {
    final valorTexto = texto
        .trim()
        .replaceAll('R\$', '')
        .replaceAll(' ', '')
        .replaceAll('.', '')
        .replaceAll(',', '.');

    return double.tryParse(valorTexto);
  }

  // ==========================================================
  // PRIORIDADE DA CONTA
  // ==========================================================

  static Color corPrioridade(int prioridade) {
    switch (prioridade) {
      case 1:
        return Colors.redAccent;
      case 2:
        return Colors.amber;
      default:
        return Colors.greenAccent;
    }
  }

  static String textoPrioridade(int prioridade) {
    switch (prioridade) {
      case 1:
        return 'ATRASADA';
      case 2:
        return 'VENCIMENTO PRÓXIMO';
      default:
        return 'EM DIA';
    }
  }

  // ==========================================================
  // SITUAÇÃO DO PAGAMENTO
  // ==========================================================

  static String situacaoPagamento(
    PagamentoRecorrenteModel pagamento,
  ) {
    if (pagamento.status == 'cancelado') {
      return 'CANCELADO';
    }

    if (pagamento.estaPago) {
      return 'PAGO';
    }

    if (pagamento.pagamentoParcial) {
      return 'PAGAMENTO PARCIAL';
    }

    final hoje = DateTime.now();
    final vencimento = pagamento.dataVencimento;

    final dataHoje = DateTime(
      hoje.year,
      hoje.month,
      hoje.day,
    );

    final dataVencimento = DateTime(
      vencimento.year,
      vencimento.month,
      vencimento.day,
    );

    if (dataVencimento.isBefore(dataHoje)) {
      return 'ATRASADO';
    }

    return 'PENDENTE';
  }

  static Color corSituacao(
    PagamentoRecorrenteModel pagamento,
  ) {
    switch (situacaoPagamento(pagamento)) {
      case 'PAGO':
        return Colors.greenAccent;
      case 'PAGAMENTO PARCIAL':
        return Colors.orangeAccent;
      case 'ATRASADO':
        return Colors.redAccent;
      case 'CANCELADO':
        return Colors.grey;
      default:
        return Colors.amber;
    }
  }
}
