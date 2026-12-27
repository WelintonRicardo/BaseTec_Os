import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/config_blocos.dart';
import 'package:basetec_os/funcionalidades/orcamentos/dados/orcamento_mensagem.dart';
import '../widgets/operacao_base.dart';

/// Informações comerciais usadas em documentos e atendimentos:
/// garantia, validade de orçamento, formas de pagamento, rodapé etc.
/// Tabela: empresa_config_comercial (rodar 08_config_comercial.sql).
class TelaInformacoesComerciais extends StatefulWidget {
  const TelaInformacoesComerciais({super.key});

  @override
  State<TelaInformacoesComerciais> createState() =>
      _TelaInformacoesComerciaisState();
}

class _TelaInformacoesComerciaisState extends State<TelaInformacoesComerciais> {
  final SupabaseClient _client = Supabase.instance.client;

  bool _carregando = true;
  bool _salvando = false;
  bool _alterado = false;
  String? _erro;
  String? _empresaId;

  /// Onde os termos da garantia aparecem: todos | orcamento | nenhum.
  String _garantiaExibir = 'todos';

  final _garantiaDias = TextEditingController(text: '90');
  final _validadeDias = TextEditingController(text: '15');
  final _termosGarantia = TextEditingController();
  final _condicoes = TextEditingController();
  final _formas = TextEditingController();
  final _obs = TextEditingController();
  final _rodape = TextEditingController();
  final _horario = TextEditingController();
  final _whats = TextEditingController();
  final _orcCor = TextEditingController();
  final _orcMsg = TextEditingController(text: MensagemOrcamento.modeloPadrao);
  final _orcAprovado =
      TextEditingController(text: MensagemOrcamento.modeloAprovado);
  final _orcDestaques = TextEditingController();

