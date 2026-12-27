import 'package:flutter/material.dart';

import '../tema_cores.dart';
import '../upgrade/upgrade_global.dart';
import 'sidebar_erp.dart';
import '../tema/filtro_modo_claro.dart';

class LayoutErp extends StatefulWidget {
  final List<Widget> paginas;

  const LayoutErp({super.key, required this.paginas});

  /// Troca a página aberta do layout em exibição (atalhos entre abas).
  /// Retorna false se nenhum layout está aberto.
  static bool irParaPagina(int indice) {
    final estado = _LayoutErpState._ativo;

    if (estado == null || !estado.mounted) return false;

    if (indice < 0 || indice >= estado.widget.paginas.length) return false;

    estado._selecionar(indice);

    return true;
  }

  @override
  State<LayoutErp> createState() => _LayoutErpState();
}

class _LayoutErpState extends State<LayoutErp> {
  static _LayoutErpState? _ativo;

  int paginaAtual = 0;

  @override
  void initState() {
    super.initState();

    _ativo = this;
  }

  @override
  void dispose() {
    if (identical(_ativo, this)) _ativo = null;

    super.dispose();
  }

  void _selecionar(int indice) {
    setState(() => paginaAtual = indice);
  }

  Widget _botaoCabecalho({
    required IconData icone,
    required String dica,
    required VoidCallback aoTocar,
    required double tamanho,
    double margemDireita = 0,
  }) {
    return Tooltip(
      message: dica,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: aoTocar,
        child: Container(
          height: tamanho,
          width: tamanho,
          margin: EdgeInsets.only(right: margemDireita),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.03),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withOpacity(0.05)),
          ),
          child: Icon(icone, color: AppCores.textoBranco),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.sizeOf(context).width;

    // Celular: o menu vira uma gaveta e o cabeçalho fica compacto.
    final mobile = largura < 800;
    final medio = largura < 1100;

    final tamanhoBotao = mobile ? 42.0 : 46.0;

    // No modo claro o menu lateral continua escuro (como no modelo).
    final sidebar = SemInversao(
      child: SidebarErp(
      paginaAtual: paginaAtual,
      gaveta: mobile,
      onSelecionarPagina: (index) {
        setState(() {
          paginaAtual = index;
        });

        if (mobile) Navigator.of(context).maybePop();
      },
      ),
    );

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,

      drawer: mobile
          ? Drawer(
              width: 280,
              backgroundColor: AppCores.fundoEscuro,
              shape: const RoundedRectangleBorder(),
              child: sidebar,
            )
          : null,

      body: Container(
        decoration: const BoxDecoration(gradient: AppCores.gradienteFundo),

        child: SafeArea(
          child: Row(
            children: [
              // =================================================
              // SIDEBAR (telas largas)
              // =================================================
              if (!mobile) sidebar,

              // =================================================
              // CONTEÚDO
              // =================================================
              Expanded(
                child: Column(
                  children: [
                    // =============================================
                    // HEADER
                    // =============================================
                    Container(
                      height: mobile ? 64 : 80,

                      padding: EdgeInsets.symmetric(
                        horizontal: mobile ? 12 : 28,
                      ),

                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.02),

                        border: Border(
                          bottom: BorderSide(
                            color: Colors.white.withOpacity(0.05),
                          ),
                        ),
                      ),

                      child: Row(
                        children: [
                          // MENU (celular) / VOLTAR PARA A HOME (telas largas)
                          if (mobile)
                            Builder(
                              builder: (ctx) => _botaoCabecalho(
                                icone: Icons.menu_rounded,
                                dica: 'Menu',
                                aoTocar: () => Scaffold.of(ctx).openDrawer(),
                                tamanho: tamanhoBotao,
                                margemDireita: 10,
                              ),
                            )
                          else
                            _botaoCabecalho(
                              icone: Icons.arrow_back_rounded,
                              dica: 'Voltar ao início',
                              aoTocar: () => Navigator.of(context).maybePop(),
                              tamanho: tamanhoBotao,
                              margemDireita: 14,
                            ),

                          Expanded(
                            child: Text(
                              'Financeiro',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppCores.textoBranco,
                                fontSize: mobile ? 20 : 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),

                          // PESQUISA (some no celular)
                          if (!mobile) ...[
                            Container(
                              width: medio ? 200 : 280,
                              height: 46,

                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.03),

                                borderRadius: BorderRadius.circular(16),

                                border: Border.all(
                                  color: Colors.white.withOpacity(0.05),
                                ),
                              ),

                              child: const TextField(
                                style: TextStyle(color: AppCores.textoBranco),

                                decoration: InputDecoration(
                                  border: InputBorder.none,

                                  hintText: 'Pesquisar...',

                                  hintStyle: TextStyle(
                                    color: AppCores.textoCinza,
                                  ),

                                  prefixIcon: Icon(
                                    Icons.search_rounded,
                                    color: AppCores.textoCinza,
                                  ),
                                ),
                              ),
                            ),

                            const SizedBox(width: 12),
                          ],

                          // UPGRADE (só aparece para o gestor)
                          const BotaoUpgradeAppBar(),

                          SizedBox(width: mobile ? 6 : 12),

                          // NOTIFICAÇÃO
                          Container(
                            height: tamanhoBotao,
                            width: tamanhoBotao,

                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.03),

                              borderRadius: BorderRadius.circular(14),

                              border: Border.all(
                                color: Colors.white.withOpacity(0.05),
                              ),
                            ),

                            child: const Icon(
                              Icons.notifications_none_rounded,
                              color: AppCores.textoBranco,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // =============================================
                    // PÁGINA
                    // =============================================
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),

                        child: Container(
                          key: ValueKey(paginaAtual),

                          child: widget.paginas[paginaAtual],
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
    );
  }
}
