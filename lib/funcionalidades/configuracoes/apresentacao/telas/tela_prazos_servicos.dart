import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';

class TelaPrazosServicos extends StatefulWidget {
  const TelaPrazosServicos({super.key});

  @override
  State<TelaPrazosServicos> createState() => _TelaPrazosServicosState();
}

/// Serviços padrão sugeridos para quem ainda não configurou nada.
/// (nome, tempo de execução em minutos, prazo em dias, explicação)
const List<(String, int, int, String)> _servicosPadrao = [
  (
    'Visita técnica / orçamento',
    45,
    2,
    'O técnico vai ao local avaliar o problema e passar o valor do conserto.',
  ),
  (
    'Manutenção preventiva',
    90,
    7,
    'Revisão e limpeza para evitar defeitos. Costuma ser agendada com folga.',
  ),
  (
    'Reparo',
    120,
    3,
    'Conserto de um defeito. Quanto antes, melhor para o cliente.',
  ),
  (
    'Instalação',
    180,
    5,
    'Instalar um equipamento novo no local do cliente.',
  ),
  (
    'Troca de peça',
    90,
    5,
    'Substituir uma peça defeituosa, quando a peça já está disponível.',
  ),
];

String? _explicacaoDoServico(String nome) {
  final n = nome.trim().toLowerCase();

  for (final p in _servicosPadrao) {
    if (p.$1.toLowerCase() == n) return p.$4;
  }

  return null;
}

class _Servico {
  String? id; // null = ainda não salvo
  String nome;
  int tempoMin;
  int prazoDias;
  bool ativo;
  _Servico({
    this.id,
    required this.nome,
    this.tempoMin = 60,
    this.prazoDias = 0,
    this.ativo = true,
  });
}

class _TelaPrazosServicosState extends State<TelaPrazosServicos> {
  bool _carregando = true;
  bool _salvando = false;
  bool _alterado = false;

  // Empresa que ainda não configurou nada: mostra os serviços padrão,
  // que só são gravados quando a pessoa toca em Salvar.
  bool _usandoPadrao = false;
  String? _erro;
  String? _empresaId;

  final List<_Servico> _itens = [];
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
          .from('empresa_servicos')
          .select()
          .eq('empresa_id', id)
          .order('nome');
      _itens
        ..clear()
        ..addAll((rows as List).map((r) => _Servico(
              id: r['id'].toString(),
              nome: (r['nome'] ?? '').toString(),
              tempoMin: (r['tempo_minutos'] as num?)?.toInt() ?? 60,
              prazoDias: (r['prazo_dias'] as num?)?.toInt() ?? 0,
              ativo: r['ativo'] != false,
            )));

      var padrao = false;

