import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';

import 'menu_item_widget.dart';

class SidebarTecnico extends StatelessWidget {
  const SidebarTecnico({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 260,
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        border: Border(
          right: BorderSide(
            color: Colors.white.withOpacity(.05),
          ),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 20),

          const CircleAvatar(
            radius: 36,
            child: Icon(Icons.person),
          ),

          const SizedBox(height: 12),

          const Text(
            'Weliton Ricardo',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 4),

          Text(
            'Hidroeletrica360',
            style: TextStyle(
              color: Colors.white.withOpacity(.6),
            ),
          ),

          const SizedBox(height: 24),

          MenuItemWidget(
            icon: Icons.dashboard,
            titulo: 'Dashboard',
            selecionado: true,
            onTap: () {},
          ),

          MenuItemWidget(
            icon: Icons.calendar_month,
            titulo: 'Agenda',
            onTap: () {},
          ),

          MenuItemWidget(
            icon: Icons.assignment,
            titulo: 'Ordens de Serviço',
            onTap: () {},
          ),

          MenuItemWidget(
            icon: Icons.route,
            titulo: 'Rotas',
            onTap: () {},
          ),

          MenuItemWidget(
            icon: Icons.inventory_2,
            titulo: 'Estoque',
            onTap: () {},
          ),

          MenuItemWidget(
            icon: Icons.attach_money,
            titulo: 'Financeiro',
            onTap: () {},
          ),

          MenuItemWidget(
            icon: Icons.chat,
            titulo: 'Mensagens',
            onTap: () {},
          ),

          MenuItemWidget(
            icon: Icons.settings,
            titulo: 'Configurações',
            onTap: () {},
          ),

          const Spacer(),

          const Divider(),

          MenuItemWidget(
            icon: Icons.logout,
            titulo: 'Sair',
            onTap: () {},
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }
}