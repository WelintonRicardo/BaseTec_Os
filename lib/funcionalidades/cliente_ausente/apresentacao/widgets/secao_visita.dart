// lib/funcionalidades/cliente_ausente/apresentacao/widgets/secao_visita.dart

import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/cliente_ausente_controller.dart';
import '../../dominio/modelos/cliente_ausente_model.dart';

/// Dados da visita: quando, onde (GPS), o que encontrou e quanto esperou.
class SecaoVisita extends StatelessWidget {
  const SecaoVisita({super.key, required this.controller});

  final ClienteAusenteController controller;

  static String _dataHora(DateTime? d) {
    if (d == null) return '--';
    String dois(int n) => n.toString().padLeft(2, '0');
    return '${dois(d.day)}/${dois(d.month)}/${d.year} às '
        '${dois(d.hour)}:${dois(d.minute)}';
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
              Icon(Icons.place_rounded, color: AppCores.primaria),
              SizedBox(width: 8),
              Text(
                'A visita',
                style: TextStyle(
                  color: AppCores.textoBranco,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Quando
          Row(
            children: [
              const Icon(Icons.schedule_rounded,
                  size: 18, color: Colors.white54),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Chegada: ${_dataHora(c.chegadaEm)}',
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Onde
          _gps(c),
          const SizedBox(height: 18),

          DropdownButtonFormField<String>(
            key: ValueKey('situacao-${c.motivo?.codigo}'),
            initialValue: c.situacaoLocal,
            isExpanded: true,
            dropdownColor: AppCores.cardEscuro,
            decoration: InputDecoration(
              labelText: naoLocalizada
                  ? 'O que você encontrou?'
                  : 'O que você encontrou no local?',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            items: [
              for (final s in c.opcoesSituacao)
                DropdownMenuItem(
                  value: s,
                  child: Text(s, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: c.motivo == null ? null : c.escolherSituacao,
          ),
          const SizedBox(height: 16),

          const Text(
            'Quanto tempo você aguardou no local?',
            style: TextStyle(color: Colors.white70, fontSize: 13.5),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in ClienteAusenteController.esperas)
                ChoiceChip(
                  label: Text(m == 60 ? '1 h ou mais' : '$m min'),
                  selected: c.esperaMin == m,
                  onSelected: (_) => c.escolherEspera(m),
                  selectedColor: AppCores.primaria,
                  labelStyle: TextStyle(
                    color: c.esperaMin == m
                        ? Colors.white
                        : AppCores.textoBranco,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),

          if (naoLocalizada) ...[
            const SizedBox(height: 18),
            TextFormField(
              controller: c.enderecoCorretoController,
              maxLength: 200,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Endereço correto informado (se o cliente passou)',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _gps(ClienteAusenteController c) {
    if (c.buscandoGps) {
      return const Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Marcando o local da visita...',
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ],
      );
    }

    if (c.temGps) {
      final m = c.precisaoGps?.round();
      return Row(
        children: [
          const Icon(Icons.my_location_rounded, size: 18, color: Colors.green),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              m == null
                  ? 'Local da visita marcado.'
                  : 'Local da visita marcado (precisão de ${m}m).',
              style: const TextStyle(color: Colors.green),
            ),
          ),
        ],
      );
    }

    return InkWell(
      onTap: c.buscarGps,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            const Icon(Icons.location_off_rounded,
                size: 18, color: Colors.orange),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                c.avisoGps ?? 'Local não marcado. Toque para tentar de novo.',
                style: const TextStyle(color: Colors.orange),
              ),
            ),
            const Icon(Icons.refresh_rounded, size: 18, color: Colors.orange),
          ],
        ),
      ),
    );
  }
}
