import 'package:flutter/material.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/financeiro_base.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';

class TelaCategoriasFinanceiras extends StatefulWidget {
  const TelaCategoriasFinanceiras({super.key});

  @override
  State<TelaCategoriasFinanceiras> createState() =>
      _TelaCategoriasFinanceirasState();
}

class _Categoria {
  String? id;
  String nome;
  String tipo; // receita | despesa
  String cor;
  bool ativo;
  _Categoria({
    this.id,
    required this.nome,
    required this.tipo,
    required this.cor,
    this.ativo = true,
  });
}

class _TelaCategoriasFinanceirasState extends State<TelaCategoriasFinanceiras>
    with SingleTickerProviderStateMixin {
  static const _paleta = <String>[
    '#22C55E', '#10B981', '#14B8A6', '#06B6D4', '#3B82F6', '#6366F1',
    '#A855F7', '#EC4899', '#EF4444', '#F97316', '#F59E0B', '#EAB308',
    '#64748B',
  ];

  late final TabController _abas =
      TabController(length: 2, vsync: this)..addListener(() {
        if (!_abas.indexIsChanging) setState(() {});
      });

  bool _carregando = true, _salvando = false, _alterado = false;
  String? _erro, _empresaId;
  final List<_Categoria> _itens = [];
  final List<String> _removidos = [];

  // Tipos que ainda não têm categorias: mostram as sugestões padrão,
  // gravadas só quando a pessoa toca em Salvar.
  bool _usandoPadrao = false;

  String get _tipoAtual => _abas.index == 0 ? 'despesa' : 'receita';

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _abas.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final id = await OperacaoBase.empresaId();
      final rows = await OperacaoBase.client
          .from('empresa_categorias_financeiras')
          .select()
          .eq('empresa_id', id)
          .order('nome');
      _itens
        ..clear()
        ..addAll((rows as List).map((r) => _Categoria(
              id: r['id'].toString(),
              nome: r['nome'].toString(),
              tipo: r['tipo'].toString(),
              cor: r['cor'].toString(),
              ativo: r['ativo'] != false,
            )));
      var padrao = false;
      for (final t in const ['despesa', 'receita']) {
        if (!_itens.any((i) => i.tipo == t)) {
          _adicionarPadrao(t);
          padrao = true;
        }
      }

      if (!mounted) return;
      setState(() {
        _empresaId = id;
        _carregando = false;
        _usandoPadrao = padrao;
        _alterado = padrao;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = FinanceiroBase.erro(e);
        _carregando = false;
      });
    }
  }

  Future<void> _editar([_Categoria? c]) async {
    final nome = TextEditingController(text: c?.nome ?? '');
    var cor = c?.cor ?? (_tipoAtual == 'receita' ? '#22C55E' : '#EF4444');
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    c == null
                        ? 'Nova categoria de ${_tipoAtual == 'receita' ? 'receita' : 'despesa'}'
                        : 'Editar categoria',
                    style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 18,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 16),
                TextFormField(
                  controller: nome,
                  maxLength: 60,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(color: AppCores.textoPrincipal),
                  decoration: OperacaoBase.deco('Nome',
                          dica: 'Ex.: Combustível')
                      .copyWith(counterText: ''),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Informe o nome' : null,
                ),
                const SizedBox(height: 14),
                const Text('Cor',
                    style: TextStyle(color: AppCores.textoSecundario)),
                const SizedBox(height: 8),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  for (final h in _paleta)
                    GestureDetector(
                      onTap: () => setM(() => cor = h),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: OperacaoBase.cor(h),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: cor == h
                                  ? Colors.white
                                  : AppCores.bordaEscura,
                              width: cor == h ? 3 : 1),
                        ),
                        child: cor == h
                            ? const Icon(Icons.check,
                                size: 16, color: Colors.white)
                            : null,
                      ),
                    ),
                ]),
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
    );

    final texto = nome.text.trim();
    Future.delayed(const Duration(milliseconds: 500), nome.dispose);
    if (ok != true || !mounted) return;

    final repetido = _itens.any((i) =>
        i != c &&
        i.tipo == (c?.tipo ?? _tipoAtual) &&
        i.nome.toLowerCase() == texto.toLowerCase());
    if (repetido) {
      OperacaoBase.aviso(context, 'Já existe uma categoria com esse nome.');
      return;
    }

    setState(() {
      if (c == null) {
        _itens.add(_Categoria(nome: texto, tipo: _tipoAtual, cor: cor));
      } else {
        c.nome = texto;
        c.cor = cor;
      }
      _alterado = true;
    });
  }

  static const _padraoDespesas = [
    ('Carro', '#0EA5E9'),
    ('Combustível', '#F97316'),
    ('Peças e materiais', '#3B82F6'),
    ('Ferramentas', '#6366F1'),
    ('Alimentação', '#F59E0B'),
    ('Manutenção de veículo', '#64748B'),
    ('Impostos e taxas', '#EF4444'),
    ('Salários e comissões', '#A855F7'),
  ];

  static const _padraoReceitas = [
    ('Serviços prestados', '#22C55E'),
    ('Venda de peças', '#14B8A6'),
    ('Visita técnica', '#06B6D4'),
    ('Outras receitas', '#10B981'),
  ];

  void _adicionarPadrao(String tipo) {
    final base = tipo == 'receita' ? _padraoReceitas : _padraoDespesas;
    for (final b in base) {
      if (_itens.any((i) =>
          i.tipo == tipo && i.nome.toLowerCase() == b.$1.toLowerCase())) {
        continue;
      }
      _itens.add(_Categoria(nome: b.$1, tipo: tipo, cor: b.$2));
    }
  }

  void _sugestoes() {
    setState(() {
      _adicionarPadrao(_tipoAtual);
      _alterado = true;
    });
  }

  void _remover(_Categoria c) {
    setState(() {
      if (c.id != null) _removidos.add(c.id!);
      _itens.remove(c);
      _alterado = true;
    });
  }

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    try {
      final db = OperacaoBase.client;
      for (final id in _removidos) {
        await db.from('empresa_categorias_financeiras').delete().eq('id', id);
      }
      for (final c in _itens) {
        final dados = {
          'empresa_id': _empresaId,
          'nome': c.nome,
          'tipo': c.tipo,
          'cor': c.cor,
          'ativo': c.ativo,
        };
        if (c.id == null) {
          final r = await db
              .from('empresa_categorias_financeiras')
              .insert(dados)
              .select('id')
              .single();
          c.id = r['id'].toString();
        } else {
          await db
              .from('empresa_categorias_financeiras')
              .update(dados)
              .eq('id', c.id!);
        }
      }
      if (!mounted) return;
      setState(() {
        _removidos.clear();
        _alterado = false;
        _salvando = false;
        _usandoPadrao = false;
      });
      OperacaoBase.salvoEVolta(context, 'Categorias salvas.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${FinanceiroBase.erro(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Categorias financeiras',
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
        icone: Icons.category_outlined,
        titulo: 'Categorias financeiras',
        descricao:
            'Organize receitas e despesas da empresa em categorias para ler melhor o financeiro.',
      ),
      principal: principal,
      lateral: const PainelLateralConfig(
        comoFunciona:
            'As categorias aparecem ao lançar uma receita ou despesa e nos relatórios financeiros, para você ver para onde o dinheiro vai.',
        dicas: [
          'Poucas categorias bem escolhidas são melhores que muitas parecidas.',
          'Desative em vez de apagar para manter o histórico.',
          'Lembre de tocar em Salvar ao terminar.',
        ],
      ),
    );
  }

  Widget _corpo() => _moldura(_principal());

  Widget _principal() {
    final lista = _itens.where((i) => i.tipo == _tipoAtual).toList();
    final ehReceita = _tipoAtual == 'receita';

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (_usandoPadrao) ...[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppCores.alerta.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppCores.alerta.withValues(alpha: 0.35)),
          ),
          child: const Row(
            children: [
              Icon(Icons.lightbulb_outline_rounded,
                  size: 18, color: AppCores.alerta),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Estas são as categorias sugeridas. Tire o que não usa, '
                  'adicione o que falta e toque em Salvar.',
                  style: TextStyle(
                      color: AppCores.textoPrincipal, fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],
      Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppCores.bordaEscura),
        ),
        child: TabBar(
          controller: _abas,
          indicatorSize: TabBarIndicatorSize.tab,
          indicator: BoxDecoration(
            color: AppCores.primaria,
            borderRadius: BorderRadius.circular(12),
          ),
          labelColor: Colors.white,
          unselectedLabelColor: AppCores.textoSecundario,
          dividerColor: Colors.transparent,
          tabs: [
            Tab(
                text:
                    'Despesas (${_itens.where((i) => i.tipo == 'despesa').length})'),
            Tab(
                text:
                    'Receitas (${_itens.where((i) => i.tipo == 'receita').length})'),
          ],
        ),
      ),
      SecaoOperacao(
        titulo: ehReceita ? 'Categorias de receita' : 'Categorias de despesa',
        icone: ehReceita
            ? Icons.trending_up_rounded
            : Icons.trending_down_rounded,
        descricao: ehReceita
            ? 'Para onde vai o dinheiro que entra: serviços, peças, visitas.'
            : 'Para onde vai o dinheiro que sai: combustível, peças, impostos.',
        acao: Wrap(
          spacing: 4,
          children: [
            TextButton.icon(
              onPressed: _sugestoes,
              icon: const Icon(Icons.auto_awesome_rounded, size: 18),
              label: const Text('Sugestões'),
            ),
            TextButton.icon(
              onPressed: () => _editar(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Nova'),
            ),
          ],
        ),
        filhos: [
          if (lista.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24, horizontal: 12),
              child: Text(
                'Nenhuma categoria na lista. Toque em "Sugestões" para '
                'trazer as padrão ou em "Nova" para criar a sua.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppCores.textoCinza, fontSize: 13),
              ),
            )
          else
            for (final c in lista) _linha(c),
        ],
      ),
    ]);
  }

  Widget _linha(_Categoria c) {
    final cor = OperacaoBase.cor(c.cor);
    final ativa = c.ativo;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: ativa ? cor.withValues(alpha: 0.35) : AppCores.bordaEscura,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _editar(c),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: cor.withValues(alpha: ativa ? 0.18 : 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    c.tipo == 'receita'
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                    color: ativa ? cor : AppCores.textoCinza,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.nome,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ativa
                              ? AppCores.textoPrincipal
                              : AppCores.textoCinza,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        ativa ? 'Ativa' : 'Desativada',
                        style: TextStyle(
                          color: ativa
                              ? AppCores.concluido
                              : AppCores.textoCinza,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: ativa,
                  onChanged: (v) => setState(() {
                    c.ativo = v;
                    _alterado = true;
                  }),
                ),
                IconButton(
                  tooltip: 'Remover',
                  onPressed: () => _remover(c),
                  icon: const Icon(Icons.delete_outline_rounded,
                      color: Colors.redAccent, size: 20),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
