import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../compartilhado/upgrade/upgrade_global.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../../assinatura/dados/contratacao_modelos.dart';
import '../../assinatura/dados/empresa_modelos.dart';
import '../../assinatura/dados/empresa_repositorio.dart';
import '../../assinatura/dados/gestao_assinatura_repositorio.dart';
import '../../assinatura/dados/plano_assinatura.dart';
import '../../assinatura/dados/planos_repositorio.dart';
import 'tela_acompanhar_pagamento.dart';

/// ======================================================
/// TROCAR DE PLANO (assinatura ativa)
/// - Plano maior (ou mais técnicos): paga só a diferença proporcional
///   dos dias que faltam, por Pix ou boleto, e vale na hora.
/// - Plano menor (ou menos técnicos): vale a partir da próxima renovação.
/// Todos os valores vêm do servidor.
/// ======================================================
class TelaTrocarPlano extends StatefulWidget {
  const TelaTrocarPlano({super.key});

  @override
  State<TelaTrocarPlano> createState() => _TelaTrocarPlanoState();
}

class _TelaTrocarPlanoState extends State<TelaTrocarPlano> {
  final _repo = GestaoAssinaturaRepositorio();

  bool _carregando = true;
  String? _erroGeral;
  InfoAssinatura? _info;
  List<PlanoAssinatura> _planos = const [];

  PlanoAssinatura? _escolhido;
  int _tecnicos = 1;
  MetodoPagamento _metodo = MetodoPagamento.pix;

  SimulacaoMudanca? _sim;
  bool _calculando = false;
  String? _erroSim;
  bool _enviando = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final info = await EmpresaRepositorio().obterAssinatura();
      final planos = await PlanosRepositorio().listarAtivos();

      if (!mounted) return;

      PlanoAssinatura? atual;
      for (final p in planos) {
        if (p.codigo == info?.planoCodigo) atual = p;
      }

