import 'filtro_mes.dart';
import 'vinculo_os.dart';

/// Cards de resumo do painel da base. A mesma regra é usada para contar
/// (número do card) e para listar (ao tocar no card), então os dois sempre
/// batem.
enum CartaoOS {
  total,
  concluidas,
  pendentes,
  aguardandoPeca,
  clienteAusente,

  /// Dia agendado já passou e a OS continua aberta.
  atrasadas,
}

/// Status de OS que ainda precisa ser atendida.
const Set<String> _abertas = {
  '',
  'pendente',
  'agendada',
  'agendado',
  'garantia',
  'retorno',
  'em_deslocamento',
  'em_execucao',
};

/// True quando a OS era para um dia anterior a hoje e não foi atendida.
/// Aguardando peça e cliente ausente têm cards próprios e não entram aqui.
bool osAtrasada(Map<String, dynamic> os) {
  if (os['deletado'] == true) return false;
  if (!_abertas.contains(VinculoOS.statusNorm(os['status']))) return false;

  final data =
      DateTime.tryParse('${os['janela_inicio_agendada'] ?? ''}')?.toLocal();
  if (data == null) return false;

  final hoje = DateTime.now();
  return data.isBefore(DateTime(hoje.year, hoje.month, hoje.day));
}

/// Card em que a OS entra, ou null quando não entra em nenhum.
CartaoOS? cartaoDaOS(Map<String, dynamic> os) {
  switch (VinculoOS.statusNorm(os['status'])) {
    case 'concluido':
    case 'concluida':
      return CartaoOS.concluidas;
    case 'pendente':
      return CartaoOS.pendentes;
    case 'aguardando_peca':
      // Visita já resolvida por um retorno é contada só pelo retorno.
      return VinculoOS.resolvida(os) ? null : CartaoOS.aguardandoPeca;
    case 'cliente_ausente':
      return CartaoOS.clienteAusente;
  }

  return null;
}

/// True quando a OS deve aparecer na lista do [cartao].
bool osNoCartao(
  Map<String, dynamic> os,
  CartaoOS cartao, {
  bool soMesAtual = true,
}) {
  // Atraso não depende do mês: conta tudo o que ficou para trás.
  if (cartao == CartaoOS.atrasadas) return osAtrasada(os);

  final doCard = cartaoDaOS(os);

  if (doCard == null) return false;
  if (cartao != CartaoOS.total && doCard != cartao) return false;

  return !soMesAtual || osDoMes(os);
}

String rotuloCartaoOS(CartaoOS cartao) {
  switch (cartao) {
    case CartaoOS.total:
      return 'Todas as OS';
    case CartaoOS.concluidas:
      return 'OS concluídas';
    case CartaoOS.pendentes:
      return 'OS pendentes';
    case CartaoOS.aguardandoPeca:
      return 'OS aguardando peça';
    case CartaoOS.clienteAusente:
      return 'OS com cliente ausente';
    case CartaoOS.atrasadas:
      return 'OS atrasadas';
  }
}
