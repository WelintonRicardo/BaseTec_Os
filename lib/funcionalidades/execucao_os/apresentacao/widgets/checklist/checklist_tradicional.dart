
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';

class ChecklistTradicional extends StatelessWidget {
  final List<Map<String, dynamic>> itens;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  const ChecklistTradicional({
    super.key,
    required this.itens,
    required this.onChanged,
  });

  void _alterarItem(int indice, bool valor) {
    final novosItens = itens
        .map((item) => Map<String, dynamic>.from(item))
        .toList();

    novosItens[indice]['checked'] = valor;

    onChanged(novosItens);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.checklist,
                color: AppCores.primaria,
                size: 23,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Checklist de Atendimento',
                  style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          const Divider(color: AppCores.bordaEscura),

          ...List.generate(itens.length, (indice) {
            final item = itens[indice];

            return CheckboxListTile(
              value: item['checked'] == true,
              onChanged: (valor) {
                _alterarItem(indice, valor ?? false);
              },
              activeColor: AppCores.primaria,
              checkColor: AppCores.textoBranco,
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 4,
              ),
              title: Text(
                item['titulo']?.toString() ?? '',
                style: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 13,
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