      if (_itens.isEmpty) {
        _adicionarPadroes();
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
        _erro = OperacaoBase.mensagemErro(e);
        _carregando = false;
      });
    }
  }

  String _fmtTempo(int m) {
    if (m < 60) return '$m min';
    final h = m ~/ 60, r = m % 60;
    return r == 0 ? '${h}h' : '${h}h${r.toString().padLeft(2, '0')}';
  }

  Future<void> _editar([_Servico? s]) async {
    final nome = TextEditingController(text: s?.nome ?? '');
    final tempo = TextEditingController(text: '${s?.tempoMin ?? 60}');
    final prazo = TextEditingController(text: '${s?.prazoDias ?? 0}');
    final chave = GlobalKey<FormState>();

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppCores.cardEscuro,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
        child: Form(
          key: chave,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s == null ? 'Novo serviço' : 'Editar serviço',
                  style: const TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 18,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
              TextFormField(
                controller: nome,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(color: AppCores.textoPrincipal),
                decoration: OperacaoBase.deco('Nome do serviço',
                        dica: 'Ex.: Instalação de bomba')
                    .copyWith(counterText: ''),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Informe o nome' : null,
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: tempo,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(color: AppCores.textoPrincipal),
                    decoration:
                        OperacaoBase.deco('Tempo de execução', sufixo: 'min'),
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return (n == null || n < 5 || n > 1440)
                          ? '5 a 1440'
                          : null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: prazo,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(color: AppCores.textoPrincipal),
                    decoration:
                        OperacaoBase.deco('Prazo p/ atender', sufixo: 'dias'),
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return (n == null || n > 365) ? '0 a 365' : null;
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 6),
              const Text(
                'Tempo = duração da visita (usado no planejamento de rotas). '
                'Prazo = em quantos dias o atendimento deve acontecer (0 = sem prazo).',
                style: TextStyle(color: AppCores.textoCinza, fontSize: 12),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    if (chave.currentState!.validate()) Navigator.pop(c, true);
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
    );

    if (ok == true) {
      setState(() {
        if (s == null) {
          _itens.add(_Servico(
            nome: nome.text.trim(),
            tempoMin: int.parse(tempo.text),
            prazoDias: int.parse(prazo.text),
          ));
        } else {
          s.nome = nome.text.trim();
          s.tempoMin = int.parse(tempo.text);
          s.prazoDias = int.parse(prazo.text);
        }
        _alterado = true;
      });
    }
    // Espera a animação de fechamento da folha antes de descartar.
    Future.delayed(const Duration(milliseconds: 500), () {
      nome.dispose();
      tempo.dispose();
      prazo.dispose();
    });
  }

  void _adicionarPadroes() {
    for (final b in _servicosPadrao) {
      if (_itens.any((i) => i.nome.toLowerCase() == b.$1.toLowerCase())) {
        continue;
      }
      _itens.add(_Servico(nome: b.$1, tempoMin: b.$2, prazoDias: b.$3));
    }
  }

  void _sugestoes() {
    setState(() {
      _adicionarPadroes();
      _alterado = true;
    });
  }

  Future<void> _remover(_Servico s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text('Remover serviço?',
            style: TextStyle(color: AppCores.textoPrincipal)),
        content: Text('"${s.nome}" será removido ao salvar.',
            style: const TextStyle(color: AppCores.textoSecundario)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Remover')),
        ],
      ),
    );
    if (ok != true) return;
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
        await c.from('empresa_servicos').delete().eq('id', id);
      }
      for (final s in _itens) {
        final dados = {
          'empresa_id': _empresaId,
          'nome': s.nome,
          'tempo_minutos': s.tempoMin,
          'prazo_dias': s.prazoDias,
          'ativo': s.ativo,
        };
        if (s.id == null) {
          final r = await c
              .from('empresa_servicos')
              .insert(dados)
              .select('id')
              .single();
          s.id = r['id'].toString();
        } else {
          await c.from('empresa_servicos').update(dados).eq('id', s.id!);
        }
      }
      if (!mounted) return;
      setState(() {
        _removidos.clear();
        _alterado = false;
        _usandoPadrao = false;
        _salvando = false;
      });
      OperacaoBase.salvoEVolta(context, 'Serviços salvos.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${OperacaoBase.mensagemErro(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Prazos e serviços',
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
        icone: Icons.timer_outlined,
        titulo: 'Prazos e serviços',
        descricao:
            'Cadastre os tipos de serviço da sua empresa, quanto tempo cada '
            'um leva e em quantos dias deve ser atendido.',
      ),
      principal: _principal(),
      lateral: const PainelLateralConfig(
        comoFunciona:
            'Duração é o tempo que o técnico leva no atendimento: o sistema '
            'usa isso para montar a agenda e a rota do dia. Prazo é em '
            'quantos dias o cliente deve ser atendido; "Sem prazo" quer '
            'dizer que não há data limite.',
        dicas: [
          'Use durações realistas: elas definem quantas OS cabem no dia.',
          'Desligue a chave de um serviço para escondê-lo sem apagar.',
          'Toque em "Sugestões" para recuperar os serviços padrão.',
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
          _avisoPadrao(
            'Estes são os serviços padrão. Ajuste o que quiser e toque em '
            'Salvar para usá-los na sua empresa.',
          ),
          const SizedBox(height: 14),
        ],
        SecaoOperacao(
          titulo: 'Tipos de serviço ($_ativos ativos)',
          icone: Icons.timer_outlined,
          descricao:
              'Toque em um serviço para ajustar a duração e o prazo.',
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
                label: const Text('Novo'),
              ),
            ],
          ),
          filhos: [
            if (_itens.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24, horizontal: 12),
                child: Text(
                  'Nenhum serviço na lista. Toque em "Sugestões" para voltar '
                  'aos serviços padrão ou em "Novo" para criar o seu.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppCores.textoCinza, fontSize: 13),
                ),
              )
            else
              for (final s in _itens) _item(s),
          ],
        ),
      ],
    );
  }

  Widget _avisoPadrao(String texto) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.alerta.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.alerta.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lightbulb_outline_rounded,
              size: 18, color: AppCores.alerta),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(
                  color: AppCores.textoPrincipal, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _item(_Servico s) {
    final explicacao = _explicacaoDoServico(s.nome);
    final cor = s.ativo ? AppCores.primaria : AppCores.textoCinza;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: s.ativo
              ? AppCores.primaria.withValues(alpha: 0.25)
              : AppCores.bordaEscura,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _editar(s),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: cor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.build_circle_outlined,
                          color: cor, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.nome,
                            style: TextStyle(
                              color: s.ativo
                                  ? AppCores.textoPrincipal
                                  : AppCores.textoCinza,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (explicacao != null) ...[
                            const SizedBox(height: 3),
                            Text(
                              explicacao,
                              style: const TextStyle(
                                color: AppCores.textoCinza,
                                fontSize: 12.5,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Switch(
                      value: s.ativo,
                      onChanged: (v) => setState(() {
                        s.ativo = v;
                        _alterado = true;
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _etiqueta(Icons.timer_outlined,
                              'Duração ${_fmtTempo(s.tempoMin)}'),
                          _etiqueta(
                            Icons.event_available_outlined,
                            s.prazoDias == 0
                                ? 'Sem prazo'
                                : 'Em até ${s.prazoDias} ${s.prazoDias == 1 ? 'dia' : 'dias'}',
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Editar',
                      onPressed: () => _editar(s),
                      icon: const Icon(Icons.edit_outlined,
                          color: AppCores.textoSecundario, size: 20),
                    ),
                    IconButton(
                      tooltip: 'Remover',
                      onPressed: () => _remover(s),
                      icon: const Icon(Icons.delete_outline_rounded,
                          color: Colors.redAccent, size: 20),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _etiqueta(IconData i, String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppCores.bordaEscura),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 14, color: AppCores.primaria),
          const SizedBox(width: 5),
          Text(t,
              style: const TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600)),
        ]),
      );
}
