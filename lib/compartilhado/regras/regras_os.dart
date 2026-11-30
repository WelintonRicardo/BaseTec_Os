
class RegrasOS {
  // ==========================================
  // STATUS INICIAIS
  // ==========================================

  static const List<String> statusIniciais = [
    'PENDENTE',
    'GARANTIA',
    'RETORNO_CONCLUSAO',
  ];

  // ==========================================
  // STATUS EXECUÇÃO
  // ==========================================

  static const List<String> statusExecucao = [
    'EM_EXECUCAO',
  ];

  // ==========================================
  // STATUS FINAIS
  // ==========================================

  static const List<String> statusFinais = [
    'CONCLUIDO',
    'AGUARDANDO PECA',
    'CLIENTE AUSENTE',
  ];

  // ==========================================
  // NORMALIZAR STATUS
  // ==========================================

  static String normalizarStatus(String? status) {
    return (status ?? '')
        .trim()
        .toUpperCase()
        .replaceAll('_', ' ')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  // ==========================================
  // PODE INICIAR EXECUÇÃO
  // ==========================================

  static bool podeIniciarExecucao(String? status) {
    if (status == null) return false;

    return !statusFinais.contains(normalizarStatus(status));
  }

  // ==========================================
  // STATUS FINAL
  // ==========================================

  static bool isStatusFinal(String? status) {
    return statusFinais.contains(normalizarStatus(status));
  }

  // ==========================================
  // STATUS EM EXECUÇÃO
  // ==========================================

  static bool isEmExecucao(String? status) {
    return normalizarStatus(status) == 'EM EXECUCAO';
  }

  static const String statusDeslocamento = 'EM_DESLOCAMENTO';

static bool isEmDeslocamento(String? status) {
  return normalizarStatus(status) == 'EM DESLOCAMENTO';
}
}
