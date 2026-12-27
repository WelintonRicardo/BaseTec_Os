import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../compartilhado/tema_cores.dart';
import '../aplicacao/financeiro_controller.dart';

/// Gráfico "Visão Geral de Gastos": despesas do mês por categoria.
///
/// - Mostra as despesas efetivas (lançamentos e gastos de técnicos aprovados).
/// - Se houver gastos de técnicos aguardando aprovação, aparece um seletor
///   para incluí-los numa fatia cinza própria. Se ainda não há nada aprovado,
///   o gráfico já abre mostrando os pendentes, para nunca ficar vazio à toa.
/// - Atualiza sozinho quando o mês ou os lançamentos mudam.
class GraficoPizza extends StatefulWidget {
  final FinanceiroController controller;

  const GraficoPizza({super.key, required this.controller});

  @override
  State<GraficoPizza> createState() => _GraficoPizzaState();
}

class _GraficoPizzaState extends State<GraficoPizza> {
  int _tocado = -1;

  // null = automático (decide pelos dados); true/false = escolha da pessoa.
  bool? _escolhaIncluirPendentes;

  static const Color _corPendente = Color(0xFF64748B);

  static const List<Color> _paleta = [
    AppCores.graficoAzul,
    AppCores.graficoLaranja,
    AppCores.graficoRoxo,
    AppCores.graficoVerde,
    AppCores.graficoRosa,
    Color(0xFFFACC15),
    Color(0xFF2DD4BF),
    Color(0xFFF87171),
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _conteudo(),
    );
  }

  Widget _conteudo() {
    final c = widget.controller;

    final aprovados = c.gastosParaGrafico();
    final totalAprovado = aprovados.values.fold<double>(0, (a, b) => a + b);
    final totalPendente = c.totalGastosPendentes;

    final temPendentes = totalPendente > 0;

    // Sem nada aprovado e com pendentes: mostra os pendentes por padrão.
    final incluirPendentes = temPendentes &&
        (_escolhaIncluirPendentes ?? totalAprovado <= 0);

    final dados = c.gastosParaGrafico(incluirPendentes: incluirPendentes);

    final itens = dados.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) {
        // A fatia de pendentes sempre por último.
        if (a.key == FinanceiroController.categoriaPendente) return 1;
        if (b.key == FinanceiroController.categoriaPendente) return -1;

        return b.value.compareTo(a.value);
      });

    final total = itens.fold<double>(0, (a, b) => a + b.value);

    if (itens.isEmpty || total <= 0) {
      return _vazio();
    }

    if (_tocado >= itens.length) _tocado = -1;

    final cores = _coresDasFatias(itens);

    return LayoutBuilder(
      builder: (context, constraints) {
        final disponivel =
            constraints.maxWidth.isFinite ? constraints.maxWidth : 300.0;

        final diametro = disponivel.clamp(200.0, 300.0);
        final externo = diametro / 2;
        final centro = externo * 0.58;
        final espessura = externo - centro - 6;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (temPendentes) ...[
              _seletor(incluirPendentes),
              const SizedBox(height: 18),
            ],

            // ====================================================
            // GRÁFICO
            // ====================================================
            Center(
              child: SizedBox(
                width: diametro,
                height: diametro,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(
                      PieChartData(
                        pieTouchData: PieTouchData(
                          touchCallback: (evento, resposta) {
                            final indice =
                                resposta?.touchedSection?.touchedSectionIndex ??
                                    -1;

                            if (indice != _tocado) {
                              setState(() => _tocado = indice);
                            }
                          },
                        ),
                        sectionsSpace: 3,
                        centerSpaceRadius: centro,
                        borderData: FlBorderData(show: false),
                        sections: List.generate(itens.length, (i) {
                          final item = itens[i];
                          final pct = item.value / total * 100;
                          final ativo = i == _tocado;

                          return PieChartSectionData(
                            value: item.value,
                            color: cores[i],
                            radius: ativo ? espessura + 6 : espessura,
                            title: pct >= 8 ? '${pct.toStringAsFixed(0)}%' : '',
                            titleStyle: TextStyle(
                              color: Colors.white,
                              fontSize: ativo ? 15 : 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          );
                        }),
                      ),
                    ),
                    _centro(itens, total),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 22),

            // ====================================================
            // LEGENDA COM VALORES
            // ====================================================
            ...List.generate(itens.length, (i) {
              final item = itens[i];
              final pct = item.value / total * 100;

              return _linhaLegenda(
                cor: cores[i],
                nome: item.key,
                valor: item.value,
                pct: pct,
                destaque: i == _tocado,
              );
            }),
          ],
        );
      },
    );
  }

  // =========================================================
  // PARTES
  // =========================================================

  List<Color> _coresDasFatias(List<MapEntry<String, double>> itens) {
    var proxima = 0;

    return [
      for (final item in itens)
        if (item.key == FinanceiroController.categoriaPendente)
          _corPendente
        else
          _paleta[proxima++ % _paleta.length],
    ];
  }

  Widget _vazio() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.donut_large_rounded,
            size: 44,
            color: AppCores.textoSecundario.withOpacity(0.6),
          ),
          const SizedBox(height: 12),
          const Text(
            'Nenhuma despesa neste mês',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Os gastos aparecem aqui por categoria assim que forem '
            'lançados ou aprovados.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _seletor(bool incluirPendentes) {
    Widget botao(String texto, bool selecionado, VoidCallback aoTocar) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: aoTocar,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selecionado
                  ? AppCores.primaria.withOpacity(0.18)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selecionado
                    ? AppCores.primaria.withOpacity(0.55)
                    : Colors.transparent,
              ),
            ),
            child: Text(
              texto,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selecionado
                    ? AppCores.textoBranco
                    : AppCores.textoSecundario,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Row(
        children: [
          botao('Só aprovados', !incluirPendentes, () {
            setState(() {
              _escolhaIncluirPendentes = false;
              _tocado = -1;
            });
          }),
          botao('Com aguardando', incluirPendentes, () {
            setState(() {
              _escolhaIncluirPendentes = true;
              _tocado = -1;
            });
          }),
        ],
      ),
    );
  }

  Widget _centro(List<MapEntry<String, double>> itens, double total) {
    final tocado = _tocado >= 0 && _tocado < itens.length ? itens[_tocado] : null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            tocado?.key ?? 'Total',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _brl(tocado?.value ?? total),
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _linhaLegenda({
    required Color cor,
    required String nome,
    required double valor,
    required double pct,
    required bool destaque,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: destaque
            ? Colors.white.withOpacity(0.07)
            : Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              nome,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _brl(valor),
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
          SizedBox(
            width: 46,
            child: Text(
              '${pct.toStringAsFixed(0)}%',
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 1234.5 -> "R$ 1.234,50"
  String _brl(double valor) {
    final partes = valor.abs().toStringAsFixed(2).split('.');
    final inteiro = partes[0];

    final buffer = StringBuffer();

    for (var i = 0; i < inteiro.length; i++) {
      if (i > 0 && (inteiro.length - i) % 3 == 0) buffer.write('.');
      buffer.write(inteiro[i]);
    }

    return 'R\$ ${buffer.toString()},${partes[1]}';
  }
}
