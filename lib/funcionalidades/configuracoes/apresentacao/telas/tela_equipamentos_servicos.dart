import 'package:flutter/material.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';
import '../../../cadastro/controle/cadastro_os_controller.dart';

class TelaEquipamentosServicos extends StatefulWidget {
  const TelaEquipamentosServicos({super.key});

  @override
  State<TelaEquipamentosServicos> createState() =>
      _TelaEquipamentosServicosState();
}

class _Opcao {
  String? id;
  String nome;
  bool ativo;
  _Opcao({this.id, required this.nome, this.ativo = true});
}

class _TelaEquipamentosServicosState extends State<TelaEquipamentosServicos> {
  bool _carregando = true, _salvando = false, _alterado = false;
  String? _erro, _empresaId;

  // Empresa sem lista própria: mostra a lista padrão, gravada só no Salvar.
  bool _usandoPadrao = false;
  final List<_Opcao> _itens = [];
  final List<String> _removidos = [];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  String _mensagem(Object e) {
    final t = e.toString();
    if (t.contains('does not exist') ||
        t.contains('PGRST205') ||
        t.contains('42P01')) {
      return 'A lista de equipamentos ainda não existe no banco. '
          'Rode o arquivo 36_equipamentos_opcoes.sql no SQL Editor do Supabase.';
    }
    if (t.contains('23505')) {
      return 'Já existe uma opção com esse nome.';
    }
    if (t.contains('42501')) {
      return 'Só o gestor pode alterar esta lista.';
    }
    return t;
  }

