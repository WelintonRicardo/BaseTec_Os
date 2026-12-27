import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../widgets/cabecalho_configuracoes_widget.dart';
import '../widgets/menu_configuracoes_widget.dart';
import '../widgets/card_config_grande.dart';
import '../../dados/status_configuracao_repositorio.dart';
import '../../assinatura/dados/empresa_modelos.dart';
import '../../assinatura/dados/empresa_repositorio.dart';
import 'tela_dados_empresa.dart';
import 'tela_identidade_visual.dart';
import 'tela_horario_funcionamento.dart';
import 'tela_regras_os.dart';
import 'tela_prazos_servicos.dart';
import 'tela_status_personalizados.dart';
import 'tela_equipamentos_servicos.dart';
import 'tela_planejamento_rotas.dart';
import 'tela_deslocamentos.dart';
import 'tela_rastreamento_gps.dart';
import 'tela_informacoes_comerciais.dart';
import 'tela_painel_empresas.dart';
import 'tela_minha_assinatura.dart';
import 'tela_tecnico_adicional.dart';
import 'tela_categorias_financeiras.dart';
import 'tela_formas_pagamento.dart';
import '../../../financeiro/apresentacao/telas/tela_configuracoes_financeiras.dart';
import 'tela_alertas_sistema.dart';
import 'tela_avisos_sonoros.dart';
import 'tela_usuarios_acessos.dart';
import 'tela_permissoes.dart';
import 'tela_seguranca.dart';
import 'tela_historico_atividades.dart';
import '../../../../compartilhado/permissoes/permissoes_usuario.dart';
import '../../../../compartilhado/pdf/apresentacao/tela_central_pdf.dart';
import '../../../../compartilhado/tema/theme_controller.dart';
import '../../../rota/apresentacao/tela_comparar_rotas.dart';
import '../../../rota/apresentacao/tela_localizar_enderecos.dart';
import '../../../tecnico/apresentacao/telas/tela_cadastro_tecnico.dart';
import '../../../tecnico/dados/servicos/tecnico_controller.dart';
import '../../../tutorial/apresentacao/tutorial_primeiros_passos.dart';

class TelaConfiguracoes extends StatefulWidget {
  const TelaConfiguracoes({super.key});

  @override
  State<TelaConfiguracoes> createState() => _TelaConfiguracoesState();
}

class _TelaConfiguracoesState extends State<TelaConfiguracoes> {
  int _categoriaSelecionada = 0;

  // Definido pelo banco. Só a administradora da plataforma
  // (Hidroelétrica360) vê o "Painel das empresas".
  bool _ehAdminPlataforma = false;

  late List<_CategoriaConfiguracao> _categorias;

  InfoAssinatura? _assinatura;

  // Situação (Configurado / Pendente / Opcional) de cada opção, lida do banco.
  Map<String, SituacaoConfig> _situacoes = {};
  final StatusConfiguracaoRepositorio _statusRepo =
      StatusConfiguracaoRepositorio();

  final TextEditingController _buscaController = TextEditingController();
  String _busca = '';

  // Só o gestor vê o plano e o botão de upgrade.
  bool get _mostrarPlano =>
      !PermissoesUsuario.instancia.ehAdministrador;

  @override
  void initState() {
    super.initState();

    _categorias = _montarCategorias();

    _verificarAdminPlataforma();
    _carregarAssinatura();
    _carregarSituacoes();
  }

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  Future<void> _carregarSituacoes() async {
    try {
      final r = await _statusRepo.carregar();

      if (!mounted) return;

      setState(() => _situacoes = r);
    } catch (_) {
      // Sem a situação, os cartões apenas aparecem sem selo.
    }
  }

  SituacaoConfig? _situacaoDe(_OpcaoConfiguracao o) =>
      o.id == null ? null : _situacoes[o.id];

  /// Categorias que ainda têm alguma configuração essencial pendente.
  Set<int> get _categoriasComPendencia {
    final r = <int>{};

    for (var i = 0; i < _categorias.length; i++) {
      final temPendente = _categorias[i].opcoes.any(
        (o) => o.essencial && _situacaoDe(o) == SituacaoConfig.pendente,
      );

      if (temPendente) r.add(i);
    }

    return r;
  }

  Future<void> _carregarAssinatura() async {
    if (!_mostrarPlano) return;

    try {
      final info = await EmpresaRepositorio().obterAssinatura();

      if (!mounted) return;

      setState(() => _assinatura = info);
    } catch (_) {
      // Sem a assinatura, o botão de upgrade continua disponível.
    }
  }

