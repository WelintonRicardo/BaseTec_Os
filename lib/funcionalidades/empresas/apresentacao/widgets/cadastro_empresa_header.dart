import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../controle/cadastro_empresa_controller.dart';
import 'cadastro_empresa_progresso.dart';

class CadastroEmpresaHeader extends StatelessWidget {
  final CadastroEmpresaController controller;

  const CadastroEmpresaHeader({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: AppCores.glass,
        border: Border.all(color: AppCores.bordaEscura),
        boxShadow: AppCores.sombraCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          /// IDENTIDADE (mesma marca da tela de login)
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppCores.primaria,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.handyman_rounded,
                  color: Colors.white,
                  size: 21,
                ),
              ),
              const SizedBox(width: 10),
              const Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'BaseTec',
                      style: TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    TextSpan(
                      text: ' OS',
                      style: TextStyle(
                        color: Color(0xFF4DA3FF),
                        fontSize: 20,
                        fontWeight: FontWeight.w300,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 22),

          /// TÍTULO
          const Text(
            'Crie a conta da sua empresa',
            style: TextStyle(
              color: AppCores.textoPrincipal,
              fontSize: 26,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.5,
            ),
          ),

          const SizedBox(height: 6),

          /// SUBTÍTULO
          const Text(
            'Organize atendimentos, ordens de serviço e técnicos em campo '
            'em um só lugar.',
            style: TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 14,
              height: 1.4,
            ),
          ),

          const SizedBox(height: 14),

          /// DESTAQUE DO TESTE GRÁTIS
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: AppCores.primaria.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppCores.primaria.withValues(alpha: 0.4),
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.card_giftcard_rounded,
                  size: 16,
                  color: AppCores.primaria,
                ),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '30 dias grátis do plano Premium, sem cobrança',
                    style: TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          /// PROGRESSO REAL
          CadastroEmpresaProgresso(controller: controller),
        ],
      ),
    );
  }
}