import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';

class AppBarTecnico extends StatelessWidget
    implements PreferredSizeWidget {
  const AppBarTecnico({super.key});

  @override
  Widget build(BuildContext context) {
    return AppBar(
      elevation: 0,
      backgroundColor: AppCores.cardEscuro,
      centerTitle: true,

      leading: IconButton(
        icon: const Icon(Icons.menu),
        onPressed: () {
          Scaffold.of(context).openDrawer();
        },
      ),

      title: const Text(
        'Painel do Técnico',
        style: TextStyle(
          color: AppCores.textoBranco,
          fontWeight: FontWeight.bold,
        ),
      ),

      actions: [
        IconButton(
          onPressed: () {},
          icon: const Icon(Icons.notifications_none),
        ),

        const SizedBox(width: 8),

        CircleAvatar(
          radius: 16,
          child: Icon(Icons.person),
        ),

        const SizedBox(width: 16),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}