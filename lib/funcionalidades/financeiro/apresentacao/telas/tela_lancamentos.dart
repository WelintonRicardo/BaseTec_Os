
import 'package:flutter/material.dart';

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
  final LancamentosController controller = LancamentosController();

  String busca = '';

  TipoLancamento? filtroTipo;
  StatusLancamento? filtroStatus;
  DateTime? filtroData;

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
  // CADASTRAR LANÇAMENTO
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
  // FILTRO DE DATA
  // =========================================================

  Future<void> _selecionarData() async {
    final agora = DateTime.now();

    final selecionada = await showDatePicker(
      context: context,
      initialDate: filtroData ?? agora,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Selecione a data dos lançamentos',
      cancelText: 'Cancelar',
      confirmText: 'Selecionar',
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

    if (selecionada != null && mounted) {
      setState(() {
        filtroData = DateTime(
          selecionada.year,
          selecionada.month,
          selecionada.day,
        );
      });
    }
  }

  void _limparData() {
    setState(() => filtroData = null);
  }

  bool _mesmaData(DateTime a, DateTime b) {
    return a.year == b.year &&
        a.month == b.month &&
        a.day == b.day;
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
  // LISTA FILTRADA - MAIS RECENTES PRIMEIRO
  // =========================================================

  List<LancamentoModel> get lancamentosFiltrados {
    final lista = controller.lancamentos.where((item) {
      final termo = busca.toLowerCase();

      final matchBusca =
          item.titulo.toLowerCase().contains(termo) ||
          item.categoria.toLowerCase().contains(termo) ||
          (item.descricao ?? '').toLowerCase().contains(termo) ||
          _nomeOrigem(item).toLowerCase().contains(termo);

      final matchTipo = filtroTipo == null || item.tipo == filtroTipo;

      final matchStatus =
          filtroStatus == null || item.status == filtroStatus;

      final matchData = filtroData == null ||
          _mesmaData(item.dataLancamento, filtroData!);

      return matchBusca && matchTipo && matchStatus && matchData;
    }).toList();

    lista.sort(
      (a, b) => b.dataLancamento.compareTo(a.dataLancamento),
    );

    return lista;
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        title: const Text(
          'Lançamentos Financeiros',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: carregando || processando
                ? null
                : _carregarLancamentos,
            icon: const Icon(
              Icons.refresh_rounded,
              color: AppCores.primaria,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: ElevatedButton.icon(
              onPressed: processando ? null : _novoLancamento,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Novo lançamento'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppCores.primaria,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: AppCores.gradienteFundo,
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                _filtros(),
                const SizedBox(height: 20),
                Expanded(child: _conteudo()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================
  // CONTEÚDO
  // =========================================================

  Widget _conteudo() {
    if (carregando) {
      return const Center(
        child: CircularProgressIndicator(
          color: AppCores.primaria,
        ),
      );
    }

    final lista = lancamentosFiltrados;

    if (lista.isEmpty) {
      return _estadoVazio();
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 56,
                dataRowMinHeight: 68,
                dataRowMaxHeight: 76,
                headingTextStyle: const TextStyle(
                  color: AppCores.textoBranco,
                  fontWeight: FontWeight.bold,
                ),
                columns: const [
                  DataColumn(label: Text('Título')),
                  DataColumn(label: Text('Categoria')),
                  DataColumn(label: Text('Tipo')),
                  DataColumn(label: Text('Valor')),
                  DataColumn(label: Text('Status')),
                  DataColumn(label: Text('Data')),
                  DataColumn(label: Text('Origem')),
                  DataColumn(label: Text('Ações')),
                ],
                rows: lista.map((item) {
                  final cor = item.tipo == TipoLancamento.receita
                      ? AppCores.receita
                      : AppCores.despesa;

                  final automatico = item.geradoAutomaticamente;
                  final origemOS = item.origemAutomacao == 'os';

                  return DataRow(
                    cells: [
                      DataCell(
                        SizedBox(
                          width: 180,
                          child: Row(
                            children: [
                              if (origemOS) ...[
                                const Icon(
                                  Icons.open_in_new_rounded,
                                  color: AppCores.primaria,
                                  size: 15,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Expanded(
                                child: Text(
                                  item.titulo,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: origemOS
                                        ? AppCores.primaria
                                        : AppCores.textoBranco,
                                    fontWeight: origemOS
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        onTap: origemOS
                            ? () => _abrirDetalhesOS(item)
                            : null,
                      ),
                      DataCell(
                        Text(
                          item.categoria,
                          style: const TextStyle(
                            color: AppCores.textoCinza,
                          ),
                        ),
                      ),
                      DataCell(_tipoChip(item.tipo, cor)),
                      DataCell(
                        Text(
                          'R\$ ${item.valor.toStringAsFixed(2)}',
                          style: TextStyle(
                            color: cor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      DataCell(_statusChip(item.status)),
                      DataCell(
                        Text(
                          _formatarData(item.dataLancamento),
                          style: const TextStyle(
                            color: AppCores.textoCinza,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          _nomeOrigem(item),
                          style: TextStyle(
                            color: automatico
                                ? AppCores.primaria
                                : AppCores.textoCinza,
                          ),
                        ),
                      ),
                      DataCell(
                        Row(
                          children: [
                            IconButton(
                              tooltip: automatico
                                  ? 'Lançamento automático'
                                  : 'Editar',
                              onPressed: automatico
                                  ? null
                                  : () {
                                      _mensagem(
                                        'A edição será habilitada após '
                                        'a integração do formulário de edição.',
                                      );
                                    },
                              icon: Icon(
                                Icons.edit_rounded,
                                color: automatico
                                    ? AppCores.textoCinza
                                    : AppCores.primaria,
                              ),
                            ),
                            IconButton(
                              tooltip: automatico
                                  ? 'Lançamento automático protegido'
                                  : 'Excluir',
                              onPressed: automatico || processando
                                  ? null
                                  : () => _confirmarExclusao(item),
                              icon: Icon(
                                Icons.delete_rounded,
                                color: automatico
                                    ? AppCores.textoCinza
                                    : AppCores.despesa,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
          if (processando)
            Positioned.fill(
              child: Container(
                color: Colors.black.withOpacity(0.25),
                child: const Center(
                  child: CircularProgressIndicator(
                    color: AppCores.primaria,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // =========================================================
  // ESTADO VAZIO
  // =========================================================

  Widget _estadoVazio() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.receipt_long_outlined,
              size: 64,
              color: AppCores.textoCinza,
            ),
            const SizedBox(height: 16),
            const Text(
              'Nenhum lançamento encontrado',
              style: TextStyle(
                color: AppCores.textoBranco,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Cadastre um lançamento ou altere os filtros.',
              style: TextStyle(color: AppCores.textoCinza),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _novoLancamento,
              icon: const Icon(Icons.add),
              label: const Text('Novo lançamento'),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================
  // FILTROS
  // =========================================================

  Widget _filtros() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 14,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 300,
            child: TextField(
              onChanged: (value) {
                setState(() => busca = value);
              },
              style: const TextStyle(
                color: AppCores.textoBranco,
              ),
              decoration: InputDecoration(
                hintText: 'Buscar lançamento...',
                hintStyle: const TextStyle(
                  color: AppCores.textoCinza,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppCores.primaria,
                ),
                filled: true,
                fillColor: Colors.white.withOpacity(0.03),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          _dropdownTipo(),
          _dropdownStatus(),
          _filtroData(),
        ],
      ),
    );
  }

  // =========================================================
  // BOTÃO FILTRO DATA
  // =========================================================

  Widget _filtroData() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        OutlinedButton.icon(
          onPressed: _selecionarData,
          icon: const Icon(
            Icons.calendar_month_rounded,
            color: AppCores.primaria,
          ),
          label: Text(
            filtroData == null
                ? 'Filtrar por data'
                : _formatarData(filtroData!),
            style: const TextStyle(
              color: AppCores.textoBranco,
            ),
          ),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 18,
            ),
            side: const BorderSide(color: AppCores.bordaEscura),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        if (filtroData != null)
          IconButton(
            tooltip: 'Limpar filtro de data',
            onPressed: _limparData,
            icon: const Icon(
              Icons.close_rounded,
              color: AppCores.despesa,
            ),
          ),
      ],
    );
  }

  // =========================================================
  // DROPDOWN TIPO
  // =========================================================

  Widget _dropdownTipo() {
    return SizedBox(
      width: 200,
      child: DropdownButtonFormField<TipoLancamento?>(
        value: filtroTipo,
        dropdownColor: AppCores.cardEscuro,
        decoration: _inputDecoration('Tipo'),
        style: const TextStyle(color: AppCores.textoBranco),
        items: [
          const DropdownMenuItem(
            value: null,
            child: Text('Todos'),
          ),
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
          setState(() => filtroTipo = value);
        },
      ),
    );
  }

  // =========================================================
  // DROPDOWN STATUS
  // =========================================================

  Widget _dropdownStatus() {
    return SizedBox(
      width: 200,
      child: DropdownButtonFormField<StatusLancamento?>(
        value: filtroStatus,
        dropdownColor: AppCores.cardEscuro,
        decoration: _inputDecoration('Status'),
        style: const TextStyle(color: AppCores.textoBranco),
        items: [
          const DropdownMenuItem(
            value: null,
            child: Text('Todos'),
          ),
          ...StatusLancamento.values.map((status) {
            return DropdownMenuItem(
              value: status,
              child: Text(_nomeStatus(status)),
            );
          }),
        ],
        onChanged: (value) {
          setState(() => filtroStatus = value);
        },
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

  // =========================================================
  // INPUT DECORATION
  // =========================================================

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(
        color: AppCores.textoCinza,
      ),
      filled: true,
      fillColor: Colors.white.withOpacity(0.03),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    );
  }
}
