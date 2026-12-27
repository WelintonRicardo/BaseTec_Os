import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../compartilhado/tema_cores.dart';

/// Peças e serviços cobrados do cliente nesta OS, cada um com o valor pago
/// e a forma de pagamento. Salva direto no banco (tabela os_pecas): o que o
/// técnico adiciona já fica registrado, sem depender de finalizar a OS.
class CardPecasOs extends StatefulWidget {
  final Map<String, dynamic> ordemServico;

  const CardPecasOs({super.key, required this.ordemServico});

  @override
  State<CardPecasOs> createState() => _CardPecasOsState();
}

class _CardPecasOsState extends State<CardPecasOs> {
  static const _formasPadrao = [
    'Dinheiro',
    'Pix',
    'Cartão de débito',
    'Cartão de crédito',
    'Boleto',
    'Outros',
  ];

  SupabaseClient get _c => Supabase.instance.client;

  bool _carregando = true;
  String? _erro;
  List<Map<String, dynamic>> _itens = [];
  List<String> _formas = _formasPadrao;

  dynamic get _osId => widget.ordemServico['id'];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  String _mensagemErro(Object e) {
    final t = e.toString();
    if (t.contains('does not exist') ||
        t.contains('PGRST205') ||
        t.contains('42P01')) {
      return 'Rode o arquivo 14_pecas_e_horarios.sql no Supabase para '
          'habilitar o registro de peças.';
    }
    return 'Não foi possível carregar as peças.';
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      final r = await _c
          .from('os_pecas')
          .select()
          .eq('ordem_servico_id', _osId)
          .order('criado_em');

      _itens = (r as List).map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) {
      _erro = _mensagemErro(e);
    }

    // Formas de pagamento cadastradas pela empresa (opcional).
    try {
      final f = await _c
          .from('empresa_formas_pagamento')
          .select('nome')
          .eq('ativo', true)
          .order('ordem');
      final nomes = (f as List)
          .map((e) => (e['nome'] ?? '').toString().trim())
          .where((n) => n.isNotEmpty)
          .toList();
      if (nomes.isNotEmpty) _formas = nomes;
    } catch (_) {}

