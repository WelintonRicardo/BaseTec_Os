
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';

class CabecalhoContasWidget extends StatelessWidget {
  final VoidCallback onAtualizar;
  final VoidCallback onNovaConta;

  const CabecalhoContasWidget({
    super.key,
    required this.onAtualizar,
    required this.onNovaConta,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Contas recorrentes',
                style: TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Gerencie seus compromissos financeiros.',
                style: TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Atualizar',
          onPressed: onAtualizar,
          icon: const Icon(
            Icons.refresh_rounded,
            color: AppCores.textoBranco,
          ),
        ),
        const SizedBox(width: 8),
        ElevatedButton.icon(
          onPressed: onNovaConta,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Nova conta'),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blueAccent,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(
              horizontal: 17,
              vertical: 15,
            ),
          ),
        ),
      ],
    );
  }
}
