import 'package:flutter/material.dart';

import 'card_atalho.dart';

class TecnicoAtalhosWidget extends StatelessWidget {
  const TecnicoAtalhosWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Ações Rápidas',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),

        const SizedBox(height: 12),

        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            CardAtalho(
              icon: Icons.play_circle_fill,
              titulo: 'Iniciar OS',
              onTap: () {},
            ),

            CardAtalho(
              icon: Icons.route,
              titulo: 'Ver Rota',
              onTap: () {},
            ),

            CardAtalho(
              icon: Icons.camera_alt,
              titulo: 'Fotos',
              onTap: () {},
            ),

            CardAtalho(
              icon: Icons.assignment,
              titulo: 'Laudos',
              onTap: () {},
            ),

            CardAtalho(
              icon: Icons.qr_code_scanner,
              titulo: 'Check-in',
              onTap: () {},
            ),

            CardAtalho(
              icon: Icons.inventory_2,
              titulo: 'Estoque',
              onTap: () {},
            ),
          ],
        ),
      ],
    );
  }
}