    if (mounted) setState(() => _carregando = false);
  }

  double _valor(Map<String, dynamic> i) =>
      double.tryParse('${i['valor']}') ?? 0;

  double get _total => _itens.fold(0.0, (s, i) => s + _valor(i));

  String _moeda(double v) {
    final partes = v.toStringAsFixed(2).split('.');
    final inteiro = partes[0];
    final b = StringBuffer();
    for (var i = 0; i < inteiro.length; i++) {
      if (i > 0 && (inteiro.length - i) % 3 == 0) b.write('.');
      b.write(inteiro[i]);
    }
    return 'R\$ $b,${partes[1]}';
  }

  void _aviso(String m, {bool erro = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(m),
      backgroundColor: erro ? Colors.redAccent : AppCores.concluido,
    ));
  }

  Future<void> _abrirFormulario({Map<String, dynamic>? item}) async {
    final nome = TextEditingController(text: item?['nome']?.toString() ?? '');
    final valor = TextEditingController(
      text: item == null
          ? ''
          : _valor(item).toStringAsFixed(2).replaceAll('.', ','),
    );
    var tipo = item?['tipo']?.toString() == 'servico' ? 'servico' : 'peca';
    String? forma = item?['forma_pagamento']?.toString();
    if (forma != null && !_formas.contains(forma)) {
      _formas = [..._formas, forma];
    }
    var salvando = false;
    String? msg;

    final salvou = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppCores.cardEscuro,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => Padding(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item == null ? 'Adicionar peça ou serviço' : 'Editar item',
                    style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 18,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                        value: 'peca',
                        label: Text('Peça'),
                        icon: Icon(Icons.settings_suggest_rounded)),
                    ButtonSegment(
                        value: 'servico',
                        label: Text('Serviço'),
                        icon: Icon(Icons.build_rounded)),
                  ],
                  selected: {tipo},
                  onSelectionChanged: (v) => setM(() => tipo = v.first),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nome,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(color: AppCores.textoPrincipal),
                  decoration: _deco(
                      tipo == 'peca' ? 'Nome da peça' : 'Descrição do serviço',
                      'Ex.: Placa eletrônica'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: valor,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: AppCores.textoPrincipal),
                  decoration:
                      _deco('Valor pago pelo cliente', '0,00', prefixo: 'R\$ '),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: forma,
                  dropdownColor: AppCores.fundoEscuro,
                  iconEnabledColor: AppCores.primaria,
                  style: const TextStyle(color: AppCores.textoPrincipal),
                  decoration: _deco('Forma de pagamento', 'Selecione'),
                  items: [
                    for (final f in _formas)
                      DropdownMenuItem(value: f, child: Text(f)),
                  ],
                  onChanged: (v) => setM(() => forma = v),
                ),
                if (msg != null) ...[
                  const SizedBox(height: 10),
                  Text(msg!,
                      style: const TextStyle(
                          color: Colors.redAccent, fontSize: 12.5)),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: salvando
                        ? null
                        : () async {
                            final v = double.tryParse(valor.text
                                .trim()
                                .replaceAll('.', '')
                                .replaceAll(',', '.'));
                            if (nome.text.trim().isEmpty) {
                              setM(() => msg = 'Informe o nome.');
                              return;
                            }
                            if (v == null || v < 0) {
                              setM(() => msg = 'Informe um valor válido.');
                              return;
                            }
                            if (forma == null) {
                              setM(() =>
                                  msg = 'Escolha a forma de pagamento.');
                              return;
                            }
                            setM(() {
                              salvando = true;
                              msg = null;
                            });
                            try {
                              await _salvarItem(
                                id: item?['id']?.toString(),
                                tipo: tipo,
                                nome: nome.text.trim(),
                                valor: v,
                                forma: forma!,
                              );
                              if (ctx.mounted) Navigator.pop(ctx, true);
                            } catch (e) {
                              setM(() {
                                salvando = false;
                                msg = _mensagemErro(e);
                              });
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppCores.primaria,
                      foregroundColor: Colors.white,
                    ),
                    icon: salvando
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.check_rounded),
                    label: Text(salvando ? 'Salvando...' : 'Salvar'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    nome.dispose();
    valor.dispose();

    if (salvou == true) {
      _aviso('Item salvo.', erro: false);
      _carregar();
    }
  }

  Future<void> _salvarItem({
    String? id,
    required String tipo,
    required String nome,
    required double valor,
    required String forma,
  }) async {
    final dados = {
      'tipo': tipo,
      'nome': nome,
      'valor': valor,
      'forma_pagamento': forma,
    };

    if (id != null) {
      await _c.from('os_pecas').update(dados).eq('id', id);
      return;
    }

    await _c.from('os_pecas').insert({
      ...dados,
      'empresa_id': widget.ordemServico['empresa_id'],
      'ordem_servico_id': _osId,
      'tecnico_id': widget.ordemServico['tecnico_id']?.toString(),
    });
  }

  Future<void> _remover(Map<String, dynamic> item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text('Remover item?',
            style: TextStyle(color: AppCores.textoPrincipal)),
        content: Text('${item['nome']} - ${_moeda(_valor(item))}',
            style: const TextStyle(color: AppCores.textoSecundario)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remover',
                  style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await _c.from('os_pecas').delete().eq('id', item['id']);
      _carregar();
    } catch (e) {
      _aviso('Não foi possível remover.');
    }
  }

  InputDecoration _deco(String rotulo, String dica, {String? prefixo}) =>
      InputDecoration(
        labelText: rotulo,
        hintText: dica,
        prefixText: prefixo,
        labelStyle: const TextStyle(color: AppCores.textoSecundario),
        hintStyle: const TextStyle(color: AppCores.textoCinza),
        filled: true,
        fillColor: AppCores.fundoEscuro,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppCores.bordaEscura),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppCores.bordaEscura),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppCores.primaria),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.settings_suggest_rounded,
                color: AppCores.primaria, size: 23),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('Peças e serviços cobrados',
                  style: TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 16,
                      fontWeight: FontWeight.bold)),
            ),
            TextButton.icon(
              onPressed: _erro != null ? null : () => _abrirFormulario(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Adicionar'),
            ),
          ]),
          const Divider(color: AppCores.bordaEscura),
          if (_carregando)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_erro != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_erro!,
                  style: const TextStyle(color: AppCores.textoSecundario)),
            )
          else if (_itens.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Nenhuma peça ou serviço lançado. Toque em "Adicionar" para '
                'registrar o nome, o valor pago pelo cliente e a forma de '
                'pagamento.',
                style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
              ),
            )
          else ...[
            for (final i in _itens)
              InkWell(
                onTap: () => _abrirFormulario(item: i),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    Icon(
                      i['tipo'] == 'servico'
                          ? Icons.build_rounded
                          : Icons.settings_suggest_rounded,
                      size: 20,
                      color: AppCores.textoSecundario,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${i['nome']}',
                              style: const TextStyle(
                                  color: AppCores.textoPrincipal,
                                  fontWeight: FontWeight.w600)),
                          Text(
                            '${i['tipo'] == 'servico' ? 'Serviço' : 'Peça'}'
                            ' • ${i['forma_pagamento'] ?? 'Forma não informada'}',
                            style: const TextStyle(
                                color: AppCores.textoCinza, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Text(_moeda(_valor(i)),
                        style: const TextStyle(
                            color: AppCores.textoPrincipal,
                            fontWeight: FontWeight.w700)),
                    IconButton(
                      tooltip: 'Remover',
                      onPressed: () => _remover(i),
                      icon: const Icon(Icons.delete_outline_rounded,
                          color: AppCores.despesa, size: 20),
                    ),
                  ]),
                ),
              ),
            const Divider(color: AppCores.bordaEscura),
            Row(children: [
              const Expanded(
                child: Text('Total cobrado',
                    style: TextStyle(
                        color: AppCores.textoSecundario,
                        fontWeight: FontWeight.w600)),
              ),
              Text(_moeda(_total),
                  style: const TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 16,
                      fontWeight: FontWeight.w800)),
            ]),
          ],
        ],
      ),
    );
  }
}
