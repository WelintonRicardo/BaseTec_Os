import 'dart:async';

import 'package:flutter/material.dart';

import '../../compartilhado/tema_cores.dart';
import 'almoco_service.dart';
import 'tela_almoco_tecnico.dart';

String _dois(int n) => n.toString().padLeft(2, '0');

String _hhmm(DateTime d) => '${_dois(d.hour)}:${_dois(d.minute)}';

String _restante(Duration d) {
  if (d.isNegative) {
    final m = (-d.inMinutes);
    return m < 1 ? 'passou do horário' : 'passou há $m min';
  }

  final m = d.inMinutes;
  if (m >= 60) return 'faltam ${m ~/ 60} h ${_dois(m % 60)} min';
  if (m >= 1) return 'faltam $m min';

  return 'faltam ${d.inSeconds} s';
}

/// ======================================================
/// CARD DO TÉCNICO: "Você está em horário de almoço"
/// Aparece no painel inicial enquanto o almoço está em andamento.
/// ======================================================
class CardAlmocoTecnico extends StatefulWidget {
  const CardAlmocoTecnico({super.key});

  @override
  State<CardAlmocoTecnico> createState() => _CardAlmocoTecnicoState();
}

class _CardAlmocoTecnicoState extends State<CardAlmocoTecnico> {
  Timer? _relogio;

  @override
  void initState() {
    super.initState();
    _relogio = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && AlmocoMonitor.instancia.atual.value != null) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _relogio?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AlmocoTecnico?>(
      valueListenable: AlmocoMonitor.instancia.atual,
      builder: (context, a, _) {
        if (a == null) return const SizedBox.shrink();

        final fim = a.fimPrevisto;
        final ini = a.iniciadoEm;
        final atrasado = fim != null && DateTime.now().isAfter(fim);
        final cor = atrasado ? Colors.redAccent : AppCores.pendente;

        final horario = (ini != null && fim != null)
            ? '${_hhmm(ini)} – ${_hhmm(fim)}'
            : '';

        return Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const TelaAlmocoTecnico()),
              ),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: cor.withValues(alpha: 0.6)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: cor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.restaurant_rounded, color: cor, size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            atrasado
                                ? 'Seu almoço passou do horário'
                                : 'Você está em horário de almoço',
                            style: const TextStyle(
                              color: AppCores.textoBranco,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (horario.isNotEmpty) horario,
                              if (fim != null) _restante(fim.difference(DateTime.now())),
                            ].join(' · '),
                            style: TextStyle(color: cor, fontSize: 14),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Toque para ver ou finalizar',
                            style: TextStyle(
                              color: AppCores.textoSecundario,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded,
                        color: AppCores.textoSecundario),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// ======================================================
/// CARD DA BASE: técnicos em almoço agora
/// [almocos] = linhas de almocos_tecnicos em andamento (por técnico).
/// ======================================================
class CardAlmocosBase extends StatefulWidget {
  const CardAlmocosBase({super.key, required this.almocos});

  final Map<String, Map<String, dynamic>> almocos;

  @override
  State<CardAlmocosBase> createState() => _CardAlmocosBaseState();
}

class _CardAlmocosBaseState extends State<CardAlmocosBase> {
  Timer? _relogio;

  @override
  void initState() {
    super.initState();
    _relogio = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && widget.almocos.isNotEmpty) setState(() {});
    });
  }

  @override
  void dispose() {
    _relogio?.cancel();
    super.dispose();
  }

  DateTime? _data(dynamic v) => DateTime.tryParse('${v ?? ''}')?.toLocal();

  @override
  Widget build(BuildContext context) {
    if (widget.almocos.isEmpty) return const SizedBox.shrink();

    final lista = widget.almocos.values.toList()
      ..sort((a, b) => '${a['tecnico_nome']}'.compareTo('${b['tecnico_nome']}'));

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.pendente.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.pendente.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.restaurant_rounded,
                  color: AppCores.pendente, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  lista.length == 1
                      ? '1 técnico em almoço agora'
                      : '${lista.length} técnicos em almoço agora',
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final a in lista) _linha(a),
        ],
      ),
    );
  }

  Widget _linha(Map<String, dynamic> a) {
    final nome = '${a['tecnico_nome'] ?? 'Técnico'}'.trim();
    final ini = _data(a['iniciado_em']);
    final fim = _data(a['fim_previsto']);
    final atrasado = fim != null && DateTime.now().isAfter(fim);
    final cor = atrasado ? Colors.redAccent : AppCores.pendente;

    final horario =
        (ini != null && fim != null) ? '${_hhmm(ini)} às ${_hhmm(fim)}' : '';

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text(
            nome.isEmpty ? 'Técnico' : nome,
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (horario.isNotEmpty)
            Text('· almoço das $horario',
                style: const TextStyle(
                    color: AppCores.textoSecundario, fontSize: 14)),
          if (fim != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: cor.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _restante(fim.difference(DateTime.now())),
                style: TextStyle(
                    color: cor, fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}
