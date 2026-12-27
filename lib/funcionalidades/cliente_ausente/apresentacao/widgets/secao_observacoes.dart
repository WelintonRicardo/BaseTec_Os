// lib/funcionalidades/cliente_ausente/apresentacao/widgets/secao_observacoes.dart

import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';

class SecaoObservacoes extends StatelessWidget {
  final TextEditingController controller;

  const SecaoObservacoes({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white10),
      ),
      child: TextFormField(
        controller: controller,
        minLines: 3,
        maxLines: 6,
        maxLength: 1000,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: 'Observações (opcional)',
          alignLabelWithHint: true,
          hintText: 'Algo que ajude a base a reagendar ou a explicar à '
              'seguradora.',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}
