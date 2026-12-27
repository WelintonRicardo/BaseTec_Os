import 'package:basetec_os/funcionalidades/autenticacao/sessao_unica/sessao_unica.dart';
import 'package:basetec_os/funcionalidades/equipe/sessao_trabalho_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:basetec_os/funcionalidades/cadastro/apresentacao/telas/cadastro_os/tela_cadastro_os.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../../../compartilhado/upgrade/upgrade_global.dart';
import '../../../../compartilhado/permissoes/permissoes_usuario.dart';
import '../../../painel_tecnicos/tela_painel_tecnicos.dart';
import '../../../equipe/tela_equipe.dart';

import '../../../../compartilhado/alerta/aviso_sonoro.dart';
import '../../../../compartilhado/alerta/push_notificacoes.dart';
import '../../../margem/apresentacao/tela_margem_os.dart';
import '../../../nfse/apresentacao/telas/tela_nfse.dart';
import '../../../orcamentos/apresentacao/telas/tela_orcamentos.dart';

import '../../../dashboard/apresentacao/telas/tela_configuracoes.dart';
import '../../../configuracoes/assinatura/dados/empresa_modelos.dart';
import '../../../configuracoes/assinatura/dados/empresa_repositorio.dart';

import '../../../financeiro/apresentacao/telas/tela_financeiro.dart';
import '../../../financeiro/apresentacao/telas/tela_fluxo_caixa.dart';
import '../../../financeiro/apresentacao/telas/tela_relatorios.dart';
import '../../../financeiro/apresentacao/telas/tela_configuracoes_financeiras.dart';

import '../../../../compartilhado/layouts/layout_erp.dart';

import '../../../financeiro/apresentacao/telas/tela_lancamentos.dart';
import '../../../financeiro/receitas/apresentacao/telas/tela_receitas.dart';
import '../../../financeiro/despesas/apresentacao/telas/tela_despesas.dart';
import '../../../financeiro/contas_recorrentes/apresentacao/telas/tela_contas_recorrentes.dart';

/// Ações da AppBar do administrativo: notificações e o menu do canto.
///
/// O menu reúne só o que a base usa no dia a dia. Cadastros, Central PDF,
/// dados da empresa, plano, ferramentas de rota e tema ficam em
/// Configurações; os filtros por status ficam nos cards do painel.
///
/// [onAtualizar] é opcional: sem ele, "Atualizar agora" não aparece.
List<Widget> buildAppBarActions(
  BuildContext context, {
  VoidCallback? onAtualizar,
}) {
  return [
    // =========================================================
    // UPGRADE (só aparece para o gestor)
    // =========================================================
    const BotaoUpgradeAppBar(),

    // =========================================================
    // NOTIFICAÇÕES
    // =========================================================
    IconButton(
      tooltip: 'Notificações',

      icon: const Icon(
        Icons.notifications_none_rounded,
        color: AppCores.textoBranco,
      ),

      onPressed: () {},
    ),

    // =========================================================
    // MENU
    // =========================================================
    MenuAdministrativo(onAtualizar: onAtualizar),

    const SizedBox(width: 10),
  ];
}

// =============================================================
// CENTRAL FINANCEIRA (aberta pelo menu e pelos orçamentos)
// =============================================================

Widget centralFinanceira() {
  return LayoutErp(
    paginas: [
      // DASHBOARD FINANCEIRO
      const TelaFinanceiro(),

      // LANÇAMENTOS
      const TelaLancamentos(),

      // RECEITAS
      const TelaReceitas(),

      // DESPESAS
      const TelaDespesas(),

      // CONTAS RECORRENTES
      const TelaContasRecorrentes(),

      // FLUXO CAIXA
      const TelaFluxoCaixa(),

      // RELATÓRIOS
      const TelaRelatorios(),

      // AUTOMAÇÃO
      const Center(
        child: Text(
          'Automação',
          style: TextStyle(color: AppCores.textoBranco),
        ),
      ),

      // CONFIGURAÇÕES
      const TelaConfiguracoesFinanceiras(),
    ],
  );
}

/// Leva a Central Financeira recém-aberta para a aba Relatórios.
void irParaRelatorios() {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!LayoutErp.irParaPagina(6)) {
      Future.delayed(
        const Duration(milliseconds: 350),
        () => LayoutErp.irParaPagina(6),
      );
    }
  });
}

// =============================================================
// MENU DO CANTO
// =============================================================

class MenuAdministrativo extends StatefulWidget {
  final VoidCallback? onAtualizar;

