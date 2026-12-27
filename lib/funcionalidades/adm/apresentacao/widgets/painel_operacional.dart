// lib/funcionalidades/adm/apresentacao/widgets/painel_operacional.dart
//
// Peças do novo painel do administrativo: menu lateral (desktop), números do
// dia, cartão com título, bloco recolhível (celular) e ações rápidas.

import 'package:flutter/material.dart';

import '../../../../compartilhado/alerta/aviso_sonoro.dart';
import '../../../../compartilhado/permissoes/permissoes_usuario.dart';
import '../../../../compartilhado/tema_cores.dart';
import '../../../cadastro/apresentacao/telas/cadastro_os/tela_cadastro_os.dart';
import '../../../dashboard/apresentacao/telas/tela_configuracoes.dart';
import '../../../equipe/tela_equipe.dart';
import '../../../margem/apresentacao/tela_margem_os.dart';
import '../../../nfse/apresentacao/telas/tela_nfse.dart';
import '../../../orcamentos/apresentacao/telas/tela_orcamentos.dart';
import '../../../painel_tecnicos/tela_painel_tecnicos.dart';
import 'appbar_acoes.dart';

/// Roxo do painel (destaques e botão principal).
class PainelCores {
  const PainelCores._();

  static const Color lima = Color(0xFF7C3AED);
  static const Color limaEscuro = Color(0xFF1E1B4B);
  static const Color azul = Color(0xFF3B82F6);
  static const Color ambar = Color(0xFFF5A524);
  static const Color verde = Color(0xFF22C55E);
}

void _abrir(BuildContext context, Widget tela) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => tela));
}

// =====================================================================
// MENU LATERAL (só no desktop)
// =====================================================================

class MenuLateralAdmin extends StatelessWidget {
  const MenuLateralAdmin({super.key, required this.aoAtualizar});

  /// Recarrega os dados da tela.
  final VoidCallback aoAtualizar;

