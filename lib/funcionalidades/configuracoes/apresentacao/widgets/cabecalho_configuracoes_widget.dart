
import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';

class CabecalhoConfiguracoesWidget extends StatelessWidget {
  final bool isDesktop;

  /// Ação em destaque (ex.: botão de upgrade).
  final Widget? acao;

  /// Volta para a tela inicial (painel), fechando as telas empilhadas.
  static void _voltarAoInicio(BuildContext context) {
    Navigator.of(context).popUntil((rota) => rota.isFirst);
  }

  const CabecalhoConfiguracoesWidget({
    super.key,
    required this.isDesktop,
    this.acao,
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
          if (!isDesktop) ...[
            IconButton(
              tooltip: 'Voltar ao início',
              onPressed: () => _voltarAoInicio(context),
              icon: const Icon(
                Icons.arrow_back_rounded,
                color: AppCores.textoPrincipal,
              ),
            ),
            const SizedBox(width: 4),
          ],
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppCores.primaria.withValues(alpha: 0.13),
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
          if (acao != null) ...[
            acao!,
            const SizedBox(width: 12),
          ],
          if (isDesktop) ...[
            OutlinedButton.icon(
              onPressed: () => _voltarAoInicio(context),
              icon: const Icon(Icons.home_rounded, size: 18),
              label: const Text('Voltar ao início'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppCores.textoPrincipal,
                side: const BorderSide(color: AppCores.bordaEscura),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
            const SizedBox(width: 12),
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
