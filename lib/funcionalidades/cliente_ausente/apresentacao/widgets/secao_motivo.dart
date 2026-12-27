// lib/funcionalidades/cliente_ausente/apresentacao/widgets/secao_motivo.dart

import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../dominio/modelos/cliente_ausente_model.dart';

/// Primeira pergunta da tela: o que aconteceu na visita.
class SecaoMotivo extends StatelessWidget {
  const SecaoMotivo({
    super.key,
    required this.motivo,
    required this.aoEscolher,
  });

  final MotivoVisita? motivo;
  final ValueChanged<MotivoVisita> aoEscolher;

  @override
  Widget build(BuildContext context) {
    Widget opcao(MotivoVisita m, IconData icone, String texto) {
      final ativo = motivo == m;

      return Expanded(
        child: Material(
          color: ativo
              ? AppCores.ausente.withValues(alpha: .22)
              : Colors.black.withValues(alpha: .18),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => aoEscolher(m),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: ativo ? AppCores.ausente : Colors.white12,
                  width: ativo ? 2 : 1,
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    icone,
                    size: 32,
                    color: ativo ? AppCores.ausente : Colors.white54,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    texto,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: ativo ? AppCores.textoBranco : Colors.white70,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'O que aconteceu na visita?',
            style: TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 12),
          // IntrinsicHeight: a tela rola (altura sem limite), então o
          // "stretch" precisa de uma altura calculada pelo conteúdo.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                opcao(MotivoVisita.ausente, Icons.person_off_rounded,
                    'Cliente ausente'),
                const SizedBox(width: 10),
                opcao(MotivoVisita.naoLocalizada, Icons.wrong_location_rounded,
                    'Residência não localizada'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
