// lib/funcionalidades/orcamentos/apresentacao/telas/tela_orcamento_form.dart

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../dados/orcamento_modelos.dart';
import '../../dados/orcamento_repositorio.dart';
import '../widgets/orcamento_widgets.dart';

/// O que voltou do formulário. [enviar] = abrir o WhatsApp em seguida.
typedef ResultadoOrcamento = ({Orcamento orcamento, bool enviar});

class TelaOrcamentoForm extends StatefulWidget {
  const TelaOrcamentoForm({super.key, this.orcamento, this.copiar = false});

  final Orcamento? orcamento;

  /// true = usa [orcamento] só como modelo para um novo.
  final bool copiar;

  @override
  State<TelaOrcamentoForm> createState() => _TelaOrcamentoFormState();
}

class _LinhaItem {
  _LinhaItem(this.tipo, {String descricao = '', double qtd = 1, double valor = 0})
      : descricao = TextEditingController(text: descricao),
        quantidade = TextEditingController(text: OrcFmt.quantidade(qtd)),
        valor = TextEditingController(text: OrcFmt.campo(valor));

  TipoItem tipo;
  final TextEditingController descricao;
  final TextEditingController quantidade;
  final TextEditingController valor;

  double get qtd => OrcFmt.numero(quantidade.text) ?? 0;
  double get preco => OrcFmt.numero(valor.text) ?? 0;

  ItemOrcamento get item => ItemOrcamento(
        tipo: tipo,
        descricao: descricao.text,
        quantidade: qtd,
        valor: preco,
      );

  void dispose() {
    descricao.dispose();
    quantidade.dispose();
    valor.dispose();
  }
}

class _TelaOrcamentoFormState extends State<TelaOrcamentoForm> {
  final _repo = OrcamentoRepositorio();
  final _form = GlobalKey<FormState>();

  static const _camposTexto = [
    'cliente_nome', 'cliente_telefone', 'cliente_email', //
    'cep', 'rua', 'numero_casa', 'complemento', 'bairro', 'cidade', 'estado',
    'servico', 'descricao', 'equipamento', 'marca', 'modelo',
    'condicoes_pagamento', 'observacoes', 'notas_internas',
  ];

  late final Map<String, TextEditingController> _c = {
    for (final campo in _camposTexto)
      campo: TextEditingController(text: widget.orcamento?.t(campo) ?? ''),
  };

  final _desconto = TextEditingController();
  final _garantia = TextEditingController(text: '90');
  final _validadeTexto = TextEditingController();

  final List<_LinhaItem> _itens = [];
  DateTime _validade = DateTime.now().add(const Duration(days: 15));

  List<Map<String, dynamic>> _tecnicos = [];
  String _tecnicoId = '';
  String _tecnicoNome = '';

  List<Map<String, dynamic>> _sugestoes = [];
  Timer? _esperaBusca;
  int _buscaId = 0;
  String _ultimoCep = '';

  bool _salvando = false;
  bool _mexeu = false;

  bool get _editando => widget.orcamento != null && !widget.copiar;

  @override
  void initState() {
    super.initState();

    final o = widget.orcamento;
    if (o != null) {
      _desconto.text = OrcFmt.campo(o.desconto);
      _garantia.text = '${o.garantiaDias}';
      _tecnicoId = o.tecnicoId;
      _tecnicoNome = o.tecnico;
      _ultimoCep = o.t('cep').replaceAll(RegExp(r'\D'), '');
      // Orçamento vencido (ou sem data) volta com validade nova: é o que
      // "Renovar validade" promete.
      final hoje = DateTime.now();
      final hojeDia = DateTime(hoje.year, hoje.month, hoje.day);
      if (_editando && o.validade != null && !o.validade!.isBefore(hojeDia)) {
        _validade = o.validade!;
      }
      for (final i in o.itens) {
        _itens.add(_LinhaItem(
          i.tipo,
          descricao: i.descricao,
          qtd: i.quantidade,
          valor: i.valor,
        ));
      }
    }
    if (_itens.isEmpty) _itens.add(_LinhaItem(TipoItem.maoObra));

    _validadeTexto.text = OrcFmt.data(_validade);
    _carregarApoio();
  }

