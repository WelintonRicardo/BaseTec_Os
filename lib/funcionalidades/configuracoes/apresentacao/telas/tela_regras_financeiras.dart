import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/financeiro_base.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';
import '../widgets/rotas_base.dart' show ChaveConfig, DeslizanteConfig;

class TelaRegrasFinanceiras extends StatefulWidget {
  const TelaRegrasFinanceiras({super.key});

  @override
  State<TelaRegrasFinanceiras> createState() => _TelaRegrasFinanceirasState();
}

class _TelaRegrasFinanceirasState extends State<TelaRegrasFinanceiras> {
  bool _carregando = true, _salvando = false, _alterado = false;
  String? _erro, _empresaId;

  bool _exigirCategoria = true;
  bool _tecnicoLanca = true;
  double _retroativo = 30;
  double _fechamento = 1;
  double _multa = 2;
  double _juros = 1;
  double _descontoMax = 10;
  final _comprovante = TextEditingController(text: '0,00');
  final _aprovacao = TextEditingController(text: '0,00');

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _comprovante.dispose();
    _aprovacao.dispose();
    super.dispose();
  }

  String _fmt(num v) => v.toStringAsFixed(2).replaceAll('.', ',');

  double? _num(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  Future<void> _carregar() async {
    try {
      final id = await OperacaoBase.empresaId();
      final r = await OperacaoBase.client
          .from('empresa_regras_financeiras')
          .select()
          .eq('empresa_id', id)
          .maybeSingle();
      if (r != null) {
        _exigirCategoria = r['exigir_categoria'] != false;
        _tecnicoLanca = r['tecnico_lanca_despesa'] != false;
        _retroativo = ((r['retroativo_dias'] as num?) ?? 30).toDouble();
        _fechamento = ((r['dia_fechamento'] as num?) ?? 1).toDouble();
        _multa = ((r['multa_atraso_pct'] as num?) ?? 2).toDouble();
        _juros = ((r['juros_mes_pct'] as num?) ?? 1).toDouble();
        _descontoMax = ((r['desconto_max_pct'] as num?) ?? 10).toDouble();
        _comprovante.text = _fmt((r['exigir_comprovante_acima'] as num?) ?? 0);
        _aprovacao.text = _fmt((r['aprovacao_acima'] as num?) ?? 0);
      }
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

  void _m(VoidCallback f) => setState(() {
        f();
        _alterado = true;
      });

  Future<void> _salvar() async {
    final comp = _num(_comprovante);
    final aprov = _num(_aprovacao);
    if (comp == null || comp < 0 || aprov == null || aprov < 0) {
      OperacaoBase.aviso(context, 'Confira os valores em reais.');
      return;
    }
    setState(() => _salvando = true);
    try {
      await OperacaoBase.client.from('empresa_regras_financeiras').upsert({
        'empresa_id': _empresaId,
        'exigir_categoria': _exigirCategoria,
        'tecnico_lanca_despesa': _tecnicoLanca,
        'retroativo_dias': _retroativo.round(),
        'dia_fechamento': _fechamento.round(),
        'multa_atraso_pct': _multa,
        'juros_mes_pct': _juros,
        'desconto_max_pct': _descontoMax.round(),
        'exigir_comprovante_acima': comp,
        'aprovacao_acima': aprov,
        'atualizado_em': DateTime.now().toUtc().toIso8601String(),
      });
      if (!mounted) return;
      setState(() {
        _alterado = false;
        _salvando = false;
      });
      OperacaoBase.aviso(context, 'Regras financeiras salvas.', ok: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${FinanceiroBase.erro(e)}');
    }
  }

  Widget _valor(TextEditingController c, String rotulo, String ajuda) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9,\.]')),
        ],
        style: const TextStyle(color: AppCores.textoPrincipal),
        decoration: OperacaoBase.deco(rotulo, sufixo: 'R\$'),
        onChanged: (_) => _m(() {}),
      ),
      const SizedBox(height: 4),
      Text(ajuda,
          style: const TextStyle(color: AppCores.textoCinza, fontSize: 12)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Regras financeiras',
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
        icone: Icons.rule_rounded,
        titulo: 'Regras financeiras',
        descricao:
            'Defina o que é obrigatório e o que o técnico pode lançar no financeiro.',
      ),
      principal: principal,
      lateral: const PainelLateralConfig(
        comoFunciona:
            'Essas regras valem para todos os lançamentos da empresa e ajudam a manter o financeiro organizado e confiável.',
        dicas: [
          'Exigir categoria deixa os relatórios mais fiéis.',
          'Limite o que o técnico pode lançar para evitar erros.',
          'Lembre de tocar em Salvar ao terminar.',
        ],
      ),
    );
  }

  Widget _corpo() => _moldura(_principal());

  Widget _principal() {
    return Column(children: [
      SecaoOperacao(
        titulo: 'Lançamentos',
        icone: Icons.edit_note_rounded,
        filhos: [
          ChaveConfig(
            titulo: 'Exigir categoria',
            sub: 'Todo lançamento precisa ter uma categoria.',
            valor: _exigirCategoria,
            onChanged: (v) => _m(() => _exigirCategoria = v),
          ),
          ChaveConfig(
            titulo: 'Técnico pode lançar despesas',
            sub: 'Permite que o técnico registre gastos de campo (combustível, peças).',
            valor: _tecnicoLanca,
            onChanged: (v) => _m(() => _tecnicoLanca = v),
          ),
          DeslizanteConfig(
            titulo: 'Lançamento retroativo',
            sub: 'Até quantos dias no passado é possível lançar. 0 = só hoje.',
            valor: _retroativo,
            min: 0,
            max: 90,
            divisoes: 18,
            unidade: 'dias',
            onChanged: (v) => _m(() => _retroativo = v),
          ),
        ],
      ),
      SecaoOperacao(
        titulo: 'Controle de gastos',
        icone: Icons.fact_check_outlined,
        descricao: 'Use 0 para não exigir.',
        filhos: [
          _valor(_comprovante, 'Exigir comprovante acima de',
              'Despesas acima deste valor precisam de foto do comprovante.'),
          const SizedBox(height: 14),
          _valor(_aprovacao, 'Exigir aprovação do gestor acima de',
              'Despesas acima deste valor ficam aguardando aprovação.'),
        ],
      ),
      SecaoOperacao(
        titulo: 'Cobrança e descontos',
        icone: Icons.percent_rounded,
        filhos: [
          DeslizanteConfig(
            titulo: 'Multa por atraso',
            sub: 'Cobrada uma vez sobre o valor em atraso.',
            valor: _multa,
            min: 0,
            max: 10,
            divisoes: 20,
            unidade: '%',
            onChanged: (v) => _m(() => _multa = v),
          ),
          DeslizanteConfig(
            titulo: 'Juros ao mês',
            sub: 'Aplicado proporcionalmente aos dias de atraso.',
            valor: _juros,
            min: 0,
            max: 10,
            divisoes: 20,
            unidade: '%',
            onChanged: (v) => _m(() => _juros = v),
          ),
          DeslizanteConfig(
            titulo: 'Desconto máximo',
            sub: 'Maior desconto que pode ser dado em uma OS.',
            valor: _descontoMax,
            min: 0,
            max: 50,
            divisoes: 50,
            unidade: '%',
            onChanged: (v) => _m(() => _descontoMax = v),
          ),
        ],
      ),
      SecaoOperacao(
        titulo: 'Fechamento',
        icone: Icons.event_repeat_rounded,
        filhos: [
          DeslizanteConfig(
            titulo: 'Dia de fechamento do mês',
            sub: 'Dia em que o período financeiro é fechado nos relatórios.',
            valor: _fechamento,
            min: 1,
            max: 28,
            divisoes: 27,
            unidade: '',
            onChanged: (v) => _m(() => _fechamento = v),
          ),
        ],
      ),
    ]);
  }
}
