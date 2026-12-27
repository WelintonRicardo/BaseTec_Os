import 'dart:async';

import 'package:flutter/material.dart';
import 'package:basetec_os/compartilhado/regras/status_os_empresa.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/operacao_base.dart';

class TelaStatusPersonalizados extends StatefulWidget {
  const TelaStatusPersonalizados({super.key});

  @override
  State<TelaStatusPersonalizados> createState() =>
      _TelaStatusPersonalizadosState();
}

class _Status {
  String? id;
  final String chave;
  String rotulo;
  String cor;
  bool ativo;
  final bool sistema;
  _Status({
    this.id,
    required this.chave,
    required this.rotulo,
    required this.cor,
    this.ativo = true,
    this.sistema = false,
  });
}

class _TelaStatusPersonalizadosState extends State<TelaStatusPersonalizados> {
  // Status que o sistema já usa internamente: podem ser renomeados e
  // recoloridos, mas não removidos.
  static const _padrao = <(String, String, String)>[
    ('pendente', 'Pendente', '#F59E0B'),
    ('em_deslocamento', 'Em deslocamento', '#3B82F6'),
    ('em_execucao', 'Em execução', '#06B6D4'),
    ('aguardando_peca', 'Aguardando peça', '#A855F7'),
    ('cliente_ausente', 'Cliente ausente', '#F97316'),
    ('retorno', 'Retorno', '#EC4899'),
    ('garantia', 'Garantia', '#14B8A6'),
    ('concluida', 'Concluída', '#22C55E'),
    ('cancelada', 'Cancelada', '#EF4444'),
  ];

  static const _paleta = <String>[
    '#3B82F6', '#06B6D4', '#14B8A6', '#22C55E', '#84CC16', '#EAB308',
    '#F59E0B', '#F97316', '#EF4444', '#EC4899', '#A855F7', '#6366F1',
    '#64748B',
  ];

  bool _carregando = true;
  bool _salvando = false;
  bool _alterado = false;
  String? _erro;
  String? _empresaId;

  final List<_Status> _itens = [];
  final List<String> _removidos = [];

  final TextEditingController _buscaController = TextEditingController();
  String _busca = '';

  static const _descricoes = <String, String>{
    'pendente': 'Aguardando início do atendimento.',
    'em_deslocamento': 'Técnico a caminho do atendimento.',
    'em_execucao': 'Atendimento em andamento.',
    'aguardando_peca': 'Aguardando a chegada de peça ou componente.',
    'cliente_ausente':
        'Não foi possível realizar o atendimento (cliente não presente).',
    'retorno': 'Ordem que retornou para nova análise ou ajuste.',
    'garantia': 'Atendimento referente ao período de garantia.',
    'concluida': 'Atendimento finalizado com sucesso.',
    'cancelada': 'Ordem cancelada, que não será atendida.',
  };

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final id = await OperacaoBase.empresaId();
      final rows = await OperacaoBase.client
          .from('empresa_status_os')
          .select()
          .eq('empresa_id', id)
          .order('ordem');
      final salvos = {
        for (final r in rows as List) r['chave'].toString(): r,
      };

