import 'package:flutter/material.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../dados/margem_repositorio.dart';
import 'tela_custos_tecnico.dart';
import 'tela_margem_os.dart';

/// Cartão do painel do técnico: lucro que ele deu à base neste mês, com
/// atalhos para a margem de cada OS e para o cadastro de custos dele.
class CartaoMargemTecnico extends StatefulWidget {
  final String tecnicoId;
  final String nome;

  const CartaoMargemTecnico({
    super.key,
    required this.tecnicoId,
    required this.nome,
  });

  @override
  State<CartaoMargemTecnico> createState() => _CartaoMargemTecnicoState();
}

class _CartaoMargemTecnicoState extends State<CartaoMargemTecnico> {
  ResumoMargem? _resumo;
  bool _carregando = true;
  bool _falhou = false;
  String _erro = '';

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final hoje = DateUtils.dateOnly(DateTime.now());
      final l = await MargemRepositorio.buscar(
        DateTime(hoje.year, hoje.month, 1),
        hoje,
        tecnicoId: widget.tecnicoId,
      );
      if (!mounted) return;
      setState(() {
        _resumo = ResumoMargem.de(l);
        _carregando = false;
        _falhou = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _falhou = true;
        _erro = MargemRepositorio.erro(e);
      });
    }
  }

  Future<void> _abrir(Widget tela) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => tela));
    if (mounted) _carregar();
  }

  @override
  Widget build(BuildContext context) {
    final r = _resumo;

    Widget corpo;
    if (_carregando) {
      corpo = const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    } else if (_falhou || r == null) {
      corpo = Text(_erro,
          style: const TextStyle(
              color: AppCores.textoSecundario, fontSize: 12.5, height: 1.4));
    } else if (r.quantidade == 0) {
      corpo = const Text(
        'Nenhuma OS concluída por este técnico neste mês.',
        style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
      );
    } else {
      final cor = r.semCustos
          ? AppCores.alerta
          : r.lucro < 0
          ? Colors.redAccent
          : (r.margem != null && r.margem! < MargemFaixas.baixa
              ? AppCores.alerta
              : AppCores.concluido);

      Widget numero(String t, String v, Color c) => Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t,
                    style: const TextStyle(
                        color: AppCores.textoCinza, fontSize: 11.5)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(v,
                      style: TextStyle(
                          color: c, fontSize: 16, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          );

      corpo = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            numero('Receita', moedaMargem(r.receita), AppCores.textoPrincipal),
            numero('Custos', r.semCustos ? 'Não informados' : moedaMargem(r.custo),
                AppCores.alerta),
            numero('Lucro', r.semCustos ? '--' : moedaMargem(r.lucro), cor),
          ]),
          const SizedBox(height: 8),
          Text(
            '${r.quantidade} OS concluídas'
            '${r.semCustos ? ' · informe os custos para ver o lucro' : r.margem == null ? '' : ' · margem ${r.margem!.toStringAsFixed(0)}%'}'
            '${r.prejuizo > 0 ? ' · ${r.prejuizo} com prejuízo' : ''}',
            style: TextStyle(color: cor, fontSize: 12.5),
          ),
        ],
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(children: [
            Icon(Icons.trending_up_rounded, size: 19, color: AppCores.primaria),
            SizedBox(width: 8),
            Expanded(
              child: Text('Resultado do mês',
                  style: TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 15,
                      fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 12),
          corpo,
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, children: [
            ElevatedButton.icon(
              onPressed: () => _abrir(TelaMargemOs(
                tecnicoId: widget.tecnicoId,
                tecnicoNome: widget.nome,
              )),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppCores.primaria,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.insights_rounded, size: 18),
              label: const Text('Margem por OS'),
            ),
            OutlinedButton.icon(
              onPressed: () => _abrir(TelaCustosTecnico(
                tecnicoId: widget.tecnicoId,
                nome: widget.nome,
              )),
              icon: const Icon(Icons.payments_outlined, size: 18),
              label: const Text('Custos do técnico'),
            ),
          ]),
        ],
      ),
    );
  }
}
