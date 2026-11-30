import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';

class CardAtalho extends StatelessWidget {
  final IconData icon;
  final String titulo;
  final VoidCallback onTap;

  const CardAtalho({
    super.key,
    required this.icon,
    required this.titulo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        width: 130,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AppCores.bordaEscura,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 28,
              color: AppCores.primaria,
            ),

            const SizedBox(height: 10),

            Text(
              titulo,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}