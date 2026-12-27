import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../controle/cadastro_empresa_controller.dart';
import 'cadastro_empresa_campos.dart';

/// Toda empresa nova recebe 30 dias do plano Premium. A escolha do plano
/// pago acontece depois, dentro do sistema (Configurações > Financeiro >
/// Planos e assinatura), então o cadastro não pede mais um plano.
class CadastroEmpresaPlano extends StatefulWidget {
  final CadastroEmpresaController controller;

  const CadastroEmpresaPlano({super.key, required this.controller});

  @override
  State<CadastroEmpresaPlano> createState() => _CadastroEmpresaPlanoState();
}

class _CadastroEmpresaPlanoState extends State<CadastroEmpresaPlano> {
  static const List<String> _beneficios = [
    'Ordens de serviço, técnicos em campo e rotas',
    'Checklists online e relatórios',
    'Controle financeiro da operação',
    'Sem cobrança durante o teste',
  ];

  @override
  void initState() {
    super.initState();

    // Mantém o controller coerente com o teste grátis (plano Premium),
    // já que o cadastro não oferece mais a escolha de plano.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.selecionarPlano('premium');
    });
  }

  @override
  Widget build(BuildContext context) {
    return CartaoSecaoCadastro(
      titulo: 'Seu teste grátis',
      subtitulo: 'Já incluído no cadastro. Você não precisa escolher um plano '
          'agora.',
      icone: Icons.card_giftcard_rounded,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppCores.primaria.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AppCores.primaria.withValues(alpha: 0.45),
            width: 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Text(
                  '30 dias',
                  style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppCores.primaria,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'plano Premium',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            for (final beneficio in _beneficios)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.check_circle_outline_rounded,
                      size: 17,
                      color: AppCores.concluido,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        beneficio,
                        style: const TextStyle(
                          color: AppCores.textoSecundario,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            const Text(
              'Depois do teste, você escolhe o plano que cabe na sua empresa '
              'em Configurações > Financeiro > Planos e assinatura.',
              style: TextStyle(
                color: AppCores.textoCinza,
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}