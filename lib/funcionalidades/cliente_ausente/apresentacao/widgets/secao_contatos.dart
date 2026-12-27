// lib/funcionalidades/cliente_ausente/apresentacao/widgets/secao_contatos.dart

import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/cliente_ausente_controller.dart';
import '../../dominio/modelos/cliente_ausente_model.dart';

/// Tentativas de contato (até 4), cada uma com tipo, resultado e horário.
class SecaoContatos extends StatelessWidget {
  const SecaoContatos({super.key, required this.controller});

  final ClienteAusenteController controller;

  Future<void> _escolherHora(
    BuildContext context,
    TentativaEditavel t,
  ) async {
    final h = await showTimePicker(context: context, initialTime: t.hora);
    if (h == null) return;
    t.hora = h;
    controller.mudou();
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final naoLocalizada = c.motivo == MotivoVisita.naoLocalizada;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.phone_in_talk, color: AppCores.primaria),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tentativas de contato',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            naoLocalizada
                ? 'Conte o que você fez para achar o endereço. Registre pelo '
                    'menos uma.'
                : 'Conte como tentou falar com o cliente. Registre pelo '
                    'menos uma.',
            style: const TextStyle(color: Colors.white60, fontSize: 13),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < c.tentativas.length; i++) ...[
            if (i > 0) const Divider(height: 28, color: Colors.white12),
            _linha(context, i),
          ],
          if (c.tentativas.length < ClienteAusenteController.maxTentativas) ...[
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: c.adicionarTentativa,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Adicionar outra tentativa'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _linha(BuildContext context, int i) {
    final c = controller;
    final t = c.tentativas[i];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Tentativa ${i + 1}',
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            InkWell(
              onTap: () => _escolherHora(context, t),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.schedule_rounded,
                        size: 16, color: Colors.white54),
                    const SizedBox(width: 4),
                    Text(
                      t.horaTexto,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (c.tentativas.length > 1)
              IconButton(
                tooltip: 'Remover tentativa',
                onPressed: () => c.removerTentativa(i),
                icon: const Icon(Icons.close_rounded, color: Colors.white54),
              ),
          ],
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          key: ValueKey('tipo-$i-${c.motivo?.codigo}'),
          initialValue: t.tipo,
          isExpanded: true,
          dropdownColor: AppCores.cardEscuro,
          decoration: InputDecoration(
            labelText: 'O que você fez',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          items: [
            for (final o in c.opcoesTipo)
              DropdownMenuItem(
                value: o,
                child: Text(o, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: c.motivo == null
              ? null
              : (v) {
                  t.tipo = v;
                  c.mudou();
                },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('resultado-$i-${c.motivo?.codigo}'),
          initialValue: t.resultado,
          isExpanded: true,
          dropdownColor: AppCores.cardEscuro,
          decoration: InputDecoration(
            labelText: 'Resultado',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          items: [
            for (final o in c.opcoesResultado)
              DropdownMenuItem(
                value: o,
                child: Text(o, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: c.motivo == null
              ? null
              : (v) {
                  t.resultado = v;
                  c.mudou();
                },
        ),
      ],
    );
  }
}
