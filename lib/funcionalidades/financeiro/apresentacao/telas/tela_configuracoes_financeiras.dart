import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../compartilhado/layouts/layout_erp.dart';
import '../../../../compartilhado/tema_cores.dart';
import '../../../configuracoes/apresentacao/telas/tela_categorias_financeiras.dart';
import '../../../configuracoes/apresentacao/telas/tela_formas_pagamento.dart';
import '../../aplicacao/fluxo_caixa_dados.dart';
import '../../aplicacao/regras_financeiras.dart';
import '../../contas_recorrentes/apresentacao/telas/tela_contas_recorrentes.dart';

/// Configurações da Central Financeira.
/// Tudo aqui tem efeito real: o banco aplica as regras e o app usa os
/// parâmetros no dashboard, nas contas e nos relatórios.
class TelaConfiguracoesFinanceiras extends StatefulWidget {
  const TelaConfiguracoesFinanceiras({super.key});

  @override
  State<TelaConfiguracoesFinanceiras> createState() =>
      _TelaConfiguracoesFinanceirasState();
}

class _TelaConfiguracoesFinanceirasState
    extends State<TelaConfiguracoesFinanceiras> {
  final _db = Supabase.instance.client;

  RegrasFinanceiras _r = RegrasFinanceiras();
  String _original = '';

  final _metaCtrl = TextEditingController();
  final _aprovCtrl = TextEditingController();
  final _multaCtrl = TextEditingController();
  final _jurosCtrl = TextEditingController();

  bool _carregando = true;
  bool _salvando = false;
  String? _erro;

  // Situação da configuração (checklist)
  int _qtdCategorias = 0;
  int _qtdFormas = 0;
  int _qtdContas = 0;

  bool get _alterado => jsonEncode(_r.toMap()) != _original;

  @override
  void initState() {
    super.initState();

    _carregar();
  }

  @override
  void dispose() {
    _metaCtrl.dispose();
    _aprovCtrl.dispose();
    _multaCtrl.dispose();
    _jurosCtrl.dispose();

    super.dispose();
  }

  // ==========================================================
  // DADOS
  // ==========================================================

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      final regras = await RegrasFinanceirasRepositorio.obter();

      await _carregarContagens();

      if (!mounted) return;

      setState(() {
        _r = regras;
        _original = jsonEncode(regras.toMap());
        _preencherCampos();
        _carregando = false;
      });
    } catch (e) {
      debugPrint('Erro ao carregar configurações financeiras: $e');

      if (!mounted) return;

      setState(() {
        _erro = 'Não foi possível carregar as configurações.';
        _carregando = false;
      });
    }
  }

  Future<int> _contar(String tabela, {bool ativo = true}) async {
    try {
      dynamic q = _db.from(tabela).select('id');

      if (ativo) q = q.eq('ativo', true);

      final r = await q;

      return (r as List).length;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _carregarContagens() async {
    final r = await Future.wait<int>([
      _contar('empresa_categorias_financeiras'),
      _contar('empresa_formas_pagamento'),
      _contar('contas_recorrentes'),
    ]);

    _qtdCategorias = r[0];
    _qtdFormas = r[1];
    _qtdContas = r[2];
  }

  void _preencherCampos() {
    _metaCtrl.text = _moeda(_r.metaLucroMensal);
    _aprovCtrl.text = _moeda(_r.aprovacaoAcima);
    _multaCtrl.text = _decimal(_r.multaPct);
    _jurosCtrl.text = _decimal(_r.jurosMesPct);
  }

  String _moeda(double v) =>
      v == 0 ? '' : v.toStringAsFixed(2).replaceAll('.', ',');

  String _decimal(double v) =>
      v.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '').replaceAll('.', ',');

  double _ler(String t) {
    var s = t.trim();

    if (s.isEmpty) return 0;

    if (s.contains(',')) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else if (RegExp(r'^\d+\.\d{1,2}$').hasMatch(s)) {
      // "1500.50": ponto como decimal
    } else {
      s = s.replaceAll('.', '');
    }

    return double.tryParse(s) ?? 0;
  }

  Future<void> _salvar() async {
    if (_salvando) return;

    setState(() => _salvando = true);

    try {
      await RegrasFinanceirasRepositorio.salvar(_r);

      if (!mounted) return;

      setState(() {
        _original = jsonEncode(_r.toMap());
        _salvando = false;
      });

      _aviso('Configurações salvas.', ok: true);
    } catch (e) {
      if (!mounted) return;

      setState(() => _salvando = false);

      final msg = e.toString().contains('Somente o gestor')
          ? 'Somente o gestor pode alterar estas configurações.'
          : 'Não foi possível salvar. Confira os valores e tente de novo.';

      _aviso(msg, ok: false);
    }
  }

  void _descartar() {
    setState(() {
      _r = RegrasFinanceiras.fromMap(
        Map<String, dynamic>.from(jsonDecode(_original) as Map),
      );
      _preencherCampos();
    });
  }

  void _aviso(String texto, {required bool ok}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: ok ? AppCores.receita : AppCores.despesa,
      ),
    );
  }

  Future<void> _abrir(Widget tela) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => tela));

    if (!mounted) return;

    await _carregarContagens();

    if (mounted) setState(() {});
  }

  // ==========================================================
  // BUILD
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    final mobile = MediaQuery.sizeOf(context).width < 600;

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: mobile ? 58 : 70,
        title: Text(
          mobile ? 'Configurações' : 'Configurações financeiras',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.bold,
            fontSize: mobile ? 20 : 26,
          ),
        ),
      ),
      bottomNavigationBar: _alterado ? _barraSalvar() : null,
      body: Container(
        decoration: const BoxDecoration(gradient: AppCores.gradienteFundo),
        child: SafeArea(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : _erro != null
                  ? _blocoErro()
                  : LayoutBuilder(
                      builder: (context, c) {
                        final w = c.maxWidth;

                        final pad = w < 600 ? 16.0 : 24.0;

                        return SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(pad, 12, pad, 40),
                          child: Center(
                            child: ConstrainedBox(
                              constraints:
                                  const BoxConstraints(maxWidth: 1000),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: _secoes(),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ),
    );
  }

  Widget _blocoErro() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _erro ?? '',
            style: const TextStyle(color: AppCores.textoSecundario),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _carregar,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Tentar de novo'),
          ),
        ],
      ),
    );
  }

  Widget _barraSalvar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        border: Border(top: BorderSide(color: AppCores.bordaEscura)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.4),
            blurRadius: 20,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            const Icon(Icons.edit_note_rounded, color: AppCores.alerta),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Você alterou as configurações.',
                style: TextStyle(color: AppCores.textoBranco, fontSize: 14),
              ),
            ),
            TextButton(
              onPressed: _salvando ? null : _descartar,
              child: const Text('Descartar'),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: _salvando ? null : _salvar,
              icon: _salvando
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              label: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================================
  // SEÇÕES
  // ==========================================================

  List<Widget> _secoes() {
    return [
      _checklist(),

      const SizedBox(height: 18),

      _secao(
        icone: Icons.flag_rounded,
        cor: AppCores.receita,
        titulo: 'Meta mensal',
        efeito: 'Aparece no Dashboard financeiro e nos Relatórios.',
        filhos: [
          _campoDinheiro(
            controller: _metaCtrl,
            rotulo: 'Meta de lucro por mês (R\$)',
            ajuda:
                'Quanto você quer que sobre por mês (entradas menos saídas). '
                'Deixe vazio para não usar meta.',
            onChanged: (v) => setState(() => _r.metaLucroMensal = _ler(v)),
          ),
        ],
      ),

      const SizedBox(height: 18),

      _secao(
        icone: Icons.engineering_rounded,
        cor: AppCores.graficoAzul,
        titulo: 'Gastos dos técnicos',
        efeito: 'O sistema aplica estas regras no momento do lançamento.',
        filhos: [
          _interruptor(
            titulo: 'Técnicos podem lançar despesas',
            texto: _r.tecnicoLancaDespesa
                ? 'Os técnicos registram gastos (combustível, material...) '
                    'e você aprova.'
                : 'Os técnicos não conseguem mais registrar gastos. '
                    'Só você lança as despesas.',
            valor: _r.tecnicoLancaDespesa,
            onChanged: (v) => setState(() => _r.tecnicoLancaDespesa = v),
          ),
          const Divider(height: 28, color: Colors.white12),
          _campoDinheiro(
            controller: _aprovCtrl,
            rotulo: 'Aprovar automaticamente gastos até (R\$)',
            ajuda: _r.aprovacaoAcima > 0
                ? 'Gastos de até ${moedaBR(_r.aprovacaoAcima)} já entram '
                    'aprovados. Acima disso, esperam a sua aprovação.'
                : 'Vazio ou zero: todo gasto espera a sua aprovação.',
            onChanged: (v) => setState(() => _r.aprovacaoAcima = _ler(v)),
          ),
        ],
      ),

      const SizedBox(height: 18),

      _secao(
        icone: Icons.fact_check_rounded,
        cor: AppCores.graficoLaranja,
        titulo: 'Lançamentos',
        efeito: 'Vale para quem lança. O gestor pode lançar em qualquer data.',
        filhos: [
          _interruptor(
            titulo: 'Exigir categoria nos lançamentos manuais',
            texto: _r.exigirCategoria
                ? 'Não deixa salvar um lançamento sem categoria, e os '
                    'relatórios ficam organizados.'
                : 'Permite lançamentos sem categoria.',
            valor: _r.exigirCategoria,
            onChanged: (v) => setState(() => _r.exigirCategoria = v),
          ),
          const Divider(height: 28, color: Colors.white12),
          _slider(
            titulo: 'Prazo para lançar movimentos antigos',
            texto: _r.retroativoDias == 0
                ? 'Só é possível lançar com a data de hoje.'
                : 'Técnicos e demais usuários podem lançar até '
                    '${_r.retroativoDias} dia(s) para trás.',
            valor: _r.retroativoDias.toDouble(),
            min: 0,
            max: 90,
            divisoes: 90,
            sufixo: ' dias',
            onChanged: (v) => setState(() => _r.retroativoDias = v.round()),
          ),
        ],
      ),

      const SizedBox(height: 18),

      _secao(
        icone: Icons.event_busy_rounded,
        cor: AppCores.despesa,
        titulo: 'Contas atrasadas',
        efeito:
            'Usado em "Próximas contas" e nos Relatórios para mostrar quanto '
            'a conta custa com os encargos.',
        filhos: [
          Row(
            children: [
              Expanded(
                child: _campoDinheiro(
                  controller: _multaCtrl,
                  rotulo: 'Multa por atraso (%)',
                  onChanged: (v) =>
                      setState(() => _r.multaPct = _ler(v).clamp(0, 20).toDouble()),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _campoDinheiro(
                  controller: _jurosCtrl,
                  rotulo: 'Juros ao mês (%)',
                  onChanged: (v) => setState(
                    () => _r.jurosMesPct = _ler(v).clamp(0, 20).toDouble(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Exemplo: uma conta de R\$ 1.000,00 vencida há 30 dias passa a '
            'custar ${moedaBR(_r.valorComEncargos(1000, 30))}.',
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 13,
            ),
          ),
        ],
      ),

      const SizedBox(height: 18),

      _secao(
        icone: Icons.notifications_active_rounded,
        cor: AppCores.alerta,
        titulo: 'Alertas dos Relatórios',
        efeito:
            'Define quando o painel "O que merece sua atenção" deve te avisar.',
        filhos: [
          _slider(
            titulo: 'Queda do faturamento',
            texto: 'Avisar se as entradas caírem mais de ${_r.alertaQuedaReceita}% '
                'contra o período anterior.',
            valor: _r.alertaQuedaReceita.toDouble(),
            min: 5,
            max: 50,
            divisoes: 45,
            sufixo: '%',
            onChanged: (v) => setState(() => _r.alertaQuedaReceita = v.round()),
          ),
          _slider(
            titulo: 'Aumento das despesas',
            texto: 'Avisar se as saídas subirem mais de ${_r.alertaAltaDespesa}% '
                'contra o período anterior.',
            valor: _r.alertaAltaDespesa.toDouble(),
            min: 5,
            max: 100,
            divisoes: 95,
            sufixo: '%',
            onChanged: (v) => setState(() => _r.alertaAltaDespesa = v.round()),
          ),
          _slider(
            titulo: 'Margem mínima por serviço',
            texto: 'Avisar quando um serviço deixar menos de '
                '${_r.alertaMargemServico}% de margem.',
            valor: _r.alertaMargemServico.toDouble(),
            min: 0,
            max: 60,
            divisoes: 60,
            sufixo: '%',
            onChanged: (v) => setState(() => _r.alertaMargemServico = v.round()),
          ),
          _slider(
            titulo: 'Custo do técnico acima da média',
            texto: 'Avisar quando o gasto por OS de um técnico passar '
                '${_r.alertaCustoTecnico}% da média da equipe.',
            valor: _r.alertaCustoTecnico.toDouble(),
            min: 10,
            max: 200,
            divisoes: 38,
            sufixo: '%',
            onChanged: (v) => setState(() => _r.alertaCustoTecnico = v.round()),
          ),
          _slider(
            titulo: 'Visitas perdidas',
            texto: 'Avisar se mais de ${_r.alertaPerdaVisitas}% das visitas '
                'terminarem em cliente ausente ou cancelamento.',
            valor: _r.alertaPerdaVisitas.toDouble(),
            min: 1,
            max: 50,
            divisoes: 49,
            sufixo: '%',
            onChanged: (v) => setState(() => _r.alertaPerdaVisitas = v.round()),
          ),
          _slider(
            titulo: 'Dependência de um cliente',
            texto: 'Avisar se um único cliente passar de '
                '${_r.alertaDependenciaCliente}% do faturamento das OS.',
            valor: _r.alertaDependenciaCliente.toDouble(),
            min: 20,
            max: 100,
            divisoes: 80,
            sufixo: '%',
            onChanged: (v) =>
                setState(() => _r.alertaDependenciaCliente = v.round()),
          ),
          _slider(
            titulo: 'Aviso de contas a vencer',
            texto: 'Avisar das contas que vencem nos próximos '
                '${_r.alertaDiasVencimento} dia(s).',
            valor: _r.alertaDiasVencimento.toDouble(),
            min: 1,
            max: 30,
            divisoes: 29,
            sufixo: ' dias',
            onChanged: (v) =>
                setState(() => _r.alertaDiasVencimento = v.round()),
          ),
        ],
      ),

      const SizedBox(height: 18),

      _secao(
        icone: Icons.tune_rounded,
        cor: AppCores.graficoRoxo,
        titulo: 'Cadastros do financeiro',
        efeito: 'Listas usadas nos lançamentos e nas peças das OS.',
        filhos: [
          _atalho(
            icone: Icons.category_rounded,
            titulo: 'Categorias financeiras',
            texto: '$_qtdCategorias cadastrada(s)',
            onTap: () => _abrir(const TelaCategoriasFinanceiras()),
          ),
          _atalho(
            icone: Icons.payments_rounded,
            titulo: 'Formas de pagamento',
            texto: '$_qtdFormas cadastrada(s)',
            onTap: () => _abrir(const TelaFormasPagamento()),
          ),
          _atalho(
            icone: Icons.autorenew_rounded,
            titulo: 'Contas recorrentes',
            texto: '$_qtdContas conta(s) ativa(s)',
            onTap: () {
              if (!LayoutErp.irParaPagina(4)) {
                _abrir(const TelaContasRecorrentes());
              }
            },
          ),
        ],
      ),
    ];
  }

  // ==========================================================
  // CHECKLIST
  // ==========================================================

  Widget _checklist() {
    final itens = [
      (
        'Meta mensal definida',
        _r.metaLucroMensal > 0,
        'Defina sua meta de lucro para acompanhar o mês.',
      ),
      (
        'Categorias financeiras cadastradas',
        _qtdCategorias > 0,
        'Sem categorias, os relatórios não mostram para onde vai o dinheiro.',
      ),
      (
        'Formas de pagamento cadastradas',
        _qtdFormas > 0,
        'Necessárias para registrar o recebimento das peças.',
      ),
      (
        'Contas recorrentes cadastradas',
        _qtdContas > 0,
        'Cadastre aluguel, salários e outras contas fixas para o ponto de equilíbrio.',
      ),
    ];

    final feitos = itens.where((i) => i.$2).length;
    final completo = feitos == itens.length;
    final cor = completo ? AppCores.receita : AppCores.alerta;

    return _secao(
      icone: completo ? Icons.verified_rounded : Icons.checklist_rounded,
      cor: cor,
      titulo: completo ? 'Tudo configurado' : 'Complete a configuração',
      efeito: '$feitos de ${itens.length} itens prontos.',
      filhos: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: feitos / itens.length,
            minHeight: 8,
            backgroundColor: Colors.white.withOpacity(0.07),
            valueColor: AlwaysStoppedAnimation<Color>(cor),
          ),
        ),
        const SizedBox(height: 16),
        for (final i in itens)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  i.$2
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 20,
                  color: i.$2 ? AppCores.receita : AppCores.textoCinza,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        i.$1,
                        style: TextStyle(
                          color: i.$2
                              ? AppCores.textoSecundario
                              : AppCores.textoBranco,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (!i.$2)
                        Text(
                          i.$3,
                          style: const TextStyle(
                            color: AppCores.textoCinza,
                            fontSize: 12.5,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ==========================================================
  // COMPONENTES
  // ==========================================================

  Widget _secao({
    required IconData icone,
    required Color cor,
    required String titulo,
    required String efeito,
    required List<Widget> filhos,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppCores.bordaEscura),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.22),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: cor.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icone, color: cor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      efeito,
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ...filhos,
        ],
      ),
    );
  }

  Widget _campoDinheiro({
    required TextEditingController controller,
    required String rotulo,
    String? ajuda,
    required ValueChanged<String> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controller,
          onChanged: onChanged,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          style: const TextStyle(color: AppCores.textoBranco),
          decoration: InputDecoration(
            labelText: rotulo,
            labelStyle: const TextStyle(color: AppCores.textoSecundario),
            filled: true,
            fillColor: Colors.white.withOpacity(0.04),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: AppCores.bordaEscura),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: AppCores.bordaEscura),
            ),
          ),
        ),
        if (ajuda != null) ...[
          const SizedBox(height: 8),
          Text(
            ajuda,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12.5,
            ),
          ),
        ],
      ],
    );
  }

  Widget _interruptor({
    required String titulo,
    required String texto,
    required bool valor,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titulo,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                texto,
                style: const TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        Switch(value: valor, onChanged: onChanged),
      ],
    );
  }

  Widget _slider({
    required String titulo,
    required String texto,
    required double valor,
    required double min,
    required double max,
    required int divisoes,
    required String sufixo,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${valor.round()}$sufixo',
                style: const TextStyle(
                  color: AppCores.primaria,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          Slider(
            value: valor.clamp(min, max).toDouble(),
            min: min,
            max: max,
            divisions: divisoes,
            onChanged: onChanged,
          ),
          Text(
            texto,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _atalho({
    required IconData icone,
    required String titulo,
    required String texto,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          children: [
            Icon(icone, color: AppCores.textoSecundario),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: const TextStyle(
                      color: AppCores.textoBranco,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    texto,
                    style: const TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppCores.textoCinza,
            ),
          ],
        ),
      ),
    );
  }
}
