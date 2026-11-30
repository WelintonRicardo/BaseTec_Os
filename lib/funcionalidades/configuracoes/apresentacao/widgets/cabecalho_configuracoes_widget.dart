
import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';

class CabecalhoConfiguracoesWidget extends StatelessWidget {
  final bool isDesktop;

  const CabecalhoConfiguracoesWidget({
    super.key,
    required this.isDesktop,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 30 : 18,
        vertical: 20,
      ),
      decoration: BoxDecoration(
        color: AppCores.navbar,
        border: Border(
          bottom: BorderSide(color: AppCores.bordaEscura),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppCores.primaria.withOpacity(0.13),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.settings_rounded,
              color: AppCores.primaria,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Central de Configurações',
                  style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: isDesktop ? 20 : 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Administração e controle da empresa',
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (isDesktop) ...[
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: AppCores.superficie,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppCores.bordaEscura),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.admin_panel_settings_outlined,
                    color: AppCores.primaria,
                    size: 16,
                  ),
                  SizedBox(width: 7),
                  Text(
                    'Administrador',
                    style: TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