      _itens.clear();
      for (final p in _padrao) {
        final r = salvos.remove(p.$1);
        _itens.add(_Status(
          id: r?['id']?.toString(),
          chave: p.$1,
          rotulo: (r?['rotulo'] ?? p.$2).toString(),
          cor: (r?['cor'] ?? p.$3).toString(),
          ativo: r?['ativo'] != false,
          sistema: true,
        ));
      }
      for (final r in salvos.values) {
        _itens.add(_Status(
          id: r['id'].toString(),
          chave: r['chave'].toString(),
          rotulo: r['rotulo'].toString(),
          cor: r['cor'].toString(),
          ativo: r['ativo'] != false,
        ));
      }
      if (!mounted) return;
      setState(() {
        _empresaId = id;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = OperacaoBase.mensagemErro(e);
        _carregando = false;
      });
    }
  }

  String _chaveDe(String nome) {
    var c = nome
        .toLowerCase()
        .replaceAll(RegExp(r'[áàâãä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[íìîï]'), 'i')
        .replaceAll(RegExp(r'[óòôõö]'), 'o')
        .replaceAll(RegExp(r'[úùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (c.isEmpty) c = 'status';
    c = 'x_$c';
    if (c.length > 40) c = c.substring(0, 40);
    var final_ = c;
    var n = 2;
    while (_itens.any((i) => i.chave == final_)) {
      final suf = '_$n';
      final_ = c.substring(0, c.length.clamp(0, 40 - suf.length)) + suf;
      n++;
    }
    return final_;
  }

  Future<void> _editar([_Status? s]) async {
    final nome = TextEditingController(text: s?.rotulo ?? '');
    var cor = s?.cor ?? '#3B82F6';
    final chave = GlobalKey<FormState>();

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppCores.cardEscuro,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (c) => StatefulBuilder(
        builder: (c, setM) => Padding(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
          child: Form(
            key: chave,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s == null ? 'Novo status' : 'Editar status',
                    style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 18,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 16),
                TextFormField(
                  controller: nome,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(color: AppCores.textoPrincipal),
                  decoration: OperacaoBase.deco('Nome do status',
                          dica: 'Ex.: Aguardando aprovação')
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
                        Navigator.pop(c, true);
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

    if (ok == true) {
      setState(() {
        if (s == null) {
          final r = nome.text.trim();
          _itens.add(_Status(chave: _chaveDe(r), rotulo: r, cor: cor));
        } else {
          s.rotulo = nome.text.trim();
          s.cor = cor;
        }
        _alterado = true;
      });
    }
    // A folha de edição ainda está animando o fechamento: descartar o
    // controlador agora causa erro. Espera a animação terminar.
    Future.delayed(const Duration(milliseconds: 500), nome.dispose);
  }

  void _remover(_Status s) {
    setState(() {
      if (s.id != null) _removidos.add(s.id!);
      _itens.remove(s);
      _alterado = true;
    });
  }

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    try {
      final c = OperacaoBase.client;
      for (final id in _removidos) {
        await c.from('empresa_status_os').delete().eq('id', id);
      }
      await c.from('empresa_status_os').upsert([
        for (var i = 0; i < _itens.length; i++)
          {
            'empresa_id': _empresaId,
            'chave': _itens[i].chave,
            'rotulo': _itens[i].rotulo,
            'cor': _itens[i].cor,
            'ativo': _itens[i].sistema ? true : _itens[i].ativo,
            'sistema': _itens[i].sistema,
            'ordem': i,
          }
      ], onConflict: 'empresa_id,chave');
      if (!mounted) return;
      setState(() {
        _removidos.clear();
        _alterado = false;
        _salvando = false;
      });
      // Aplica na hora, sem precisar sair e entrar de novo.
      unawaited(StatusOsEmpresa.atual.carregar());
      OperacaoBase.salvoEVolta(context, 'Status salvos.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${OperacaoBase.mensagemErro(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Status personalizados',
      carregando: _carregando,
      erro: _erro,
      alterado: _alterado,
      salvando: _salvando,
      onSalvar: _salvar,
      larguraMaxima: 1180,
      corpo: _carregando || _erro != null ? const SizedBox() : _corpo(),
    );
  }

  Widget _corpo() {
    return LayoutBuilder(
      builder: (context, c) {
        final largo = c.maxWidth >= 900;

        final lista = _cartaoLista();
        final lateral = Column(
          children: [
            _cartaoComoFunciona(),
            const SizedBox(height: 14),
            _cartaoDicas(),
          ],
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _hero(),
            const SizedBox(height: 16),
            if (largo)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: lista),
                  const SizedBox(width: 16),
                  SizedBox(width: 300, child: lateral),
                ],
              )
            else ...[
              lista,
              const SizedBox(height: 14),
              lateral,
            ],
          ],
        );
      },
    );
  }

  Widget _hero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppCores.primaria.withValues(alpha: 0.22),
            AppCores.secundaria.withValues(alpha: 0.10),
            AppCores.cardEscuro,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppCores.primaria.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppCores.primaria, AppCores.secundaria],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.list_alt_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: 16),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Status das ordens',
                  style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Os status do sistema podem ser renomeados, reorganizados e '
                  'recoloridos. Arraste para alterar a ordem de exibição nas '
                  'ordens de serviço.',
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _cartaoLista() {
    final termo = _busca.trim().toLowerCase();
    final buscando = termo.isNotEmpty;

    final visiveis = buscando
        ? _itens
            .where((s) =>
                s.rotulo.toLowerCase().contains(termo) ||
                (_descricaoDe(s)).toLowerCase().contains(termo))
            .toList()
        : _itens;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              SizedBox(
                width: 280,
                child: TextField(
                  controller: _buscaController,
                  onChanged: (v) => setState(() => _busca = v),
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 13,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Buscar status...',
                    hintStyle: const TextStyle(
                      color: AppCores.textoCinza,
                      fontSize: 13,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: AppCores.textoCinza,
                      size: 20,
                    ),
                    isDense: true,
                    filled: true,
                    fillColor: AppCores.fundoEscuro,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide:
                          const BorderSide(color: AppCores.bordaEscura),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide:
                          const BorderSide(color: AppCores.bordaEscura),
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.drag_indicator_rounded,
                    size: 16,
                    color: AppCores.textoCinza,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    buscando
                        ? 'Limpe a busca para reordenar'
                        : 'Arraste e solte para reordenar',
                    style: const TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(width: 14),
                  ElevatedButton.icon(
                    onPressed: () => _editar(),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Novo status'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppCores.primaria,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (visiveis.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 26),
              child: Center(
                child: Text(
                  'Nenhum status encontrado.',
                  style: TextStyle(color: AppCores.textoCinza),
                ),
              ),
            )
          else if (buscando)
            Column(
              children: [
                for (final s in visiveis) _item(s, 0, reordenavel: false),
              ],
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
          const SizedBox(height: 4),
          Text(
            _itens.length == 1
                ? '1 status cadastrado'
                : '${_itens.length} status cadastrados',
            style: const TextStyle(
              color: AppCores.textoCinza,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  String _descricaoDe(_Status s) =>
      _descricoes[s.chave] ?? 'Status personalizado da sua empresa.';

  Widget _item(_Status s, int i, {bool reordenavel = true}) {
    final cor = OperacaoBase.cor(s.cor);

    final acoes = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _botaoIcone(
          icone: Icons.edit_outlined,
          dica: 'Editar',
          onTap: () => _editar(s),
        ),
        const SizedBox(width: 8),
        _botaoIcone(
          icone: Icons.delete_outline_rounded,
          dica: s.sistema
              ? 'Status do sistema não pode ser removido'
              : 'Remover',
          cor: s.sistema ? AppCores.textoCinza : Colors.redAccent,
          onTap: s.sistema ? null : () => _remover(s),
        ),
      ],
    );

    return Container(
      key: ValueKey(s.chave),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final largo = c.maxWidth >= 560;

          final nome = Text(
            s.rotulo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppCores.textoPrincipal,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          );

          final descricao = Text(
            _descricaoDe(s),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12.5,
            ),
          );

          return Row(
            children: [
              if (reordenavel)
                ReorderableDragStartListener(
                  index: i,
                  child: const Padding(
                    padding: EdgeInsets.only(right: 10),
                    child: Icon(
                      Icons.drag_indicator_rounded,
                      color: AppCores.textoCinza,
                    ),
                  ),
                ),
              Container(
                width: 16,
                height: 16,
                margin: const EdgeInsets.only(right: 12),
                decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
              ),
              if (largo) ...[
                SizedBox(width: 190, child: nome),
                const SizedBox(width: 12),
                Expanded(child: descricao),
              ] else
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      nome,
                      const SizedBox(height: 3),
                      descricao,
                    ],
                  ),
                ),
              const SizedBox(width: 10),
              acoes,
            ],
          );
        },
      ),
    );
  }

  Widget _botaoIcone({
    required IconData icone,
    required String dica,
    required VoidCallback? onTap,
    Color cor = AppCores.textoPrincipal,
  }) {
    return Tooltip(
      message: dica,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppCores.cardEscuro,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppCores.bordaEscura),
          ),
          child: Icon(icone, size: 18, color: cor),
        ),
      ),
    );
  }

  Widget _cartaoComoFunciona() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  color: AppCores.primaria, size: 20),
              SizedBox(width: 8),
              Text(
                'Como funciona?',
                style: TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          SizedBox(height: 10),
          Text(
            'Os status representam as etapas por onde a ordem de serviço '
            'passa, como pendente, em execução e concluída.\n\n'
            'Os status do sistema podem ser renomeados e recoloridos, mas '
            'não removidos. Você também pode criar os seus.',
            style: TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12.5,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _cartaoDicas() {
    Widget dica(String texto) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.check_rounded,
                  color: AppCores.concluido, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  texto,
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lightbulb_outline_rounded,
                  color: AppCores.alerta, size: 20),
              SizedBox(width: 8),
              Text(
                'Dicas',
                style: TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          dica('Use nomes claros e objetivos.'),
          dica('Defina uma cor para facilitar a identificação.'),
          dica('Mantenha a ordem de acordo com o fluxo do seu atendimento.'),
        ],
      ),
    );
  }
}
