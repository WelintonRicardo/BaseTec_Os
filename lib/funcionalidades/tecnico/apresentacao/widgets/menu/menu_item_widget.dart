import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';

class MenuItemWidget extends StatelessWidget {
  final IconData icon;
  final String titulo;
  final bool selecionado;
  final VoidCallback onTap;

  const MenuItemWidget({
    super.key,
    required this.icon,
    required this.titulo,
    required this.onTap,
    this.selecionado = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 4,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          color: selecionado
              ? AppCores.primaria.withOpacity(.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: selecionado
                  ? AppCores.primaria
                  : Colors.white70,
            ),

            const SizedBox(width: 12),

            Expanded(
              child: Text(
                titulo,
                style: TextStyle(
                  color: selecionado
                      ? Colors.white
                      : Colors.white70,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}