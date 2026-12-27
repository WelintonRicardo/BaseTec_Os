import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';

/// ======================================================
/// RESUMO DO DIA DO TÉCNICO
/// ======================================================
///
/// Mostra o que JÁ ACONTECEU (km rodado e tempo de deslocamento,
/// medidos pelo GPS) ao lado do que foi PREVISTO para o dia.

class TecnicoResumoRotaCard extends StatelessWidget {
  final int totalAtendimentos;

  // Previsto
  final int minutosEstimados;
  final double kmEstimados;
  final int minutosDeslocamentoEstimado;
  final int minutosServico;
  final bool rotaOtimizada;

  // Realizado (GPS)
  final double kmRodado;

  /// Parte do km rodado que é estimada (GPS incompleto / retorno).
  final double kmEstimadoNoRealizado;

  /// Trechos sem rota real: o km do dia precisa de conferência.
  final int trechosSemRotaReal;
  final int minutosDeslocados;
  final bool emDeslocamento;

  /// Custo da empresa por km (Configurações > Deslocamentos).
  final double valorPorKm;

  const TecnicoResumoRotaCard({
    super.key,
    required this.totalAtendimentos,
    required this.minutosEstimados,
    required this.kmEstimados,
    required this.rotaOtimizada,
    this.minutosDeslocamentoEstimado = 0,
    this.minutosServico = 0,
    this.kmRodado = 0,
    this.kmEstimadoNoRealizado = 0,
    this.trechosSemRotaReal = 0,
    this.minutosDeslocados = 0,
    this.emDeslocamento = false,
    this.valorPorKm = 0,
  });

  static String _tempo(int minutos) {
    if (minutos <= 0) return '0 min';

    final h = minutos ~/ 60;
    final m = minutos % 60;

    if (h == 0) return '$m min';
    if (m == 0) return '${h}h';

    return '${h}h ${m}min';
  }

  static String _km(double km) => km.toStringAsFixed(1).replaceAll('.', ',');

  double _progresso(double atual, double total) {
    if (total <= 0) return 0;
    return (atual / total).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final corStatus = emDeslocamento
        ? AppCores.primaria
        : (rotaOtimizada ? AppCores.concluido : AppCores.alerta);

    final textoStatus = emDeslocamento
        ? 'Em deslocamento'
        : (rotaOtimizada ? 'Rota otimizada' : 'Rota pendente');

    final iconeStatus = emDeslocamento
        ? Icons.navigation_rounded
        : (rotaOtimizada
              ? Icons.check_circle_rounded
              : Icons.pending_rounded);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppCores.bordaEscura),
        boxShadow: AppCores.sombraCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ================= CABEÇALHO =================
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppCores.primaria.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.route_rounded,
                  color: AppCores.primaria,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Resumo do dia',
                      style: TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Realizado e previsto',
                      style: TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: corStatus.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(iconeStatus, color: corStatus, size: 14),
                    const SizedBox(width: 5),
                    Text(
                      textoStatus,
                      style: TextStyle(
                        color: corStatus,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // ================= REALIZADO =================
          LayoutBuilder(
            builder: (context, c) {
              final km = _destaque(
                icone: Icons.speed_rounded,
                titulo: 'Km rodado',
                valor: _km(kmRodado),
                sufixo: 'km',
                rodape: (kmEstimados > 0
                        ? 'de ${_km(kmEstimados)} km previstos'
                        : 'sem previsão de km') +
                    (kmEstimadoNoRealizado > 0.05
                        ? '\ninclui ${_km(kmEstimadoNoRealizado)} km pela rota real '
                            '(retorno / trechos sem GPS completo)'
                        : '') +
                    (trechosSemRotaReal > 0
                        ? '\n⚠ $trechosSemRotaReal trecho(s) sem rota real: '
                            'km a conferir'
                        : ''),
                progresso: _progresso(kmRodado, kmEstimados),
                cor: AppCores.graficoAzul,
              );

              final tempo = _destaque(
                icone: Icons.timer_outlined,
                titulo: 'Tempo na estrada',
                valor: _tempo(minutosDeslocados),
                rodape: minutosDeslocamentoEstimado > 0
                    ? 'de ${_tempo(minutosDeslocamentoEstimado)} previstos'
                    : 'sem previsão de tempo',
                progresso: _progresso(
                  minutosDeslocados.toDouble(),
                  minutosDeslocamentoEstimado.toDouble(),
                ),
                cor: AppCores.graficoLaranja,
              );

              if (c.maxWidth < 330) {
                return Column(
                  children: [km, const SizedBox(height: 10), tempo],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: km),
                  const SizedBox(width: 10),
                  Expanded(child: tempo),
                ],
              );
            },
          ),

          const SizedBox(height: 14),

          // ================= PREVISTO =================
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.18),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                _mini(
                  Icons.assignment_outlined,
                  '$totalAtendimentos',
                  'Atendimentos',
                ),
                _divisor(),
                _mini(
                  Icons.build_outlined,
                  _tempo(minutosServico),
                  'Em serviço',
                ),
                _divisor(),
                _mini(
                  Icons.schedule_rounded,
                  _tempo(minutosEstimados),
                  'Total previsto',
                ),
                if (valorPorKm > 0) ...[
                  _divisor(),
                  _mini(
                    Icons.local_gas_station_outlined,
                    'R\$ ${(kmRodado * valorPorKm).toStringAsFixed(2).replaceAll('.', ',')}',
                    'Custo do km',
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _destaque({
    required IconData icone,
    required String titulo,
    required String valor,
    required String rodape,
    required double progresso,
    required Color cor,
    String? sufixo,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cor.withOpacity(0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cor.withOpacity(0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, color: cor, size: 17),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  titulo,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  valor,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                if (sufixo != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    sufixo,
                    style: const TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progresso,
              minHeight: 6,
              backgroundColor: Colors.white.withOpacity(0.08),
              valueColor: AlwaysStoppedAnimation<Color>(cor),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            rodape,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _mini(IconData icone, String valor, String titulo) {
    return Expanded(
      child: Column(
        children: [
          Icon(icone, color: AppCores.textoSecundario, size: 17),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              valor,
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            titulo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _divisor() => Container(
    width: 1,
    height: 34,
    color: Colors.white.withOpacity(0.08),
  );
}