  @override
  Widget build(BuildContext context) {
    final perm = PermissoesUsuario.instancia;

    final itens = <_ItemMenu>[
      const _ItemMenu(Icons.home_rounded, 'Início', null, ativo: true),
      if (perm.pode('gerenciar_os'))
        _ItemMenu(Icons.request_quote_rounded, 'Orçamentos',
            () => _abrir(context, const TelaOrcamentos())),
      _ItemMenu(Icons.query_stats_rounded, 'Técnicos',
          () => _abrir(context, const TelaPainelTecnicos())),
      if (perm.ehGestor)
        _ItemMenu(Icons.groups_2_rounded, 'Equipe e jornada',
            () => _abrir(context, const TelaEquipe())),
      if (perm.podeFinanceiro)
        _ItemMenu(Icons.account_balance_wallet_rounded, 'Financeiro',
            () => _abrir(context, centralFinanceira())),
      if (perm.podeFinanceiro)
        _ItemMenu(Icons.trending_up_rounded, 'Margem por OS',
            () => _abrir(context, const TelaMargemOs())),
      if (perm.podeFinanceiro)
        _ItemMenu(Icons.description_rounded, 'NFS-e',
            () => _abrir(context, const TelaNfse())),
      if (perm.ehGestor)
        _ItemMenu(Icons.bar_chart_rounded, 'Relatórios', () {
          _abrir(context, centralFinanceira());
          irParaRelatorios();
        }),
      _ItemMenu(Icons.settings_rounded, 'Configurações',
          () => _abrir(context, const TelaConfiguracoes())),
    ];

    return Container(
      width: 220,
      decoration: const BoxDecoration(
        color: Color(0xFF08101F),
        border: Border(right: BorderSide(color: AppCores.bordaEscura)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 18, 18, 14),
              child: Row(
                children: [
                  Icon(Icons.settings_suggest_rounded,
                      color: PainelCores.lima, size: 30),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'BaseTec OS',
                      style: TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Material(
                color: PainelCores.lima,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => AvisoSonoro.durante(
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const TelaCadastroOS(),
                      ),
                    ),
                  ),
                  child: const SizedBox(
                    height: 48,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_rounded, color: Colors.white),
                        SizedBox(width: 6),
                        Text(
                          'Nova OS',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [for (final i in itens) _linha(i)],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
              child: _linha(
                _ItemMenu(Icons.sync_rounded, 'Atualizar', aoAtualizar),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _linha(_ItemMenu i) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: i.ativo ? PainelCores.lima : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: i.aoTocar,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(
                  i.icone,
                  size: 20,
                  color: i.ativo ? Colors.white : AppCores.textoSecundario,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    i.titulo,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: i.ativo ? Colors.white : AppCores.textoPrincipal,
                      fontWeight: i.ativo ? FontWeight.w800 : FontWeight.w500,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemMenu {
  const _ItemMenu(this.icone, this.titulo, this.aoTocar, {this.ativo = false});

  final IconData icone;
  final String titulo;
  final VoidCallback? aoTocar;
  final bool ativo;
}

// =====================================================================
// NÚMEROS DO DIA
// =====================================================================

class ResumoDoDia {
  const ResumoDoDia({
    this.total = 0,
    this.pendentes = 0,
    this.emCampo = 0,
    this.concluidas = 0,
  });

  final int total;
  final int pendentes;
  final int emCampo;
  final int concluidas;

  /// Conta as OS do dia (canceladas ficam de fora).
  static ResumoDoDia de(List<Map<String, dynamic>> lista, DateTime dia) {
    var total = 0, pend = 0, campo = 0, conc = 0;

    for (final os in lista) {
      final data =
          DateTime.tryParse('${os['janela_inicio_agendada'] ?? ''}')?.toLocal();
      if (data == null ||
          data.year != dia.year ||
          data.month != dia.month ||
          data.day != dia.day) {
        continue;
      }

      final s = '${os['status'] ?? 'pendente'}'
          .trim()
          .toLowerCase()
          .replaceAll(' ', '_');

      if (s.contains('cancel')) continue;
      total++;

      if (s == 'em_deslocamento' || s == 'em_execucao') {
        campo++;
      } else if (s.startsWith('conclu') || s.startsWith('finaliz')) {
        conc++;
      } else if (s == 'pendente' || s == 'garantia' || s == 'retorno') {
        pend++;
      }
    }

    return ResumoDoDia(
      total: total,
      pendentes: pend,
      emCampo: campo,
      concluidas: conc,
    );
  }
}

class KpisDoDia extends StatelessWidget {
  const KpisDoDia({
    super.key,
    required this.resumo,
    required this.totalMes,
    required this.atrasadas,
    this.ehHoje = true,
    this.aoTocarMes,
    this.aoTocarAtrasadas,
  });

  final ResumoDoDia resumo;
  final int totalMes;

  /// OS de dias anteriores que continuam abertas.
  final int atrasadas;

  /// Falso quando a pessoa escolheu outro dia no calendário.
  final bool ehHoje;

  final VoidCallback? aoTocarMes;
  final VoidCallback? aoTocarAtrasadas;

  @override
  Widget build(BuildContext context) {
    final cards = <Widget Function(double)>[
      (w) => _Kpi(
            largura: w,
            valor: '${resumo.total}',
            rotulo: ehHoje ? 'OS hoje' : 'OS no dia',
            icone: Icons.assignment_rounded,
            cor: PainelCores.azul,
          ),
      (w) => _Kpi(
            largura: w,
            valor: '${resumo.pendentes}',
            rotulo: ehHoje ? 'Pendentes hoje' : 'Pendentes no dia',
            icone: Icons.schedule_rounded,
            cor: PainelCores.ambar,
          ),
      (w) => _Kpi(
            largura: w,
            valor: '${resumo.emCampo}',
            rotulo: 'Em campo',
            icone: Icons.route_rounded,
            cor: const Color(0xFF38BDF8),
          ),
      (w) => _Kpi(
            largura: w,
            valor: '${resumo.concluidas}',
            rotulo: 'Concluídas',
            icone: Icons.check_circle_rounded,
            cor: PainelCores.verde,
          ),
      (w) => _Kpi(
            largura: w,
            valor: '$atrasadas',
            rotulo: 'Atrasadas',
            icone: Icons.warning_amber_rounded,
            cor: atrasadas > 0 ? AppCores.despesa : AppCores.textoSecundario,
            aoTocar: aoTocarAtrasadas,
          ),
      (w) => _Kpi(
            largura: w,
            valor: '$totalMes',
            rotulo: 'OS no mês',
            icone: Icons.calendar_month_rounded,
            cor: AppCores.textoSecundario,
            aoTocar: aoTocarMes,
          ),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        const espaco = 10.0;
        final disponivel = c.maxWidth;
        final colunas = disponivel >= 960 ? 6 : (disponivel >= 420 ? 3 : 2);
        final w = (disponivel - espaco * (colunas - 1)) / colunas;

        return Wrap(
          spacing: espaco,
          runSpacing: espaco,
          children: [for (final f in cards) f(w)],
        );
      },
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({
    required this.largura,
    required this.valor,
    required this.rotulo,
    required this.icone,
    required this.cor,
    this.aoTocar,
  });

  final double largura;
  final String valor;
  final String rotulo;
  final IconData icone;
  final Color cor;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: largura,
      child: Material(
        color: cor.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: aoTocar,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cor.withValues(alpha: .45)),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: cor.withValues(alpha: .18),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icone, color: cor, size: 21),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          valor,
                          style: const TextStyle(
                            color: AppCores.textoBranco,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            height: 1.05,
                          ),
                        ),
                      ),
                      // Encolhe um pouco em vez de cortar ("Concluíd...").
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          rotulo,
                          maxLines: 1,
                          style: const TextStyle(
                            color: AppCores.textoSecundario,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =====================================================================
// CARTÃO COM TÍTULO
// =====================================================================

class CartaoPainel extends StatelessWidget {
  const CartaoPainel({
    super.key,
    required this.titulo,
    required this.icone,
    required this.child,
    this.detalhe,
  });

  final String titulo;
  final IconData icone;
  final Widget child;

  /// Texto pequeno à direita do título (a data, por exemplo).
  final String? detalhe;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: PainelCores.lima.withValues(alpha: .18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, color: PainelCores.lima, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  titulo,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (detalhe != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: AppCores.bordaEscura),
                  ),
                  child: Text(
                    detalhe!,
                    style: const TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// Bloco que abre e fecha (usado para o calendário no celular).
class BlocoRecolhivel extends StatefulWidget {
  const BlocoRecolhivel({
    super.key,
    required this.titulo,
    required this.resumo,
    required this.icone,
    required this.child,
    this.abertoNoInicio = false,
  });

  final String titulo;
  final String resumo;
  final IconData icone;
  final Widget child;
  final bool abertoNoInicio;

  @override
  State<BlocoRecolhivel> createState() => _BlocoRecolhivelState();
}

class _BlocoRecolhivelState extends State<BlocoRecolhivel> {
  late bool _aberto = widget.abertoNoInicio;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _aberto = !_aberto),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border:
                    Border.all(color: PainelCores.lima.withValues(alpha: .18)),
              ),
              child: Row(
                children: [
                  Icon(widget.icone, color: PainelCores.lima),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.titulo,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  Text(
                    widget.resumo,
                    style: const TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    _aberto
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: AppCores.textoSecundario,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_aberto) ...[const SizedBox(height: 10), widget.child],
      ],
    );
  }
}