  void _abrirAssinatura() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const TelaMinhaAssinatura()),
    );
  }

  bool get _semUpgrade => _assinatura?.acessoIlimitado == true;

  /// Botão de upgrade em destaque (cabeçalho).
  Widget? _botaoUpgrade({required bool compacto}) {
    if (!_mostrarPlano || _semUpgrade) return null;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppCores.primaria, AppCores.secundaria],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppCores.primaria.withValues(alpha: 0.45),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _abrirAssinatura,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compacto ? 12 : 18,
              vertical: 11,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.rocket_launch_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  compacto ? 'Upgrade' : 'Fazer upgrade',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Cartão do plano atual com o botão de upgrade.
  Widget? _cartaoPlano() {
    if (!_mostrarPlano) return null;

    final info = _assinatura;

    final nome = info?.planoNome ?? 'Seu plano';

    String situacao;

    if (info == null) {
      situacao = 'Gerencie sua assinatura';
    } else if (info.acessoIlimitado) {
      situacao = 'Acesso ilimitado';
    } else if (info.emTeste && info.diasRestantesTeste != null) {
      final d = info.diasRestantesTeste!;
      situacao = d == 1
          ? 'Teste grátis: 1 dia restante'
          : 'Teste grátis: $d dias restantes';
    } else {
      situacao = info.statusTexto;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF2B2486),
            const Color(0xFF3D1F8A),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppCores.primaria.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.workspace_premium_rounded,
                color: AppCores.alerta,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  nome,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            situacao,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: _semUpgrade
                ? OutlinedButton(
                    onPressed: _abrirAssinatura,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Ver assinatura'),
                        SizedBox(width: 8),
                        Icon(Icons.arrow_forward_rounded, size: 18),
                      ],
                    ),
                  )
                : _botaoUpgradeLargo(),
          ),
        ],
      ),
    );
  }

  Widget _botaoUpgradeLargo() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppCores.primaria, AppCores.secundaria],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _abrirAssinatura,
          borderRadius: BorderRadius.circular(12),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 11),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.rocket_launch_rounded,
                  color: Colors.white,
                  size: 17,
                ),
                SizedBox(width: 8),
                Text(
                  'Fazer upgrade',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _verificarAdminPlataforma() async {
    final admin = await EmpresaRepositorio().ehAdminPlataforma();

    if (!mounted || !admin) return;

    setState(() {
      _ehAdminPlataforma = true;
      _categorias = _montarCategorias();
    });
  }

  // Para ligar uma opção a uma tela, informe o parâmetro `destino`.
  // Opções sem `destino` mostram o aviso de "em breve".
  // Opções com `acao` agem na hora, sem abrir tela.
  List<_CategoriaConfiguracao> _montarCategorias() {
    final perm = PermissoesUsuario.instancia;
    final modoEscuro = context.read<ThemeController>().isDark;

    final todas = [
    _CategoriaConfiguracao(
      titulo: 'Empresa',
      descricao: 'Dados cadastrais e identidade visual da empresa.',
      icone: Icons.business_rounded,
      opcoes: [
        _OpcaoConfiguracao(
          id: 'dados_empresa',
          essencial: true,
          titulo: 'Dados da empresa',
          descricao: 'Nome, CNPJ, endereço e contatos.',
          icone: Icons.apartment_rounded,
          destino: (_) => const TelaDadosEmpresa(),
        ),
        _OpcaoConfiguracao(
          id: 'identidade',
          essencial: true,
          titulo: 'Identidade visual',
          descricao: 'Logotipo e personalização visual.',
          icone: Icons.palette_outlined,
          destino: (_) => const TelaIdentidadeVisual(),
        ),
        _OpcaoConfiguracao(
          id: 'comerciais',
          essencial: true,
          titulo: 'Informações comerciais',
          descricao: 'Dados utilizados em documentos e atendimentos.',
          icone: Icons.badge_outlined,
          destino: (_) => const TelaInformacoesComerciais(),
        ),
      ],
    ),
    _CategoriaConfiguracao(
      titulo: 'Operação',
      descricao: 'Regras de funcionamento e atendimento.',
      icone: Icons.assignment_rounded,
      opcoes: [
        _OpcaoConfiguracao(
          id: 'horario',
          essencial: true,
          titulo: 'Horário de funcionamento',
          descricao: 'Defina os horários de trabalho da empresa.',
          icone: Icons.schedule_rounded,
          destino: (_) => const TelaHorarioFuncionamento(),
        ),
        _OpcaoConfiguracao(
          id: 'regras_os',
          titulo: 'Regras das OS',
          descricao: 'Configure regras e comportamentos das ordens.',
          icone: Icons.fact_check_outlined,
          destino: (_) => const TelaRegrasOS(),
        ),
        _OpcaoConfiguracao(
          id: 'prazos',
          essencial: true,
          titulo: 'Prazos e serviços',
          descricao: 'Defina tempos padrão para cada tipo de serviço.',
          icone: Icons.timer_outlined,
          destino: (_) => const TelaPrazosServicos(),
        ),
        _OpcaoConfiguracao(
          id: 'status_os',
          titulo: 'Status personalizados',
          descricao: 'Gerencie os status utilizados nas ordens.',
          icone: Icons.list_alt_rounded,
          destino: (_) => const TelaStatusPersonalizados(),
        ),
        _OpcaoConfiguracao(
          id: 'equipamentos',
          essencial: true,
          titulo: 'Equipamentos e serviços',
          descricao: 'Monte a lista de opções da nova OS.',
          icone: Icons.handyman_outlined,
          destino: (_) => const TelaEquipamentosServicos(),
        ),
      ],
    ),
    _CategoriaConfiguracao(
      titulo: 'Rotas',
      descricao: 'Planejamento, deslocamento e rastreamento.',
      icone: Icons.route_rounded,
      opcoes: [
        _OpcaoConfiguracao(
          id: 'rotas',
          titulo: 'Planejamento de rotas',
          descricao: 'Parâmetros utilizados na organização das visitas.',
          icone: Icons.alt_route_rounded,
          destino: (_) => const TelaPlanejamentoRotas(),
        ),
        _OpcaoConfiguracao(
          titulo: 'Deslocamentos',
          descricao: 'Regras de início e encerramento dos deslocamentos.',
          icone: Icons.directions_car_outlined,
          destino: (_) => const TelaDeslocamentos(),
        ),
        _OpcaoConfiguracao(
          titulo: 'Rastreamento GPS',
          descricao: 'Preferências de localização e acompanhamento.',
          icone: Icons.gps_fixed_rounded,
          destino: (_) => const TelaRastreamentoGps(),
        ),
        if (perm.ehGestor) ...[
          _OpcaoConfiguracao(
            titulo: 'Localizar endereços das OS',
            descricao: 'Encontre no mapa as OS que estão sem localização.',
            icone: Icons.pin_drop_rounded,
            destino: (_) => const TelaLocalizarEnderecos(),
          ),
          _OpcaoConfiguracao(
            titulo: 'Comparar rotas (teste)',
            descricao: 'Compare a rota atual com a do motor novo.',
            icone: Icons.compare_arrows_rounded,
            destino: (_) => const TelaCompararRotas(),
          ),
        ],
      ],
    ),
    _CategoriaConfiguracao(
      titulo: 'Financeiro',
      descricao: 'Parâmetros e preferências financeiras.',
      icone: Icons.account_balance_wallet_rounded,
      opcoes: [
        _OpcaoConfiguracao(
          titulo: 'Planos e assinatura',
          descricao: 'Consulte os planos, limites e valores da assinatura.',
          icone: Icons.workspace_premium_rounded,
          destino: (_) => const TelaMinhaAssinatura(),
        ),
        _OpcaoConfiguracao(
          titulo: 'Técnicos adicionais',
          descricao: 'Contrate mais técnicos quando a equipe crescer.',
          icone: Icons.person_add_alt_1_rounded,
          destino: (_) => const TelaTecnicoAdicional(),
        ),
        _OpcaoConfiguracao(
          titulo: 'Categorias financeiras',
          descricao: 'Organize receitas e despesas.',
          icone: Icons.category_outlined,
          destino: (_) => const TelaCategoriasFinanceiras(),
        ),
        _OpcaoConfiguracao(
          id: 'formas_pagamento',
          essencial: true,
          titulo: 'Formas de pagamento',
          descricao: 'Gerencie as formas de recebimento e pagamento.',
          icone: Icons.payments_outlined,
          destino: (_) => const TelaFormasPagamento(),
        ),
        _OpcaoConfiguracao(
          titulo: 'Regras financeiras',
          descricao: 'Configure parâmetros dos lançamentos.',
          icone: Icons.account_balance_outlined,
          destino: (_) => const TelaConfiguracoesFinanceiras(),
        ),
      ],
    ),
    _CategoriaConfiguracao(
      titulo: 'Notificações',
      descricao: 'Avisos sonoros e alertas do sistema.',
      icone: Icons.notifications_active_outlined,
      opcoes: [
        _OpcaoConfiguracao(
          titulo: 'Avisos sonoros',
          descricao: 'Volume, sons e quais avisos de OS tocar.',
          icone: Icons.volume_up_outlined,
          destino: (_) => const TelaAvisosSonoros(),
        ),
        _OpcaoConfiguracao(
          titulo: 'Alertas do sistema',
          descricao: 'Configure os avisos administrativos.',
          icone: Icons.notifications_outlined,
          destino: (_) => const TelaAlertasSistema(),
        ),
        // "Lembretes automáticos" (TelaLembretesAutomaticos) e "Integrações"
        // (TelaIntegracoes) ficam fora do menu até o envio ao cliente existir.
      ],
    ),
    _CategoriaConfiguracao(
      titulo: 'Administração',
      descricao: 'Usuários, permissões e segurança.',
      icone: Icons.admin_panel_settings_outlined,
      opcoes: [
        _OpcaoConfiguracao(
          titulo: 'Usuários e acessos',
          descricao: 'Gerencie quem pode acessar o sistema.',
          icone: Icons.manage_accounts_outlined,
          destino: (_) => const TelaUsuariosAcessos(),
        ),
        _OpcaoConfiguracao(
          titulo: 'Permissões',
          descricao: 'Controle o acesso às funcionalidades.',
          icone: Icons.key_outlined,
          destino: (_) => const TelaPermissoes(),
        ),
        _OpcaoConfiguracao(
          titulo: 'Segurança',
          descricao: 'Preferências e políticas de segurança.',
          icone: Icons.shield_outlined,
          destino: (_) => const TelaSeguranca(),
        ),
        _OpcaoConfiguracao(
          titulo: 'Histórico de atividades',
          descricao: 'Consulte registros de alterações administrativas.',
          icone: Icons.history_rounded,
          destino: (_) => const TelaHistoricoAtividades(),
        ),
        if (_ehAdminPlataforma)
          _OpcaoConfiguracao(
            titulo: 'Painel das empresas',
            descricao: 'Acompanhe a situação das empresas cadastradas.',
            icone: Icons.insights_rounded,
            destino: (_) => const TelaPainelEmpresas(),
          ),
      ],
    ),
    _CategoriaConfiguracao(
      titulo: 'Equipe e sistema',
      descricao: 'Técnicos, Central PDF e aparência.',
      icone: Icons.tune_rounded,
      opcoes: [
        if (perm.pode('gerenciar_tecnicos'))
          _OpcaoConfiguracao(
            titulo: 'Cadastrar técnico',
            descricao: 'Crie o acesso de um novo técnico.',
            icone: Icons.person_add_alt_1_rounded,
            destino: (_) => TelaCadastroTecnico(controller: TecnicoController()),
          ),
        if (perm.pode('central_pdf'))
          _OpcaoConfiguracao(
            titulo: 'Central PDF',
            descricao: 'Logo, cores e modelo dos laudos em PDF.',
            icone: Icons.picture_as_pdf_rounded,
            destino: (_) => const TelaCentralPdf(),
          ),
        _OpcaoConfiguracao(
          titulo: modoEscuro ? 'Usar modo claro' : 'Usar modo escuro',
          descricao: 'Troque a aparência do sistema neste aparelho.',
          icone: modoEscuro
              ? Icons.light_mode_rounded
              : Icons.dark_mode_rounded,
          acao: _trocarTema,
        ),
        _OpcaoConfiguracao(
          titulo: 'Primeiros passos',
          descricao: 'Guia rápido para começar a usar o sistema.',
          icone: Icons.rocket_launch_rounded,
          destino: (_) => const TelaPrimeirosPassos(),
        ),
      ],
    ),
  ];

    // Administrador: só Operação, Rotas, Notificações e Equipe e sistema.
    // Financeiro, empresa, planos e administração ficam com o gestor.
    if (PermissoesUsuario.instancia.ehAdministrador) {
      const liberadas = {
        'Operação',
        'Rotas',
        'Notificações',
        'Equipe e sistema',
      };
      return todas.where((c) => liberadas.contains(c.titulo)).toList();
    }

    return todas;
  }

  // Resumo das categorias usado pelo menu lateral/horizontal.
  List<({String titulo, String descricao, IconData icone})>
      get _resumoCategorias {
    return _categorias
        .map(
          (e) => (
            titulo: e.titulo,
            descricao: e.descricao,
            icone: e.icone,
          ),
        )
        .toList();
  }

  void _selecionarCategoria(int index) {
    setState(() {
      _categoriaSelecionada = index;
      _busca = '';
      _buscaController.clear();
    });
  }

  void _trocarTema() {
    context.read<ThemeController>().toggleTheme();

    // O texto da opção muda junto (claro <-> escuro).
    setState(() => _categorias = _montarCategorias());
  }

  Future<void> _abrirOpcao(_OpcaoConfiguracao opcao) async {
    final acao = opcao.acao;

    if (acao != null) {
      acao();
      return;
    }

    final destino = opcao.destino;

    if (destino != null) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: destino),
      );

      // Ao voltar, atualiza os selos (o usuário pode ter configurado algo).
      if (mounted) _carregarSituacoes();
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${opcao.titulo} estará disponível em breve.'),
          backgroundColor: AppCores.cardEscuro,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final largura = constraints.maxWidth;
            final isDesktop = largura >= 1000;

            final categoria = _categorias[_categoriaSelecionada];
            final resumoCategorias = _resumoCategorias;

            return Column(
              children: [
                CabecalhoConfiguracoesWidget(
                  isDesktop: isDesktop,
                  acao: _botaoUpgrade(compacto: !isDesktop),
                ),
                Expanded(
                  child: isDesktop
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              width: 300,
                              child: MenuConfiguracoesWidget(
                                categorias: resumoCategorias,
                                selecionado: _categoriaSelecionada,
                                onSelecionar: _selecionarCategoria,
                                horizontal: false,
                                rodape: _cartaoPlano(),
                                comPendencia: _categoriasComPendencia,
                              ),
                            ),
                            Container(
                              width: 1,
                              color: AppCores.bordaEscura,
                            ),
                            Expanded(
                              child: _buildConteudo(
                                categoria,
                                largura - 301,
                              ),
                            ),
                          ],
                        )
                      : Column(
                          children: [
                            MenuConfiguracoesWidget(
                              categorias: resumoCategorias,
                              selecionado: _categoriaSelecionada,
                              onSelecionar: _selecionarCategoria,
                              horizontal: true,
                              comPendencia: _categoriasComPendencia,
                            ),
                            Expanded(
                              child: _buildConteudo(categoria, largura),
                            ),
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ===========================================================
  // CONTEÚDO DA CATEGORIA
  // ===========================================================

  Widget _buildConteudo(
    _CategoriaConfiguracao categoria,
    double largura,
  ) {
    final padding = largura < 600 ? 16.0 : 28.0;

    final essenciais = categoria.opcoes.where((o) => o.essencial).toList();
    final demais = categoria.opcoes.where((o) => !o.essencial).toList();
    final todas = [...essenciais, ...demais];

    final conhecidas = essenciais
        .where((o) => _situacaoDe(o) != null)
        .toList();

    final concluidas = conhecidas
        .where((o) => _situacaoDe(o) != SituacaoConfig.pendente)
        .length;

    final temProgresso = conhecidas.isNotEmpty;
    final tudoPronto = temProgresso && concluidas == conhecidas.length;

    final lateralAoLado = largura >= 980;

    final progresso = temProgresso
        ? _cartaoProgresso(conhecidas, concluidas)
        : null;

    final dicas = _cartaoDicas(categoria.titulo);

    final larguraGrade =
        lateralAoLado ? largura - padding * 2 - 316 : largura - padding * 2;

    final colunas = larguraGrade >= 900
        ? 3
        : larguraGrade >= 560
            ? 2
            : 1;

    final buscando = _busca.trim().isNotEmpty;

    final principal = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heroCategoria(categoria, largura),
        const SizedBox(height: 18),
        _campoBusca(),
        const SizedBox(height: 22),
        if (buscando)
          ..._resultadoBusca(colunas)
        else ...[
          if (!lateralAoLado && progresso != null) ...[
            progresso,
            const SizedBox(height: 18),
          ],
          if (categoria.titulo == 'Operação' &&
              essenciais.length >= 2 &&
              !tudoPronto) ...[
            _comecePorAqui(essenciais),
            const SizedBox(height: 22),
          ],
          _tituloPrincipal(),
          const SizedBox(height: 16),
          _grade(todas, colunas),
        ],
        if (!lateralAoLado) ...[
          const SizedBox(height: 22),
          dicas,
        ],
      ],
    );

    return SingleChildScrollView(
      padding: EdgeInsets.all(padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (MediaQuery.of(context).size.width < 1000 &&
              _cartaoPlano() != null) ...[
            _cartaoPlano()!,
            const SizedBox(height: 18),
          ],
          if (lateralAoLado)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: principal),
                const SizedBox(width: 20),
                SizedBox(
                  width: 296,
                  child: Column(
                    children: [
                      if (progresso != null && !buscando) ...[
                        progresso,
                        const SizedBox(height: 16),
                      ],
                      dicas,
                    ],
                  ),
                ),
              ],
            )
          else
            principal,
        ],
      ),
    );
  }

  Widget _campoBusca() {
    const azul = Color(0xFF3B6CF0);

    return TextField(
      controller: _buscaController,
      onChanged: (v) => setState(() => _busca = v),
      style: const TextStyle(color: AppCores.textoPrincipal, fontSize: 14),
      decoration: InputDecoration(
        hintText: 'Buscar configuração... (ex.: prazo, horário, pagamento)',
        hintStyle: const TextStyle(
          color: AppCores.textoSecundario,
          fontSize: 13,
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: AppCores.textoSecundario,
          size: 24,
        ),
        suffixIcon: _busca.isEmpty
            ? null
            : IconButton(
                tooltip: 'Limpar busca',
                onPressed: () => setState(() {
                  _busca = '';
                  _buscaController.clear();
                }),
                icon: const Icon(
                  Icons.close_rounded,
                  color: AppCores.textoCinza,
                  size: 20,
                ),
              ),
        filled: true,
        fillColor: const Color(0xFF0E1538),
        contentPadding: const EdgeInsets.symmetric(vertical: 18),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: azul.withValues(alpha: 0.45)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: azul, width: 1.6),
        ),
      ),
    );
  }

  List<Widget> _resultadoBusca(int colunas) {
    final termo = _busca.trim().toLowerCase();

    final achados = <_OpcaoConfiguracao>[];

    for (final c in _categorias) {
      for (final o in c.opcoes) {
        final texto = '${o.titulo} ${o.descricao} ${c.titulo}'.toLowerCase();

        if (texto.contains(termo)) {
          achados.add(
            _OpcaoConfiguracao(
              id: o.id,
              essencial: o.essencial,
              titulo: o.titulo,
              descricao: '${c.titulo} · ${o.descricao}',
              icone: o.icone,
              destino: o.destino,
              acao: o.acao,
            ),
          );
        }
      }
    }

    if (achados.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 30),
          child: Center(
            child: Text(
              'Nenhuma configuração encontrada.',
              style: TextStyle(color: AppCores.textoSecundario),
            ),
          ),
        ),
      ];
    }

    return [
      Text(
        achados.length == 1
            ? '1 resultado'
            : '${achados.length} resultados',
        style: const TextStyle(
          color: AppCores.textoCinza,
          fontSize: 12,
        ),
      ),
      const SizedBox(height: 12),
      _grade(achados, colunas),
    ];
  }

  Widget _tituloPrincipal() {
    return const Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(Icons.layers_rounded, color: AppCores.textoSecundario, size: 40),
        SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'O que você deseja configurar?',
                style: TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Escolha uma das opções abaixo para gerenciar as informações '
                'desta área.',
                style: TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Cartões em linhas; cada linha toma a altura do maior cartão.
  Widget _grade(List<_OpcaoConfiguracao> opcoes, int colunas) {
    final linhas = <Widget>[];

    for (var i = 0; i < opcoes.length; i += colunas) {
      final fim = (i + colunas) > opcoes.length ? opcoes.length : i + colunas;
      final grupo = opcoes.sublist(i, fim);

      linhas.add(
        Padding(
          padding: EdgeInsets.only(bottom: fim < opcoes.length ? 16 : 0),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var k = 0; k < colunas; k++) ...[
                  if (k > 0) const SizedBox(width: 16),
                  Expanded(
                    child: k < grupo.length
                        ? CardConfigGrande(
                            titulo: grupo[k].titulo,
                            descricao: grupo[k].descricao,
                            icone: grupo[k].icone,
                            emBreve: grupo[k].destino == null &&
                                grupo[k].acao == null,
                            situacao: _situacaoDe(grupo[k]),
                            alturaMinima: colunas > 1 ? 300 : 0,
                            onTap: () => _abrirOpcao(grupo[k]),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Column(children: linhas);
  }

  static const _herois = <String, (String, String)>{
    'Empresa': (
      'Configurações da Empresa',
      'Gerencie os dados cadastrais, a identidade visual e as informações '
          'comerciais da sua empresa em um só lugar.',
    ),
    'Operação': (
      'Configurações da Operação',
      'Defina como sua assistência técnica funciona: horários, regras, '
          'serviços e etapas do atendimento.',
    ),
    'Rotas': (
      'Configurações de Rotas',
      'Planejamento das visitas, deslocamentos e rastreamento dos técnicos.',
    ),
    'Financeiro': (
      'Configurações Financeiras',
      'Plano, técnicos adicionais, categorias, formas de pagamento e regras '
          'dos lançamentos.',
    ),
    'Notificações': (
      'Notificações',
      'Avisos sonoros das OS e alertas por e-mail para o gestor.',
    ),
    'Administração': (
      'Administração e Segurança',
      'Usuários, permissões, segurança e histórico de atividades.',
    ),
    'Equipe e sistema': (
      'Equipe e Sistema',
      'Cadastro de técnicos, modelo dos laudos em PDF, aparência e guia de '
          'primeiros passos.',
    ),
  };

  static const _dicasPorArea = <String, List<String>>{
    'Empresa': [
      'Mantenha os dados cadastrais sempre atualizados.',
      'Use o logotipo da sua empresa para personalizar o sistema.',
      'Preencha as informações comerciais para garantir a emissão correta '
          'de documentos.',
    ],
    'Operação': [
      'Comece pelo horário de funcionamento e pela lista de serviços.',
      'Os prazos ajudam o sistema a montar a agenda e as rotas.',
      'Ative só as regras que fazem sentido para o seu dia a dia.',
    ],
    'Rotas': [
      'Escolha de onde o técnico sai e para onde volta no fim do dia.',
      'Ajuste a velocidade média para as estimativas ficarem realistas.',
      'O rastreamento por GPS mostra o quilômetro realmente rodado.',
    ],
    'Financeiro': [
      'Cadastre as formas de pagamento que você aceita.',
      'Categorias bem organizadas facilitam os relatórios.',
      'Confira seu plano para não passar do limite de OS.',
    ],
    'Notificações': [
      'Alertas ajudam a não perder prazos e atrasos.',
      'Ajuste o volume e o som dos avisos para não perder mudanças nas OS.',
      'Ligue o resumo diário para acompanhar o dia por e-mail.',
    ],
    'Administração': [
      'Dê a cada pessoa apenas as permissões de que ela precisa.',
      'Use senhas fortes e troque quando alguém sair da equipe.',
      'O histórico mostra quem alterou o quê e quando.',
    ],
    'Equipe e sistema': [
      'Coloque sua logo na Central PDF antes de enviar o primeiro laudo.',
      'O modo claro ajuda em ambientes com muita luz.',
    ],
  };

  /// Cabeçalho grande da área, com selo, título e ilustração.
  Widget _heroCategoria(_CategoriaConfiguracao categoria, double largura) {
    final textos = _herois[categoria.titulo] ??
        ('Configurações de ${categoria.titulo}', categoria.descricao);

    final estreito = largura < 600;
    final comImagem = categoria.titulo == 'Empresa' && largura >= 900;
    final comIlustracao = !comImagem && largura >= 760;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        estreito ? 20 : 34,
        estreito ? 20 : 28,
        comImagem ? 10 : (estreito ? 20 : 34),
        estreito ? 20 : 28,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF1B2F86),
            Color(0xFF2E2A94),
            Color(0xFF4A2FB0),
          ],
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: const Color(0xFF7C5CFF).withValues(alpha: 0.55),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4A2FB0).withValues(alpha: 0.30),
            blurRadius: 34,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF3B6CF0),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(categoria.icone, size: 16, color: Colors.white),
                      const SizedBox(width: 8),
                      Text(
                        categoria.titulo,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  textos.$1,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: estreito ? 22 : 30,
                    fontWeight: FontWeight.w800,
                    height: 1.12,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  textos.$2,
                  style: TextStyle(
                    color: const Color(0xFFD5DBF5),
                    fontSize: estreito ? 13 : 14,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          if (comImagem) ...[
            const SizedBox(width: 12),
            SizedBox(
              height: 190,
              child: Image.asset(
                'assets/images/hero_empresa.png',
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => _ilustracaoHero(categoria.icone),
              ),
            ),
          ] else if (comIlustracao) ...[
            const SizedBox(width: 24),
            _ilustracaoHero(categoria.icone),
          ],
        ],
      ),
    );
  }

  /// Ilustração decorativa do banner (feita só com formas e o ícone da área).
  Widget _ilustracaoHero(IconData icone) {
    return SizedBox(
      width: 190,
      height: 150,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF8B5CF6).withValues(alpha: 0.25),
              ),
            ),
          ),
          Positioned(
            left: 6,
            bottom: 0,
            child: Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF3B82F6).withValues(alpha: 0.28),
              ),
            ),
          ),
          Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF3B82F6), Color(0xFF8B5CF6)],
              ),
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF3B82F6).withValues(alpha: 0.55),
                  blurRadius: 34,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Icon(icone, color: Colors.white, size: 58),
          ),
        ],
      ),
    );
  }

  /// Fundo roxo-azulado usado nos painéis da direita.
  BoxDecoration _decoPainel() {
    return BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1B2570), Color(0xFF2A1C6E)],
      ),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color: const Color(0xFF7C5CFF).withValues(alpha: 0.35),
      ),
    );
  }

  Widget _cartaoDicas(String area) {
    final dicas = _dicasPorArea[area] ?? const <String>[];

    if (dicas.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: _decoPainel(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lightbulb_outline_rounded,
                  color: AppCores.alerta, size: 26),
              SizedBox(width: 10),
              Text(
                'Dicas',
                style: TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          for (final d in dicas)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B1030),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      color: Color(0xFF22C55E),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      d,
                      style: const TextStyle(
                        color: Color(0xFFDDE3FA),
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Faixa "Comece por aqui": os passos essenciais, em ordem.
  Widget _comecePorAqui(List<_OpcaoConfiguracao> essenciais) {
    final passos = <Widget>[];

    for (var i = 0; i < essenciais.length; i++) {
      final o = essenciais[i];
      final pronto = _situacaoDe(o) == SituacaoConfig.configurado;

      if (i > 0) {
        passos.add(
          const Icon(
            Icons.arrow_forward_rounded,
            color: AppCores.textoCinza,
            size: 16,
          ),
        );
      }

      passos.add(
        InkWell(
          onTap: () => _abrirOpcao(o),
          borderRadius: BorderRadius.circular(24),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppCores.superficie,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: pronto
                    ? AppCores.concluido.withValues(alpha: 0.5)
                    : AppCores.bordaEscura,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: pronto ? AppCores.concluido : AppCores.primaria,
                    shape: BoxShape.circle,
                  ),
                  child: pronto
                      ? const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 14,
                        )
                      : Text(
                          '${i + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
                const SizedBox(width: 8),
                Text(
                  o.titulo,
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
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
          const Row(
            children: [
              Icon(
                Icons.flag_rounded,
                color: AppCores.primaria,
                size: 20,
              ),
              SizedBox(width: 8),
              Text(
                'Comece por aqui',
                style: TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Se esta é a primeira configuração, siga esta ordem para deixar o sistema pronto.',
            style: TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: passos,
          ),
        ],
      ),
    );
  }

  /// Progresso das configurações essenciais da categoria.
  Widget _cartaoProgresso(
    List<_OpcaoConfiguracao> essenciais,
    int concluidas,
  ) {
    final total = essenciais.length;
    final valor = total == 0 ? 0.0 : concluidas / total;
    final percentual = (valor * 100).round();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: _decoPainel(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Progresso da configuração',
            style: TextStyle(
              color: AppCores.textoPrincipal,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              SizedBox(
                width: 108,
                height: 108,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 108,
                      height: 108,
                      child: CircularProgressIndicator(
                        value: valor,
                        strokeWidth: 12,
                        strokeCap: StrokeCap.round,
                        backgroundColor: const Color(0xFF0B1030),
                        valueColor: const AlwaysStoppedAnimation(
                          Color(0xFF10E07A),
                        ),
                      ),
                    ),
                    Text(
                      '$percentual%',
                      style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Text(
                  '$concluidas de $total configurações concluídas',
                  style: const TextStyle(
                    color: Color(0xFFDDE3FA),
                    fontSize: 14.5,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoriaConfiguracao {
  final String titulo;
  final String descricao;
  final IconData icone;
  final List<_OpcaoConfiguracao> opcoes;

  const _CategoriaConfiguracao({
    required this.titulo,
    required this.descricao,
    required this.icone,
    required this.opcoes,
  });
}

class _OpcaoConfiguracao {
  /// Identificador usado para ler a situação (Configurado/Pendente) do banco.
  final String? id;

  /// Configuração essencial para começar a usar o sistema.
  final bool essencial;

  final String titulo;
  final String descricao;
  final IconData icone;

  /// Tela aberta ao tocar na opção. Quando null, a opção ainda
  /// não está disponível e mostra o aviso de "em breve".
  final WidgetBuilder? destino;

  /// Ação executada na hora, sem abrir tela (ex.: trocar o tema).
  final VoidCallback? acao;

  const _OpcaoConfiguracao({
    this.id,
    this.essencial = false,
    required this.titulo,
    required this.descricao,
    required this.icone,
    this.destino,
    this.acao,
  });
}