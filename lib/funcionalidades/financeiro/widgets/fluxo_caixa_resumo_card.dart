import 'package:flutter/material.dart';

import '../../../compartilhado/layouts/layout_erp.dart';
import '../../../compartilhado/tema_cores.dart';
import '../aplicacao/fluxo_caixa_dados.dart';
import '../apresentacao/telas/tela_fluxo_caixa.dart';
import 'fluxo_caixa_graficos.dart';

/// Posição da aba "Fluxo de Caixa" no menu da Central Financeira.
const int paginaFluxoCaixa = 5;

/// Versão compacta do fluxo de caixa para o dashboard financeiro:
/// últimos 6 meses + atalho para a aba completa.
class FluxoCaixaResumoCard extends StatefulWidget {
  /// Muda a cada recarga do dashboard para atualizar o gráfico.
  final int versao;
  final double altura;

  const FluxoCaixaResumoCard({
    super.key,
    this.versao = 0,
    this.altura = 280,
  });

  @override
  State<FluxoCaixaResumoCard> createState() => _FluxoCaixaResumoCardState();
}

class _FluxoCaixaResumoCardState extends State<FluxoCaixaResumoCard> {
  ResumoFluxo? _resumo;
  bool _carregando = true;
  bool _erro = false;

  @override
  void initState() {
    super.initState();

    _carregar();
  }

  @override
  void didUpdateWidget(covariant FluxoCaixaResumoCard antigo) {
    super.didUpdateWidget(antigo);

    if (antigo.versao != widget.versao) _carregar();
  }

  Future<void> _carregar() async {
    try {
      final r = await FluxoCaixaDados.carregar(PeriodoFluxo.seisMeses);

      if (!mounted) return;

      setState(() {
        _resumo = r;
        _carregando = false;
        _erro = false;
      });
    } catch (e) {
      debugPrint('Erro no resumo do fluxo de caixa: $e');

      if (!mounted) return;

      setState(() {
        _carregando = false;
        _erro = true;
      });
    }
  }

  void _abrirCompleto() {
    // Dentro da Central Financeira, troca de aba; fora dela, abre a tela.
    if (LayoutErp.irParaPagina(paginaFluxoCaixa)) return;

    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const TelaFluxoCaixa()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _resumo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (r != null)
          Wrap(
            spacing: 22,
            runSpacing: 8,
            children: [
              _total('Entradas', r.totalEntradas, AppCores.receita),
              _total('Saídas', r.totalSaidas, AppCores.despesa),
              _total(
                'Saldo',
                r.saldo,
                r.saldo >= 0 ? AppCores.graficoAzul : AppCores.despesa,
              ),
            ],
          ),

        const SizedBox(height: 12),

        const LegendaFluxo(),

        const SizedBox(height: 14),

        SizedBox(
          height: widget.altura,
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : _erro || r == null
                  ? const Center(
                      child: Text(
                        'Não foi possível carregar o fluxo de caixa.',
                        style: TextStyle(color: AppCores.textoSecundario),
                      ),
                    )
                  : r.semMovimento
                      ? const Center(
                          child: Text(
                            'Sem lançamentos nos últimos 6 meses.',
                            style: TextStyle(color: AppCores.textoSecundario),
                          ),
                        )
                      : GraficoEntradasSaidas(
                          pontos: r.pontos,
                          altura: widget.altura,
                        ),
        ),

        const SizedBox(height: 14),

        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _abrirCompleto,
            icon: const Icon(Icons.open_in_full_rounded, size: 18),
            label: const Text('Ver fluxo de caixa completo'),
          ),
        ),
      ],
    );
  }

  Widget _total(String titulo, double valor, Color cor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$titulo (6 meses)',
          style: const TextStyle(
            color: AppCores.textoSecundario,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          moedaBR(valor),
          style: TextStyle(
            color: cor,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
