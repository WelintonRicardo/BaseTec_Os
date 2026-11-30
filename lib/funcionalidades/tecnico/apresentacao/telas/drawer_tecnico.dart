import 'package:flutter/material.dart';

class DrawerTecnico extends StatelessWidget {
  const DrawerTecnico({super.key});

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: Column(
        children: [
          UserAccountsDrawerHeader(
            accountName: const Text('Weliton Ricardo'),
            accountEmail: const Text('Hidroeletrica360'),
            currentAccountPicture: const CircleAvatar(
              child: Icon(Icons.person),
            ),
          ),

          _item(Icons.dashboard, 'Dashboard'),
          _item(Icons.calendar_month, 'Minha Agenda'),
          _item(Icons.route, 'Rotas'),
          _item(Icons.assignment, 'Ordens de Serviço'),
          _item(Icons.location_on, 'Check-in'),
          _item(Icons.inventory_2, 'Estoque'),
          _item(Icons.attach_money, 'Financeiro'),
          _item(Icons.chat, 'Mensagens'),
          _item(Icons.settings, 'Configurações'),

          const Spacer(),

          const Divider(),

          _item(Icons.logout, 'Sair'),
        ],
      ),
    );
  }

  Widget _item(
    IconData icon,
    String titulo,
  ) {
    return ListTile(
      leading: Icon(icon),
      title: Text(titulo),
      onTap: () {},
    );
  }
}