import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../compartilhado/tema_cores.dart';
import '../../gastos/modelos/gasto_model.dart';
import 'aprovacao_gastos_repositorio.dart';

String _brl(double v) {
  final negativo = v < 0;
  final partes = v.abs().toStringAsFixed(2).split('.');
  final inteiro = partes[0];
  final buffer = StringBuffer();
  for (var i = 0; i < inteiro.length; i++) {
    if (i > 0 && (inteiro.length - i) % 3 == 0) buffer.write('.');
    buffer.write(inteiro[i]);
  }
  return '${negativo ? '-' : ''}R\$ $buffer,${partes[1]}';
}

String _data(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Tela do gestor para revisar os gastos dos técnicos:
/// aprovar, reprovar (com motivo), editar categoria/valor e devolver para
/// "aguardando aprovação".
class TelaAprovacaoGastos extends StatefulWidget {
  final int mes;
  final int ano;

  const TelaAprovacaoGastos({super.key, required this.mes, required this.ano});

  @override
  State<TelaAprovacaoGastos> createState() => _TelaAprovacaoGastosState();
}

class _TelaAprovacaoGastosState extends State<TelaAprovacaoGastos> {
  final _repo = AprovacaoGastosRepositorio();
  final _busca = TextEditingController();

  List<GastoRevisao> _todos = [];
  bool _carregando = true;
  bool _salvando = false;
  String? _erro;

  String _aba = 'pendente'; // pendente | aprovado | rejeitado
  bool _soMes = true;
  String? _tecnico; // id
  String? _categoria;
  final Set<String> _marcados = {};
  bool _alterou = false;

  static const _meses = [
    'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho', 'Julho',
    'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
  ];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      final inicio = _soMes ? DateTime(widget.ano, widget.mes, 1) : null;
      final fim = _soMes ? DateTime(widget.ano, widget.mes + 1, 1) : null;
      final lista = await _repo.listar(inicio: inicio, fim: fim);

      if (!mounted) return;

      setState(() {
        _todos = lista;
        _marcados.clear();
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erro = 'Não foi possível carregar os gastos.';
      });
    }
  }

  // ---------------------------------------------------------------- filtros

  List<GastoRevisao> get _daAba => _todos.where((g) => g.status == _aba).toList();

  List<GastoRevisao> get _visiveis {
    final q = _busca.text.trim().toLowerCase();

    return _daAba.where((g) {
      if (_tecnico != null && g.tecnicoId != _tecnico) return false;
      if (_categoria != null && g.categoria != _categoria) return false;
      if (q.isNotEmpty) {
        final alvo = '${g.descricao} ${g.tecnicoNome} ${g.categoria} '
                '${g.numeroOs ?? ''} ${g.clienteOs ?? ''}'
            .toLowerCase();
        if (!alvo.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  int _contar(String status) => _todos.where((g) => g.status == status).length;

  double _soma(Iterable<GastoRevisao> l) => l.fold(0.0, (a, g) => a + g.valor);

  // ------------------------------------------------------------------ ações

  Future<void> _executar(
    List<String> ids,
    String status, {
    String? observacao,
    String? categoria,
    double? valor,
    required String sucesso,
  }) async {
    if (_salvando || ids.isEmpty) return;
    setState(() => _salvando = true);

    final erro = await _repo.revisar(
      ids: ids,
      status: status,
      observacao: observacao,
      categoria: categoria,
      valor: valor,
    );

    if (!mounted) return;

    setState(() => _salvando = false);

    if (erro != null) {
      _aviso(erro, erro: true);
      return;
    }

    _alterou = true;
    _aviso(sucesso);
    await _carregar();
  }

  void _aviso(String texto, {bool erro = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: erro ? AppCores.cancelado : AppCores.concluido,
      ),
    );
  }

  Future<void> _aprovar(List<GastoRevisao> gastos) async {
    await _executar(
      gastos.map((g) => g.id).toList(),
      'aprovado',
      sucesso: gastos.length == 1
          ? 'Gasto aprovado.'
          : '${gastos.length} gastos aprovados.',
    );
  }

  Future<void> _reprovar(List<GastoRevisao> gastos) async {
    final motivo = await _pedirMotivo(gastos.length);
    if (motivo == null) return;

    await _executar(
      gastos.map((g) => g.id).toList(),
      'rejeitado',
      observacao: motivo,
      sucesso: gastos.length == 1
          ? 'Gasto reprovado.'
          : '${gastos.length} gastos reprovados.',
    );
  }

  Future<void> _voltarAguardando(GastoRevisao g) async {
    await _executar(
      [g.id],
      'pendente',
      sucesso: 'Gasto voltou para aguardando aprovação.',
    );
  }

  Future<String?> _pedirMotivo(int qtd) async {
    final c = TextEditingController();
    String? erro;

    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: AppCores.cardEscuro,
          title: Text(
            qtd == 1 ? 'Reprovar gasto' : 'Reprovar $qtd gastos',
            style: const TextStyle(color: AppCores.textoPrincipal),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Explique o motivo. O técnico poderá ver essa observação.',
                style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: c,
                maxLines: 3,
                maxLength: 400,
                autofocus: true,
                style: const TextStyle(color: AppCores.textoPrincipal),
                decoration: InputDecoration(
                  hintText: 'Ex.: sem nota fiscal / valor acima do combinado',
                  errorText: erro,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppCores.cancelado),
              onPressed: () {
                if (c.text.trim().length < 3) {
                  setD(() => erro = 'Informe o motivo');
                  return;
                }
                Navigator.pop(ctx, c.text.trim());
              },
              child: const Text('Reprovar'),
            ),
          ],
        ),
      ),
    );

    c.dispose();
    return r;
  }

  Future<void> _editar(GastoRevisao g) async {
    final valorC = TextEditingController(
      text: g.valor.toStringAsFixed(2).replaceAll('.', ','),
    );
    final obsC = TextEditingController();

    final categorias = <String>{...CategoriasGastos.todas, g.categoria}.toList();
    var cat = g.categoria;
    var status = g.status;
    String? erro;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: AppCores.cardEscuro,
          title: const Text(
            'Editar gasto',
            style: TextStyle(color: AppCores.textoPrincipal),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${g.tecnicoNome} • ${_data(g.data)}',
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: cat,
                  dropdownColor: AppCores.cardEscuro,
                  decoration: const InputDecoration(labelText: 'Categoria'),
                  items: [
                    for (final c in categorias)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) => setD(() => cat = v ?? cat),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: valorC,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: AppCores.textoPrincipal),
                  decoration: InputDecoration(
                    labelText: 'Valor (R\$)',
                    errorText: erro,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Situação',
                  style: TextStyle(color: AppCores.textoSecundario, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final s in const [
                      ['pendente', 'Aguardando'],
                      ['aprovado', 'Aprovado'],
                      ['rejeitado', 'Reprovado'],
                    ])
                      ChoiceChip(
                        label: Text(s[1]),
                        selected: status == s[0],
                        onSelected: (_) => setD(() => status = s[0]),
                      ),
                  ],
                ),
                if (status == 'rejeitado') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: obsC,
                    maxLines: 2,
                    style: const TextStyle(color: AppCores.textoPrincipal),
                    decoration: const InputDecoration(
                      labelText: 'Motivo da reprovação',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final v = double.tryParse(
                  valorC.text.trim().replaceAll('.', '').replaceAll(',', '.'),
                );
                if (v == null || v <= 0) {
                  setD(() => erro = 'Valor inválido');
                  return;
                }
                if (status == 'rejeitado' && obsC.text.trim().length < 3) {
                  setD(() => erro = 'Informe o motivo da reprovação');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );

    final valorTexto = valorC.text.trim();
    final obs = obsC.text.trim();
    valorC.dispose();
    obsC.dispose();

    if (ok != true) return;

    final v = double.tryParse(valorTexto.replaceAll('.', '').replaceAll(',', '.'));
    if (v == null) return;

    final mudouCat = cat != g.categoria;
    final mudouValor = (v - g.valor).abs() >= 0.005;

    if (!mudouCat && !mudouValor && status == g.status) {
      _aviso('Nada foi alterado.');
      return;
    }

    await _executar(
      [g.id],
      status,
      observacao: status == 'rejeitado'
          ? obs
          : (status == g.status ? g.observacaoRevisao : null),
      categoria: mudouCat ? cat : null,
      valor: mudouValor ? v : null,
      sucesso: 'Gasto atualizado.',
    );
  }

  Future<void> _abrirComprovante(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      _aviso('Comprovante indisponível.', erro: true);
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  // ------------------------------------------------------------------- tela

  @override
  Widget build(BuildContext context) {
    final lista = _visiveis;
    final marcadosNaLista = lista.where((g) => _marcados.contains(g.id)).toList();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _alterou);
      },
      child: Scaffold(
        backgroundColor: AppCores.fundoEscuro,
        appBar: AppBar(
          backgroundColor: AppCores.navbar,
          title: const Text('Revisão de gastos'),
          leading: BackButton(onPressed: () => Navigator.pop(context, _alterou)),
          actions: [
            IconButton(
              tooltip: 'Atualizar',
              onPressed: _carregando ? null : _carregar,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        bottomNavigationBar: marcadosNaLista.isEmpty
            ? null
            : _barraEmLote(marcadosNaLista),
        body: Column(
          children: [
            _cabecalho(),
            Expanded(child: _corpo(lista)),
          ],
        ),
      ),
    );
  }

  Widget _cabecalho() {
    final tecnicos = <String, String>{
      for (final g in _todos) g.tecnicoId: g.tecnicoNome,
    };
    final categorias = _todos.map((g) => g.categoria).toSet().toList()..sort();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _aba_('pendente', 'Aguardando', AppCores.pendente),
              _aba_('aprovado', 'Aprovados', AppCores.concluido),
              _aba_('rejeitado', 'Reprovados', AppCores.cancelado),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                label: Text('${_meses[widget.mes - 1]}/${widget.ano}'),
                selected: _soMes,
                onSelected: (_) {
                  if (_soMes) return;
                  _soMes = true;
                  _carregar();
                },
              ),
              ChoiceChip(
                label: const Text('Todo o período'),
                selected: !_soMes,
                onSelected: (_) {
                  if (!_soMes) return;
                  _soMes = false;
                  _carregar();
                },
              ),
              _filtro(
                'Técnico',
                _tecnico,
                tecnicos,
                (v) => setState(() => _tecnico = v),
              ),
              _filtro(
                'Categoria',
                _categoria,
                {for (final c in categorias) c: c},
                (v) => setState(() => _categoria = v),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _busca,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(color: AppCores.textoPrincipal),
            decoration: const InputDecoration(
              hintText: 'Buscar por descrição, técnico, OS...',
              prefixIcon: Icon(Icons.search),
              isDense: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _aba_(String status, String nome, Color cor) {
    final sel = _aba == status;
    final itens = _todos.where((g) => g.status == status);

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => setState(() {
        _aba = status;
        _marcados.clear();
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: sel ? cor.withValues(alpha: 0.18) : AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: sel ? cor : AppCores.bordaEscura),
        ),
        child: Text(
          '$nome (${_contar(status)}) • ${_brl(_soma(itens))}',
          style: TextStyle(
            color: sel ? cor : AppCores.textoSecundario,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _filtro(
    String rotulo,
    String? atual,
    Map<String, String> opcoes,
    void Function(String?) mudou,
  ) {
    return PopupMenuButton<String?>(
      tooltip: rotulo,
      color: AppCores.cardEscuro,
      onSelected: mudou,
      itemBuilder: (_) => [
        PopupMenuItem<String?>(value: null, child: Text('Todos ($rotulo)')),
        for (final e in opcoes.entries)
          PopupMenuItem<String?>(value: e.key, child: Text(e.value)),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: atual == null ? AppCores.bordaEscura : AppCores.primaria,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              atual == null ? rotulo : (opcoes[atual] ?? rotulo),
              style: const TextStyle(
                color: AppCores.textoPrincipal,
                fontSize: 13,
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _corpo(List<GastoRevisao> lista) {
    if (_carregando) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_erro != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_erro!, style: const TextStyle(color: AppCores.textoSecundario)),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _carregar, child: const Text('Tentar de novo')),
          ],
        ),
      );
    }

    if (lista.isEmpty) {
      final msg = switch (_aba) {
        'pendente' => 'Nenhum gasto aguardando aprovação.',
        'aprovado' => 'Nenhum gasto aprovado neste filtro.',
        _ => 'Nenhum gasto reprovado neste filtro.',
      };
      return Center(
        child: Text(msg, style: const TextStyle(color: AppCores.textoSecundario)),
      );
    }

    final todosMarcados = lista.every((g) => _marcados.contains(g.id));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        if (_aba != 'aprovado' || lista.length > 1)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() {
                if (todosMarcados) {
                  _marcados.clear();
                } else {
                  _marcados.addAll(lista.map((g) => g.id));
                }
              }),
              icon: Icon(
                todosMarcados ? Icons.check_box : Icons.check_box_outline_blank,
              ),
              label: Text(todosMarcados ? 'Desmarcar todos' : 'Selecionar todos'),
            ),
          ),
        for (final g in lista) _itemGasto(g),
      ],
    );
  }

  Widget _itemGasto(GastoRevisao g) {
    final cor = g.aprovado
        ? AppCores.concluido
        : g.rejeitado
            ? AppCores.cancelado
            : AppCores.pendente;
    final marcado = _marcados.contains(g.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: marcado ? AppCores.primaria : AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Checkbox(
                value: marcado,
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _marcados.add(g.id);
                  } else {
                    _marcados.remove(g.id);
                  }
                }),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.categoria,
                      style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${g.tecnicoNome} • ${_data(g.data)}',
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                _brl(g.valor),
                style: TextStyle(
                  color: cor,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            g.descricao,
            style: const TextStyle(color: AppCores.textoPrincipal, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              if (g.numeroOs != null)
                _info(
                  Icons.assignment_outlined,
                  'OS ${g.numeroOs}${g.clienteOs != null ? ' • ${g.clienteOs}' : ''}',
                ),
              if (g.formaPagamento != null)
                _info(Icons.payments_outlined, g.formaPagamento!),
            ],
          ),
          if (g.observacaoRevisao != null) ...[
            const SizedBox(height: 6),
            Text(
              'Observação: ${g.observacaoRevisao}',
              style: TextStyle(color: cor, fontSize: 12),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (!g.aprovado)
                _botao('Aprovar', Icons.check, AppCores.concluido, () => _aprovar([g])),
              if (!g.rejeitado)
                _botao('Reprovar', Icons.close, AppCores.cancelado, () => _reprovar([g])),
              _botao('Editar', Icons.edit_outlined, AppCores.primaria, () => _editar(g)),
              if (!g.pendente)
                _botao(
                  'Voltar p/ aguardando',
                  Icons.undo,
                  AppCores.pendente,
                  () => _voltarAguardando(g),
                ),
              if (g.comprovanteUrl != null)
                _botao(
                  'Comprovante',
                  Icons.receipt_long_outlined,
                  AppCores.textoSecundario,
                  () => _abrirComprovante(g.comprovanteUrl!),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _info(IconData i, String t) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(i, size: 14, color: AppCores.textoSecundario),
          const SizedBox(width: 4),
          Text(t, style: const TextStyle(color: AppCores.textoSecundario, fontSize: 12)),
        ],
      );

  Widget _botao(String t, IconData i, Color c, VoidCallback f) => OutlinedButton.icon(
        onPressed: _salvando ? null : f,
        icon: Icon(i, size: 16, color: c),
        label: Text(t, style: TextStyle(color: c, fontSize: 12)),
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: c.withValues(alpha: 0.6)),
          visualDensity: VisualDensity.compact,
        ),
      );

  Widget _barraEmLote(List<GastoRevisao> sel) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: const BoxDecoration(
          color: AppCores.navbar,
          border: Border(top: BorderSide(color: AppCores.bordaEscura)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${sel.length} selecionado(s) • ${_brl(_soma(sel))}',
                style: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (_aba != 'aprovado')
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppCores.concluido),
                onPressed: _salvando ? null : () => _aprovar(sel),
                icon: const Icon(Icons.check),
                label: const Text('Aprovar'),
              ),
            const SizedBox(width: 8),
            if (_aba != 'rejeitado')
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppCores.cancelado),
                onPressed: _salvando ? null : () => _reprovar(sel),
                icon: const Icon(Icons.close),
                label: const Text('Reprovar'),
              ),
          ],
        ),
      ),
    );
  }
}
