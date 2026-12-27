
import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';

class TelaSelecaoChecklist extends StatelessWidget {
  const TelaSelecaoChecklist({super.key});

  static const String tradicional = 'tradicional';
  static const String inteligente = 'inteligente';

  /// O checklist inteligente só existe para máquina de lavar. Devolve o modelo
  /// certo para o equipamento da OS, ou null quando a OS não diz qual é (aí o
  /// técnico escolhe).
  static String? modeloParaEquipamento(String? equipamento) {
    final e = (equipamento ?? '').toLowerCase().trim();
    if (e.isEmpty) return null;

    return ehMaquinaDeLavar(e) ? null : tradicional;
  }

  static bool ehMaquinaDeLavar(String texto) {
    final t = texto.toLowerCase();
    if (t.contains('louça') || t.contains('louca')) return false;

    return RegExp(
      r'm[aá]quina\s+(de\s+)?lava|lavadora|lava\s*-?\s*roupa',
    ).hasMatch(t);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.cardEscuro,
        title: const Text(
          'Modelo de Checklist',
          style: TextStyle(color: AppCores.textoBranco),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 20),
            const Text(
              'Como deseja realizar este atendimento?',
              style: TextStyle(
                color: AppCores.textoBranco,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Escolha o modelo de checklist que será utilizado nesta execução.',
              style: TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 28),

            _cardModelo(
              context: context,
              titulo: 'Checklist tradicional',
              descricao:
                  'Serve para qualquer equipamento: defeito, solução, '
                  'fotos e peças.',
              icone: Icons.checklist,
              modelo: tradicional,
              novo: false,
            ),

            const SizedBox(height: 18),

            _cardModelo(
              context: context,
              titulo: 'Checklist inteligente',
              descricao:
                  'Só para máquina de lavar com abertura em cima. '
                  'As perguntas guiam o diagnóstico.',
              icone: Icons.fact_check_outlined,
              modelo: inteligente,
              novo: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _cardModelo({
    required BuildContext context,
    required String titulo,
    required String descricao,
    required IconData icone,
    required String modelo,
    required bool novo,
  }) {
    return Card(
      color: AppCores.cardEscuro,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: novo ? AppCores.primaria : AppCores.bordaEscura,
          width: novo ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          Navigator.pop(context, modelo);
        },
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    icone,
                    color: novo
                        ? AppCores.primaria
                        : AppCores.textoSecundario,
                    size: 30,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      titulo,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (novo)
                    const Icon(
                      Icons.new_releases,
                      color: AppCores.primaria,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                descricao,
                style: const TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'Selecionar',
                    style: TextStyle(
                      color: novo
                          ? AppCores.primaria
                          : AppCores.textoBranco,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.arrow_forward,
                    color: novo
                        ? AppCores.primaria
                        : AppCores.textoBranco,
                    size: 18,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
