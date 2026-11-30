import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';

class TecnicoResumoRotaCard extends StatelessWidget {
  final int totalAtendimentos;
  final int minutosEstimados;
  final double kmEstimados;
  final bool rotaOtimizada;

  const TecnicoResumoRotaCard({
    super.key,
    required this.totalAtendimentos,
    required this.minutosEstimados,
    required this.kmEstimados,
    required this.rotaOtimizada,
  });

  String _formatarTempo() {
    final horas = minutosEstimados ~/ 60;
    final minutos = minutosEstimados % 60;

    if (horas == 0) return '$minutos min';

    if (minutos == 0) return '${horas}h';

    return '${horas}h ${minutos}min';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppCores.primaria.withOpacity(0.22),
        ),
        boxShadow: AppCores.sombraCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // CABEÇALHO
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppCores.primaria.withOpacity(0.13),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.route_rounded,
                  color: AppCores.primaria,
                  size: 24,
                ),
              ),

              const SizedBox(width: 12),

              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'RESUMO DA ROTA',
                      style: TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.7,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Seu planejamento de hoje',
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),

              _statusRota(),
            ],
          ),

          const SizedBox(height: 22),

          // INDICADORES
          Row(
            children: [
              Expanded(
                child: _indicador(
                  icone: Icons.assignment_outlined,
                  valor: '$totalAtendimentos',
                  titulo: 'Atendimentos',
                ),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: _indicador(
                  icone: Icons.access_time_rounded,
                  valor: _formatarTempo(),
                  titulo: 'Tempo estimado',
                ),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: _indicador(
                  icone: Icons.directions_car_rounded,
                  valor: kmEstimados.toStringAsFixed(1),
                  titulo: 'Quilômetros',
                  sufixo: 'km',
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // RODAPÉ
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 12,
            ),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.16),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                Icon(
                  rotaOtimizada
                      ? Icons.check_circle_outline
                      : Icons.info_outline,
                  color: rotaOtimizada
                      ? AppCores.concluido
                      : Colors.orangeAccent,
                  size: 19,
                ),

                const SizedBox(width: 9),

                Expanded(
                  child: Text(
                    rotaOtimizada
                        ? 'Sequência de atendimentos otimizada'
                        : 'Rota ainda não foi otimizada',
                    style: const TextStyle(
                      color: AppCores.textoBranco,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusRota() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: (rotaOtimizada
                ? AppCores.concluido
                : Colors.orangeAccent)
            .withOpacity(0.13),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            rotaOtimizada ? Icons.check_circle : Icons.pending_outlined,
            color: rotaOtimizada
                ? AppCores.concluido
                : Colors.orangeAccent,
            size: 14,
          ),
          const SizedBox(width: 5),
          Text(
            rotaOtimizada ? 'Otimizada' : 'Pendente',
            style: TextStyle(
              color: rotaOtimizada
                  ? AppCores.concluido
                  : Colors.orangeAccent,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _indicador({
    required IconData icone,
    required String valor,
    required String titulo,
    String? sufixo,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 104),
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 13,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.16),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: Colors.white.withOpacity(0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icone,
            color: AppCores.primaria,
            size: 19,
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
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (sufixo != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    sufixo,
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 4),

          Text(
            titulo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white60,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}