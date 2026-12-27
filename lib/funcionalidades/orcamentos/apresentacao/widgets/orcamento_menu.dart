// lib/funcionalidades/orcamentos/apresentacao/widgets/orcamento_menu.dart
//
// Menu lateral dos orçamentos (fixo no computador, gaveta no celular).

import 'package:flutter/material.dart';

import '../../../../compartilhado/permissoes/permissoes_usuario.dart';
import '../../../adm/apresentacao/widgets/appbar_acoes.dart';
import '../../../configuracoes/apresentacao/telas/tela_minha_assinatura.dart';
import '../../../dashboard/apresentacao/telas/tela_configuracoes.dart';
import '../../../equipe/tela_equipe.dart';
import '../../../nfse/apresentacao/telas/tela_nfse.dart';
import '../../../painel_tecnicos/tela_painel_tecnicos.dart';
import 'orcamento_widgets.dart';

class OrcamentoMenu extends StatelessWidget {
  const OrcamentoMenu({
    super.key,
    required this.empresa,
    required this.plano,
    this.gaveta = false,
  });

  final String empresa;
  final String plano;
  final bool gaveta;

  void _abrir(BuildContext context, Widget tela) {
    final nav = Navigator.of(context);
    if (gaveta) nav.pop();
    nav.push(MaterialPageRoute<void>(builder: (_) => tela));
  }

  void _inicio(BuildContext context) {
    final nav = Navigator.of(context);
    if (gaveta) nav.pop();
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = PermissoesUsuario.instancia;

    return Material(
      color: OrcCores.menu,
      child: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 16, 14),
              child: Row(
                children: [
                  Icon(Icons.bolt_rounded, color: OrcCores.lima, size: 34),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: 'BaseTec ',
                        children: [
                          TextSpan(
                            text: 'OS',
                            style: TextStyle(color: OrcCores.lima),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: OrcCores.texto,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  _Item(
                    Icons.arrow_back_rounded,
                    'Voltar ao Início',
                    () => _inicio(context),
                  ),
                  const Divider(color: OrcCores.borda, height: 18),
                  _Item(
                    Icons.assignment_rounded,
                    'Ordens de Serviço',
                    () => _inicio(context),
                  ),
                  _Item(
                    Icons.request_quote_rounded,
                    'Orçamentos',
                    gaveta ? () => Navigator.of(context).pop() : () {},
                    ativo: true,
                  ),
                  _Item(
                    Icons.query_stats_rounded,
                    'Desempenho',
                    () => _abrir(context, const TelaPainelTecnicos()),
                  ),
                  if (p.podeFinanceiro) ...[
                    _Item(
                      Icons.account_balance_wallet_rounded,
                      'Financeiro',
                      () => _abrir(context, centralFinanceira()),
                    ),
                    _Item(
                      Icons.description_rounded,
                      'Notas fiscais',
                      () => _abrir(context, const TelaNfse()),
                    ),
                  ],
                  if (p.ehGestor) ...[
                    _Item(
                      Icons.groups_2_rounded,
                      'Equipe',
                      () => _abrir(context, const TelaEquipe()),
                    ),
                    _Item(Icons.bar_chart_rounded, 'Relatórios', () {
                      _abrir(context, centralFinanceira());
                      irParaRelatorios();
                    }),
                  ],
                  _Item(
                    Icons.settings_rounded,
                    'Configurações',
                    () => _abrir(context, const TelaConfiguracoes()),
                  ),
                ],
              ),
            ),
            if (p.ehGestor && plano.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _abrir(context, const TelaMinhaAssinatura()),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: OrcCores.verdeEscuro.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: OrcCores.verde.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.workspace_premium_rounded,
                              color: OrcCores.lima,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                plano,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: OrcCores.texto,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Ver assinatura →',
                          style: TextStyle(
                            color: OrcCores.lima,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  OrcAvatar(empresa),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.ehGestor ? 'Gestor' : 'Administrador',
                          style: const TextStyle(
                            color: OrcCores.texto,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          empresa,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: OrcCores.suave,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OrcAvatar extends StatelessWidget {
  const OrcAvatar(this.nome, {super.key});

  final String nome;

  @override
  Widget build(BuildContext context) {
    final n = nome.trim();
    return CircleAvatar(
      radius: 21,
      backgroundColor: OrcCores.verdeEscuro,
      child: Text(
        n.isEmpty ? 'B' : n.substring(0, 1).toUpperCase(),
        style: const TextStyle(
          color: OrcCores.lima,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.icone, this.texto, this.aoTocar, {this.ativo = false});

  final IconData icone;
  final String texto;
  final VoidCallback aoTocar;
  final bool ativo;

  @override
  Widget build(BuildContext context) {
    final cor = ativo ? const Color(0xFF04210A) : OrcCores.texto;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Ink(
        decoration: BoxDecoration(
          gradient: ativo ? OrcCores.botao : null,
          borderRadius: BorderRadius.circular(14),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: aoTocar,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Icon(icone, color: cor, size: 22),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    texto,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: cor,
                      fontSize: 15,
                      fontWeight: ativo ? FontWeight.w800 : FontWeight.w600,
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
