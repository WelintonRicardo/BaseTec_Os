import 'package:flutter/material.dart';
import '../../../../compartilhado/tema_cores.dart';
import '../../../painel_tecnicos/painel_modelos.dart';

/// Resumo compacto das OS do dia escolhido no calendário. Ocupa o espaço que
/// sobra ao lado do calendário quando há poucos técnicos.
class ResumoDiaCard extends StatelessWidget {
  const ResumoDiaCard({
    super.key,
    required this.ordensServico,
    required this.data,
  });

  final List<Map<String, dynamic>> ordensServico;
  final DateTime data;

  static const _dias = [
    'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado', 'domingo'
  ];

  DateTime? _quando(Map<String, dynamic> os) {
    final v = os['janela_inicio_agendada'];
    if (v == null) return null;
    try {
      return DateTime.parse(v.toString()).toLocal();
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final doDia = <MapEntry<DateTime, Map<String, dynamic>>>[];

    for (final os in ordensServico) {
      if (os['deletado'] == true) continue;
      final q = _quando(os);
      if (q == null) continue;
      if (q.year == data.year && q.month == data.month && q.day == data.day) {
        doDia.add(MapEntry(q, os));
      }
    }
    doDia.sort((a, b) => a.key.compareTo(b.key));

    var concluidas = 0, abertas = 0;
    for (final e in doDia) {
      final c = categoriaStatus(e.value['status']?.toString());
      if (c == CatStatus.concluida) {
        concluidas++;
      } else if (c == CatStatus.pendente || c == CatStatus.andamento) {
        abertas++;
      }
    }

    final titulo =
        '${_dias[data.weekday - 1]}, ${data.day.toString().padLeft(2, '0')}/${data.month.toString().padLeft(2, '0')}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppCores.cardEscuro, AppCores.cardEscuro.withOpacity(0.85)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppCores.primaria.withOpacity(0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_note_rounded,
                  color: AppCores.primaria, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Dia · $titulo',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (doDia.isEmpty)
            const Expanded(
              child: Center(
                child: Text(
                  'Nenhuma OS agendada para este dia.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppCores.textoSecundario),
                ),
              ),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _chip('${doDia.length} OS', AppCores.primaria),
                _chip('$abertas em aberto', AppCores.pendente),
                _chip('$concluidas concluídas', AppCores.concluido),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                padding: EdgeInsets.zero,
                itemCount: doDia.length,
                itemBuilder: (_, i) => _linha(doDia[i].key, doDia[i].value),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(String t, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: c.withOpacity(0.15),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(t,
            style: TextStyle(
                color: c, fontSize: 11.5, fontWeight: FontWeight.w600)),
      );

  Widget _linha(DateTime q, Map<String, dynamic> os) {
    final cat = categoriaStatus(os['status']?.toString());
    final cor = switch (cat) {
      CatStatus.concluida => AppCores.concluido,
      CatStatus.andamento => AppCores.primaria,
      CatStatus.ausente => AppCores.ausente,
      CatStatus.cancelada => AppCores.textoCinza,
      CatStatus.pendente => AppCores.pendente,
    };

    final cliente =
        (os['nome_segurado'] ?? os['cliente'] ?? 'Sem nome').toString();
    final tecnico = (os['tecnico'] ?? '').toString();
    final hora =
        '${q.hour.toString().padLeft(2, '0')}:${q.minute.toString().padLeft(2, '0')}';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 34,
            decoration: BoxDecoration(
              color: cor,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 10),
          Text(hora,
              style: TextStyle(
                  color: cor, fontWeight: FontWeight.bold, fontSize: 14)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cliente,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600)),
                if (tecnico.isNotEmpty)
                  Text(tecnico,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppCores.textoCinza, fontSize: 11.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
