
import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../services/os_admin_service.dart';

class ReagendarOsDialog extends StatefulWidget {
  final Map<String, dynamic> os;

  const ReagendarOsDialog({
    super.key,
    required this.os,
  });

  @override
  State<ReagendarOsDialog> createState() => _ReagendarOsDialogState();
}

class _ReagendarOsDialogState extends State<ReagendarOsDialog> {
  DateTime? _novaData;
  TimeOfDay? _novaHoraInicio;
  TimeOfDay? _novaHoraFim;

  bool _salvando = false;

  @override
  void initState() {
    super.initState();

    final inicio = _parseDateTime(
      widget.os['janela_inicio_agendada'],
    );

    final fim = _parseDateTime(
      widget.os['janela_fim_agendada'],
    );

    if (inicio != null) {
      _novaData = DateTime(
        inicio.year,
        inicio.month,
        inicio.day,
      );

      _novaHoraInicio = TimeOfDay(
        hour: inicio.hour,
        minute: inicio.minute,
      );
    }

    if (fim != null) {
      _novaHoraFim = TimeOfDay(
        hour: fim.hour,
        minute: fim.minute,
      );
    }
  }

  // =========================================================
  // PARSE DATA
  // =========================================================

  DateTime? _parseDateTime(dynamic valor) {
    if (valor == null) {
      return null;
    }

    try {
      return DateTime.parse(
        valor.toString(),
      ).toLocal();
    } catch (_) {
      return null;
    }
  }

  // =========================================================
  // FORMATAR DATA
  // =========================================================

  String _formatarData(DateTime? data) {
    if (data == null) {
      return 'Selecionar data';
    }

    final dia = data.day.toString().padLeft(2, '0');
    final mes = data.month.toString().padLeft(2, '0');
    final ano = data.year.toString();

    return '$dia/$mes/$ano';
  }

  // =========================================================
  // FORMATAR HORA
  // =========================================================

  String _formatarHora(TimeOfDay? hora) {
    if (hora == null) {
      return '--:--';
    }

    final h = hora.hour.toString().padLeft(2, '0');
    final m = hora.minute.toString().padLeft(2, '0');

    return '$h:$m';
  }

  // =========================================================
  // SELECIONAR DATA
  // =========================================================

  Future<void> _selecionarData() async {
    final hoje = DateTime.now();

    final data = await showDatePicker(
      context: context,
      initialDate: _novaData ?? hoje,
      firstDate: hoje,
      lastDate: DateTime(2100),
    );

    if (data == null) {
      return;
    }

    setState(() {
      _novaData = DateTime(
        data.year,
        data.month,
        data.day,
      );
    });
  }

  // =========================================================
  // SELECIONAR HORA INICIAL
  // =========================================================

  Future<void> _selecionarHoraInicio() async {
    final hora = await showTimePicker(
      context: context,
      initialTime: _novaHoraInicio ??
          const TimeOfDay(
            hour: 8,
            minute: 0,
          ),
    );

    if (hora == null) {
      return;
    }

    setState(() {
      _novaHoraInicio = hora;
    });
  }

  // =========================================================
  // SELECIONAR HORA FINAL
  // =========================================================

  Future<void> _selecionarHoraFim() async {
    final hora = await showTimePicker(
      context: context,
      initialTime: _novaHoraFim ??
          const TimeOfDay(
            hour: 10,
            minute: 0,
          ),
    );

    if (hora == null) {
      return;
    }

    setState(() {
      _novaHoraFim = hora;
    });
  }

  // =========================================================
  // MONTAR INÍCIO
  // =========================================================

  DateTime? _montarInicio() {
    if (_novaData == null || _novaHoraInicio == null) {
      return null;
    }

    return DateTime(
      _novaData!.year,
      _novaData!.month,
      _novaData!.day,
      _novaHoraInicio!.hour,
      _novaHoraInicio!.minute,
    );
  }

  // =========================================================
  // MONTAR FIM
  // =========================================================

  DateTime? _montarFim() {
    if (_novaData == null || _novaHoraFim == null) {
      return null;
    }

    return DateTime(
      _novaData!.year,
      _novaData!.month,
      _novaData!.day,
      _novaHoraFim!.hour,
      _novaHoraFim!.minute,
    );
  }

  // =========================================================
  // REAGENDAR
  // =========================================================

