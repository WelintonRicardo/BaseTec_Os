
import 'package:flutter/material.dart';
import 'package:signature/signature.dart';

class ExecucaoFormularioService {
  // =========================================================
  // PREPARAR DADOS DO FORMULÁRIO
  // =========================================================

  Map<String, dynamic> prepararDados({
    required String execucaoId,
    required dynamic ordemServicoId,
    required TextEditingController solicitacaoController,
    required TextEditingController defeitoController,
    required TextEditingController solucaoController,
    required TextEditingController observacaoFinalController,
    required bool reparoEfetuado,
    required String statusFinal,
    required int segundos,
    required List<Map<String, dynamic>> checklist,
    required SignatureController assinaturaClienteController,
    required SignatureController assinaturaTecnicoController,
    required String? fotoInicioUrl,
    required String? fotoFimUrl,
    required String fotoInicioExt,
    required String fotoFimExt,
  }) {
    return {
      'execucao_id': execucaoId,
      'ordem_servico_id': ordemServicoId,
      'solicitacao': solicitacaoController.text,
      'defeito': defeitoController.text,
      'solucao': solucaoController.text,
      'observacao_final': observacaoFinalController.text,
      'reparo_efetuado': reparoEfetuado,
      'status_final': statusFinal,
      'segundos': segundos,
      'checklist': checklist,
      'assinatura_cliente':
          serializarAssinatura(assinaturaClienteController),
      'assinatura_tecnico':
          serializarAssinatura(assinaturaTecnicoController),
      'foto_inicio_url': fotoInicioUrl,
      'foto_fim_url': fotoFimUrl,
      'foto_inicio_ext': fotoInicioExt,
      'foto_fim_ext': fotoFimExt,
    };
  }

  // =========================================================
  // SERIALIZAR ASSINATURA
  // =========================================================

  List<Map<String, dynamic>> serializarAssinatura(
    SignatureController controller,
  ) {
    return controller.points.map((ponto) {
      return {
        'x': ponto.offset.dx,
        'y': ponto.offset.dy,
        'tipo': ponto.type.name,
        'pressao': ponto.pressure,
      };
    }).toList();
  }

  // =========================================================
  // RESTAURAR ASSINATURA
  // =========================================================

  void restaurarAssinatura(
    SignatureController controller,
    dynamic dados,
  ) {
    if (dados is! List) return;

    final pontos = <Point>[];

    for (final item in dados) {
      if (item is! Map) continue;

      final x = item['x'];
      final y = item['y'];
      final pressao = item['pressao'];
      final tipoSalvo = item['tipo'];

      if (x is! num || y is! num) continue;

      final tipo = PointType.values.firstWhere(
        (valor) => valor.name == tipoSalvo,
        orElse: () => PointType.move,
      );

      pontos.add(
        Point(
          Offset(x.toDouble(), y.toDouble()),
          tipo,
          pressao is num ? pressao.toDouble() : 1.0,
        ),
      );
    }

    controller.points = pontos;
  }
}
