import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';

class CadastroEmpresaActions extends StatelessWidget {
  final bool loading;
  final VoidCallback onCancelar;
  final VoidCallback onSalvar;

  const CadastroEmpresaActions({
    super.key,
    required this.loading,
    required this.onCancelar,
    required this.onSalvar,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppCores.glass,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppCores.bordaEscura),
        boxShadow: AppCores.sombraCard,
      ),
      child: Column(
        children: [
          const Text(
            'Revise seus dados antes de continuar.',
            style: TextStyle(color: AppCores.textoSecundario, fontSize: 12.5),
          ),

          const SizedBox(height: 16),

          LayoutBuilder(
            builder: (context, constraints) {
              final cancelar = OutlinedButton(
                onPressed: loading ? null : onCancelar,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppCores.bordaEscura),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'Cancelar',
                  style: TextStyle(color: AppCores.textoSecundario),
                ),
              );

              final criar = ElevatedButton(
                onPressed: loading ? null : onSalvar,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppCores.primaria,
                  disabledBackgroundColor:
                      AppCores.primaria.withValues(alpha: 0.5),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: loading
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Criando conta...',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      )
                    : const Text(
                        'Criar conta e começar o teste grátis',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              );

              // Em telas estreitas, o botão principal vem primeiro e
              // ocupa a largura toda.
              if (constraints.maxWidth < 420) {
                return Column(
                  children: [
                    SizedBox(width: double.infinity, child: criar),
                    const SizedBox(height: 10),
                    SizedBox(width: double.infinity, child: cancelar),
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: cancelar),
                  const SizedBox(width: 12),
                  Expanded(flex: 2, child: criar),
                ],
              );
            },
          ),

          const SizedBox(height: 14),

          const Text(
            'Ao criar a conta, você assina digitalmente o contrato acima. '
            'O aceite fica registrado (data, hora e IP) e uma cópia é '
            'enviada ao seu e-mail.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppCores.textoCinza, fontSize: 11),
          ),
        ],
      ),
    );
  }
}