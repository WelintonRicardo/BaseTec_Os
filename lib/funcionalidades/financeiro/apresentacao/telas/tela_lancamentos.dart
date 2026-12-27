import 'package:flutter/material.dart';

import '../../../../compartilhado/layouts/banner_financeiro.dart';
import '../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/lancamentos_controller.dart';
import '../../dominio/modelos/lancamento_model.dart';
import '../../widgets/modal_novo_lancamento.dart';

class TelaLancamentos extends StatefulWidget {
  const TelaLancamentos({super.key});

  @override
  State<TelaLancamentos> createState() => _TelaLancamentosState();
}

class _TelaLancamentosState extends State<TelaLancamentos> {
  static const double _alturaLinha = 58;
  static const double _alturaCabecalhoTabela = 44;
  static const double _alturaRodape = 56;

  final LancamentosController controller = LancamentosController();

  String busca = '';

  TipoLancamento? filtroTipo;
  StatusLancamento? filtroStatus;
  DateTimeRange? filtroPeriodo;

  int pagina = 0;

  bool carregando = true;
  bool processando = false;

  @override
  void initState() {
    super.initState();
    _carregarLancamentos();
  }

  // =========================================================
  // CARREGAR LANÇAMENTOS
  // =========================================================

  Future<void> _carregarLancamentos() async {
    if (mounted) {
      setState(() => carregando = true);
    }

    try {
      await controller.carregarLancamentos();
    } catch (e) {
      if (mounted) {
        _mensagem('Erro ao carregar lançamentos: $e', erro: true);
      }
    } finally {
      if (mounted) {
        setState(() => carregando = false);
      }
    }
  }

  // =========================================================
  // CADASTRAR / EDITAR LANÇAMENTO
  // =========================================================

