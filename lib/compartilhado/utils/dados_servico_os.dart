// lib/compartilhado/utils/dados_servico_os.dart
//
// O que a OS diz sobre o serviço: equipamento, o que fazer e observações.
// Usado pelos cards do administrativo e do técnico e pelos detalhes da OS.

import 'package:flutter/material.dart';

class DadosServicoOS {
  const DadosServicoOS({
    this.tipo,
    this.equipamento,
    this.oQueFazer,
    this.observacoes,
    this.telefone,
    this.numeroAssistencia,
  });

  final String? tipo;
  final String? equipamento;
  final String? oQueFazer;
  final String? observacoes;
  final String? telefone;
  final String? numeroAssistencia;

  static String? _texto(dynamic v) {
    final t = v?.toString().trim();
    return t == null || t.isEmpty || t == 'null' ? null : t;
  }

  static String? _primeiro(Map<String, dynamic> os, List<String> campos) {
    for (final c in campos) {
      final t = _texto(os[c]);
      if (t != null) return t;
    }
    return null;
  }

  static DadosServicoOS de(Map<String, dynamic> os) {
    final partes = [
      _texto(os['equipamento']),
      _texto(os['marca']),
      _texto(os['modelo']),
    ].whereType<String>().toList();

    return DadosServicoOS(
      tipo: _texto(os['tipo_servico']),
      equipamento: partes.isEmpty ? null : partes.join(' · '),
      oQueFazer: _primeiro(os, [
        'solicitacao',
        'servico_solicitado',
        'descricao_servico',
        'descricao',
        'servico',
      ]),
      observacoes: _primeiro(os, ['informacoes_adicionais', 'observacoes']),
      telefone: _texto(os['telefone']),
      numeroAssistencia: _texto(os['numero_assistencia']),
    );
  }

  /// Blocos que os cards mostram, na ordem: equipamento, o que fazer e
  /// observações. Só entram os que têm texto.
  List<({IconData icone, String titulo, String texto})> get blocos => [
        if (equipamento != null)
          (
            icone: Icons.devices_other_rounded,
            titulo: 'EQUIPAMENTO',
            texto: equipamento!,
          ),
        if (oQueFazer != null)
          (
            icone: Icons.build_outlined,
            titulo: tipo == null ? 'O QUE FAZER' : 'O QUE FAZER · $tipo',
            texto: oQueFazer!,
          )
        else if (tipo != null)
          (
            icone: Icons.build_outlined,
            titulo: 'TIPO DE SERVIÇO',
            texto: tipo!,
          ),
        if (observacoes != null)
          (
            icone: Icons.sticky_note_2_outlined,
            titulo: 'OBSERVAÇÕES',
            texto: observacoes!,
          ),
      ];
}
