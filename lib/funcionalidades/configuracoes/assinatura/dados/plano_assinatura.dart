import 'dart:math' as math;

import 'package:flutter/material.dart' show IconData, Icons;

/// Formata um valor em reais. Exemplo: 1234.5 -> "R$ 1.234,50".
String formatarMoeda(double valor) {
  final negativo = valor < 0;
  final partes = valor.abs().toStringAsFixed(2).split('.');
  final inteiro = partes[0];
  final centavos = partes[1];

  final buffer = StringBuffer();

  for (var i = 0; i < inteiro.length; i++) {
    final restantes = inteiro.length - i;

    buffer.write(inteiro[i]);

    if (restantes > 1 && restantes % 3 == 1) {
      buffer.write('.');
    }
  }

  return '${negativo ? '-' : ''}R\$ $buffer,$centavos';
}

double _paraDouble(dynamic valor) {
  if (valor is num) return valor.toDouble();

  return double.tryParse(valor?.toString() ?? '') ?? 0;
}

List<String> _paraListaTexto(dynamic valor) {
  if (valor is! List) return const [];

  return valor
      .map((item) => item?.toString().trim() ?? '')
      .where((item) => item.isNotEmpty)
      .toList();
}

/// Plano de assinatura, lido da tabela `planos_assinatura` do Supabase.
class PlanoAssinatura {
  final String id;
  final String codigo;
  final String nome;
  final String descricao;
  final double precoMensal;

  /// null = ordens de serviço ilimitadas.
  final int? limiteOs;

  final int tecnicosIncluidos;
  final bool permiteTecnicoAdicional;
  final double precoTecnicoAdicional;
  final bool recomendado;
  final int ordem;
  final String icone;
  final List<String> destaques;

  const PlanoAssinatura({
    required this.id,
    required this.codigo,
    required this.nome,
    required this.descricao,
    required this.precoMensal,
    required this.limiteOs,
    required this.tecnicosIncluidos,
    required this.permiteTecnicoAdicional,
    required this.precoTecnicoAdicional,
    required this.recomendado,
    required this.ordem,
    required this.icone,
    required this.destaques,
  });

  factory PlanoAssinatura.fromMap(Map<String, dynamic> mapa) {
    return PlanoAssinatura(
      id: mapa['id'].toString(),
      codigo: (mapa['codigo'] ?? '').toString(),
      nome: (mapa['nome'] ?? '').toString(),
      descricao: (mapa['descricao'] ?? '').toString(),
      precoMensal: _paraDouble(mapa['preco_mensal']),
      limiteOs: (mapa['limite_os'] as num?)?.toInt(),
      tecnicosIncluidos: (mapa['tecnicos_incluidos'] as num?)?.toInt() ?? 0,
      permiteTecnicoAdicional: mapa['permite_tecnico_adicional'] == true,
      precoTecnicoAdicional: _paraDouble(mapa['preco_tecnico_adicional']),
      recomendado: mapa['recomendado'] == true,
      ordem: (mapa['ordem'] as num?)?.toInt() ?? 0,
      icone: (mapa['icone'] ?? '').toString(),
      destaques: _paraListaTexto(mapa['destaques']),
    );
  }

  // ===================================================
  // TEXTOS
  // ===================================================

  bool get ilimitado => limiteOs == null;

  String get limiteOsTexto => ilimitado ? 'Ilimitadas' : '$limiteOs OS';

  String get tecnicosIncluidosTexto {
    return tecnicosIncluidos == 1 ? '1 técnico' : '$tecnicosIncluidos técnicos';
  }

  /// Lista de benefícios exibida no card. Os números vêm das colunas
  /// do banco, então nunca ficam desatualizados.
  List<String> get beneficios {
    return [
      ilimitado
          ? 'Ordens de serviço ilimitadas'
          : '$limiteOs OS por ciclo de assinatura',
      tecnicosIncluidos == 1
          ? '1 técnico incluído'
          : '$tecnicosIncluidos técnicos incluídos',
      permiteTecnicoAdicional
          ? 'Técnicos adicionais por ${formatarMoeda(precoTecnicoAdicional)}/mês'
          : 'Não permite técnicos adicionais',
      ...destaques,
    ];
  }

  IconData get iconeData {
    switch (icone) {
      case 'rocket':
        return Icons.rocket_launch_rounded;
      case 'business':
        return Icons.business_center_rounded;
      case 'premium':
        return Icons.workspace_premium_rounded;
      case 'empresa':
        return Icons.apartment_rounded;
      default:
        return Icons.layers_rounded;
    }
  }

  // ===================================================
  // REGRAS DE CÁLCULO
  // ===================================================

  /// Quantidade de técnicos cobrados além dos incluídos no plano.
  int tecnicosAdicionais(int tecnicos) {
    if (!permiteTecnicoAdicional) return 0;

    return math.max(0, tecnicos - tecnicosIncluidos);
  }

  bool comportaTecnicos(int tecnicos) {
    return tecnicos <= tecnicosIncluidos || permiteTecnicoAdicional;
  }

  bool comportaOs(int osPorCiclo) {
    final limite = limiteOs;

    return limite == null || osPorCiclo <= limite;
  }

  /// Valor mensal do plano para uma equipe com [tecnicos] técnicos.
  double totalMensal(int tecnicos) {
    return precoMensal + (tecnicosAdicionais(tecnicos) * precoTecnicoAdicional);
  }

  /// Plano anual: paga 10 meses e usa 12.
  static const int mesesCobradosNoAnual = 10;

  /// Valor da cobrança anual (10 meses).
  double totalAnual(int tecnicos) {
    return ((totalMensal(tecnicos) * mesesCobradosNoAnual) * 100).round() / 100;
  }

  /// Quanto custariam 12 meses pagando mês a mês.
  double totalDozeMeses(int tecnicos) {
    return ((totalMensal(tecnicos) * 12) * 100).round() / 100;
  }
}