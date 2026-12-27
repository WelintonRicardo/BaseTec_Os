import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/financeiro_base.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';

class TelaFormasPagamento extends StatefulWidget {
  const TelaFormasPagamento({super.key});

  @override
  State<TelaFormasPagamento> createState() => _TelaFormasPagamentoState();
}

class _Forma {
  String? id;
  String nome;
  String tipo;
  double taxa;
  bool ativo;
  _Forma({
    this.id,
    required this.nome,
    required this.tipo,
    this.taxa = 0,
    this.ativo = true,
  });
}

class _TelaFormasPagamentoState extends State<TelaFormasPagamento> {
  static const _tipos = <String, (String, IconData)>{
    'dinheiro': ('Dinheiro', Icons.payments_outlined),
    'pix': ('Pix', Icons.qr_code_2_rounded),
    'cartao_credito': ('Cartão de crédito', Icons.credit_card_rounded),
    'cartao_debito': ('Cartão de débito', Icons.credit_card_outlined),
    'boleto': ('Boleto', Icons.receipt_long_rounded),
    'transferencia': ('Transferência', Icons.swap_horiz_rounded),
    'outro': ('Outro', Icons.more_horiz_rounded),
  };

  bool _carregando = true, _salvando = false, _alterado = false;
  String? _erro, _empresaId;
  final List<_Forma> _itens = [];
  final List<String> _removidos = [];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final id = await OperacaoBase.empresaId();
      final rows = await OperacaoBase.client
          .from('empresa_formas_pagamento')
          .select()
          .eq('empresa_id', id)
          .order('ordem')
          .order('nome');
      _itens
        ..clear()
        ..addAll((rows as List).map((r) => _Forma(
              id: r['id'].toString(),
              nome: r['nome'].toString(),
              tipo: r['tipo'].toString(),
              taxa: (r['taxa_pct'] as num?)?.toDouble() ?? 0,
              ativo: r['ativo'] != false,
            )));
      if (!mounted) return;
      setState(() {
        _empresaId = id;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = FinanceiroBase.erro(e);
        _carregando = false;
      });
    }
  }

  Future<void> _editar([_Forma? f]) async {
    final nome = TextEditingController(text: f?.nome ?? '');
    final taxa = TextEditingController(
        text: (f?.taxa ?? 0).toStringAsFixed(2).replaceAll('.', ','));
    var tipo = f?.tipo ?? 'pix';
    final chave = GlobalKey<FormState>();

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppCores.cardEscuro,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => Padding(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Form(
            key: chave,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(f == null ? 'Nova forma de pagamento' : 'Editar forma',
                      style: const TextStyle(
                          color: AppCores.textoPrincipal,
                          fontSize: 18,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 16),
                  const Text('Tipo',
                      style: TextStyle(color: AppCores.textoSecundario)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final e in _tipos.entries)
                      ChoiceChip(
                        avatar: Icon(e.value.$2, size: 16),
                        label: Text(e.value.$1),
                        selected: tipo == e.key,
                        onSelected: (_) => setM(() {
                          tipo = e.key;
                          if (nome.text.trim().isEmpty) {
                            nome.text = e.value.$1;
                          }
                        }),
                      ),
                  ]),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: nome,
                    maxLength: 60,
                    style: const TextStyle(color: AppCores.textoPrincipal),
                    decoration: OperacaoBase.deco('Nome',
                            dica: 'Ex.: Cartão Visa 12x')
                        .copyWith(counterText: ''),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Informe o nome' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: taxa,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9,\.]')),
                    ],
                    style: const TextStyle(color: AppCores.textoPrincipal),
                    decoration: OperacaoBase.deco('Taxa cobrada',
                        sufixo: '%'),
                    validator: (v) {
                      final n =
                          double.tryParse((v ?? '').replaceAll(',', '.'));
                      return (n == null || n < 0 || n > 30) ? '0 a 30' : null;
                    },
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'A taxa é informativa e ajuda a calcular o valor líquido recebido.',
                    style: TextStyle(color: AppCores.textoCinza, fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        if (chave.currentState!.validate()) {
                          Navigator.pop(ctx, true);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppCores.primaria,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text('Confirmar'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final nomeFinal = nome.text.trim();
    final taxaFinal = double.tryParse(taxa.text.replaceAll(',', '.')) ?? 0;
    nome.dispose();
    taxa.dispose();
    if (ok != true || !mounted) return;

    if (_itens.any(
        (i) => i != f && i.nome.toLowerCase() == nomeFinal.toLowerCase())) {
      OperacaoBase.aviso(context, 'Já existe uma forma com esse nome.');
      return;
    }

    setState(() {
      if (f == null) {
        _itens.add(_Forma(nome: nomeFinal, tipo: tipo, taxa: taxaFinal));
      } else {
        f.nome = nomeFinal;
        f.tipo = tipo;
        f.taxa = taxaFinal;
      }
      _alterado = true;
    });
  }

  void _sugestoes() {
    const base = ['dinheiro', 'pix', 'cartao_credito', 'cartao_debito', 'boleto'];
    setState(() {
      for (final t in base) {
        final nome = _tipos[t]!.$1;
        if (_itens.any((i) => i.nome.toLowerCase() == nome.toLowerCase())) {
          continue;
        }
        _itens.add(_Forma(nome: nome, tipo: t));
      }
      _alterado = true;
    });
  }

  void _remover(_Forma f) {
    setState(() {
      if (f.id != null) _removidos.add(f.id!);
      _itens.remove(f);
      _alterado = true;
    });
  }

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    try {
      final db = OperacaoBase.client;
      for (final id in _removidos) {
        await db.from('empresa_formas_pagamento').delete().eq('id', id);
      }
      for (var i = 0; i < _itens.length; i++) {
        final f = _itens[i];
        final dados = {
          'empresa_id': _empresaId,
          'nome': f.nome,
          'tipo': f.tipo,
          'taxa_pct': f.taxa,
          'ativo': f.ativo,
          'ordem': i,
        };
        if (f.id == null) {
          final r = await db
              .from('empresa_formas_pagamento')
              .insert(dados)
              .select('id')
              .single();
          f.id = r['id'].toString();
        } else {
          await db.from('empresa_formas_pagamento').update(dados).eq('id', f.id!);
        }
      }
      if (!mounted) return;
      setState(() {
        _removidos.clear();
        _alterado = false;
        _salvando = false;
      });
      OperacaoBase.salvoEVolta(context, 'Formas de pagamento salvas.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${FinanceiroBase.erro(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Formas de pagamento',
      carregando: _carregando,
      erro: _erro,
      alterado: _alterado,
      salvando: _salvando,
      onSalvar: _salvar,
      larguraMaxima: 1180,
      corpo: _carregando || _erro != null ? const SizedBox() : _corpo(),
    );
  }

  Widget _moldura(Widget principal) {
    return LayoutConfig(
      hero: const HeroConfig(
        icone: Icons.payments_outlined,
        titulo: 'Formas de pagamento',
        descricao:
            'Escolha como sua empresa recebe dos clientes: Pix, cartão, dinheiro e outras.',
      ),
      principal: principal,
      lateral: const PainelLateralConfig(
        comoFunciona:
            'As formas ativas aparecem ao registrar um recebimento na OS e nos relatórios financeiros. Taxas e prazos entram no cálculo do que você realmente recebe.',
        dicas: [
          'Deixe ativas só as formas que você realmente aceita.',
          'Informe a taxa do cartão para ver o valor líquido.',
          'Lembre de tocar em Salvar ao terminar.',
        ],
      ),
    );
  }

  Widget _corpo() => _moldura(_principal());

  Widget _principal() {
    return SecaoOperacao(
      titulo: 'Como sua empresa recebe',
      icone: Icons.payments_outlined,
      descricao: 'Arraste para ordenar. Formas desativadas deixam de aparecer nos lançamentos.',
      acao: TextButton.icon(
        onPressed: () => _editar(),
        icon: const Icon(Icons.add_rounded, size: 18),
        label: const Text('Nova'),
      ),
      filhos: [
        if (_itens.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Column(children: [
                const Icon(Icons.payments_outlined,
                    size: 40, color: AppCores.textoCinza),
                const SizedBox(height: 10),
                const Text('Nenhuma forma cadastrada',
                    style: TextStyle(
                        color: AppCores.textoPrincipal,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _sugestoes,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text('Adicionar as mais comuns'),
                ),
              ]),
            ),
          )
        else
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderItem: (a, b) => setState(() {
              _itens.insert(b, _itens.removeAt(a));
              _alterado = true;
            }),
            children: [
              for (var i = 0; i < _itens.length; i++) _item(_itens[i], i),
            ],
          ),
      ],
    );
  }

  Widget _item(_Forma f, int i) {
    final info = _tipos[f.tipo] ?? _tipos['outro']!;
    return Container(
      key: ObjectKey(f),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: ListTile(
        onTap: () => _editar(f),
        leading: Icon(info.$2,
            color: f.ativo ? AppCores.primaria : AppCores.textoCinza),
        title: Text(f.nome,
            style: TextStyle(
                color: f.ativo ? AppCores.textoPrincipal : AppCores.textoCinza,
                fontWeight: FontWeight.w700)),
        subtitle: Text(
          '${info.$1}${f.taxa > 0 ? ' · taxa ${f.taxa.toStringAsFixed(2).replaceAll('.', ',')}%' : ''}',
          style: const TextStyle(color: AppCores.textoCinza, fontSize: 12),
        ),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Switch(
            value: f.ativo,
            onChanged: (v) => setState(() {
              f.ativo = v;
              _alterado = true;
            }),
          ),
          IconButton(
            tooltip: 'Remover',
            onPressed: () => _remover(f),
            icon: const Icon(Icons.delete_outline_rounded,
                color: Colors.redAccent, size: 20),
          ),
          ReorderableDragStartListener(
            index: i,
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: Icon(Icons.drag_handle_rounded,
                  color: AppCores.textoCinza),
            ),
          ),
        ]),
      ),
    );
  }
}