  Future<void> _carregarApoio() async {
    try {
      final tecnicos = await _repo.tecnicos();
      if (mounted) setState(() => _tecnicos = tecnicos);
    } catch (e) {
      debugPrint('ORÇAMENTO: técnicos não carregados: $e');
    }

    if (_editando) return;

    final p = await _repo.padroes();
    if (!mounted || _mexeuNosPadroes) return;

    final jaMexeu = _mexeu;
    setState(() {
      _validade = DateTime.now().add(Duration(days: p.validadeDias));
      _validadeTexto.text = OrcFmt.data(_validade);

      if (widget.orcamento == null) {
        _garantia.text = '${p.garantiaDias}';
        if (_c['condicoes_pagamento']!.text.isEmpty) {
          _c['condicoes_pagamento']!.text = p.condicoes;
        }
        if (_c['observacoes']!.text.isEmpty) {
          _c['observacoes']!.text = p.observacoes;
        }
      }
      // Preencher os padrões não conta como alteração de quem está usando.
      _mexeu = jaMexeu;
    });
  }

  bool _mexeuNosPadroes = false;

  @override
  void dispose() {
    _esperaBusca?.cancel();
    for (final c in _c.values) {
      c.dispose();
    }
    for (final i in _itens) {
      i.dispose();
    }
    _desconto.dispose();
    _garantia.dispose();
    _validadeTexto.dispose();
    super.dispose();
  }

  // ----------------------------------------------------------
  // CLIENTE E CEP
  // ----------------------------------------------------------