  const MenuAdministrativo({super.key, this.onAtualizar});

  @override
  State<MenuAdministrativo> createState() => _MenuAdministrativoState();
}

class _MenuAdministrativoState extends State<MenuAdministrativo> {
  final EmpresaRepositorio _repositorio = EmpresaRepositorio();

  String? _nomeEmpresa;
  InfoAssinatura? _assinatura;

  @override
  void initState() {
    super.initState();

    _carregarDadosDoMenu();
  }

  // Cada consulta é independente: se uma falhar, o menu continua
  // funcionando com o que conseguiu carregar.
  Future<void> _carregarDadosDoMenu() async {
    try {
      final empresa = await _repositorio.carregarEmpresa();

      final fantasia = empresa.texto('nome_fantasia');

      if (mounted) {
        setState(() {
          _nomeEmpresa = fantasia.isNotEmpty ? fantasia : empresa.texto('nome');
        });
      }
    } catch (e) {
      debugPrint('MENU: EMPRESA NÃO CARREGADA: $e');
    }

    try {
      final info = await _repositorio.obterAssinatura();

      if (mounted) setState(() => _assinatura = info);
    } catch (e) {
      debugPrint('MENU: ASSINATURA NÃO CARREGADA: $e');
    }
  }

  // ===================================================
  // AÇÕES
  // ===================================================

