import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';

class TopBarTecnico extends StatelessWidget implements PreferredSizeWidget {
  const TopBarTecnico({super.key});

  @override
  Widget build(BuildContext context) {
    return AppBar(
      elevation: 0,
      backgroundColor: AppCores.cardEscuro,
      leading: Builder(
        builder: (context) {
          return IconButton(
            icon: const Icon(Icons.menu),
            onPressed: () {
              Scaffold.of(context).openDrawer();
            },
          );
        },
      ),

      titleSpacing: 0,

      title: Row(
        children: [
          const Text(
            'BaseTec OS',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),

          const SizedBox(width: 20),

          Expanded(
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const TextField(
                decoration: InputDecoration(
                  hintText: 'Buscar OS...',
                  prefixIcon: Icon(Icons.search),
                  border: InputBorder.none,
                ),
              ),
            ),
          ),
        ],
      ),

      actions: [
        IconButton(
          onPressed: () {},
          icon: const Icon(Icons.notifications_none),
        ),

        const SizedBox(width: 8),

        Container(
          margin: const EdgeInsets.only(right: 16),
          child: Row(
            children: const [
              CircleAvatar(radius: 18, child: Icon(Icons.person)),
              SizedBox(width: 10),
              Text('Weliton'),
              Icon(Icons.keyboard_arrow_down),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(70);
}