  void _buscarCliente(String texto) {
    _esperaBusca?.cancel();
    final id = ++_buscaId;

    if (texto.trim().length < 2) {
      if (_sugestoes.isNotEmpty) setState(() => _sugestoes = []);
      return;
    }

    _esperaBusca = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await _repo.buscarClientes(texto);
        if (mounted && id == _buscaId) setState(() => _sugestoes = r);
      } catch (e) {
        debugPrint('ORÇAMENTO: busca de cliente: $e');
      }
    });
  }

  void _usarCliente(Map<String, dynamic> m) {
    String t(String k) => (m[k] ?? '').toString().trim();

    _buscaId++;
    _ultimoCep = t('cep').replaceAll(RegExp(r'\D'), '');

    setState(() {
      _mexeu = true;
      _sugestoes = [];
      _c['cliente_nome']!.text = t('nome_segurado');
      _c['cliente_telefone']!.text = t('telefone');
      for (final k in const [
        'cep', 'rua', 'complemento', 'bairro', 'cidade', 'estado', //
      ]) {
        _c[k]!.text = t(k);
      }
      _c['numero_casa']!.text = t('numero');
    });
    FocusScope.of(context).unfocus();
  }

  Future<void> _buscarCep(String texto) async {
    final cep = texto.replaceAll(RegExp(r'\D'), '');
    if (cep.length != 8 || cep == _ultimoCep) return;
    _ultimoCep = cep;

    try {
      final r = await http
          .get(Uri.parse('https://viacep.com.br/ws/$cep/json/'))
          .timeout(const Duration(seconds: 6));
      final d = jsonDecode(r.body);
      if (!mounted || cep != _ultimoCep || d is! Map || d['erro'] != null) return;

      setState(() {
        _c['rua']!.text = '${d['logradouro'] ?? ''}';
        _c['bairro']!.text = '${d['bairro'] ?? ''}';
        _c['cidade']!.text = '${d['localidade'] ?? ''}';
        _c['estado']!.text = '${d['uf'] ?? ''}';
      });
    } catch (_) {
      _ultimoCep = '';
    }
  }

  // ----------------------------------------------------------
  // TOTAIS E SALVAR
  // ----------------------------------------------------------

  double get _subtotal => _itens.fold(0, (s, i) => s + i.item.total);
  double get _valorDesconto => OrcFmt.numero(_desconto.text) ?? 0;
  double get _total => _subtotal - _valorDesconto;

  Future<void> _escolherValidade() async {
    final hoje = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _validade.isBefore(hoje) ? hoje : _validade,
      firstDate: DateTime(hoje.year, hoje.month, hoje.day),
      lastDate: DateTime(hoje.year + 2),
    );
    if (d == null || !mounted) return;

    setState(() {
      _mexeu = true;
      _mexeuNosPadroes = true;
      _validade = d;
      _validadeTexto.text = OrcFmt.data(d);
    });
  }

  Future<void> _salvar({required bool enviar}) async {
    if (_salvando) return;

    if (!(_form.currentState?.validate() ?? false)) {
      orcAviso(context, 'Confira os campos em vermelho.', erro: true);
      return;
    }
    if (_valorDesconto > _subtotal) {
      orcAviso(context, 'O desconto está maior que o valor dos itens.', erro: true);
      return;
    }
    if (enviar && _total <= 0) {
      orcAviso(context, 'Coloque o valor de pelo menos um item.', erro: true);
      return;
    }
    if (enviar && _c['cliente_telefone']!.text.trim().isEmpty) {
      orcAviso(
        context,
        'Coloque o telefone do cliente para enviar por WhatsApp.',
        erro: true,
      );
      return;
    }

    setState(() => _salvando = true);

    try {
      final salvo = await _repo.salvar(
        {
          for (final e in _c.entries) e.key: e.value.text.trim(),
          'estado': _c['estado']!.text.trim().toUpperCase(),
          'tecnico_id': _tecnicoId.isEmpty ? null : _tecnicoId,
          'tecnico_nome': _tecnicoNome,
          'itens': [for (final i in _itens) i.item.toMap()],
          'desconto': _valorDesconto,
          'validade': OrcFmt.dataIso(_validade),
          'garantia_dias': int.tryParse(_garantia.text.trim()) ?? 0,
        },
        id: _editando ? widget.orcamento!.id : null,
      );

      if (!mounted) return;
      _mexeu = false;
      Navigator.of(context)
          .pop<ResultadoOrcamento>((orcamento: salvo, enviar: enviar));
    } catch (e) {
      debugPrint('ORÇAMENTO SALVAR: $e');
      if (!mounted) return;
      setState(() => _salvando = false);
      orcAviso(context, OrcamentoRepositorio.erro(e), erro: true);
    }
  }

  Future<void> _tentarSair() async {
    final sair = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: OrcCores.card,
        title: const Text(
          'Sair sem salvar?',
          style: TextStyle(color: OrcCores.texto),
        ),
        content: const Text(
          'O que você preencheu será perdido.',
          style: TextStyle(color: OrcCores.suave),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text(
              'Continuar aqui',
              style: TextStyle(color: OrcCores.lima),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Sair', style: TextStyle(color: OrcCores.suave)),
          ),
        ],
      ),
    );

    if (sair == true && mounted) {
      setState(() => _mexeu = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
    }
  }

  // ----------------------------------------------------------
  // TELA
  // ----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final titulo = _editando
        ? 'Editar ${widget.orcamento!.codigo}'
        : 'Novo orçamento';

    return PopScope(
      canPop: !_mexeu && !_salvando,
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu && !_salvando) _tentarSair();
      },
      child: Scaffold(
        backgroundColor: OrcCores.fundo,
        appBar: AppBar(
          backgroundColor: OrcCores.menu,
          foregroundColor: OrcCores.texto,
          title: Text(titulo),
        ),
        body: Form(
          key: _form,
          onChanged: () {
            if (mounted) setState(() => _mexeu = true);
          },
          child: LayoutBuilder(
            builder: (context, c) {
              final largo = c.maxWidth >= 1050;

              final secoes = <Widget>[
                _secaoCliente(),
                _secaoServico(),
                _secaoItens(),
                _secaoCondicoes(),
              ];

              final formulario = Column(
                children: [
                  for (final s in secoes) ...[s, const SizedBox(height: 16)],
                ],
              );

              if (largo) {
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1400),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(24, 20, 12, 24),
                            child: formulario,
                          ),
                        ),
                        SizedBox(
                          width: 350,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(12, 20, 24, 24),
                            child: _resumo(),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(14),
                      child: formulario,
                    ),
                  ),
                  _rodapeCelular(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  String? _obrigatorio(String? v) =>
      (v ?? '').trim().isEmpty ? 'Preencha este campo' : null;

  Widget _secao(IconData icone, String titulo, List<Widget> filhos, {String? sub}) {
    return OrcCartao(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OrcTitulo(icone: icone, titulo: titulo, subtitulo: sub),
          for (final f in filhos) ...[const SizedBox(height: 14), f],
        ],
      ),
    );
  }

  Widget _secaoCliente() {
    return _secao(
      Icons.person_rounded,
      'Cliente',
      sub: 'Digite o nome para puxar quem já é cliente.',
      [
        OrcLinha(
          larguraMinima: 240,
          pesos: const [3, 2],
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OrcCampo(
                  rotulo: 'Nome do cliente *',
                  controller: _c['cliente_nome']!,
                  icone: Icons.search_rounded,
                  validar: _obrigatorio,
                  aoMudar: _buscarCliente,
                  maximo: 150,
                ),
                if (_sugestoes.isNotEmpty) _listaSugestoes(),
              ],
            ),
            OrcCampo(
              rotulo: 'WhatsApp / telefone',
              controller: _c['cliente_telefone']!,
              teclado: TextInputType.phone,
              dica: '(11) 91234-5678',
              maximo: 25,
            ),
          ],
        ),
        OrcCampo(
          rotulo: 'E-mail (opcional)',
          controller: _c['cliente_email']!,
          teclado: TextInputType.emailAddress,
          maximo: 150,
        ),
        OrcLinha(
          larguraMinima: 150,
          pesos: const [2, 4, 1],
          children: [
            OrcCampo(
              rotulo: 'CEP',
              controller: _c['cep']!,
              teclado: TextInputType.number,
              aoMudar: _buscarCep,
              maximo: 9,
            ),
            OrcCampo(rotulo: 'Rua', controller: _c['rua']!, maximo: 200),
            OrcCampo(rotulo: 'Nº', controller: _c['numero_casa']!, maximo: 20),
          ],
        ),
        OrcLinha(
          larguraMinima: 150,
          pesos: const [3, 3, 3, 1],
          children: [
            OrcCampo(
              rotulo: 'Complemento',
              controller: _c['complemento']!,
              maximo: 100,
            ),
            OrcCampo(rotulo: 'Bairro', controller: _c['bairro']!, maximo: 100),
            OrcCampo(rotulo: 'Cidade', controller: _c['cidade']!, maximo: 100),
            OrcCampo(rotulo: 'UF', controller: _c['estado']!, maximo: 2),
          ],
        ),
      ],
    );
  }

  Widget _listaSugestoes() {
    return Container(
      margin: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: OrcCores.campo,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: OrcCores.borda),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(
          children: [
            for (final s in _sugestoes)
              ListTile(
                dense: true,
                leading: const Icon(Icons.person, color: OrcCores.lima),
                title: Text(
                  '${s['nome_segurado'] ?? ''}',
                  style: const TextStyle(color: OrcCores.texto),
                ),
                subtitle: Text(
                  [s['cidade'], s['telefone']]
                      .map((e) => '${e ?? ''}'.trim())
                      .where((e) => e.isNotEmpty)
                      .join(' · '),
                  style: const TextStyle(color: OrcCores.suave),
                ),
                onTap: () => _usarCliente(s),
              ),
          ],
        ),
      ),
    );
  }

  Widget _secaoServico() {
    // Um técnico que saiu da empresa continua aparecendo no orçamento dele.
    final opcoes = {
      '': 'A definir',
      if (_tecnicoId.isNotEmpty) _tecnicoId: _tecnicoNome,
      for (final t in _tecnicos) '${t['id']}': '${t['nome'] ?? ''}',
    };

    return _secao(Icons.build_rounded, 'Serviço', [
      OrcLinha(
        larguraMinima: 240,
        pesos: const [3, 2],
        children: [
          OrcCampo(
            rotulo: 'Serviço *',
            controller: _c['servico']!,
            dica: 'Ex.: Instalação de ar-condicionado',
            validar: _obrigatorio,
            maximo: 150,
          ),
          DropdownButtonFormField<String>(
            key: ValueKey('tecnico-${_tecnicos.length}'),
            initialValue: _tecnicoId,
            isExpanded: true,
            dropdownColor: OrcCores.campo,
            style: const TextStyle(color: OrcCores.texto, fontSize: 15),
            decoration: orcDecoracao(rotulo: 'Técnico'),
            items: [
              for (final e in opcoes.entries)
                DropdownMenuItem(
                  value: e.key,
                  child: Text(e.value, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => setState(() {
              _tecnicoId = v ?? '';
              _tecnicoNome = _tecnicoId.isEmpty ? '' : opcoes[_tecnicoId]!;
            }),
          ),
        ],
      ),
      OrcCampo(
        rotulo: 'O que será feito',
        controller: _c['descricao']!,
        linhas: 3,
        maximo: 2000,
      ),
      OrcLinha(
        larguraMinima: 160,
        children: [
          OrcCampo(
            rotulo: 'Equipamento',
            controller: _c['equipamento']!,
            maximo: 100,
          ),
          OrcCampo(rotulo: 'Marca', controller: _c['marca']!, maximo: 100),
          OrcCampo(rotulo: 'Modelo', controller: _c['modelo']!, maximo: 100),
        ],
      ),
    ]);
  }

  Widget _secaoItens() {
    return _secao(Icons.receipt_long_rounded, 'Itens e valores', [
      for (var i = 0; i < _itens.length; i++) _linhaItem(i),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final t in TipoItem.values)
            OrcBotao(
              texto: t.rotulo,
              icone: Icons.add_rounded,
              primario: false,
              aoTocar: _itens.length >= 100
                  ? null
                  : () => setState(() {
                        _mexeu = true;
                        _itens.add(_LinhaItem(t));
                      }),
            ),
        ],
      ),
    ]);
  }

  Widget _linhaItem(int indice) {
    final i = _itens[indice];
    final numeros = [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))];

    return Container(
      key: ObjectKey(i),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: OrcCores.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(i.tipo.icone, color: OrcCores.lima, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  i.tipo.rotulo,
                  style: const TextStyle(
                    color: OrcCores.texto,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                OrcFmt.moeda(i.item.total),
                style: const TextStyle(
                  color: OrcCores.lima,
                  fontWeight: FontWeight.w800,
                ),
              ),
              IconButton(
                tooltip: 'Remover item',
                onPressed: _itens.length == 1
                    ? null
                    : () {
                        setState(() {
                          _mexeu = true;
                          _itens.remove(i);
                        });
                        WidgetsBinding.instance
                            .addPostFrameCallback((_) => i.dispose());
                      },
                icon: const Icon(Icons.delete_outline_rounded),
                color: OrcCores.suave,
              ),
            ],
          ),
          const SizedBox(height: 6),
          OrcCampo(
            rotulo: 'Descrição',
            controller: i.descricao,
            dica: switch (i.tipo) {
              TipoItem.maoObra => 'Ex.: Instalação completa',
              TipoItem.peca => 'Ex.: Capacitor 35 µF',
              TipoItem.deslocamento => 'Ex.: Visita técnica',
            },
            validar: i.tipo == TipoItem.peca ? _obrigatorio : null,
            maximo: 200,
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: OrcCampo(
                  rotulo: 'Qtd.',
                  controller: i.quantidade,
                  teclado: const TextInputType.numberWithOptions(decimal: true),
                  formatadores: numeros,
                  validar: (v) =>
                      (OrcFmt.numero(v ?? '') ?? 0) > 0 ? null : 'Inválida',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 4,
                child: OrcCampo(
                  rotulo: 'Valor unitário',
                  controller: i.valor,
                  prefixo: 'R\$ ',
                  teclado: const TextInputType.numberWithOptions(decimal: true),
                  formatadores: numeros,
                  validar: (v) => (v ?? '').trim().isEmpty ||
                          OrcFmt.numero(v!) != null
                      ? null
                      : 'Valor inválido',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _secaoCondicoes() {
    return _secao(Icons.verified_user_rounded, 'Condições', [
      OrcLinha(
        larguraMinima: 160,
        children: [
          OrcCampo(
            rotulo: 'Desconto',
            controller: _desconto,
            prefixo: 'R\$ ',
            teclado: const TextInputType.numberWithOptions(decimal: true),
            formatadores: [
              FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
            ],
            validar: (v) =>
                (v ?? '').trim().isEmpty || OrcFmt.numero(v!) != null
                    ? null
                    : 'Valor inválido',
          ),
          OrcCampo(
            rotulo: 'Válido até',
            controller: _validadeTexto,
            leitura: true,
            aoTocar: _escolherValidade,
            icone: Icons.event_rounded,
          ),
          OrcCampo(
            rotulo: 'Garantia (dias)',
            controller: _garantia,
            teclado: TextInputType.number,
            formatadores: [FilteringTextInputFormatter.digitsOnly],
            aoMudar: (_) => _mexeuNosPadroes = true,
            maximo: 4,
          ),
        ],
      ),
      OrcCampo(
        rotulo: 'Condições de pagamento',
        controller: _c['condicoes_pagamento']!,
        dica: 'Ex.: 50% na aprovação e 50% na entrega. Pix ou cartão.',
        linhas: 2,
        maximo: 1000,
      ),
      OrcCampo(
        rotulo: 'Observações para o cliente',
        controller: _c['observacoes']!,
        linhas: 2,
        maximo: 2000,
      ),
      OrcCampo(
        rotulo: 'Notas internas (o cliente não vê)',
        controller: _c['notas_internas']!,
        icone: Icons.lock_outline_rounded,
        linhas: 2,
        maximo: 2000,
      ),
    ]);
  }

  Widget _linhaValor(String nome, String valor, {bool forte = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              nome,
              style: TextStyle(
                color: forte ? OrcCores.texto : OrcCores.suave,
                fontSize: forte ? 17 : 14,
                fontWeight: forte ? FontWeight.w800 : null,
              ),
            ),
          ),
          Text(
            valor,
            style: TextStyle(
              color: forte ? OrcCores.lima : OrcCores.texto,
              fontSize: forte ? 22 : 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _resumo() {
    return OrcCartao(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OrcTitulo(icone: Icons.summarize_rounded, titulo: 'Resumo'),
          const SizedBox(height: 12),
          _linhaValor('Itens', '${_itens.length}'),
          _linhaValor('Subtotal', OrcFmt.moeda(_subtotal)),
          if (_valorDesconto > 0)
            _linhaValor('Desconto', '- ${OrcFmt.moeda(_valorDesconto)}'),
          const Divider(color: OrcCores.borda, height: 24),
          _linhaValor('Total', OrcFmt.moeda(_total), forte: true),
          const SizedBox(height: 16),
          OrcBotao(
            texto: 'Salvar e enviar',
            icone: Icons.send_rounded,
            carregando: _salvando,
            aoTocar: () => _salvar(enviar: true),
          ),
          const SizedBox(height: 10),
          OrcBotao(
            texto: 'Só salvar',
            icone: Icons.save_outlined,
            primario: false,
            aoTocar: _salvando ? null : () => _salvar(enviar: false),
          ),
        ],
      ),
    );
  }

  Widget _rodapeCelular() {
    return Material(
      color: OrcCores.menu,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _linhaValor('Total', OrcFmt.moeda(_total), forte: true),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: OrcBotao(
                      texto: 'Só salvar',
                      primario: false,
                      aoTocar: _salvando ? null : () => _salvar(enviar: false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OrcBotao(
                      texto: 'Enviar',
                      icone: Icons.send_rounded,
                      carregando: _salvando,
                      aoTocar: () => _salvar(enviar: true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