  void _snack(String texto) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(texto), backgroundColor: AppCores.cardEscuro),
    );
  }

  void _abrir(Widget tela) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => tela));
  }

  void _aoSelecionar(String valor) {
    switch (valor) {
      // ---------------- DIA A DIA ----------------
      case 'nova_os':
        AvisoSonoro.durante(
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TelaCadastroOS()),
          ),
        );
        break;

      case 'orcamentos':
        _abrir(const TelaOrcamentos());
        break;

      case 'aviso_sonoro':
        final ligar = !AvisoSonoro.ligado;
        AvisoSonoro.definirLigado(ligar);
        if (ligar) AvisoSonoro.ativar();
        _snack(ligar
            ? 'Aviso sonoro ligado.'
            : 'Aviso sonoro desligado.');
        break;

      case 'atualizar':
        widget.onAtualizar?.call();
        _snack('Atualizando os dados...');
        break;

      // ---------------- GESTÃO ----------------
      case 'margem_os':
        _abrir(const TelaMargemOs());
        break;

      case 'financeiro':
        _abrir(centralFinanceira());
        break;

      case 'nfse':
        _abrir(const TelaNfse());
        break;

      case 'painel_tecnicos':
        _abrir(const TelaPainelTecnicos());
        break;

      case 'equipe':
        _abrir(const TelaEquipe());
        break;

      case 'relatorio':
        // Abre a Central Financeira já na aba Relatórios.
        _abrir(centralFinanceira());
        irParaRelatorios();
        break;

      case 'config':
        _abrir(const TelaConfiguracoes());
        break;

      // ---------------- SAIR ----------------
      case 'sair':
        _confirmarSaida();
        break;
    }
  }

  // Antes, "Sair" só mostrava a mensagem "Saindo..." e a sessão
  // continuava ativa.
  Future<void> _confirmarSaida() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text(
          'Sair do BaseTec OS',
          style: TextStyle(color: AppCores.textoBranco),
        ),
        content: const Text(
          'Deseja encerrar a sessão neste dispositivo?',
          style: TextStyle(color: AppCores.textoSecundario),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    try {
      await SessaoTrabalhoService.instancia.encerrarSessao();
      await PushNotificacoes.cancelarDesteAparelho();
      AvisoSonoro.definirUsuario(null);
      await SessaoUnica.instancia.liberar();
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint('ERRO AO SAIR: $e');

      if (mounted) _snack('Não foi possível sair. Tente novamente.');

      return;
    }

    // O AuthGate leva para a tela de login; aqui só fechamos as telas
    // que estavam empilhadas por cima.
    if (mounted) {
      Navigator.of(context).popUntil((rota) => rota.isFirst);
    }
  }

  // ===================================================
  // SELO DO PLANO (item "Configurações", só para o gestor)
  // ===================================================

  ({String texto, Color cor})? _seloDoPlano() {
    final info = _assinatura;

    if (info == null || info.acessoIlimitado) return null;

    if (info.emTeste) {
      if (info.testeExpirado) {
        return (texto: 'Teste encerrado', cor: Colors.redAccent);
      }

      final dias = info.diasRestantesTeste ?? 0;

      return (
        texto: dias == 1 ? '1 dia de teste' : '$dias dias de teste',
        cor: info.testeAcabando ? Colors.orange : AppCores.primaria,
      );
    }

    if (info.status == 'inadimplente') {
      return (texto: 'Pagamento pendente', cor: Colors.redAccent);
    }

    return null;
  }

  // ===================================================
  // CONSTRUÇÃO DO MENU
  // ===================================================

  List<PopupMenuEntry<String>> _itens() {
    final _perm = PermissoesUsuario.instancia;
    final email = Supabase.instance.client.auth.currentUser?.email;
    final selo = _seloDoPlano();

    return <PopupMenuEntry<String>>[
      _EntradaPersonalizada(
        alturaEstimada: 96,
        child: _CabecalhoMenu(
          nomeEmpresa: _nomeEmpresa,
          email: email,
          assinatura: _assinatura,
        ),
      ),

      const PopupMenuDivider(height: 1),

      // ---------------- DIA A DIA ----------------
      _secao('Dia a dia'),

      _item(
        valor: 'nova_os',
        icone: Icons.add_task_rounded,
        titulo: 'Nova OS',
        cor: AppCores.primaria,
      ),

      if (_perm.pode('gerenciar_os'))
        _item(
          valor: 'orcamentos',
          icone: Icons.request_quote_rounded,
          titulo: 'Orçamentos',
          cor: AppCores.concluido,
        ),

      if (AvisoSonoro.suportado)
        _item(
          valor: 'aviso_sonoro',
          icone: AvisoSonoro.ligado
              ? Icons.notifications_active_rounded
              : Icons.notifications_off_rounded,
          titulo: 'Aviso sonoro de OS',
          cor: AvisoSonoro.ligado ? AppCores.concluido : AppCores.textoCinza,
          selo: AvisoSonoro.ligado ? 'ligado' : 'desligado',
        ),

      if (widget.onAtualizar != null)
        _item(
          valor: 'atualizar',
          icone: Icons.sync_rounded,
          titulo: 'Atualizar agora',
          cor: AppCores.emAndamento,
        ),

      // ---------------- GESTÃO ----------------
      _secao('Gestão'),

      if (_perm.podeFinanceiro)
      _item(
        valor: 'margem_os',
        icone: Icons.trending_up_rounded,
        titulo: 'Margem por OS',
        cor: AppCores.concluido,
      ),

      if (_perm.podeFinanceiro)
      _item(
        valor: 'financeiro',
        icone: Icons.account_balance_wallet_rounded,
        titulo: 'Central financeira',
        cor: AppCores.concluido,
      ),

      if (_perm.podeFinanceiro)
      _item(
        valor: 'nfse',
        icone: Icons.description_rounded,
        titulo: 'NFS-e (notas fiscais)',
        cor: AppCores.receita,
      ),

      _item(
        valor: 'painel_tecnicos',
        icone: Icons.query_stats_rounded,
        titulo: 'Painel do técnico / base',
        cor: AppCores.graficoAzul,
      ),

      if (_perm.ehGestor)
        _item(
          valor: 'equipe',
          icone: Icons.groups_2_rounded,
          titulo: 'Equipe e jornada',
          cor: AppCores.graficoLaranja,
        ),

      if (_perm.ehGestor)
        _item(
          valor: 'relatorio',
          icone: Icons.bar_chart_rounded,
          titulo: 'Relatórios',
          cor: AppCores.emAndamento,
        ),

      const PopupMenuDivider(height: 1),

      _item(
        valor: 'config',
        icone: Icons.settings_rounded,
        titulo: 'Configurações',
        cor: AppCores.textoSecundario,
        selo: _perm.ehGestor ? (selo?.texto ?? '') : '',
        corSelo: selo?.cor,
      ),

      _item(
        valor: 'sair',
        icone: Icons.logout_rounded,
        titulo: 'Sair',
        perigo: true,
      ),
    ];
  }

  PopupMenuEntry<String> _secao(String texto) {
    return _EntradaPersonalizada(
      alturaEstimada: 34,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
        child: Text(
          texto,
          style: const TextStyle(
            color: AppCores.textoCinza,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }

  PopupMenuItem<String> _item({
    required String valor,
    required IconData icone,
    required String titulo,
    Color? cor,
    String selo = '',
    Color? corSelo,
    bool perigo = false,
  }) {
    final corIcone = perigo ? Colors.redAccent : (cor ?? AppCores.primaria);
    final corDoSelo = corSelo ?? AppCores.textoSecundario;

    return PopupMenuItem<String>(
      value: valor,
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: corIcone.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icone, size: 18, color: corIcone),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              titulo,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: perigo ? Colors.redAccent : AppCores.textoBranco,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (selo.isNotEmpty) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: corDoSelo.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                selo,
                style: TextStyle(
                  color: corDoSelo,
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inicial = (_nomeEmpresa ?? '').trim().isEmpty
        ? null
        : _nomeEmpresa!.trim().substring(0, 1).toUpperCase();

    return Theme(
      data: Theme.of(context).copyWith(
        hoverColor: Colors.white.withValues(alpha: 0.05),
        highlightColor: Colors.white.withValues(alpha: 0.04),
        splashColor: AppCores.primaria.withValues(alpha: 0.10),
        dividerColor: AppCores.bordaEscura,
      ),
      child: PopupMenuButton<String>(
        tooltip: 'Menu',
        position: PopupMenuPosition.under,
        offset: const Offset(0, 8),
        color: AppCores.cardEscuro,
        elevation: 18,
        shadowColor: Colors.black,
        surfaceTintColor: Colors.transparent,
        constraints: const BoxConstraints(minWidth: 300, maxWidth: 330),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppCores.bordaEscura),
        ),
        onSelected: _aoSelecionar,
        itemBuilder: (_) => _itens(),
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppCores.primaria.withValues(alpha: 0.18),
            border: Border.all(
              color: AppCores.primaria.withValues(alpha: 0.55),
              width: 1.5,
            ),
          ),
          child: inicial == null
              ? const Icon(
                  Icons.menu_rounded,
                  size: 20,
                  color: AppCores.textoBranco,
                )
              : Text(
                  inicial,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
        ),
      ),
    );
  }
}