  List<TextEditingController> get _todos => [
        _garantiaDias,
        _validadeDias,
        _termosGarantia,
        _condicoes,
        _formas,
        _obs,
        _rodape,
        _horario,
        _whats,
        _orcCor,
        _orcMsg,
        _orcAprovado,
        _orcDestaques,
      ];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    for (final c in _todos) {
      c.dispose();
    }
    super.dispose();
  }

  void _marcar() {
    if (!_alterado) setState(() => _alterado = true);
  }

  Future<void> _carregar() async {
    try {
      final user = _client.auth.currentUser;
      if (user == null) throw 'Sessão expirada. Entre novamente.';

      final perfil = await _client
          .from('perfis')
          .select('empresa_id')
          .eq('id', user.id)
          .maybeSingle();
      final id = perfil?['empresa_id']?.toString();
      if (id == null) throw 'Empresa não encontrada para este usuário.';

      final d = await _client
          .from('empresa_config_comercial')
          .select()
          .eq('empresa_id', id)
          .maybeSingle();

      if (d != null) {
        _garantiaDias.text = '${d['garantia_dias'] ?? 90}';
        _validadeDias.text = '${d['validade_orcamento_dias'] ?? 15}';
        _termosGarantia.text = (d['termos_garantia'] ?? '').toString();
        final ex = (d['garantia_exibir'] ?? 'todos').toString();
        _garantiaExibir =
            const ['todos', 'orcamento', 'nenhum'].contains(ex) ? ex : 'todos';
        _condicoes.text = (d['condicoes_pagamento'] ?? '').toString();
        _formas.text = (d['formas_pagamento'] ?? '').toString();
        _obs.text = (d['observacoes_padrao'] ?? '').toString();
        _rodape.text = (d['rodape_documentos'] ?? '').toString();
        _horario.text = (d['horario_atendimento'] ?? '').toString();
        _whats.text = (d['mensagem_whatsapp'] ?? '').toString();
        _orcCor.text = (d['orcamento_cor'] ?? '').toString();
        _orcDestaques.text = (d['orcamento_destaques'] ?? '').toString();

        final msg = (d['orcamento_msg_whatsapp'] ?? '').toString().trim();
        if (msg.isNotEmpty) _orcMsg.text = msg;

        final apr = (d['orcamento_msg_aprovado'] ?? '').toString().trim();
        if (apr.isNotEmpty) _orcAprovado.text = apr;
      }

      if (!mounted) return;
      setState(() {
        _empresaId = id;
        _carregando = false;
      });
      for (final c in _todos) {
        c.addListener(_marcar);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.toString().contains('empresa_config_comercial')
            ? 'A tabela de informações comerciais ainda não existe. '
                'Rode o arquivo 08_config_comercial.sql no Supabase.'
            : e.toString();
        _carregando = false;
      });
    }
  }

  String? _nulo(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _salvar() async {
    if (_empresaId == null || _salvando) return;
    final g = int.tryParse(_garantiaDias.text.trim());
    final v = int.tryParse(_validadeDias.text.trim());
    if (g == null || g < 0 || g > 3650) {
      _aviso('Garantia: informe de 0 a 3650 dias.');
      return;
    }
    if (v == null || v < 0 || v > 365) {
      _aviso('Validade do orçamento: informe de 0 a 365 dias.');
      return;
    }

    var cor = _orcCor.text.trim().toUpperCase();
    if (cor.isNotEmpty && !cor.startsWith('#')) cor = '#$cor';
    if (cor.isNotEmpty && !RegExp(r'^#[0-9A-F]{6}$').hasMatch(cor)) {
      _aviso('Cor do orçamento: use 6 letras/números, como #6D28D9.');
      return;
    }

    // Texto igual ao modelo padrão não precisa ficar guardado.
    String? modelo(TextEditingController c, String padrao) {
      final t = c.text.trim();
      return (t.isEmpty || t == padrao.trim()) ? null : t;
    }

    setState(() => _salvando = true);
    try {
      await _client.from('empresa_config_comercial').upsert({
        'empresa_id': _empresaId,
        'garantia_dias': g,
        'validade_orcamento_dias': v,
        'termos_garantia': _nulo(_termosGarantia),
        'garantia_exibir': _garantiaExibir,
        'condicoes_pagamento': _nulo(_condicoes),
        'formas_pagamento': _nulo(_formas),
        'observacoes_padrao': _nulo(_obs),
        'rodape_documentos': _nulo(_rodape),
        'horario_atendimento': _nulo(_horario),
        'mensagem_whatsapp': _nulo(_whats),
        'orcamento_cor': cor.isEmpty ? null : cor,
        'orcamento_msg_whatsapp': modelo(_orcMsg, MensagemOrcamento.modeloPadrao),
        'orcamento_msg_aprovado':
            modelo(_orcAprovado, MensagemOrcamento.modeloAprovado),
        'orcamento_destaques': _nulo(_orcDestaques),
        'atualizado_em': DateTime.now().toUtc().toIso8601String(),
      });
      if (!mounted) return;
      setState(() {
        _alterado = false;
        _salvando = false;
      });
      OperacaoBase.salvoEVolta(context, 'Informações comerciais salvas.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      _aviso(
        e.toString().contains('garantia_exibir')
            ? 'Rode o arquivo 67_garantia_termos.sql no Supabase '
                'e tente salvar de novo.'
            : e.toString().contains('orcamento_')
            ? 'Rode o arquivo 65_orcamento_personalizacao.sql no Supabase '
                'e tente salvar de novo.'
            : 'Erro ao salvar: $e',
      );
    }
  }

  void _aviso(String msg, {bool ok = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: ok ? AppCores.concluido : Colors.redAccent,
    ));
  }

  Future<bool> _confirmarSaida() async {
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text('Descartar alterações?',
            style: TextStyle(color: AppCores.textoPrincipal)),
        content: const Text('Você tem alterações não salvas.',
            style: TextStyle(color: AppCores.textoSecundario)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Continuar editando')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Descartar')),
        ],
      ),
    );
    return r ?? false;
  }

  // ------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_alterado,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final sair = await _confirmarSaida();
        if (sair && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: AppCores.fundoEscuro,
        appBar: AppBar(
          backgroundColor: AppCores.navbar,
          foregroundColor: AppCores.textoPrincipal,
          elevation: 0,
          title: const Text('Informações comerciais'),
        ),
        body: _carregando
            ? const Center(child: CircularProgressIndicator())
            : _erro != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_erro!,
                          textAlign: TextAlign.center,
                          style:
                              const TextStyle(color: AppCores.textoSecundario)),
                    ),
                  )
                : _corpo(),
        bottomNavigationBar: (_carregando || _erro != null) ? null : _barra(),
      ),
    );
  }

  Widget _corpo() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            children: [
              const HeroConfig(
                icone: Icons.request_quote_outlined,
                titulo: 'Informações comerciais',
                descricao:
                    'Textos padrão que aparecem nos orçamentos, nas OS e nas mensagens ao cliente.',
              ),
              const SizedBox(height: 16),
              _secao('Garantia', Icons.verified_user_outlined, [
                _numero(_garantiaDias, 'Prazo de garantia (dias)',
                    'Padrão para serviços concluídos.'),
                _texto(_termosGarantia, 'Termos da garantia',
                    'Ex.: A garantia cobre defeitos do serviço executado e não cobre mau uso...',
                    linhas: 4),
                _onde(),
              ]),
              _secao('Orçamentos e pagamento', Icons.request_quote_outlined, [
                _numero(_validadeDias, 'Validade do orçamento (dias)',
                    'Quanto tempo o orçamento vale.'),
                _texto(_formas, 'Formas de pagamento aceitas',
                    'Ex.: Pix, cartão de crédito em até 12x, dinheiro, boleto.',
                    linhas: 2),
                _texto(_condicoes, 'Condições de pagamento',
                    'Ex.: 50% na aprovação e 50% na conclusão do serviço.',
                    linhas: 3),
              ]),
              _secao('Orçamento enviado ao cliente', Icons.palette_outlined, [
                _corOrcamento(),
                _texto(_orcMsg, 'Mensagem do WhatsApp',
                    'Modelo da mensagem que acompanha o link do orçamento.',
                    linhas: 10, maximo: 2000),
                _ajudaCampos(),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() {
                      _orcMsg.text = MensagemOrcamento.modeloPadrao;
                      _marcar();
                    }),
                    icon: const Icon(Icons.restore_rounded, size: 18),
                    label: const Text('Voltar ao modelo padrão'),
                  ),
                ),
                _texto(_orcAprovado, 'Mensagem de aprovação',
                    'O cliente envia esta mensagem à empresa quando aprova.',
                    linhas: 5, maximo: 1000),
                _texto(_orcDestaques, 'Destaques da página do cliente',
                    'Até 4 frases, uma por linha. Ex.: Serviço com qualidade',
                    linhas: 4, maximo: 300),
              ]),
              _secao('Documentos', Icons.description_outlined, [
                _texto(_obs, 'Observações padrão',
                    'Texto inserido automaticamente em orçamentos e OS.',
                    linhas: 3),
                _texto(_rodape, 'Rodapé dos documentos',
                    'Ex.: Obrigado pela preferência! Contato: (00) 00000-0000',
                    linhas: 2),
              ]),
              _secao('Atendimento', Icons.support_agent_outlined, [
                _texto(_horario, 'Horário de atendimento',
                    'Ex.: Seg a Sex 8h às 18h · Sáb 8h às 12h',
                    linhas: 2),
                _texto(_whats, 'Mensagem padrão do WhatsApp',
                    'Ex.: Olá! Aqui é da {empresa}. Sua OS foi atualizada.',
                    linhas: 3),
              ]),
              const SizedBox(height: 4),
              const PainelLateralConfig(
                comoFunciona:
                    'Estes textos são usados como padrão em orçamentos, OS e mensagens. Você pode alterá-los em cada documento quando precisar.',
                dicas: [
                  'Escreva os termos da garantia de forma simples e clara.',
                  'Use {empresa} na mensagem do WhatsApp para inserir o nome da empresa.',
                  'Lembre de tocar em Salvar ao terminar.',
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _secao(String titulo, IconData icone, List<Widget> filhos) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icone, size: 20, color: AppCores.primaria),
            const SizedBox(width: 8),
            Text(titulo,
                style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 16,
                    fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 14),
          for (var i = 0; i < filhos.length; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            filhos[i],
          ],
        ],
      ),
    );
  }

  InputDecoration _deco(String rotulo, String dica) => InputDecoration(
        labelText: rotulo,
        hintText: dica,
        hintStyle: const TextStyle(color: AppCores.textoCinza, fontSize: 13),
        labelStyle: const TextStyle(color: AppCores.textoSecundario),
        alignLabelWithHint: true,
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

  Widget _numero(TextEditingController c, String rotulo, String ajuda) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: c,
          keyboardType: TextInputType.number,
          maxLength: 4,
          style: const TextStyle(color: AppCores.textoPrincipal),
          decoration: _deco(rotulo, '').copyWith(counterText: ''),
        ),
        const SizedBox(height: 4),
        Text(ajuda,
            style: const TextStyle(color: AppCores.textoCinza, fontSize: 12)),
      ],
    );
  }

  Widget _texto(TextEditingController c, String rotulo, String dica,
      {int linhas = 2, int maximo = 600}) {
    return TextField(
      controller: c,
      minLines: linhas,
      maxLines: linhas + 3,
      maxLength: maximo,
      keyboardType: TextInputType.multiline,
      style: const TextStyle(color: AppCores.textoPrincipal),
      decoration: _deco(rotulo, dica),
    );
  }

  Widget _ajudaCampos() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Campos que você pode usar no texto:',
            style: TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          for (final e in MensagemOrcamento.variaveis.entries)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: e.key,
                    style: const TextStyle(
                      color: AppCores.primaria,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextSpan(text: '  ${e.value}'),
                ]),
                style: const TextStyle(
                  color: AppCores.textoCinza,
                  fontSize: 12,
                ),
              ),
            ),
          const SizedBox(height: 6),
          const Text(
            'Linha cujo campo fica vazio some sozinha. *texto* deixa em '
            'negrito no WhatsApp.',
            style: TextStyle(color: AppCores.textoCinza, fontSize: 12),
          ),
        ],
      ),
    );
  }

  /// Escolha de onde os termos da garantia aparecem para o cliente.
  Widget _onde() {
    const opcoes = <(String, String, String)>[
      ('todos', 'Em todas as OS e nos orçamentos',
          'Laudo em PDF, página compartilhada da OS e orçamento.'),
      ('orcamento', 'Só nos orçamentos',
          'Não aparece no laudo nem na página da OS.'),
      ('nenhum', 'Em nenhum lugar',
          'Os termos ficam guardados, mas não são mostrados ao cliente.'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 4, bottom: 8),
          child: Text(
            'Onde mostrar os termos da garantia',
            style: TextStyle(
              color: AppCores.textoPrincipal,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        for (final o in opcoes)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                if (_garantiaExibir == o.$1) return;
                setState(() {
                  _garantiaExibir = o.$1;
                  _alterado = true;
                });
              },
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _garantiaExibir == o.$1
                        ? const Color(0xFF8B5CF6)
                        : Colors.white24,
                    width: _garantiaExibir == o.$1 ? 2 : 1,
                  ),
                  color: _garantiaExibir == o.$1
                      ? const Color(0xFF7C3AED).withOpacity(0.14)
                      : Colors.transparent,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _garantiaExibir == o.$1
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      size: 20,
                      color: _garantiaExibir == o.$1
                          ? const Color(0xFF8B5CF6)
                          : AppCores.textoSecundario,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            o.$2,
                            style: const TextStyle(
                              color: AppCores.textoPrincipal,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            o.$3,
                            style: const TextStyle(
                              color: AppCores.textoSecundario,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _corOrcamento() {
    const cores = <String>[
      '#6D28D9', '#1D4ED8', '#7C3AED', '#2563EB', '#B91C1C', '#C2410C',
      '#334155',
    ];

    Color de(String hex) =>
        Color(int.parse('FF${hex.substring(1)}', radix: 16));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _orcCor,
          maxLength: 7,
          style: const TextStyle(color: AppCores.textoPrincipal),
          decoration: _deco('Cor da empresa na página do orçamento',
                  'Ex.: #6D28D9 (vazio = roxo)')
              .copyWith(counterText: ''),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final hex in cores)
              InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => setState(() => _orcCor.text = hex),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: de(hex),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _orcCor.text.toUpperCase() == hex
                          ? Colors.white
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _barra() {
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(
        color: AppCores.navbar,
        border: Border(top: BorderSide(color: AppCores.bordaEscura)),
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _alterado ? 'Alterações não salvas' : 'Tudo salvo',
                  style: TextStyle(
                    color: _alterado
                        ? Colors.orangeAccent
                        : AppCores.textoSecundario,
                    fontSize: 13,
                  ),
                ),
              ),
              ElevatedButton.icon(
                onPressed: (_alterado && !_salvando) ? _salvar : null,
                icon: _salvando
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_rounded, size: 18),
                label: const Text('Salvar'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppCores.primaria,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
