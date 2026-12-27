import 'package:supabase_flutter/supabase_flutter.dart';

/// Regras da OS definidas pela empresa em Configurações > Regras das OS
/// (tabela empresa_regras_os). Se não conseguir ler, usa valores permissivos
/// para nunca travar o trabalho do técnico por falha de rede.
class RegrasEmpresa {
  const RegrasEmpresa({
    this.exigirFotosConclusao = false,
    this.minFotosConclusao = 1,
    this.exigirAssinaturaCliente = false,
    this.exigirDescricaoConclusao = false,
    this.tecnicoPodeCancelar = true,
    this.tecnicoPodeEditarValores = true,
  });

  final bool exigirFotosConclusao;
  final int minFotosConclusao;
  final bool exigirAssinaturaCliente;
  final bool exigirDescricaoConclusao;
  final bool tecnicoPodeCancelar;
  final bool tecnicoPodeEditarValores;

  factory RegrasEmpresa.fromMap(Map<String, dynamic> m) => RegrasEmpresa(
        exigirFotosConclusao: m['exigir_fotos_conclusao'] == true,
        minFotosConclusao: (m['min_fotos_conclusao'] as num?)?.toInt() ?? 1,
        exigirAssinaturaCliente: m['exigir_assinatura_cliente'] == true,
        exigirDescricaoConclusao: m['exigir_descricao_conclusao'] == true,
        tecnicoPodeCancelar: m['tecnico_pode_cancelar'] == true,
        tecnicoPodeEditarValores: m['tecnico_pode_editar_valores'] == true,
      );

  /// Lê as regras da empresa do usuário (o banco já filtra pela empresa).
  static Future<RegrasEmpresa> carregar() async {
    try {
      final r = await Supabase.instance.client
          .from('empresa_regras_os')
          .select()
          .limit(1)
          .maybeSingle();

      if (r == null) return const RegrasEmpresa();

      return RegrasEmpresa.fromMap(Map<String, dynamic>.from(r));
    } catch (_) {
      return const RegrasEmpresa();
    }
  }

  /// Confere se a OS pode ser concluída. Devolve a mensagem do que falta,
  /// ou null se está tudo certo. Só vale quando o resultado é "concluído";
  /// aguardando peça e cliente ausente não exigem nada.
  String? validarConclusao({
    required String statusFinal,
    required int fotos,
    required bool temAssinaturaCliente,
    required String descricao,
  }) {
    final status = statusFinal.trim().toLowerCase();
    if (status != 'concluido' && status != 'concluida') return null;

    final faltas = <String>[];

    if (exigirFotosConclusao && fotos < minFotosConclusao) {
      final falta = minFotosConclusao - fotos;
      faltas.add(
        minFotosConclusao > 2
            ? 'adicione as fotos do atendimento (a regra pede $minFotosConclusao; '
                'ajuste em Configurações > Regras das OS)'
            : 'adicione ${falta == 1 ? 'mais 1 foto' : 'mais $falta fotos'}',
      );
    }

    if (exigirAssinaturaCliente && !temAssinaturaCliente) {
      faltas.add('colete a assinatura do cliente');
    }

    if (exigirDescricaoConclusao && descricao.trim().isEmpty) {
      faltas.add('descreva a solução aplicada');
    }

    if (faltas.isEmpty) return null;

    return 'Para concluir esta OS: ${faltas.join('; ')}.';
  }
}
