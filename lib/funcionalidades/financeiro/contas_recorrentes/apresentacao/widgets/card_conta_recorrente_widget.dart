import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../dados/modelos/conta_recorrente_model.dart';
import '../utilitarios/formatadores_contas_recorrentes.dart';

enum _AcaoContaRecorrente {
  editar,
  excluir,
}

class CardContaRecorrenteWidget extends StatelessWidget {
  final ContaRecorrenteModel conta;
  final int prioridade;
  final VoidCallback onAbrirVencimentos;
  final VoidCallback? onEditar;
  final VoidCallback? onExcluir;

  const CardContaRecorrenteWidget({
    super.key,
    required this.conta,
    required this.prioridade,
    required this.onAbrirVencimentos,
    this.onEditar,
    this.onExcluir,
  });

  // ==========================================================
  // PARCELA ATUAL
  // ==========================================================

  /// Parcela atual e total, quando a conta tem quantidade definida.
  ({int atual, int total})? get _parcela {
    final frequencia = conta.frequencia.toLowerCase();

    if (frequencia == 'recorrente') return null;

    final quantidade = conta.quantidadePeriodos;

    if (quantidade == null || quantidade <= 0) return null;

    final total = frequencia == 'anual' ? quantidade * 12 : quantidade;

    final p = conta.primeiroVencimento;
    final v = conta.proximoVencimento;

    final inicio = DateTime(p.year, p.month, p.day);
    final vencimento = DateTime(v.year, v.month, v.day);

    int parcela;

    switch (frequencia) {
      case 'semanal':
        parcela = (vencimento.difference(inicio).inDays ~/ 7) + 1;
        break;

      case 'quinzenal':
        parcela = (vencimento.difference(inicio).inDays ~/ 14) + 1;
        break;

      case 'mensal':
      case 'anual':
        parcela = ((vencimento.year - inicio.year) * 12 +
                vencimento.month -
                inicio.month) +
            1;
        break;

      default:
        return null;
    }

    return (atual: parcela.clamp(1, total).toInt(), total: total);
  }

  // ==========================================================
  // PRAZO
  // ==========================================================

  int get _dias {
    final hoje = DateTime.now();
    final h = DateTime(hoje.year, hoje.month, hoje.day);
    final v = conta.proximoVencimento;

    return DateTime(v.year, v.month, v.day).difference(h).inDays;
  }

  String get _textoPrazo {
    final d = _dias;

    if (d < 0) {
      final n = -d;

      return 'Atrasada há $n dia${n == 1 ? '' : 's'}';
    }

    if (d == 0) return 'Vence hoje';
    if (d == 1) return 'Vence amanhã';

    return 'Vence em $d dias';
  }

  // ==========================================================
  // ÍCONE PELO TIPO DA CONTA
  // ==========================================================

  IconData get _icone {
    final t = '${conta.nome} ${conta.categoria}'.toLowerCase();

    bool tem(List<String> chaves) => chaves.any(t.contains);

    if (tem(['luz', 'energia', 'eletric', 'elétric'])) {
      return Icons.bolt_rounded;
    }

    if (tem(['água', 'agua', 'saneamento'])) {
      return Icons.water_drop_rounded;
    }

    if (tem(['internet', 'telefone', 'celular', 'wifi', 'plano'])) {
      return Icons.wifi_rounded;
    }

    if (tem(['aluguel', 'condom', 'imóvel', 'imovel', 'iptu'])) {
      return Icons.home_rounded;
    }

    if (tem(['cartão', 'cartao', 'fatura'])) {
      return Icons.credit_card_rounded;
    }

    if (tem(['seguro'])) return Icons.shield_rounded;

    if (tem(['carro', 'veículo', 'veiculo', 'combust', 'moto', 'ipva'])) {
      return Icons.directions_car_rounded;
    }

    if (tem(['salário', 'salario', 'funcion', 'folha', 'pró-labore'])) {
      return Icons.groups_rounded;
    }

    if (tem(['imposto', 'taxa', 'das ', 'simples', 'tributo'])) {
      return Icons.account_balance_rounded;
    }

    if (tem(['software', 'sistema', 'assinatura', 'mensalidade'])) {
      return Icons.cloud_rounded;
    }

    if (tem(['contador', 'contabil', 'contábil'])) {
      return Icons.calculate_rounded;
    }

    return Icons.receipt_long_rounded;
  }

  // ==========================================================
  // MENU DE AÇÕES
  // ==========================================================

