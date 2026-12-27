import 'dart:async';
import 'package:flutter/material.dart';
import 'package:basetec_os/compartilhado/permissoes/permissoes_usuario.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../dados/margem_repositorio.dart';
import 'tela_margem_os.dart';

/// Atalho no painel do gestor: mostra o lucro do mês e abre a Margem por OS.
class AtalhoMargemOs extends StatefulWidget {
  const AtalhoMargemOs({super.key});

  @override
  State<AtalhoMargemOs> createState() => _AtalhoMargemOsState();
}

class _AtalhoMargemOsState extends State<AtalhoMargemOs> {
  ResumoMargem? _resumo;
  bool _falhou = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _carregar();
    _timer = Timer.periodic(const Duration(minutes: 3), (_) => _carregar());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _carregar() async {
    if (!PermissoesUsuario.instancia.podeFinanceiro) return;

    try {
      final hoje = DateUtils.dateOnly(DateTime.now());
      final l = await MargemRepositorio.buscar(
        DateTime(hoje.year, hoje.month, 1),
        hoje,
      );
      if (!mounted) return;
      setState(() {
        _resumo = ResumoMargem.de(l);
        _falhou = false;
      });
    } catch (_) {
      if (mounted) setState(() => _falhou = true);
    }
  }

  Future<void> _abrir() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const TelaMargemOs()),
    );
    if (mounted) _carregar();
  }

  @override
  Widget build(BuildContext context) {
    if (!PermissoesUsuario.instancia.podeFinanceiro) {
      return const SizedBox.shrink();
    }

    final r = _resumo;
    final temDados = r != null && r.quantidade > 0;

    final Color cor = !temDados
        ? AppCores.primaria
        : (r.lucro < 0
            ? Colors.redAccent
            : (r.margem != null && r.margem! < MargemFaixas.baixa
                ? AppCores.alerta
                : AppCores.concluido));

    final String subtitulo = _falhou || r == null
        ? 'Veja quanto cada atendimento deixou de lucro'
        : (!temDados
            ? 'Veja quanto cada atendimento deixou de lucro'
            : 'Lucro do mês: ${moedaMargem(r.lucro)}'
                '${r.margem == null ? '' : ' · margem ${r.margem!.toStringAsFixed(0)}%'}'
                '${r.prejuizo > 0 ? ' · ${r.prejuizo} com prejuízo' : ''}');

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cor.withValues(alpha: 0.40)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _abrir,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: cor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(Icons.trending_up_rounded, color: cor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Margem por OS',
                        style: TextStyle(
                          color: AppCores.textoPrincipal,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitulo,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: cor, fontSize: 12),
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
  }
}
