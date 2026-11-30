
import 'package:flutter/material.dart';

import '../../aplicacao/despesas_controller.dart';
import '../widgets/filtros_despesas.dart';
import '../widgets/resumo_despesas.dart';
import '../widgets/tabela_despesas.dart';

class TelaDespesas extends StatefulWidget {
  const TelaDespesas({super.key});

  @override
  State<TelaDespesas> createState() => _TelaDespesasState();
}

class _TelaDespesasState extends State<TelaDespesas> {
  late final DespesasController _controller;

  @override
  void initState() {
    super.initState();

    _controller = DespesasController();
    _controller.carregarDespesas();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _construirCabecalho(),
              const SizedBox(height: 24),

              FiltrosDespesas(
                controller: _controller,
              ),

              const SizedBox(height: 20),

              if (_controller.carregando)
                _construirCarregamento()
              else if (_controller.erro != null)
                _construirErro()
              else ...[
                ResumoDespesas(
                  controller: _controller,
                ),
                const SizedBox(height: 20),
                TabelaDespesas(
                  controller: _controller,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _construirCabecalho() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Despesas',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'Acompanhe e controle os gastos da sua equipe técnica.',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).textTheme.bodySmall?.color,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Atualizar despesas',
          onPressed: _controller.carregando
              ? null
              : () => _controller.carregarDespesas(),
          icon: const Icon(Icons.refresh),
        ),
      ],
    );
  }

  Widget _construirCarregamento() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 70),
      child: Center(
        child: Column(
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Carregando despesas...'),
          ],
        ),
      ),
    );
  }

  Widget _construirErro() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.error.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        children: [
          Icon(
            Icons.error_outline,
            size: 36,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 12),
          const Text(
            'Não foi possível carregar as despesas.',
            style: TextStyle(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _controller.erro!,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () => _controller.carregarDespesas(),
            icon: const Icon(Icons.refresh),
            label: const Text('Tentar novamente'),
          ),
        ],
      ),
    );
  }
}
