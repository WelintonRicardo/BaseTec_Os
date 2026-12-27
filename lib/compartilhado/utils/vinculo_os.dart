// lib/compartilhado/utils/vinculo_os.dart
//
// Vínculo entre chamados do mesmo atendimento.
// O número da OS vem no formato "72507633/1": a parte antes da barra é o
// chamado de origem e o número depois é a visita (/1 primeira, /2 retorno...).
//
// Regra: uma visita que ficou "aguardando peça" é considerada RESOLVIDA
// quando existe uma visita posterior (retorno) do mesmo chamado que não foi
// cancelada. Assim o caso é contado uma vez só (pelo retorno: agendado,
// concluído ou novamente aguardando peça) e a visita antiga some do painel
// de "aguardando peça".

class VinculoOS {
  static final RegExp _formato = RegExp(r'^\s*(.+?)\s*/\s*(\d+)\s*$');

  static String _numero(Map<String, dynamic> os) {
    for (final campo in ['numero_assistencia', 'numero_os']) {
      final v = os[campo]?.toString().trim() ?? '';
      if (v.isNotEmpty && v != 'null' && _formato.hasMatch(v)) return v;
    }
    return '';
  }

  static String? base(Map<String, dynamic> os) =>
      _formato.firstMatch(_numero(os))?.group(1)?.toLowerCase();

  static int? visita(Map<String, dynamic> os) =>
      int.tryParse(_formato.firstMatch(_numero(os))?.group(2) ?? '');

  static String statusNorm(dynamic v) {
    final t = (v ?? '')
        .toString()
        .trim()
        .toLowerCase()
        .replaceAll(' ', '_')
        .replaceAll('ç', 'c');
    return t;
  }

  static bool _cancelada(Map<String, dynamic> os) {
    if (os['deletado'] == true) return true;
    final s = statusNorm(os['status']);
    return s.startsWith('cancel');
  }

  /// Preenche, em cada OS, os campos de vínculo:
  /// vinculo_resolvida (bool), vinculo_retorno ("/2"), vinculo_retorno_status,
  /// vinculo_origem ("/1" quando a OS é um retorno).
  static void marcar(Iterable<Map<String, dynamic>> ordens) {
    final grupos = <String, List<Map<String, dynamic>>>{};

    for (final os in ordens) {
      os.remove('vinculo_retorno');
      os.remove('vinculo_retorno_status');
      os.remove('vinculo_origem');
      os['vinculo_resolvida'] = false;

      final b = base(os);
      if (b == null || visita(os) == null) continue;
      (grupos[b] ??= []).add(os);
    }

    for (final grupo in grupos.values) {
      if (grupo.length < 2) continue;

      grupo.sort((a, b) => visita(a)!.compareTo(visita(b)!));

      for (var i = 0; i < grupo.length; i++) {
        final os = grupo[i];

        // Visita anterior (a imediatamente menor).
        if (i > 0) {
          os['vinculo_origem'] = '/${visita(grupo[i - 1])}';
        }

        // Última visita posterior não cancelada.
        Map<String, dynamic>? depois;
        for (var j = grupo.length - 1; j > i; j--) {
          if (visita(grupo[j])! > visita(os)! && !_cancelada(grupo[j])) {
            depois = grupo[j];
            break;
          }
        }
        if (depois == null) continue;

        os['vinculo_retorno'] = '/${visita(depois)}';
        os['vinculo_retorno_status'] = statusNorm(depois['status']);

        if (statusNorm(os['status']) == 'aguardando_peca') {
          os['vinculo_resolvida'] = true;
        }
      }
    }
  }

  static bool resolvida(Map<String, dynamic> os) =>
      os['vinculo_resolvida'] == true;

  static bool retornoConcluido(Map<String, dynamic> os) {
    final s = os['vinculo_retorno_status']?.toString() ?? '';
    return s == 'concluido' || s == 'concluida';
  }
}
