import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../compartilhado/tema_cores.dart';
import '../aplicacao/fluxo_caixa_dados.dart';

/// Escolhe um passo "redondo" (1, 2, 2,5, 5 x 10^n) para o eixo.
double _intervaloBonito(double maximo) {
  if (maximo <= 0) return 25;

  final bruto = maximo / 4;
  final grandeza = math.pow(10, (math.log(bruto) / math.ln10).floor()).toDouble();
  final fator = bruto / grandeza;

  final base = fator <= 1
      ? 1
      : fator <= 2
          ? 2
          : fator <= 2.5
              ? 2.5
              : fator <= 5
                  ? 5
                  : 10;

  return base * grandeza;
}

// ============================================================
// BARRAS: ENTRADAS x SAÍDAS
// ============================================================

class GraficoEntradasSaidas extends StatelessWidget {
  final List<PontoFluxo> pontos;
  final double altura;

  const GraficoEntradasSaidas({
    super.key,
    required this.pontos,
    this.altura = 300,
  });

  @override
  Widget build(BuildContext context) {
    var maior = 0.0;

    for (final p in pontos) {
      maior = math.max(maior, math.max(p.entradas, p.saidas));
    }

    final intervalo = _intervaloBonito(maior);
    final maxY = maior == 0 ? 100.0 : (maior / intervalo).ceil() * intervalo;

    return SizedBox(
      height: altura,
      child: LayoutBuilder(
        builder: (context, c) {
          final n = pontos.length;
          final pequeno = c.maxWidth < 520;

          final larguraBarra =
              ((c.maxWidth - 60) / n * 0.32).clamp(3.0, 22.0).toDouble();

          // Em gráficos diários mostra só alguns rótulos para não amontoar.
          final passo = n <= 12 ? 1 : (pequeno ? 5 : 2);

          return BarChart(
            BarChartData(
              minY: 0,
              maxY: maxY,
              alignment: BarChartAlignment.spaceAround,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: intervalo,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: Colors.white.withOpacity(0.06),
                  strokeWidth: 1,
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: pequeno ? 52 : 64,
                    interval: intervalo,
                    getTitlesWidget: (v, meta) {
                      if (v > maxY + 0.001) return const SizedBox();

                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          moedaCurta(v),
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.45),
                            fontSize: pequeno ? 10 : 11,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 30,
                    interval: 1,
                    getTitlesWidget: (v, meta) {
                      final i = v.toInt();

                      if (i < 0 || i >= n || i % passo != 0) {
                        return const SizedBox();
                      }

                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          pontos[i].rotulo,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.6),
                            fontSize: pequeno ? 10 : 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => AppCores.cardEscuro,
                  tooltipPadding: const EdgeInsets.all(12),
                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                    final p = pontos[group.x];

                    return BarTooltipItem(
                      '${p.rotuloLongo}\n'
                      'Entradas: ${moedaBR(p.entradas)}\n'
                      'Saídas: ${moedaBR(p.saidas)}\n'
                      'Saldo: ${moedaBR(p.saldo)}',
                      TextStyle(
                        color: p.saldo >= 0
                            ? AppCores.receita
                            : AppCores.despesa,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    );
                  },
                ),
              ),
              barGroups: [
                for (var i = 0; i < n; i++)
                  BarChartGroupData(
                    x: i,
                    barsSpace: 3,
                    barRods: [
                      BarChartRodData(
                        toY: pontos[i].entradas,
                        width: larguraBarra,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(larguraBarra / 2.5),
                        ),
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            AppCores.receita.withOpacity(0.45),
                            AppCores.receita,
                          ],
                        ),
                      ),
                      BarChartRodData(
                        toY: pontos[i].saidas,
                        width: larguraBarra,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(larguraBarra / 2.5),
                        ),
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            AppCores.despesa.withOpacity(0.45),
                            AppCores.despesa,
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ============================================================
// LINHA: SALDO ACUMULADO
// ============================================================

class GraficoSaldoAcumulado extends StatelessWidget {
  final List<PontoFluxo> pontos;
  final double altura;

  const GraficoSaldoAcumulado({
    super.key,
    required this.pontos,
    this.altura = 240,
  });

  @override
  Widget build(BuildContext context) {
    final n = pontos.length;

    var minimo = 0.0;
    var maximo = 0.0;

    for (final p in pontos) {
      minimo = math.min(minimo, p.acumulado);
      maximo = math.max(maximo, p.acumulado);
    }

    final amplitude = maximo - minimo;
    final intervalo = _intervaloBonito(amplitude == 0 ? 100 : amplitude);

    final minY = minimo < 0 ? (minimo / intervalo).floor() * intervalo : 0.0;
    final maxY =
        maximo > 0 ? (maximo / intervalo).ceil() * intervalo : intervalo;

    final finalPositivo = n == 0 || pontos.last.acumulado >= 0;
    final cor = finalPositivo ? AppCores.receita : AppCores.despesa;

    return SizedBox(
      height: altura,
      child: LayoutBuilder(
        builder: (context, c) {
          final pequeno = c.maxWidth < 520;
          final passo = n <= 12 ? 1 : (pequeno ? 5 : 2);

          return LineChart(
            LineChartData(
              minX: 0,
              maxX: math.max(1, n - 1).toDouble(),
              minY: minY,
              maxY: maxY,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: intervalo,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: Colors.white.withOpacity(0.06),
                  strokeWidth: 1,
                ),
              ),
              extraLinesData: ExtraLinesData(
                horizontalLines: [
                  HorizontalLine(
                    y: 0,
                    color: Colors.white.withOpacity(0.28),
                    strokeWidth: 1,
                    dashArray: [6, 4],
                  ),
                ],
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: pequeno ? 52 : 64,
                    interval: intervalo,
                    getTitlesWidget: (v, meta) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          moedaCurta(v),
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.45),
                            fontSize: pequeno ? 10 : 11,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 30,
                    interval: 1,
                    getTitlesWidget: (v, meta) {
                      final i = v.toInt();

                      if (v != i.toDouble() ||
                          i < 0 ||
                          i >= n ||
                          i % passo != 0) {
                        return const SizedBox();
                      }

                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          pontos[i].rotulo,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.6),
                            fontSize: pequeno ? 10 : 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                handleBuiltInTouches: true,
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => AppCores.cardEscuro,
                  tooltipPadding: const EdgeInsets.all(12),
                  getTooltipItems: (spots) {
                    return spots.map((s) {
                      final p = pontos[s.x.toInt()];

                      return LineTooltipItem(
                        '${p.rotuloLongo}\nSaldo acumulado\n${moedaBR(p.acumulado)}',
                        TextStyle(
                          color: p.acumulado >= 0
                              ? AppCores.receita
                              : AppCores.despesa,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      );
                    }).toList();
                  },
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: [
                    for (var i = 0; i < n; i++)
                      FlSpot(i.toDouble(), pontos[i].acumulado),
                  ],
                  isCurved: true,
                  curveSmoothness: 0.22,
                  preventCurveOverShooting: true,
                  barWidth: 3.5,
                  color: cor,
                  isStrokeCapRound: true,
                  dotData: FlDotData(
                    show: n <= 14,
                    getDotPainter: (spot, percent, bar, index) {
                      return FlDotCirclePainter(
                        radius: 4,
                        color: AppCores.cardEscuro,
                        strokeWidth: 2.5,
                        strokeColor: cor,
                      );
                    },
                  ),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        cor.withOpacity(0.32),
                        cor.withOpacity(0.0),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ============================================================
// LEGENDA
// ============================================================

class LegendaFluxo extends StatelessWidget {
  const LegendaFluxo({super.key});

  Widget _item(Color cor, String texto) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: cor,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          texto,
          style: const TextStyle(
            color: AppCores.textoSecundario,
            fontSize: 12.5,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 18,
      runSpacing: 6,
      children: [
        _item(AppCores.receita, 'Entradas'),
        _item(AppCores.despesa, 'Saídas'),
      ],
    );
  }
}