  Widget _menuAcoes() {
    if (onEditar == null && onExcluir == null) {
      return const SizedBox.shrink();
    }

    return PopupMenuButton<_AcaoContaRecorrente>(
      tooltip: 'Ações da conta',
      padding: EdgeInsets.zero,
      icon: const Icon(
        Icons.more_horiz_rounded,
        color: AppCores.textoSecundario,
      ),
      color: AppCores.cardEscuro,
      onSelected: (acao) {
        switch (acao) {
          case _AcaoContaRecorrente.editar:
            onEditar?.call();
            break;

          case _AcaoContaRecorrente.excluir:
            onExcluir?.call();
            break;
        }
      },
      itemBuilder: (context) => [
        if (onEditar != null)
          const PopupMenuItem<_AcaoContaRecorrente>(
            value: _AcaoContaRecorrente.editar,
            child: Row(
              children: [
                Icon(Icons.edit_rounded, color: Colors.blueAccent, size: 19),
                SizedBox(width: 10),
                Text(
                  'Editar',
                  style: TextStyle(color: AppCores.textoBranco, fontSize: 13),
                ),
              ],
            ),
          ),
        if (onExcluir != null)
          const PopupMenuItem<_AcaoContaRecorrente>(
            value: _AcaoContaRecorrente.excluir,
            child: Row(
              children: [
                Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.redAccent,
                  size: 19,
                ),
                SizedBox(width: 10),
                Text(
                  'Excluir',
                  style: TextStyle(color: Colors.redAccent, fontSize: 13),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _etiqueta(String texto, Color cor, {IconData? icone}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icone != null) ...[
            Icon(icone, size: 12, color: cor),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              texto,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: cor,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // BUILD
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    final cor = FormatadoresContasRecorrentes.corPrioridade(prioridade);
    final parcela = _parcela;
    final recorrente = conta.frequencia.toLowerCase() == 'recorrente';

    return Container(
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: prioridade == 3
              ? AppCores.bordaEscura
              : cor.withValues(alpha: 0.4),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Faixa lateral com a cor da situação
            Container(width: 5, color: cor),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ---------- TOPO: ícone, nome, menu ----------
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: cor.withValues(alpha: 0.13),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Icon(_icone, color: cor, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                conta.nome,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppCores.textoBranco,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15.5,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${conta.categoria} • '
                                '${FormatadoresContasRecorrentes.capitalizar(conta.frequencia)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppCores.textoSecundario,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _menuAcoes(),
                      ],
                    ),

                    const SizedBox(height: 14),

                    // ---------- VALOR e PRAZO ----------
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                FormatadoresContasRecorrentes.formatarMoeda(
                                  conta.valor,
                                ),
                                style: const TextStyle(
                                  color: AppCores.textoBranco,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 24,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _etiqueta(
                            _textoPrazo,
                            cor,
                            icone: prioridade == 1
                                ? Icons.error_outline_rounded
                                : Icons.schedule_rounded,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      'Próximo vencimento: '
                      '${FormatadoresContasRecorrentes.formatarData(conta.proximoVencimento)}',
                      style: const TextStyle(
                        color: AppCores.textoCinza,
                        fontSize: 12,
                      ),
                    ),

                    // ---------- PARCELAS ----------
                    const SizedBox(height: 12),

                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: parcela != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Text(
                                      'Parcelas',
                                      style: TextStyle(
                                        color: AppCores.textoSecundario,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      '${parcela.atual} de ${parcela.total}',
                                      style: const TextStyle(
                                        color: AppCores.textoBranco,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: parcela.atual / parcela.total,
                                    minHeight: 6,
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.07),
                                    valueColor: const AlwaysStoppedAnimation(
                                      Colors.blueAccent,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                Icon(
                                  recorrente
                                      ? Icons.all_inclusive_rounded
                                      : Icons.info_outline_rounded,
                                  size: 15,
                                  color: AppCores.textoSecundario,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  recorrente
                                      ? 'Sem data para acabar'
                                      : 'Quantidade de parcelas não definida',
                                  style: const TextStyle(
                                    color: AppCores.textoSecundario,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                    ),

                    const SizedBox(height: 14),

                    // ---------- AÇÃO ----------
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: onAbrirVencimentos,
                          icon: const Icon(Icons.event_note_rounded, size: 18),
                          label: Text(
                            prioridade == 1
                                ? 'Pagar / ver vencimentos'
                                : 'Vencimentos e pagamentos',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: cor.withValues(alpha: 0.14),
                            foregroundColor: cor,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