      setState(() {
        _info = info;
        _planos = planos;
        _escolhido = atual;
        _tecnicos = ((info?.tecnicosIncluidos ?? 1) + (info?.tecnicosAdicionais ?? 0))
            .clamp(1, 200)
            .toInt();
        _carregando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _erroGeral = 'Não foi possível carregar seus dados.';
        _carregando = false;
      });
    }
  }

  int get _maxTecnicos {
    final p = _escolhido;
    if (p == null) return 1;
    return p.permiteTecnicoAdicional ? 200 : p.tecnicosIncluidos;
  }

  void _escolherPlano(PlanoAssinatura p) {
    setState(() {
      _escolhido = p;
      final minimo = (_info?.tecnicosCadastrados ?? 1).clamp(1, 200).toInt();
      if (_tecnicos > (p.permiteTecnicoAdicional ? 200 : p.tecnicosIncluidos)) {
        _tecnicos = p.tecnicosIncluidos;
      }
      if (_tecnicos < p.tecnicosIncluidos) _tecnicos = p.tecnicosIncluidos;
      if (_tecnicos < minimo && minimo <= _maxTecnicos) _tecnicos = minimo;
    });
    _agendarCalculo();
  }

  void _mudarTecnicos(int v) {
    final p = _escolhido;
    if (p == null) return;
    final novo = v.clamp(p.tecnicosIncluidos, _maxTecnicos).toInt();
    setState(() => _tecnicos = novo);
    _agendarCalculo();
  }

  void _agendarCalculo() {
    _debounce?.cancel();
    setState(() {
      _sim = null;
      _erroSim = null;
      _calculando = true;
    });
    _debounce = Timer(const Duration(milliseconds: 400), _calcular);
  }

  Future<void> _calcular() async {
    final p = _escolhido;
    if (p == null) return;

    try {
      final s = await _repo.simularTroca(
        planoCodigo: p.codigo,
        tecnicos: _tecnicos,
      );
      if (!mounted) return;
      setState(() {
        _sim = s;
        _calculando = false;
      });
    } on ErroContratacao catch (e) {
      if (!mounted) return;
      setState(() {
        _erroSim = e.mensagem;
        _calculando = false;
      });
    }
  }

  Future<void> _confirmar() async {
    final p = _escolhido;
    final s = _sim;
    if (p == null || s == null || _enviando) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text('Confirmar mudança',
            style: TextStyle(color: AppCores.textoPrincipal)),
        content: Text(
          s.ehUpgrade
              ? 'Você vai pagar ${formatarMoeda(s.valorAgora)} agora e o plano '
                  '${s.plano} passa a valer na hora. A mensalidade seguinte será '
                  '${formatarMoeda(s.novoValorMensal)}.'
              : 'O plano ${s.plano} (${formatarMoeda(s.novoValorMensal)}/mês) vale a partir da '
                  'próxima renovação${s.proximoVencimento != null ? ' (${s.proximoVencimento})' : ''}. '
                  'Até lá você continua com o plano atual.',
          style: const TextStyle(color: AppCores.textoSecundario),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Voltar')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirmar')),
        ],
      ),
    );

    if (ok != true) return;

    setState(() => _enviando = true);

    try {
      final r = await _repo.trocarPlano(
        planoCodigo: p.codigo,
        tecnicos: _tecnicos,
        metodo: _metodo,
      );

      if (!mounted) return;

      if (r.agendado) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(r.mensagem ?? 'Mudança agendada para a próxima renovação.'),
        ));
        Navigator.of(context).pop();
        return;
      }

      final cobranca = r.cobranca;
      if (cobranca != null) {
        await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => TelaAcompanharPagamento(resultado: cobranca),
        ));
        if (mounted) Navigator.of(context).pop();
      }
    } on ErroContratacao catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.mensagem)));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OcultarUpgrade(
      child: Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.navbar,
        foregroundColor: AppCores.textoPrincipal,
        elevation: 0,
        title: const Text('Trocar de plano'),
      ),
      body: SafeArea(
        child: _carregando
            ? const Center(child: CircularProgressIndicator())
            : _erroGeral != null
                ? Center(
                    child: Text(_erroGeral!,
                        style: const TextStyle(color: AppCores.textoPrincipal)))
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 700),
                        child: _corpo(),
                      ),
                    ),
                  ),
      ),
    ));
  }

  Widget _caixa(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppCores.bordaEscura),
        ),
        child: child,
      );

  Widget _corpo() {
    final info = _info;
    final p = _escolhido;
    final s = _sim;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _caixa(Text(
        'Plano atual: ${info?.planoNome ?? '-'}'
        '${(info?.tecnicosAdicionais ?? 0) > 0 ? ' + ${info!.tecnicosAdicionais} técnico(s) adicional(is)' : ''}',
        style: const TextStyle(
            color: AppCores.textoPrincipal, fontWeight: FontWeight.w700),
      )),
      const Text('Escolha o novo plano',
          style: TextStyle(
              color: AppCores.textoPrincipal,
              fontWeight: FontWeight.w800,
              fontSize: 16)),
      const SizedBox(height: 10),
      for (final plano in _planos) _cardPlano(plano, info),
      if (p != null) ...[
        _caixa(Row(children: [
          const Icon(Icons.groups_rounded, color: AppCores.primaria),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('Técnicos no plano',
                style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontWeight: FontWeight.w700)),
          ),
          IconButton(
            onPressed: _tecnicos > p.tecnicosIncluidos
                ? () => _mudarTecnicos(_tecnicos - 1)
                : null,
            icon: const Icon(Icons.remove_circle_outline),
          ),
          Text('$_tecnicos',
              style: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontWeight: FontWeight.w800,
                  fontSize: 18)),
          IconButton(
            onPressed: _tecnicos < _maxTecnicos
                ? () => _mudarTecnicos(_tecnicos + 1)
                : null,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ])),
      ],
      if (_calculando) const Center(child: CircularProgressIndicator()),
      if (_erroSim != null)
        _caixa(Text(_erroSim!, style: const TextStyle(color: Colors.orangeAccent))),
      if (s != null) ...[
        _caixa(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Novo valor mensal: ${formatarMoeda(s.novoValorMensal)}',
              style: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontWeight: FontWeight.w800,
                  fontSize: 16)),
          const SizedBox(height: 6),
          Text('Hoje: ${formatarMoeda(s.mensalAtual)}/mês',
              style: const TextStyle(color: AppCores.textoCinza)),
          const SizedBox(height: 10),
          Text(
            s.ehUpgrade
                ? 'Você paga agora ${formatarMoeda(s.valorAgora)} (diferença proporcional '
                    'a ${s.diasRestantes} de ${s.diasCiclo} dias do ciclo) e o plano vale na hora.'
                : 'Sem cobrança agora. Vale a partir da próxima renovação'
                    '${s.proximoVencimento != null ? ' (${s.proximoVencimento})' : ''}.',
            style: const TextStyle(color: AppCores.textoSecundario, height: 1.4),
          ),
        ])),
        if (s.ehUpgrade)
          _caixa(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Pagar a diferença com',
                style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 10, children: [
              for (final m in const [MetodoPagamento.pix, MetodoPagamento.boleto])
                ChoiceChip(
                  label: Text(m.rotulo),
                  selected: _metodo == m,
                  onSelected: (_) => setState(() => _metodo = m),
                ),
            ]),
          ])),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _enviando ? null : _confirmar,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppCores.primaria,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: _enviando
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Text(s.ehUpgrade ? 'Pagar e trocar de plano' : 'Agendar mudança'),
          ),
        ),
      ],
    ]);
  }

  Widget _cardPlano(PlanoAssinatura plano, InfoAssinatura? info) {
    final sel = _escolhido?.codigo == plano.codigo;
    final atual = info?.planoCodigo == plano.codigo;

    return InkWell(
      onTap: () => _escolherPlano(plano),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: sel ? AppCores.primaria : AppCores.bordaEscura,
              width: sel ? 2 : 1),
        ),
        child: Row(children: [
          Icon(sel ? Icons.radio_button_checked : Icons.radio_button_off,
              color: sel ? AppCores.primaria : AppCores.textoCinza),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(plano.nome + (atual ? '  (atual)' : ''),
                  style: const TextStyle(
                      color: AppCores.textoPrincipal,
                      fontWeight: FontWeight.w800)),
              Text(
                '${plano.tecnicosIncluidos} técnico(s) incluído(s) · '
                '${plano.limiteOs == null ? 'OS ilimitadas' : '${plano.limiteOs} OS'}',
                style: const TextStyle(color: AppCores.textoCinza, fontSize: 12),
              ),
            ]),
          ),
          Text('${formatarMoeda(plano.precoMensal)}/mês',
              style: const TextStyle(
                  color: AppCores.textoPrincipal, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}
