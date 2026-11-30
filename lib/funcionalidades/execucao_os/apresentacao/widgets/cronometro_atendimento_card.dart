
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../controle/services/cronometro_atendimento_service.dart';

class CronometroAtendimentoCard extends StatefulWidget {
  final CronometroAtendimentoService service;

  const CronometroAtendimentoCard({
    super.key,
    required this.service,
  });

  @override
  State<CronometroAtendimentoCard> createState() =>
      _CronometroAtendimentoCardState();
}

class _CronometroAtendimentoCardState
    extends State<CronometroAtendimentoCard>
    with WidgetsBindingObserver {
  Timer? _timer;

  bool _dialogAberto = false;
  String _ultimoAlerta = '';

  CronometroAtendimentoService get service => widget.service;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);
    service.addListener(_atualizarTela);

    _inicializar();
  }

  Future<void> _inicializar() async {
    await service.inicializar();

    if (!mounted) return;

    _verificarAlertas();

    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        if (!mounted) return;

        service.atualizarEstado();
        _verificarAlertas();
      },
    );
  }

  void _atualizarTela() {
    if (mounted) {
      setState(() {});
    }
  }

  // =========================================================
  // ALERTAS
  // =========================================================

  void _verificarAlertas() {
    if (!mounted || _dialogAberto) return;

    final estado = service.estado;

    if (estado == 'prazo_inicial_excedido' &&
        _ultimoAlerta != estado) {
      _ultimoAlerta = estado;
      _emitirAlerta();
      _mostrarAlertaPrazo();
    }

    if (estado == 'previsao_pendente' &&
        _ultimoAlerta != estado) {
      _ultimoAlerta = estado;
      _emitirAlerta();
      _mostrarAlertaPrevisao();
    }
  }

  void _emitirAlerta() {
    SystemSound.play(SystemSoundType.alert);
  }

  Future<void> _mostrarAlertaPrazo() async {
    if (!mounted || _dialogAberto) return;

    _dialogAberto = true;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          title: const Text('Tempo de atendimento excedido'),
          content: const Text(
            'O tempo previsto para este atendimento terminou. '
            'Se precisar de mais tempo, solicite uma prorrogação '
            'de 10 minutos.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fechar'),
            ),
          ],
        );
      },
    );

    _dialogAberto = false;
  }

  Future<void> _mostrarAlertaPrevisao() async {
    if (!mounted || _dialogAberto) return;

    _dialogAberto = true;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          title: const Text('Informe a previsão de conclusão'),
          content: const Text(
            'Os 10 minutos adicionais terminaram. '
            'Informe quantos minutos ainda serão necessários '
            'para concluir o atendimento.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Informar depois'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(context);
                _abrirFormularioPrevisao();
              },
              child: const Text('Informar previsão'),
            ),
          ],
        );
      },
    );

    _dialogAberto = false;
  }

  // =========================================================
  // PRORROGAÇÃO
  // =========================================================

  Future<void> _solicitarProrrogacao() async {
    final sucesso = await service.solicitarProrrogacao();

    if (!mounted) return;

    if (sucesso) {
      setState(() {
        _ultimoAlerta = '';
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Prorrogação de 10 minutos iniciada.'),
        ),
      );
    }
  }

  // =========================================================
  // PREVISÃO DE CONCLUSÃO
  // =========================================================

  Future<void> _abrirFormularioPrevisao() async {
    final controller = TextEditingController();

    final minutos = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          title: const Text('Previsão de conclusão'),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Minutos necessários',
              hintText: 'Ex.: 20',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final valor = int.tryParse(controller.text.trim());

                if (valor != null && valor > 0) {
                  Navigator.pop(context, valor);
                }
              },
              child: const Text('Salvar previsão'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (minutos == null || !mounted) return;

    final sucesso =
        await service.registrarPrevisaoConclusao(minutos);

    if (!mounted) return;

    if (sucesso) {
      setState(() {
        _ultimoAlerta = '';
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Previsão registrada: $minutos minutos.',
          ),
        ),
      );
    }
  }

  // =========================================================
  // CICLO DE VIDA
  // =========================================================

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      service.atualizarEstado();
      _verificarAlertas();
    }
  }

  // =========================================================
  // APRESENTAÇÃO
  // =========================================================

  Color _corEstado() {
    switch (service.estado) {
      case 'aguardando_inicio':
        return Colors.blue;

      case 'dentro_prazo':
        return Colors.green;

      case 'dentro_prorrogacao':
        return Colors.orange;

      case 'prazo_inicial_excedido':
      case 'previsao_pendente':
        return Colors.red;

      case 'previsao_registrada':
        return Colors.orange;

      case 'finalizado':
        return Colors.grey;

      default:
        return Colors.blueGrey;
    }
  }

  String _tituloEstado() {
    switch (service.estado) {
      case 'aguardando_inicio':
        return 'AGUARDANDO INÍCIO';

      case 'dentro_prazo':
        return 'ATENDIMENTO EM ANDAMENTO';

      case 'dentro_prorrogacao':
        return 'PRORROGAÇÃO EM ANDAMENTO';

      case 'prazo_inicial_excedido':
        return 'PRAZO EXCEDIDO';

      case 'previsao_pendente':
        return 'PREVISÃO NECESSÁRIA';

      case 'previsao_registrada':
        return 'PREVISÃO DE CONCLUSÃO REGISTRADA';

      case 'finalizado':
        return 'ATENDIMENTO FINALIZADO';

      default:
        return 'CARREGANDO CRONÔMETRO';
    }
  }

  @override
  Widget build(BuildContext context) {
    final cor = _corEstado();

    final aguardando =
        service.estado == 'aguardando_inicio';

    final encerrado = service.estado == 'finalizado';

    final tempo = aguardando
        ? service.inicioCronometro?.difference(DateTime.now()) ??
            Duration.zero
        : service.tempoRestante;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: cor.withValues(alpha: 0.8),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.timer,
                color: cor,
                size: 26,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'TEMPO DE ATENDIMENTO',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          Text(
            _tituloEstado(),
            style: TextStyle(
              color: cor,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),

          const SizedBox(height: 8),

          Center(
            child: Text(
              service.formatarDuracao(tempo),
              style: TextStyle(
                color: cor,
                fontSize: 42,
                fontWeight: FontWeight.bold,
                fontFeatures: const [
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          Text(
            'Tempo previsto: ${service.duracaoInicialMinutos} minutos',
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 13,
            ),
          ),

          if (service.prorrogacoes > 0)
            const Padding(
              padding: EdgeInsets.only(top: 5),
              child: Text(
                'Prorrogação utilizada: 10 minutos',
                style: TextStyle(
                  color: Colors.orange,
                  fontSize: 13,
                ),
              ),
            ),

          if (service.previsaoConclusaoMinutos != null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                'Previsão adicional: '
                '${service.previsaoConclusaoMinutos} minutos',
                style: const TextStyle(
                  color: Colors.orange,
                  fontSize: 13,
                ),
              ),
            ),

          if (!encerrado &&
              service.estado == 'prazo_inicial_excedido') ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _solicitarProrrogacao,
                icon: const Icon(Icons.add_alarm),
                label: const Text('Solicitar mais 10 minutos'),
              ),
            ),
          ],

          if (!encerrado &&
              service.estado == 'previsao_pendente') ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _abrirFormularioPrevisao,
                icon: const Icon(Icons.schedule),
                label: const Text('Informar previsão de conclusão'),
              ),
            ),
          ],

          if (encerrado)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'Cronômetro encerrado.',
                style: TextStyle(
                  color: AppCores.textoBranco,
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();

    service.removeListener(_atualizarTela);

    WidgetsBinding.instance.removeObserver(this);

    super.dispose();
  }
}