  Future<void> _reagendar() async {
    final inicio = _montarInicio();
    final fim = _montarFim();

    if (inicio == null || fim == null) {
      _mostrarMensagem(
        'Selecione a data e o período do atendimento.',
      );
      return;
    }

    if (fim.isBefore(inicio)) {
      _mostrarMensagem(
        'O horário final não pode ser anterior ao horário inicial.',
      );
      return;
    }

    setState(() {
      _salvando = true;
    });

    final sucesso = await OsAdminService().reagendarOS(
      osId: widget.os['id'].toString(),
      novaDataInicio: inicio,
      novaDataFim: fim,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _salvando = false;
    });

    if (!sucesso) {
      _mostrarMensagem(
        'Não foi possível reagendar o atendimento.',
      );
      return;
    }

    Navigator.of(context).pop(true);
  }

  // =========================================================
  // MENSAGEM
  // =========================================================

  void _mostrarMensagem(String mensagem) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensagem),
      ),
    );
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    final cliente =
        widget.os['nome_segurado']?.toString() ??
        'Cliente não informado';

    final numeroOs =
        widget.os['numero_os']?.toString() ??
        widget.os['id']?.toString() ??
        '-';

    return AlertDialog(
      backgroundColor: AppCores.cardEscuro,

      title: const Text(
        'Reagendar atendimento',
        style: TextStyle(
          color: AppCores.textoPrincipal,
          fontWeight: FontWeight.bold,
        ),
      ),

      content: SizedBox(
        width: 430,

        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            // =====================================================
            // OS
            // =====================================================

            Text(
              'OS: $numeroOs',
              style: const TextStyle(
                color: AppCores.textoPrincipal,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 4),

            // =====================================================
            // CLIENTE
            // =====================================================

            Text(
              cliente,
              style: const TextStyle(
                color: AppCores.textoSecundario,
              ),
            ),

            const SizedBox(height: 20),

            // =====================================================
            // DATA
            // =====================================================

            const Text(
              'Nova data',
              style: TextStyle(
                color: AppCores.textoSecundario,
              ),
            ),

            const SizedBox(height: 6),

            InkWell(
              onTap: _salvando
                  ? null
                  : _selecionarData,

              borderRadius: BorderRadius.circular(10),

              child: Container(
                width: double.infinity,

                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),

                decoration: BoxDecoration(
                  color: AppCores.superficie,

                  border: Border.all(
                    color: AppCores.bordaEscura,
                  ),

                  borderRadius: BorderRadius.circular(10),
                ),

                child: Row(
                  children: [
                    const Icon(
                      Icons.calendar_month,
                      color: AppCores.primaria,
                    ),

                    const SizedBox(width: 10),

                    Text(
                      _formatarData(_novaData),
                      style: const TextStyle(
                        color: AppCores.textoPrincipal,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // =====================================================
            // PERÍODO
            // =====================================================

            const Text(
              'Período do atendimento',
              style: TextStyle(
                color: AppCores.textoSecundario,
              ),
            ),

            const SizedBox(height: 6),

            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: _salvando
                        ? null
                        : _selecionarHoraInicio,

                    borderRadius: BorderRadius.circular(10),

                    child: _campoHora(
                      'Início',
                      _formatarHora(
                        _novaHoraInicio,
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: InkWell(
                    onTap: _salvando
                        ? null
                        : _selecionarHoraFim,

                    borderRadius: BorderRadius.circular(10),

                    child: _campoHora(
                      'Fim',
                      _formatarHora(
                        _novaHoraFim,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),

      actions: [
        // =======================================================
        // CANCELAR
        // =======================================================

        TextButton(
          onPressed: _salvando
              ? null
              : () => Navigator.of(context).pop(false),

          child: const Text(
            'Cancelar',
          ),
        ),

        // =======================================================
        // REAGENDAR
        // =======================================================

        ElevatedButton(
          onPressed: _salvando
              ? null
              : _reagendar,

          child: _salvando
              ? const SizedBox(
                  width: 18,
                  height: 18,

                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : const Text(
                  'Reagendar',
                ),
        ),
      ],
    );
  }

  // ===========================================================
  // CAMPO DE HORA
  // ===========================================================

  Widget _campoHora(
    String titulo,
    String valor,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 12,
      ),

      decoration: BoxDecoration(
        color: AppCores.superficie,

        border: Border.all(
          color: AppCores.bordaEscura,
        ),

        borderRadius: BorderRadius.circular(10),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Text(
            titulo,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
            ),
          ),

          const SizedBox(height: 4),

          Text(
            valor,
            style: const TextStyle(
              color: AppCores.textoPrincipal,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