  Future<void> _novoLancamento() async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => ModalNovoLancamento(
        onSalvar: (lancamento) async {
          if (processando) return;

          setState(() => processando = true);

          try {
            await controller.adicionarLancamento(lancamento);

            if (!mounted) return;

            setState(() {});
            _mensagem('Lançamento cadastrado com sucesso!');
          } catch (e) {
            if (mounted) {
              _mensagem('Erro ao cadastrar lançamento: $e', erro: true);
            }
            rethrow;
          } finally {
            if (mounted) {
              setState(() => processando = false);
            }
          }
        },
      ),
    );
  }

  Future<void> _editarLancamento(LancamentoModel item) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => ModalNovoLancamento(
        lancamento: item,
        onSalvar: (lancamento) async {
          if (processando) return;

          setState(() => processando = true);

          try {
            await controller.atualizarLancamento(lancamento);

            if (!mounted) return;

            setState(() {});
            _mensagem('Lançamento atualizado com sucesso!');
          } catch (e) {
            if (mounted) {
              _mensagem('Erro ao atualizar lançamento: $e', erro: true);
            }
            rethrow;
          } finally {
            if (mounted) {
              setState(() => processando = false);
            }
          }
        },
      ),
    );
  }

  // =========================================================
  // EXCLUIR LANÇAMENTO
  // =========================================================

  Future<void> _confirmarExclusao(LancamentoModel lancamento) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text(
          'Excluir lançamento?',
          style: TextStyle(color: AppCores.textoBranco),
        ),
        content: Text(
          'Deseja realmente excluir "${lancamento.titulo}"?\n\n'
          'Essa operação não poderá ser desfeita.',
          style: const TextStyle(color: AppCores.textoCinza),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppCores.despesa,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;

    setState(() => processando = true);

    try {
      await controller.removerLancamento(lancamento.id);

      if (!mounted) return;

      setState(() {});
      _mensagem('Lançamento excluído com sucesso!');
    } catch (e) {
      if (mounted) {
        _mensagem('Não foi possível excluir: $e', erro: true);
      }
    } finally {
      if (mounted) {
        setState(() => processando = false);
      }
    }
  }

  // =========================================================
  // DETALHES DA OS
  // =========================================================

  void _abrirDetalhesOS(LancamentoModel lancamento) {
    if (lancamento.origemAutomacao != 'os') return;

    showDialog(
      context: context,
      builder: (dialogContext) {
        final descricao = lancamento.descricao?.trim();

        return AlertDialog(
          backgroundColor: AppCores.cardEscuro,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: AppCores.bordaEscura),
          ),
          title: Row(
            children: [
              const Icon(
                Icons.receipt_long_rounded,
                color: AppCores.primaria,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  lancamento.titulo,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _detalheOS(
                  'Origem',
                  'Ordem de Serviço',
                  Icons.assignment_outlined,
                ),
                _detalheOS(
                  'Serviço / Descrição',
                  descricao == null || descricao.isEmpty
                      ? 'Nenhuma descrição registrada na receita.'
                      : descricao,
                  Icons.build_outlined,
                ),
                _detalheOS(
                  'Categoria',
                  lancamento.categoria,
                  Icons.category_outlined,
                ),
                _detalheOS(
                  'Valor da receita',
                  'R\$ ${lancamento.valor.toStringAsFixed(2)}',
                  Icons.attach_money_rounded,
                  destaque: true,
                ),
                _detalheOS(
                  'Data do lançamento',
                  _formatarData(lancamento.dataLancamento),
                  Icons.calendar_today_outlined,
                ),
                _detalheOS(
                  'Status',
                  _nomeStatus(lancamento.status),
                  Icons.info_outline_rounded,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Fechar'),
            ),
          ],
        );
      },
    );
  }

  Widget _detalheOS(
    String titulo,
    String valor,
    IconData icone, {
    bool destaque = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icone,
            color: destaque ? AppCores.receita : AppCores.primaria,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(
                    color: AppCores.textoCinza,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  valor,
                  style: TextStyle(
                    color: destaque
                        ? AppCores.receita
                        : AppCores.textoBranco,
                    fontWeight: FontWeight.bold,
                    fontSize: destaque ? 17 : 14,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // IDENTIFICAR ORIGEM
  // =========================================================

  String _nomeOrigem(LancamentoModel item) {
    switch (item.origemAutomacao) {
      case 'os':
        return 'Ordem de Serviço';
      case 'gastos_tecnicos':
        return 'Gasto técnico';
      case 'manual':
        return 'Manual';
      case 'financeiro':
        return 'Financeiro';
      default:
        return item.geradoAutomaticamente
            ? 'Automático'
            : 'Manual';
    }
  }

  // =========================================================
  // FORMATAÇÃO DE DATA
  // =========================================================

  String _formatarData(DateTime data) {
    final dia = data.day.toString().padLeft(2, '0');
    final mes = data.month.toString().padLeft(2, '0');
    final ano = data.year.toString();

    return '$dia/$mes/$ano';
  }

  // =========================================================
  // MENSAGENS
  // =========================================================

  void _mensagem(String mensagem, {bool erro = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensagem),
        backgroundColor: erro ? AppCores.despesa : AppCores.receita,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }


  // =========================================================
  // FORMATAÇÃO
  // =========================================================

  String _moeda(double valor) {
    final negativo = valor < 0;
    final partes = valor.abs().toStringAsFixed(2).split('.');
    final inteiro = partes[0];
    final buffer = StringBuffer();

    for (int i = 0; i < inteiro.length; i++) {
      if (i > 0 && (inteiro.length - i) % 3 == 0) buffer.write('.');
      buffer.write(inteiro[i]);
    }

    return '${negativo ? '-' : ''}R\$ $buffer,${partes[1]}';
  }

  String _dataCurta(DateTime data) {
    final dia = data.day.toString().padLeft(2, '0');
    final mes = data.month.toString().padLeft(2, '0');
    return '$dia/$mes';
  }

  // =========================================================
  // FILTRO DE PERÍODO
  // =========================================================

  Future<void> _selecionarPeriodo() async {
    final agora = DateTime.now();

    final selecionado = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: filtroPeriodo ??
          DateTimeRange(
            start: DateTime(agora.year, agora.month, 1),
            end: DateTime(agora.year, agora.month, agora.day),
          ),
      helpText: 'Selecione o período dos lançamentos',
      cancelText: 'Cancelar',
      confirmText: 'Aplicar',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
              primary: AppCores.primaria,
              onPrimary: Colors.white,
              surface: AppCores.cardEscuro,
              onSurface: AppCores.textoBranco,
            ),
          ),
          child: child!,
        );
      },
    );

    if (selecionado != null && mounted) {
      setState(() {
        filtroPeriodo = DateTimeRange(
          start: DateTime(
            selecionado.start.year,
            selecionado.start.month,
            selecionado.start.day,
          ),
          end: DateTime(
            selecionado.end.year,
            selecionado.end.month,
            selecionado.end.day,
          ),
        );
        pagina = 0;
      });
    }
  }

  // =========================================================
  // LISTAS
  // =========================================================

  /// Busca + período (base dos cards de resumo).
  List<LancamentoModel> get _base {
    final termo = busca.trim().toLowerCase();

    return controller.lancamentos.where((item) {
      final matchBusca = termo.isEmpty ||
          item.titulo.toLowerCase().contains(termo) ||
          item.categoria.toLowerCase().contains(termo) ||
          (item.descricao ?? '').toLowerCase().contains(termo) ||
          _nomeOrigem(item).toLowerCase().contains(termo);

      var matchData = true;

      if (filtroPeriodo != null) {
        final d = DateTime(
          item.dataLancamento.year,
          item.dataLancamento.month,
          item.dataLancamento.day,
        );

        matchData = !d.isBefore(filtroPeriodo!.start) &&
            !d.isAfter(filtroPeriodo!.end);
      }

      return matchBusca && matchData;
    }).toList();
  }

  List<LancamentoModel> get lancamentosFiltrados {
    final lista = _base.where((item) {
      final matchTipo = filtroTipo == null || item.tipo == filtroTipo;
      final matchStatus =
          filtroStatus == null || item.status == filtroStatus;

      return matchTipo && matchStatus;
    }).toList();

    lista.sort((a, b) => b.dataLancamento.compareTo(a.dataLancamento));

    return lista;
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: const BoxDecoration(gradient: AppCores.gradienteFundo),
        child: LayoutBuilder(
          builder: (context, c) {
            final largura = c.maxWidth;
            final altura = c.maxHeight;

            final mobile = largura < 600;
            final tabela = largura >= 900;
            final fit = tabela && altura >= 600;
            final pad = mobile ? 12.0 : 18.0;

            final banner = BannerFinanceiro(
              titulo: 'Lançamentos Financeiros',
              subtitulo: 'Visualize, filtre e gerencie todas as '
                  'movimentações financeiras do sistema.',
              icone: Icons.receipt_long_rounded,
              altura: mobile ? 72 : (altura < 760 ? 76 : 92),
              mobile: mobile,
              arte: ArteBanner.moedas,
            );

            if (fit) {
              return Padding(
                padding: EdgeInsets.all(pad),
                child: Column(
                  children: [
                    banner,
                    const SizedBox(height: 8),
                    _legendaPeriodo(mobile),
                    const SizedBox(height: 8),
                    _cardsResumo(mobile, altura < 760),
                    const SizedBox(height: 12),
                    _filtros(mobile),
                    const SizedBox(height: 12),
                    Expanded(child: _areaTabela(true, tabela, mobile)),
                  ],
                ),
              );
            }

            return SingleChildScrollView(
              padding: EdgeInsets.all(pad),
              child: Column(
                children: [
                  banner,
                  const SizedBox(height: 8),
                  _legendaPeriodo(mobile),
                  const SizedBox(height: 8),
                  _cardsResumo(mobile, false),
                  const SizedBox(height: 12),
                  _filtros(mobile),
                  const SizedBox(height: 12),
                  _areaTabela(false, tabela, mobile),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  // =========================================================
  // LEGENDA DO PERÍODO
  // =========================================================

  String _dataCompleta(DateTime d) {
    final dia = d.day.toString().padLeft(2, '0');
    final mes = d.month.toString().padLeft(2, '0');
    return '$dia/$mes/${d.year}';
  }

  String get _textoPeriodo {
    final base = _base;

    if (filtroPeriodo != null) {
      return 'Período filtrado: ${_dataCompleta(filtroPeriodo!.start)} '
          'até ${_dataCompleta(filtroPeriodo!.end)}';
    }

    if (base.isEmpty) return 'Nenhum lançamento encontrado';

    var menor = base.first.dataLancamento;
    var maior = base.first.dataLancamento;

    for (final e in base) {
      if (e.dataLancamento.isBefore(menor)) menor = e.dataLancamento;
      if (e.dataLancamento.isAfter(maior)) maior = e.dataLancamento;
    }

    return 'Todo o histórico: ${_dataCompleta(menor)} '
        'até ${_dataCompleta(maior)}';
  }

  Widget _legendaPeriodo(bool mobile) {
    final total = _base.length;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: mobile ? 10 : 14,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.date_range_rounded,
            color: AppCores.primaria,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Cards: $_textoPeriodo · $total lançamento'
              '${total == 1 ? '' : 's'}',
              maxLines: mobile ? 3 : 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontSize: 12.5,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: _explicarCards,
            icon: const Icon(Icons.info_outline_rounded, size: 17),
            label: Text(mobile ? 'Ajuda' : 'Como ler os cards'),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
          ),
        ],
      ),
    );
  }

  void _explicarCards() {
    Widget item(String titulo, String texto, Color cor) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 10,
              height: 10,
              margin: const EdgeInsets.only(top: 5, right: 10),
              decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: const TextStyle(
                      color: AppCores.textoBranco,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    texto,
                    style: const TextStyle(
                      color: AppCores.textoCinza,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppCores.bordaEscura),
        ),
        title: const Text(
          'Como ler os cards',
          style: TextStyle(color: AppCores.textoBranco),
        ),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Período considerado: $_textoPeriodo.\n'
                  'Sem filtro de data, os cards somam todos os lançamentos '
                  'cadastrados. Use "Filtrar por data" para ver só um período. '
                  'A busca também altera os cards; os filtros Tipo e Status '
                  'alteram apenas a tabela.',
                  style: const TextStyle(
                    color: AppCores.textoCinza,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 16),
                item(
                  'Total de receitas',
                  'Soma de todas as receitas do período (pagas e em aberto), '
                  'sem contar as canceladas.',
                  AppCores.receita,
                ),
                item(
                  'Total de despesas',
                  'Soma de todas as despesas do período, sem contar as '
                  'canceladas.',
                  AppCores.despesa,
                ),
                item(
                  'Margem de lucro',
                  'Quanto de cada R\$ 100 de receita sobra como lucro: '
                  '(receitas − despesas) ÷ receitas. Abaixo de zero significa '
                  'prejuízo no período.',
                  AppCores.primaria,
                ),
                item(
                  'Faturamento líquido estimado',
                  'Receitas menos despesas do período. É "estimado" porque '
                  'inclui receitas e despesas ainda pendentes; o card informa '
                  'quanto desse valor ainda falta receber.',
                  AppCores.primaria,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Entendi'),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // CARDS DE RESUMO
  // =========================================================

  Widget _cardsResumo(bool mobile, bool compacto) {
    final base = _base;

    final receitas = base.where(
      (e) =>
          e.tipo == TipoLancamento.receita &&
          e.status != StatusLancamento.cancelado,
    ).toList();

    final despesas = base.where(
      (e) =>
          e.tipo == TipoLancamento.despesa &&
          e.status != StatusLancamento.cancelado,
    ).toList();

    double soma(List<LancamentoModel> l) =>
        l.fold(0.0, (t, e) => t + e.valor);

    String qtd(List<LancamentoModel> l) =>
        '${l.length} lançamento${l.length == 1 ? '' : 's'}';

    final totalReceitas = soma(receitas);
    final totalDespesas = soma(despesas);

    // Estimado: considera tudo do período, inclusive o que ainda não foi
    // pago ou recebido.
    final liquido = totalReceitas - totalDespesas;

    final margem = totalReceitas > 0 ? (liquido / totalReceitas) * 100 : 0.0;

    final aReceber = soma(
      receitas.where(
        (e) =>
            e.status == StatusLancamento.pendente ||
            e.status == StatusLancamento.vencido,
      ).toList(),
    );

    final corResultado = liquido >= 0 ? AppCores.primaria : AppCores.despesa;

    final cards = [
      _cardResumo(
        'Total de receitas',
        _moeda(totalReceitas),
        qtd(receitas),
        Icons.trending_up_rounded,
        AppCores.receita,
        mobile,
        compacto,
      ),
      _cardResumo(
        'Total de despesas',
        _moeda(totalDespesas),
        qtd(despesas),
        Icons.trending_down_rounded,
        AppCores.despesa,
        mobile,
        compacto,
      ),
      _cardResumo(
        'Margem de lucro',
        totalReceitas > 0
            ? '${margem.toStringAsFixed(1).replaceAll('.', ',')}%'
            : '—',
        totalReceitas > 0
            ? 'Lucro de ${_moeda(liquido)}'
            : 'Sem receitas no período',
        Icons.percent_rounded,
        corResultado,
        mobile,
        compacto,
      ),
      _cardResumo(
        'Faturamento líquido estimado',
        _moeda(liquido),
        aReceber > 0
            ? 'Inclui ${_moeda(aReceber)} a receber'
            : 'Receitas − despesas',
        Icons.account_balance_wallet_outlined,
        corResultado,
        mobile,
        compacto,
      ),
    ];

    if (mobile || MediaQuery.of(context).size.width < 760) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: cards[0]),
              const SizedBox(width: 10),
              Expanded(child: cards[1]),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: cards[2]),
              const SizedBox(width: 10),
              Expanded(child: cards[3]),
            ],
          ),
        ],
      );
    }

    return Row(
      children: [
        for (int i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: cards[i]),
        ],
      ],
    );
  }

  Widget _cardResumo(
    String titulo,
    String valor,
    String detalhe,
    IconData icone,
    Color cor,
    bool mobile,
    bool compacto,
  ) {
    final tamIcone = mobile ? 36.0 : (compacto ? 40.0 : 46.0);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: mobile ? 10 : 14,
        vertical: mobile ? 10 : (compacto ? 8 : 12),
      ),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cor.withOpacity(0.45)),
      ),
      child: Row(
        children: [
          Container(
            width: tamIcone,
            height: tamIcone,
            decoration: BoxDecoration(
              color: cor.withOpacity(0.16),
              shape: BoxShape.circle,
              border: Border.all(color: cor.withOpacity(0.5)),
            ),
            child: Icon(icone, color: cor, size: tamIcone * 0.52),
          ),
          SizedBox(width: mobile ? 8 : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppCores.textoCinza,
                    fontSize: mobile ? 11.5 : 13,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    valor,
                    maxLines: 1,
                    style: TextStyle(
                      color: cor,
                      fontSize: mobile ? 15 : 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detalhe,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppCores.textoCinza.withOpacity(0.85),
                    fontSize: mobile ? 10.5 : 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // FILTROS
  // =========================================================

  Widget _filtros(bool mobile) {
    return Container(
      padding: EdgeInsets.all(mobile ? 10 : 12),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;

          if (w >= 1000) {
            return Row(
              children: [
                Expanded(child: _campoBusca()),
                const SizedBox(width: 10),
                SizedBox(width: 150, child: _dropdownTipo()),
                const SizedBox(width: 10),
                SizedBox(width: 150, child: _dropdownStatus()),
                const SizedBox(width: 10),
                _botaoData(220),
                const SizedBox(width: 6),
                _botaoAtualizar(),
                const SizedBox(width: 6),
                _botaoNovo(),
              ],
            );
          }

          final tercos = (w - 20) / 3;
          final metade = (w - 10) / 2;

          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SizedBox(width: w, child: _campoBusca()),
              SizedBox(
                width: mobile ? metade : tercos,
                child: _dropdownTipo(),
              ),
              SizedBox(
                width: mobile ? metade : tercos,
                child: _dropdownStatus(),
              ),
              _botaoData(mobile ? w : tercos),
              SizedBox(
                width: w,
                child: Row(
                  children: [
                    Expanded(child: _botaoNovo()),
                    const SizedBox(width: 8),
                    _botaoAtualizar(),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _campoBusca() {
    return SizedBox(
      height: 46,
      child: TextField(
        onChanged: (value) {
          setState(() {
            busca = value;
            pagina = 0;
          });
        },
        style: const TextStyle(color: AppCores.textoBranco),
        decoration: InputDecoration(
          hintText: 'Buscar lançamento...',
          hintStyle: const TextStyle(color: AppCores.textoCinza),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: AppCores.primaria,
          ),
          filled: true,
          fillColor: Colors.white.withOpacity(0.04),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _botaoData(double largura) {
    final ativo = filtroPeriodo != null;

    final texto = ativo
        ? '${_dataCurta(filtroPeriodo!.start)} a '
              '${_dataCurta(filtroPeriodo!.end)}'
        : 'Filtrar por data';

    return SizedBox(
      width: largura,
      height: 46,
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _selecionarPeriodo,
              icon: const Icon(
                Icons.calendar_month_rounded,
                color: AppCores.primaria,
                size: 20,
              ),
              label: Text(
                texto,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 13,
                ),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 46),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                side: BorderSide(
                  color: ativo ? AppCores.primaria : AppCores.bordaEscura,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          if (ativo)
            IconButton(
              tooltip: 'Limpar filtro de data',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                setState(() {
                  filtroPeriodo = null;
                  pagina = 0;
                });
              },
              icon: const Icon(
                Icons.close_rounded,
                color: AppCores.despesa,
                size: 20,
              ),
            ),
        ],
      ),
    );
  }

  Widget _botaoAtualizar() {
    return SizedBox(
      width: 46,
      height: 46,
      child: OutlinedButton(
        onPressed: carregando || processando ? null : _carregarLancamentos,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          side: const BorderSide(color: AppCores.bordaEscura),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: const Tooltip(
          message: 'Atualizar',
          child: Icon(
            Icons.refresh_rounded,
            color: AppCores.primaria,
            size: 22,
          ),
        ),
      ),
    );
  }

  Widget _botaoNovo() {
    return SizedBox(
      height: 46,
      child: ElevatedButton.icon(
        onPressed: processando ? null : _novoLancamento,
        icon: const Icon(Icons.add_rounded, size: 20),
        label: const Text('Novo lançamento'),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppCores.primaria,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _dropdownTipo() {
    return SizedBox(
      height: 46,
      child: DropdownButtonFormField<TipoLancamento?>(
        value: filtroTipo,
        isExpanded: true,
        dropdownColor: AppCores.cardEscuro,
        decoration: _inputDecoration('Tipo'),
        style: const TextStyle(color: AppCores.textoBranco, fontSize: 13),
        items: [
          const DropdownMenuItem(value: null, child: Text('Todos')),
          ...TipoLancamento.values.map((tipo) {
            return DropdownMenuItem(
              value: tipo,
              child: Text(
                tipo == TipoLancamento.receita ? 'Receita' : 'Despesa',
              ),
            );
          }),
        ],
        onChanged: (value) {
          setState(() {
            filtroTipo = value;
            pagina = 0;
          });
        },
      ),
    );
  }

  Widget _dropdownStatus() {
    return SizedBox(
      height: 46,
      child: DropdownButtonFormField<StatusLancamento?>(
        value: filtroStatus,
        isExpanded: true,
        dropdownColor: AppCores.cardEscuro,
        decoration: _inputDecoration('Status'),
        style: const TextStyle(color: AppCores.textoBranco, fontSize: 13),
        items: [
          const DropdownMenuItem(value: null, child: Text('Todos')),
          ...StatusLancamento.values.map((status) {
            return DropdownMenuItem(
              value: status,
              child: Text(_nomeStatus(status)),
            );
          }),
        ],
        onChanged: (value) {
          setState(() {
            filtroStatus = value;
            pagina = 0;
          });
        },
      ),
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: AppCores.textoCinza, fontSize: 13),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 12,
      ),
      filled: true,
      fillColor: Colors.white.withOpacity(0.04),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

  // =========================================================
  // ÁREA DA TABELA
  // =========================================================

  Widget _areaTabela(bool fit, bool tabela, bool mobile) {
    final lista = lancamentosFiltrados;

    Widget corpo;

    if (carregando) {
      corpo = const SizedBox(
        height: 220,
        child: Center(
          child: CircularProgressIndicator(color: AppCores.primaria),
        ),
      );
    } else if (lista.isEmpty) {
      corpo = _estadoVazio();
    } else if (fit) {
      corpo = LayoutBuilder(
        builder: (context, c) {
          final disponivel =
              c.maxHeight - _alturaCabecalhoTabela - _alturaRodape;

          final tamanho = (disponivel / _alturaLinha).floor();

          return _conteudoTabela(
            lista,
            tamanho < 3 ? 3 : tamanho,
            true,
            true,
            mobile,
          );
        },
      );
    } else {
      corpo = _conteudoTabela(lista, mobile ? 8 : 10, false, tabela, mobile);
    }

    return Stack(
      children: [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: AppCores.gradienteCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppCores.bordaEscura),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: corpo,
          ),
        ),
        if (processando)
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.25),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Center(
                child: CircularProgressIndicator(color: AppCores.primaria),
              ),
            ),
          ),
      ],
    );
  }

  Widget _conteudoTabela(
    List<LancamentoModel> lista,
    int tamanho,
    bool fit,
    bool tabela,
    bool mobile,
  ) {
    final paginas = (lista.length / tamanho).ceil();

    if (pagina > paginas - 1) pagina = paginas - 1;
    if (pagina < 0) pagina = 0;

    final inicio = pagina * tamanho;
    final fim = (inicio + tamanho) > lista.length
        ? lista.length
        : inicio + tamanho;

    final itens = lista.sublist(inicio, fim);

    final linhas = Column(
      mainAxisSize: fit ? MainAxisSize.max : MainAxisSize.min,
      children: [
        for (final item in itens)
          tabela ? _linhaTabela(item) : _cardMobile(item),
      ],
    );

    final rodape = _rodape(lista.length, itens.length, paginas, mobile);

    if (fit) {
      return Column(
        children: [
          _cabecalhoTabela(),
          Expanded(
            child: ClipRect(
              child: Align(alignment: Alignment.topCenter, child: linhas),
            ),
          ),
          rodape,
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (tabela) _cabecalhoTabela(),
        if (!tabela) const SizedBox(height: 6),
        linhas,
        rodape,
      ],
    );
  }

  // =========================================================
  // TABELA (DESKTOP)
  // =========================================================

  static const List<int> _flex = [30, 17, 12, 16, 13, 12, 16, 13];

  Widget _celula(int i, Widget filho, {Alignment alinhamento = Alignment.centerLeft}) {
    return Expanded(
      flex: _flex[i],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Align(alignment: alinhamento, child: filho),
      ),
    );
  }

  Widget _cabecalhoTabela() {
    const estilo = TextStyle(
      color: AppCores.textoCinza,
      fontWeight: FontWeight.bold,
      fontSize: 12.5,
    );

    Widget t(String s) => Text(s, style: estilo, maxLines: 1);

    return Container(
      height: _alturaCabecalhoTabela,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppCores.bordaEscura)),
      ),
      child: Row(
        children: [
          _celula(0, t('Título / Referência')),
          _celula(1, t('Categoria')),
          _celula(2, t('Tipo')),
          _celula(3, t('Valor')),
          _celula(4, t('Status')),
          _celula(5, t('Data')),
          _celula(6, t('Origem')),
          _celula(7, t('Ações'), alinhamento: Alignment.center),
        ],
      ),
    );
  }

  Widget _linhaTabela(LancamentoModel item) {
    final receita = item.tipo == TipoLancamento.receita;
    final cor = receita ? AppCores.receita : AppCores.despesa;
    final automatico = item.geradoAutomaticamente;
    final origemOS = item.origemAutomacao == 'os';
    final referencia = (item.descricao ?? '').trim();

    return InkWell(
      onTap: origemOS ? () => _abrirDetalhesOS(item) : null,
      child: Container(
        height: _alturaLinha,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: AppCores.bordaEscura.withOpacity(0.6)),
          ),
        ),
        child: Row(
          children: [
            _celula(
              0,
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (origemOS) ...[
                        const Icon(
                          Icons.open_in_new_rounded,
                          color: AppCores.primaria,
                          size: 14,
                        ),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: Text(
                          item.titulo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: origemOS
                                ? AppCores.primaria
                                : AppCores.textoBranco,
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (referencia.isNotEmpty)
                    Text(
                      referencia,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppCores.textoCinza,
                        fontSize: 11.5,
                      ),
                    ),
                ],
              ),
            ),
            _celula(
              1,
              Text(
                item.categoria,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppCores.textoCinza,
                  fontSize: 13,
                ),
              ),
            ),
            _celula(2, _tipoChip(item.tipo, cor)),
            _celula(
              3,
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${receita ? '' : '- '}${_moeda(item.valor)}',
                  maxLines: 1,
                  style: TextStyle(
                    color: cor,
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ),
            _celula(4, _statusChip(item.status)),
            _celula(
              5,
              Text(
                _formatarData(item.dataLancamento),
                maxLines: 1,
                style: const TextStyle(
                  color: AppCores.textoCinza,
                  fontSize: 13,
                ),
              ),
            ),
            _celula(
              6,
              Text(
                _nomeOrigem(item),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: automatico ? AppCores.primaria : AppCores.textoCinza,
                  fontSize: 13,
                ),
              ),
            ),
            _celula(
              7,
              _acoes(item),
              alinhamento: Alignment.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _acoes(LancamentoModel item) {
    final automatico = item.geradoAutomaticamente;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: automatico ? 'Lançamento automático' : 'Editar',
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          padding: EdgeInsets.zero,
          onPressed: automatico || processando
              ? null
              : () => _editarLancamento(item),
          icon: Icon(
            Icons.edit_rounded,
            size: 19,
            color: automatico ? AppCores.textoCinza : AppCores.primaria,
          ),
        ),
        IconButton(
          tooltip:
              automatico ? 'Lançamento automático protegido' : 'Excluir',
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          padding: EdgeInsets.zero,
          onPressed: automatico || processando
              ? null
              : () => _confirmarExclusao(item),
          icon: Icon(
            Icons.delete_rounded,
            size: 19,
            color: automatico ? AppCores.textoCinza : AppCores.despesa,
          ),
        ),
      ],
    );
  }

  // =========================================================
  // CARD (CELULAR / TELA ESTREITA)
  // =========================================================

  Widget _cardMobile(LancamentoModel item) {
    final receita = item.tipo == TipoLancamento.receita;
    final cor = receita ? AppCores.receita : AppCores.despesa;
    final origemOS = item.origemAutomacao == 'os';

    return InkWell(
      onTap: origemOS ? () => _abrirDetalhesOS(item) : null,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: AppCores.bordaEscura.withOpacity(0.6)),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (origemOS) ...[
                        const Icon(
                          Icons.open_in_new_rounded,
                          color: AppCores.primaria,
                          size: 14,
                        ),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: Text(
                          item.titulo,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: origemOS
                                ? AppCores.primaria
                                : AppCores.textoBranco,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${item.categoria} · ${_nomeOrigem(item)} · '
                    '${_formatarData(item.dataLancamento)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppCores.textoCinza,
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _tipoChip(item.tipo, cor),
                      _statusChip(item.status),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${receita ? '' : '- '}${_moeda(item.valor)}',
                  style: TextStyle(
                    color: cor,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                _acoes(item),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================
  // RODAPÉ / PAGINAÇÃO
  // =========================================================

  Widget _rodape(int total, int naPagina, int paginas, bool mobile) {
    final texto = Text(
      'Mostrando $naPagina de $total lançamento${total == 1 ? '' : 's'}',
      style: const TextStyle(color: AppCores.textoCinza, fontSize: 12.5),
    );

    final botoes = _botoesPagina(paginas);

    return Container(
      constraints: const BoxConstraints(minHeight: _alturaRodape),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppCores.bordaEscura)),
      ),
      child: mobile
          ? Column(
              children: [
                texto,
                if (paginas > 1) ...[const SizedBox(height: 8), botoes],
              ],
            )
          : Row(
              children: [
                Expanded(child: texto),
                if (paginas > 1) botoes,
              ],
            ),
    );
  }

  Widget _botoesPagina(int paginas) {
    int ini = pagina - 2;
    int fim = pagina + 2;

    if (ini < 0) {
      fim += -ini;
      ini = 0;
    }

    if (fim > paginas - 1) {
      ini -= fim - (paginas - 1);
      fim = paginas - 1;
    }

    if (ini < 0) ini = 0;

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: [
        _botaoPag('«', pagina > 0, () => setState(() => pagina = 0)),
        _botaoPag('‹', pagina > 0, () => setState(() => pagina--)),
        for (int i = ini; i <= fim; i++)
          _botaoPag(
            '${i + 1}',
            true,
            () => setState(() => pagina = i),
            ativo: i == pagina,
          ),
        _botaoPag(
          '›',
          pagina < paginas - 1,
          () => setState(() => pagina++),
        ),
        _botaoPag(
          '»',
          pagina < paginas - 1,
          () => setState(() => pagina = paginas - 1),
        ),
      ],
    );
  }

  Widget _botaoPag(
    String texto,
    bool habilitado,
    VoidCallback acao, {
    bool ativo = false,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: habilitado && !ativo ? acao : null,
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: ativo ? AppCores.primaria : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: ativo ? AppCores.primaria : AppCores.bordaEscura,
          ),
        ),
        child: Text(
          texto,
          style: TextStyle(
            color: habilitado
                ? AppCores.textoBranco
                : AppCores.textoCinza.withOpacity(0.5),
            fontWeight: ativo ? FontWeight.bold : FontWeight.normal,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  // =========================================================
  // ESTADO VAZIO
  // =========================================================

  Widget _estadoVazio() {
    return SizedBox(
      height: 260,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.receipt_long_outlined,
                size: 56,
                color: AppCores.textoCinza,
              ),
              const SizedBox(height: 12),
              const Text(
                'Nenhum lançamento encontrado',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Cadastre um lançamento ou altere os filtros.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppCores.textoCinza),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _novoLancamento,
                icon: const Icon(Icons.add),
                label: const Text('Novo lançamento'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================
  // CHIP TIPO
  // =========================================================

  Widget _tipoChip(TipoLancamento tipo, Color cor) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: cor.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        tipo == TipoLancamento.receita ? 'Receita' : 'Despesa',
        style: TextStyle(
          color: cor,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  // =========================================================
  // CHIP STATUS
  // =========================================================

  Widget _statusChip(StatusLancamento status) {
    final Color cor;

    switch (status) {
      case StatusLancamento.pago:
        cor = AppCores.receita;
        break;
      case StatusLancamento.pendente:
        cor = Colors.orange;
        break;
      case StatusLancamento.vencido:
        cor = AppCores.despesa;
        break;
      case StatusLancamento.cancelado:
        cor = AppCores.textoCinza;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: cor.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        _nomeStatus(status).toUpperCase(),
        style: TextStyle(
          color: cor,
          fontWeight: FontWeight.bold,
          fontSize: 11,
        ),
      ),
    );
  }

  // =========================================================
  // NOMES DOS STATUS
  // =========================================================

  String _nomeStatus(StatusLancamento status) {
    switch (status) {
      case StatusLancamento.pendente:
        return 'Pendente';
      case StatusLancamento.pago:
        return 'Pago';
      case StatusLancamento.vencido:
        return 'Vencido';
      case StatusLancamento.cancelado:
        return 'Cancelado';
    }
  }

}
