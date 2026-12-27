import 'package:flutter/material.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/operacao_base.dart';

/// Registro de alterações feitas na empresa (somente o gestor consulta).
class TelaHistoricoAtividades extends StatefulWidget {
  const TelaHistoricoAtividades({super.key});

  @override
  State<TelaHistoricoAtividades> createState() => _TelaHistoricoAtividadesState();
}

class _TelaHistoricoAtividadesState extends State<TelaHistoricoAtividades> {
  static const _pagina = 40;

  bool _carregando = true, _maisCarregando = false, _fim = false;
  String? _erro;
  String _filtro = 'todos';
  final List<Map<String, dynamic>> _itens = [];

  static const _filtros = <String, String>{
    'todos': 'Tudo',
    'ordens_servico': 'OS',
    'tecnicos': 'Técnicos',
    'usuario': 'Usuários',
    'config': 'Configurações',
  };

  @override
  void initState() {
    super.initState();
    _carregar(reiniciar: true);
  }

  Future<void> _carregar({bool reiniciar = false}) async {
    if (reiniciar) {
      setState(() {
        _carregando = true;
        _erro = null;
        _fim = false;
        _itens.clear();
      });
    } else {
      setState(() => _maisCarregando = true);
    }
    try {
      dynamic q = OperacaoBase.client.from('historico_atividades').select();
      if (_filtro == 'ordens_servico' || _filtro == 'tecnicos') {
        q = q.eq('entidade', _filtro);
      } else if (_filtro == 'usuario') {
        q = q.eq('entidade', 'usuario');
      } else if (_filtro == 'config') {
        q = q.like('entidade', 'empresa%');
      }
      final r = await q
          .order('criado_em', ascending: false)
          .range(_itens.length, _itens.length + _pagina - 1);
      final lista = (r as List).map((e) => Map<String, dynamic>.from(e)).toList();
      _itens.addAll(lista);
      if (lista.length < _pagina) _fim = true;
    } catch (e) {
      final t = e.toString();
      _erro = (t.contains('does not exist') || t.contains('PGRST205') || t.contains('42P01'))
          ? 'Rode o arquivo 13_administracao.sql no SQL Editor do Supabase.'
          : t;
    }
    if (mounted) {
      setState(() {
        _carregando = false;
        _maisCarregando = false;
      });
    }
  }

  Future<void> _limpar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text('Limpar registros antigos?',
            style: TextStyle(color: AppCores.textoPrincipal)),
        content: const Text(
          'Remove os registros mais antigos que o prazo definido em '
          'Segurança. Não pode ser desfeito.',
          style: TextStyle(color: AppCores.textoSecundario),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Limpar', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final n = await OperacaoBase.client.rpc('limpar_historico_atividades');
      if (!mounted) return;
      OperacaoBase.aviso(context, '$n registro(s) removido(s).', ok: true);
      _carregar(reiniciar: true);
    } catch (e) {
      if (mounted) OperacaoBase.aviso(context, 'Erro: $e');
    }
  }

  String _data(dynamic v) {
    final d = DateTime.tryParse(v?.toString() ?? '')?.toLocal();
    if (d == null) return '-';
    String p(int n) => n.toString().padLeft(2, '0');
    return '${p(d.day)}/${p(d.month)}/${d.year} ${p(d.hour)}:${p(d.minute)}';
  }

  IconData _icone(String? entidade, String? acao) {
    if (acao == 'removeu') return Icons.delete_outline_rounded;
    switch (entidade) {
      case 'ordens_servico':
        return Icons.assignment_outlined;
      case 'tecnicos':
        return Icons.engineering_outlined;
      case 'usuario':
        return Icons.manage_accounts_outlined;
      default:
        return Icons.settings_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.navbar,
        foregroundColor: AppCores.textoPrincipal,
        elevation: 0,
        title: const Text('Histórico de atividades'),
        actions: [
          IconButton(
            tooltip: 'Limpar antigos',
            onPressed: _limpar,
            icon: const Icon(Icons.cleaning_services_outlined),
          ),
          IconButton(
            onPressed: () => _carregar(reiniciar: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              for (final e in _filtros.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(e.value),
                    selected: _filtro == e.key,
                    onSelected: (_) {
                      _filtro = e.key;
                      _carregar(reiniciar: true);
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : _erro != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(_erro!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppCores.textoSecundario)),
                      ),
                    )
                  : _itens.isEmpty
                      ? const Center(
                          child: Text('Nenhuma atividade registrada.',
                              style: TextStyle(color: AppCores.textoSecundario)))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          itemCount: _itens.length + 1,
                          itemBuilder: (_, i) {
                            if (i == _itens.length) {
                              if (_fim) return const SizedBox(height: 8);
                              return Padding(
                                padding: const EdgeInsets.all(8),
                                child: Center(
                                  child: TextButton(
                                    onPressed:
                                        _maisCarregando ? null : () => _carregar(),
                                    child: Text(_maisCarregando
                                        ? 'Carregando...'
                                        : 'Carregar mais'),
                                  ),
                                ),
                              );
                            }
                            final it = _itens[i];
                            return Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 900),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppCores.cardEscuro,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: AppCores.bordaEscura),
                                  ),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        _icone(it['entidade']?.toString(),
                                            it['acao']?.toString()),
                                        color: AppCores.primaria,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(it['resumo']?.toString() ?? '-',
                                                style: const TextStyle(
                                                    color: AppCores.textoPrincipal,
                                                    fontSize: 13.5)),
                                            const SizedBox(height: 3),
                                            Text(
                                              '${it['usuario_nome'] ?? 'Sistema'} • ${_data(it['criado_em'])}',
                                              style: const TextStyle(
                                                  color: AppCores.textoCinza,
                                                  fontSize: 11.5),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
        ),
      ]),
    );
  }
}