  Future<void> _carregar() async {
    try {
      final id = await OperacaoBase.empresaId();
      final rows = await OperacaoBase.client
          .from('empresa_equipamentos')
          .select()
          .eq('empresa_id', id)
          .order('nome');
      _itens
        ..clear()
        ..addAll((rows as List).map((r) => _Opcao(
              id: r['id'].toString(),
              nome: r['nome'].toString(),
              ativo: r['ativo'] != false,
            )));
      var padrao = false;

      if (_itens.isEmpty) {
        for (final n in CadastroOsController.equipamentosPadrao) {
          _itens.add(_Opcao(nome: n));
        }
        _itens.sort(
          (a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()),
        );
        padrao = true;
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
        _erro = _mensagem(e);
        _carregando = false;
      });
    }
  }

  bool _existe(String nome, [_Opcao? ignorar]) => _itens.any((i) =>
      i != ignorar && i.nome.toLowerCase() == nome.trim().toLowerCase());

  Future<void> _editar([_Opcao? o]) async {
    final nome = TextEditingController(text: o?.nome ?? '');
    final chave = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: Text(o == null ? 'Nova opção' : 'Editar opção',
            style: const TextStyle(color: AppCores.textoPrincipal)),
        content: Form(
          key: chave,
          child: TextFormField(
            controller: nome,
            autofocus: true,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(color: AppCores.textoPrincipal),
            decoration: OperacaoBase.deco('Nome',
                    dica: 'Ex.: Ar-condicionado, Eletricista')
                .copyWith(counterText: ''),
            validator: (v) {
              final t = (v ?? '').trim();
              if (t.isEmpty) return 'Informe o nome';
              if (_existe(t, o)) return 'Já existe uma opção com esse nome';
              return null;
            },
            onFieldSubmitted: (_) {
              if (chave.currentState!.validate()) Navigator.pop(ctx, true);
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () {
              if (chave.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );

    final texto = nome.text.trim();
    Future.delayed(const Duration(milliseconds: 500), nome.dispose);
    if (ok != true || !mounted) return;

    setState(() {
      if (o == null) {
        _itens.add(_Opcao(nome: texto));
      } else {
        o.nome = texto;
      }
      _itens.sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
      _alterado = true;
    });
  }

  void _carregarPadrao() {
    setState(() {
      for (final n in CadastroOsController.equipamentosPadrao) {
        if (!_existe(n)) _itens.add(_Opcao(nome: n));
      }
      _itens.sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
      _alterado = true;
    });
  }

  Future<void> _remover(_Opcao o) async {
    final sim = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text('Excluir opção?',
            style: TextStyle(color: AppCores.textoPrincipal)),
        content: Text(
            '"${o.nome}" some da lista ao criar novas OS. As OS que já usam '
            'essa opção não são alteradas.',
            style: const TextStyle(color: AppCores.textoSecundario)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Excluir',
                  style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (sim != true || !mounted) return;

    setState(() {
      if (o.id != null) _removidos.add(o.id!);
      _itens.remove(o);
      _alterado = true;
    });
  }

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    try {
      final db = OperacaoBase.client;
      for (final id in _removidos) {
        await db.from('empresa_equipamentos').delete().eq('id', id);
      }
      for (final o in _itens) {
        final dados = {
          'empresa_id': _empresaId,
          'nome': o.nome,
          'ativo': o.ativo,
        };
        if (o.id == null) {
          final r = await db
              .from('empresa_equipamentos')
              .insert(dados)
              .select('id')
              .single();
          o.id = r['id'].toString();
        } else {
          await db.from('empresa_equipamentos').update(dados).eq('id', o.id!);
        }
      }
      if (!mounted) return;
      setState(() {
        _removidos.clear();
        _alterado = false;
        _salvando = false;
        _usandoPadrao = false;
      });
      OperacaoBase.salvoEVolta(context, 'Lista salva.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${_mensagem(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Equipamentos e serviços',
      carregando: _carregando,
      erro: _erro,
      alterado: _alterado,
      salvando: _salvando,
      onSalvar: _salvar,
      larguraMaxima: 1180,
      corpo: _carregando || _erro != null ? const SizedBox() : _corpo(),
    );
  }

  int get _ativos => _itens.where((i) => i.ativo).length;

  Widget _corpo() {
    return LayoutConfig(
      hero: const HeroConfig(
        icone: Icons.handyman_outlined,
        titulo: 'Equipamentos e serviços',
        descricao:
            'Escolha o que sua empresa atende. Esta lista aparece no campo '
            '"Equipamento" quando alguém cria uma nova OS.',
      ),
      principal: _principal(),
      lateral: const PainelLateralConfig(
        comoFunciona:
            'Cada item da lista vira uma opção no campo "Equipamento" da '
            'nova OS. Itens desligados não aparecem lá, e as OS que já '
            'usam uma opção não são alteradas se você mudar a lista.',
        dicas: [
          'Tire da lista o que sua empresa não atende.',
          'Adicione os tipos de equipamento que faltam em "Nova".',
          'Desligue a chave para esconder um item sem apagar.',
          'Lembre de tocar em Salvar ao terminar.',
        ],
      ),
    );
  }

  Widget _principal() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_usandoPadrao) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppCores.alerta.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppCores.alerta.withValues(alpha: 0.35),
              ),
            ),
            child: const Row(
              children: [
                Icon(Icons.lightbulb_outline_rounded,
                    size: 18, color: AppCores.alerta),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Esta é a lista padrão. Tire o que sua empresa não atende, '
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
        _secaoLista(),
      ],
    );
  }

  Widget _secaoLista() {
    return SecaoOperacao(
      titulo: 'Opções da nova OS ($_ativos ativas)',
      icone: Icons.handyman_outlined,
      descricao: 'Toque em um item para renomear. A chave liga ou desliga.',
      acao: TextButton.icon(
        onPressed: () => _editar(),
        icon: const Icon(Icons.add_rounded, size: 18),
        label: const Text('Nova'),
      ),
      filhos: [
        if (_itens.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(children: [
              const Icon(Icons.handyman_outlined,
                  size: 40, color: AppCores.textoCinza),
              const SizedBox(height: 10),
              const Text('Sua lista está vazia',
                  style: TextStyle(
                      color: AppCores.textoPrincipal,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text(
                  'Enquanto estiver vazia, a nova OS usa a lista padrão.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppCores.textoCinza, fontSize: 12.5)),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _carregarPadrao,
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: const Text('Começar com a lista padrão'),
              ),
            ]),
          )
        else
          for (final o in _itens) _linha(o),
      ],
    );
  }

  Widget _linha(_Opcao o) {
    final cor = o.ativo ? AppCores.primaria : AppCores.textoCinza;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: o.ativo
              ? AppCores.primaria.withValues(alpha: 0.25)
              : AppCores.bordaEscura,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _editar(o),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: cor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.handyman_outlined, color: cor, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        o.nome,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: o.ativo
                              ? AppCores.textoPrincipal
                              : AppCores.textoCinza,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        o.ativo ? 'Aparece na nova OS' : 'Escondido da nova OS',
                        style: TextStyle(
                          color: o.ativo
                              ? AppCores.concluido
                              : AppCores.textoCinza,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: o.ativo,
                  onChanged: (v) => setState(() {
                    o.ativo = v;
                    _alterado = true;
                  }),
                ),
                IconButton(
                  tooltip: 'Excluir',
                  onPressed: () => _remover(o),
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