// =============================================================
// ENTRADA PERSONALIZADA (cabeçalho e títulos de seção)
// Não é um item clicável: só desenha o conteúdo dentro do menu.
// =============================================================

class _EntradaPersonalizada extends PopupMenuEntry<String> {
  final Widget child;
  final double alturaEstimada;

  const _EntradaPersonalizada({
    required this.child,
    required this.alturaEstimada,
  });

  @override
  double get height => alturaEstimada;

  @override
  bool represents(String? value) => false;

  @override
  State<_EntradaPersonalizada> createState() => _EntradaPersonalizadaState();
}

class _EntradaPersonalizadaState extends State<_EntradaPersonalizada> {
  @override
  Widget build(BuildContext context) => widget.child;
}

// =============================================================
// CABEÇALHO DO MENU
// =============================================================

class _CabecalhoMenu extends StatelessWidget {
  final String? nomeEmpresa;
  final String? email;
  final InfoAssinatura? assinatura;

  const _CabecalhoMenu({
    required this.nomeEmpresa,
    required this.email,
    required this.assinatura,
  });

  ({String texto, Color cor, IconData icone})? _chip() {
    final info = assinatura;

    if (info == null) return null;

    if (info.acessoIlimitado) {
      return (
        texto: 'Acesso ilimitado',
        cor: AppCores.primaria,
        icone: Icons.all_inclusive_rounded,
      );
    }

    if (info.emTeste) {
      if (info.testeExpirado) {
        return (
          texto: 'Teste encerrado',
          cor: Colors.redAccent,
          icone: Icons.timer_off_outlined,
        );
      }

      final dias = info.diasRestantesTeste ?? 0;

      return (
        texto: dias == 1
            ? 'Teste grátis: falta 1 dia'
            : 'Teste grátis: faltam $dias dias',
        cor: info.testeAcabando ? Colors.orange : AppCores.primaria,
        icone: Icons.card_giftcard_rounded,
      );
    }

    if (info.planoNome != null) {
      final problema = info.status == 'inadimplente' ||
          info.status == 'cancelada' ||
          info.status == 'expirada';

      return (
        texto: 'Plano ${info.planoNome}',
        cor: problema ? Colors.redAccent : AppCores.concluido,
        icone: Icons.workspace_premium_rounded,
      );
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final nome = (nomeEmpresa ?? '').trim().isEmpty
        ? 'Minha empresa'
        : nomeEmpresa!.trim();

    final chip = _chip();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppCores.primaria,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              nome.substring(0, 1).toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  nome,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (email != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    email!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 11.5,
                    ),
                  ),
                ],
                if (chip != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: chip.cor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: chip.cor.withValues(alpha: 0.40),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(chip.icone, size: 13, color: chip.cor),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            chip.texto,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: chip.cor,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}