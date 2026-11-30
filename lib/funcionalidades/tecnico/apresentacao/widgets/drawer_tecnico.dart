import 'package:flutter/material.dart';

class DrawerTecnico extends StatelessWidget {
  const DrawerTecnico({super.key});

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 20),

            const CircleAvatar(
              radius: 35,
              child: Icon(Icons.person),
            ),

            const SizedBox(height: 12),

            const Text(
              'Técnico',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),

            const Divider(height: 30),

            ListTile(
              leading: const Icon(Icons.dashboard),
              title: const Text('Dashboard'),
              onTap: () {},
            ),

            ListTile(
              leading: const Icon(Icons.calendar_month),
              title: const Text('Agenda'),
              onTap: () {},
            ),

            ListTile(
              leading: const Icon(Icons.assignment),
              title: const Text('Ordens de Serviço'),
              onTap: () {},
            ),

            ListTile(
              leading: const Icon(Icons.route),
              title: const Text('Rotas'),
              onTap: () {},
            ),

            ListTile(
              leading: const Icon(Icons.inventory_2),
              title: const Text('Estoque'),
              onTap: () {},
            ),

            const Spacer(),

            const Divider(),

            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Sair'),
              onTap: () {},
            ),
          ],
        ),
      ),
    );
  }
}