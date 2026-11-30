
import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../widgets/cabecalho_configuracoes_widget.dart';
import '../widgets/menu_configuracoes_widget.dart';
import '../widgets/card_configuracao_widget.dart';

class TelaConfiguracoes extends StatefulWidget {
  const TelaConfiguracoes({super.key});

  @override
  State<TelaConfiguracoes> createState() => _TelaConfiguracoesState();
}

class _TelaConfiguracoesState extends State<TelaConfiguracoes> {
  int _categoriaSelecionada = 0;

  final List<_CategoriaConfiguracao> _categorias = [
    _CategoriaConfiguracao(
      titulo: 'Empresa',
      descricao: 'Dados cadastrais e identidade visual da empresa.',
      icone: Icons.business_rounded,
      opcoes: [
        _OpcaoConfiguracao(
          titulo: 'Dados da empresa',
          descricao: 'Nome, CNPJ, endereço e contatos.',
          icone: Icons.apartment_rounded,
        ),
        _OpcaoConfiguracao(
          titulo: 'Identidade visual',
          descricao: 'Logotipo e personalização visual.',
          icone: Icons.palette_outlined,
        ),
        _OpcaoConfiguracao(
          titulo: 'Informações comerciais',
          descricao: 'Dados utilizados em documentos e atendimentos.',
          icone: Icons.badge_outlined,
        ),
      ],
    ),
    _CategoriaConfiguracao(
      titulo: 'Operação',
      descricao: 'Regras de funcionamento e atendimento.',
      icone: Icons.assignment_rounded,
      opcoes: [
        _OpcaoConfiguracao(
          titulo: 'Horário de funcionamento',
          descricao: 'Defina os horários de trabalho da empresa.',
          icone: Icons.schedule_rounded,
        ),
        _OpcaoConfiguracao(
          titulo: 'Regras das OS',
          descricao: 'Configure regras e comportamentos das ordens.',
          icone: Icons.fact_check_outlined,
        ),
        _OpcaoConfiguracao(
          titulo: 'Prazos e serviços',
          descricao: 'Defina tempos padrão para cada tipo de serviço.',
          icone: Icons.timer_outlined,
        ),
        _OpcaoConfiguracao(
          titulo: 'Status personalizados',
          descricao: 'Gerencie os status utilizados nas ordens.',
          icone: Icons.list_alt_rounded,
        ),
      ],
    ),
    _CategoriaConfiguracao(
      titulo: 'Rotas',
      descricao: 'Planejamento, deslocamento e rastreamento.',
      icone: Icons.route_rounded,
      opcoes: [
        _OpcaoConfiguracao(
          titulo: 'Planejamento de rotas',
          descricao: 'Parâmetros utilizados na organização das visitas.',
          icone: Icons.alt_route_rounded,
        ),
        _OpcaoConfiguracao(
          titulo: 'Deslocamentos',
          descricao: 'Regras de início e encerramento dos deslocamentos.',
          icone: Icons.directions_car_outlined,
        ),
        _OpcaoConfiguracao(
          titulo: 'Rastreamento GPS',
          descricao: 'Preferências de localização e acompanhamento.',
          icone: Icons.gps_fixed_rounded,
        ),
      ],
    ),
    _CategoriaConfiguracao(
      titulo: 'Financeiro',
      descricao: 'Parâmetros e preferências financeiras.',
      icone: Icons.account_balance_wallet_rounded,
      opcoes: [
        _OpcaoConfiguracao(
          titulo: 'Categorias financeiras',
          descricao: 'Organize receitas e despesas.',
          icone: Icons.category_outlined,
        ),
        _OpcaoConfiguracao(
          titulo: 'Formas de pagamento',
          descricao: 'Gerencie as formas de recebimento e pagamento.',
          icone: Icons.payments_outlined,
        ),
        _OpcaoConfiguracao(
          titulo: 'Regras financeiras',
          descricao: 'Configure parâmetros dos lançamentos.',
          icone: Icons.account_balance_outlined,
        ),
      ],
    ),
    _CategoriaConfiguracao(
      titulo: 'Notificações',
      descricao: 'Alertas, lembretes e integrações.',
      icone: Icons.notifications_active_outlined,
      opcoes: [
        _OpcaoConfiguracao(
          titulo: 'Alertas do sistema',
          descricao: 'Configure os avisos administrativos.',
          icone: Icons.notifications_outlined,
        ),
        _OpcaoConfiguracao(
          titulo: 'Lembretes automáticos',
          descricao: 'Gerencie os lembretes de compromissos.',
          icone: Icons.alarm_outlined,
        ),
        _OpcaoConfiguracao(
          titulo: 'Integrações',
          descricao: 'WhatsApp, e-mail e serviços externos.',
          icone: Icons.integration_instructions_outlined,
        ),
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
        ),
        _OpcaoConfiguracao(
          titulo: 'Permissões',
          descricao: 'Controle o acesso às funcionalidades.',
          icone: Icons.key_outlined,
        ),
        _OpcaoConfiguracao(
          titulo: 'Segurança',
          descricao: 'Preferências e políticas de segurança.',
          icone: Icons.shield_outlined,
        ),
        _OpcaoConfiguracao(
          titulo: 'Histórico de atividades',
          descricao: 'Consulte registros de alterações administrativas.',
          icone: Icons.history_rounded,
        ),
      ],
    ),
  ];

  void _selecionarCategoria(int index) {
    setState(() {
      _categoriaSelecionada = index;
    });
  }

  void _abrirOpcao(_OpcaoConfiguracao opcao) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '${opcao.titulo}: funcionalidade ainda não implementada.',
          ),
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

            return Column(
              children: [
                CabecalhoConfiguracoesWidget(
                  isDesktop: isDesktop,
                ),
                Expanded(
                  child: isDesktop
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 260,
                              child: MenuConfiguracoesWidget(
                                categorias: _categorias
                                    .map((e) => (
                                          titulo: e.titulo,
                                          descricao: e.descricao,
                                          icone: e.icone,
                                        ))
                                    .toList(),
                                selecionado: _categoriaSelecionada,
                                onSelecionar: _selecionarCategoria,
                                horizontal: false,
                              ),
                            ),
                            Container(
                              width: 1,
                              color: AppCores.bordaEscura,
                            ),
                            Expanded(
                              child: _buildConteudo(
                                categoria,
                                largura - 261,
                              ),
                            ),
                          ],
                        )
                      : Column(
                          children: [
                            MenuConfiguracoesWidget(
                              categorias: _categorias
                                  .map((e) => (
                                        titulo: e.titulo,
                                        descricao: e.descricao,
                                        icone: e.icone,
                                      ))
                                  .toList(),
                              selecionado: _categoriaSelecionada,
                              onSelecionar: _selecionarCategoria,
                              horizontal: true,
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

  Widget _buildConteudo(
    _CategoriaConfiguracao categoria,
    double largura,
  ) {
    final colunas = largura >= 1250
        ? 3
        : largura >= 650
            ? 2
            : 1;

    return SingleChildScrollView(
      padding: EdgeInsets.all(largura < 600 ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppCores.primaria.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  categoria.icone,
                  color: AppCores.primaria,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      categoria.titulo,
                      style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      categoria.descricao,
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 30),
          Row(
            children: [
              const Text(
                'OPÇÕES DE CONFIGURAÇÃO',
                style: TextStyle(
                  color: AppCores.textoCinza,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1,
                ),
              ),
              const Spacer(),
              Text(
                '${categoria.opcoes.length} opções',
                style: const TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: categoria.opcoes.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: colunas,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              mainAxisExtent: 126,
            ),
            itemBuilder: (context, index) {
              final opcao = categoria.opcoes[index];

              return CardConfiguracaoWidget(
                titulo: opcao.titulo,
                descricao: opcao.descricao,
                icone: opcao.icone,
                onTap: () => _abrirOpcao(opcao),
              );
            },
          ),
          const SizedBox(height: 30),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppCores.cardEscuro,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppCores.bordaEscura),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: AppCores.primaria,
                  size: 20,
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'As configurações desta área serão disponibilizadas '
                    'gradualmente. Nenhuma regra operacional foi alterada.',
                    style: TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 12,
                      height: 1.5,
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
  final String titulo;
  final String descricao;
  final IconData icone;

  const _OpcaoConfiguracao({
    required this.titulo,
    required this.descricao,
    required this.icone,
  });
}
