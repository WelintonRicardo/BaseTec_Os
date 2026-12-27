import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../compartilhado/upgrade/upgrade_global.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../../assinatura/dados/contratacao_modelos.dart';
import '../../assinatura/dados/empresa_modelos.dart';
import '../../assinatura/dados/empresa_repositorio.dart';
import '../../assinatura/dados/plano_assinatura.dart' show formatarMoeda;
import '../../assinatura/dados/tecnico_adicional_repositorio.dart';
import 'tela_acompanhar_pagamento.dart';
import 'tela_planos_assinatura.dart';

/// ======================================================
/// TÉCNICOS ADICIONAIS
/// Libera mais técnicos na assinatura ativa. Paga-se agora só o
/// proporcional dos dias que faltam no ciclo; na próxima renovação a
/// mensalidade já vem com o novo valor.
/// ======================================================
class TelaTecnicoAdicional extends StatefulWidget {
  const TelaTecnicoAdicional({super.key});

  @override
  State<TelaTecnicoAdicional> createState() => _TelaTecnicoAdicionalState();
}

class _TelaTecnicoAdicionalState extends State<TelaTecnicoAdicional> {
  final _repo = TecnicoAdicionalRepositorio();

  bool _carregando = true;
  String? _erroGeral;
  InfoAssinatura? _info;

  int _quantidade = 1;
  MetodoPagamento _metodo = MetodoPagamento.pix;

  SimulacaoTecnico? _sim;
  bool _calculando = false;
  String? _erroSim;
  bool _gerando = false;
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
      if (!mounted) return;
      setState(() {
        _info = info;
        _carregando = false;
      });
      if (info != null && info.status == 'ativa' && !info.acessoIlimitado) {
        _calcular();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erroGeral = 'Não foi possível carregar sua assinatura.';
        _carregando = false;
      });
    }
  }

  void _mudarQuantidade(int nova) {
    final q = nova.clamp(1, 50);
    if (q == _quantidade) return;
    setState(() {
      _quantidade = q;
      _calculando = true;
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _calcular);
  }

  Future<void> _calcular() async {
    final q = _quantidade;
    setState(() {
      _calculando = true;
      _erroSim = null;
    });
    try {
      final s = await _repo.simular(q);
      if (!mounted || q != _quantidade) return;
      setState(() {
        _sim = s;
        _calculando = false;
      });
    } on ErroContratacao catch (e) {
      if (!mounted) return;
      setState(() {
        _erroSim = e.mensagem;
        _sim = null;
        _calculando = false;
      });
    }
  }

  Future<void> _gerar() async {
    final sim = _sim;
    if (sim == null || _gerando) return;

    setState(() => _gerando = true);
    try {
      final resultado = await _repo.adicionar(
        quantidade: _quantidade,
        metodo: _metodo,
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => TelaAcompanharPagamento(resultado: resultado),
        ),
      );
      if (mounted) _carregar();
    } on ErroContratacao catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.mensagem),
        backgroundColor: Colors.redAccent,
      ));
    } finally {
      if (mounted) setState(() => _gerando = false);
    }
  }

  // ------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    return OcultarUpgrade(
      child: Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.navbar,
        foregroundColor: AppCores.textoPrincipal,
        elevation: 0,
        title: const Text('Técnicos adicionais'),
      ),
      body: SafeArea(
        child: _carregando
            ? const Center(child: CircularProgressIndicator())
            : _erroGeral != null
                ? _mensagem(Icons.cloud_off_rounded, _erroGeral!)
                : _conteudo(),
      ),
    ));
  }

  Widget _mensagem(IconData icone, String texto, {Widget? acao}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icone, size: 48, color: Colors.orange),
          const SizedBox(height: 14),
          Text(texto,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: AppCores.textoPrincipal, fontSize: 15)),
          if (acao != null) ...[const SizedBox(height: 16), acao],
        ]),
      ),
    );
  }

  Widget _conteudo() {
    final info = _info;

    if (info == null) {
      return _mensagem(Icons.info_outline_rounded,
          'Não encontramos a assinatura da sua empresa.');
    }

    if (info.acessoIlimitado) {
      return _mensagem(Icons.all_inclusive_rounded,
          'Sua empresa tem acesso ilimitado. Não é preciso contratar técnicos.');
    }

    if (info.status != 'ativa') {
      return _mensagem(
        Icons.workspace_premium_rounded,
        info.status == 'inadimplente'
            ? 'Há um pagamento em atraso. Regularize para adicionar técnicos.'
            : 'Para adicionar técnicos, primeiro contrate um plano. '
                'Na contratação você já escolhe quantos técnicos precisa.',
        acao: ElevatedButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) =>
                TelaPlanosAssinatura(codigoPlanoAtual: info.planoCodigo),
          )),
          style: ElevatedButton.styleFrom(
              backgroundColor: AppCores.primaria, foregroundColor: Colors.white),
          child: const Text('Ver planos'),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(children: [
            _cardEquipe(info),
            const SizedBox(height: 16),
            _cardQuantidade(),
            const SizedBox(height: 16),
            if (_erroSim != null)
              _aviso(_erroSim!)
            else if (_sim != null)
              _cardResumo(_sim!),
            const SizedBox(height: 16),
            if (_sim != null && _erroSim == null) ...[
              _cardMetodo(),
              const SizedBox(height: 20),
              _botao(_sim!),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _caixa({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppCores.bordaEscura),
        ),
        child: child,
      );

  Widget _aviso(String texto) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.orange.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.orange.withValues(alpha: 0.5)),
        ),
        child: Text(texto,
            style: const TextStyle(color: AppCores.textoPrincipal)),
      );

  Widget _cardEquipe(InfoAssinatura info) {
    final incluidos = info.tecnicosIncluidos ?? 0;
    final limite = incluidos + info.tecnicosAdicionais;
    final usados = info.tecnicosCadastrados;
    final cheio = usados >= limite;
    final pct = limite == 0 ? 1.0 : (usados / limite).clamp(0.0, 1.0);

    return _caixa(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.groups_rounded, color: AppCores.primaria),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Sua equipe',
                style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontWeight: FontWeight.w800,
                    fontSize: 16)),
          ),
          if (cheio)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text('Limite atingido',
                  style: TextStyle(
                      color: Colors.orange,
                      fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 10,
            backgroundColor: AppCores.fundoEscuro,
            color: cheio ? Colors.orange : AppCores.primaria,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '$usados de $limite técnicos em uso '
          '($incluidos do plano${info.tecnicosAdicionais > 0 ? ' + ${info.tecnicosAdicionais} adicionais' : ''})',
          style: const TextStyle(color: AppCores.textoSecundario, fontSize: 13),
        ),
      ]),
    );
  }

  Widget _cardQuantidade() {
    return _caixa(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Quantos técnicos quer adicionar?',
            style: TextStyle(
                color: AppCores.textoPrincipal,
                fontWeight: FontWeight.w800,
                fontSize: 16)),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _botaoRedondo(Icons.remove_rounded,
              _quantidade > 1 ? () => _mudarQuantidade(_quantidade - 1) : null),
          Container(
            width: 90,
            alignment: Alignment.center,
            child: Text('$_quantidade',
                style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 38,
                    fontWeight: FontWeight.w800)),
          ),
          _botaoRedondo(Icons.add_rounded,
              _quantidade < 50 ? () => _mudarQuantidade(_quantidade + 1) : null),
        ]),
        const SizedBox(height: 10),
        Center(
          child: Text(
            _sim == null
                ? 'Calculando...'
                : '${formatarMoeda(_sim!.precoTecnico)} por técnico, por mês',
            style: const TextStyle(color: AppCores.textoCinza, fontSize: 13),
          ),
        ),
      ]),
    );
  }

  Widget _botaoRedondo(IconData i, VoidCallback? onTap) => Material(
        color: onTap == null
            ? AppCores.fundoEscuro
            : AppCores.primaria.withValues(alpha: 0.15),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Icon(i,
                color: onTap == null ? AppCores.textoCinza : AppCores.primaria),
          ),
        ),
      );

  Widget _cardResumo(SimulacaoTecnico s) {
    String? data;
    final venc = DateTime.tryParse(s.proximoVencimento ?? '');
    if (venc != null) data = DateFormat('dd/MM/yyyy').format(venc);

    Widget linha(String a, String b, {bool forte = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Expanded(
              child: Text(a,
                  style: TextStyle(
                      color: forte
                          ? AppCores.textoPrincipal
                          : AppCores.textoSecundario,
                      fontWeight: forte ? FontWeight.w800 : FontWeight.w500)),
            ),
            Text(b,
                style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontWeight: forte ? FontWeight.w800 : FontWeight.w600,
                    fontSize: forte ? 18 : 14)),
          ]),
        );

    return _caixa(
      child: Opacity(
        opacity: _calculando ? 0.5 : 1,
        child: Column(children: [
          linha('Equipe depois', '${s.tecnicosTotalDepois} técnicos'),
          const Divider(color: AppCores.bordaEscura, height: 18),
          linha('Pagar agora', formatarMoeda(s.valorAgora), forte: true),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Proporcional aos ${s.diasRestantes} dia(s) que faltam neste '
              'ciclo (mínimo de R\$ 5,00).',
              style: const TextStyle(color: AppCores.textoCinza, fontSize: 12),
            ),
          ),
          const Divider(color: AppCores.bordaEscura, height: 22),
          linha('Mensalidade hoje', formatarMoeda(s.valorMensalAtual)),
          linha('Nova mensalidade', formatarMoeda(s.novoValorMensal)),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              data == null
                  ? 'O novo valor vale a partir da próxima renovação.'
                  : 'O novo valor vale a partir da renovação de $data.',
              style: const TextStyle(color: AppCores.textoCinza, fontSize: 12),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _cardMetodo() {
    Widget chip(MetodoPagamento m, IconData i) {
      final sel = _metodo == m;
      return Expanded(
        child: InkWell(
          onTap: () => setState(() => _metodo = m),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: sel
                  ? AppCores.primaria.withValues(alpha: 0.15)
                  : AppCores.fundoEscuro,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: sel ? AppCores.primaria : AppCores.bordaEscura,
                  width: sel ? 2 : 1),
            ),
            child: Column(children: [
              Icon(i, color: sel ? AppCores.primaria : AppCores.textoCinza),
              const SizedBox(height: 4),
              Text(m.rotulo,
                  style: TextStyle(
                      color: sel
                          ? AppCores.textoPrincipal
                          : AppCores.textoSecundario,
                      fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
    }

    return _caixa(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Forma de pagamento',
            style: TextStyle(
                color: AppCores.textoPrincipal,
                fontWeight: FontWeight.w800,
                fontSize: 16)),
        const SizedBox(height: 12),
        Row(children: [
          chip(MetodoPagamento.pix, Icons.qr_code_2_rounded),
          const SizedBox(width: 10),
          chip(MetodoPagamento.boleto, Icons.receipt_long_rounded),
        ]),
        const SizedBox(height: 10),
        const Text(
          'Os técnicos são liberados assim que o pagamento é confirmado '
          '(Pix: em instantes). Nas próximas renovações, a mensalidade já '
          'vem com o valor novo, no mesmo meio de pagamento da assinatura.',
          style: TextStyle(color: AppCores.textoCinza, fontSize: 12),
        ),
      ]),
    );
  }

  Widget _botao(SimulacaoTecnico s) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: (_gerando || _calculando) ? null : _gerar,
        icon: _gerando
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.lock_open_rounded),
        label: Text('Pagar ${formatarMoeda(s.valorAgora)} e liberar'),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppCores.primaria,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
      ),
    );
  }
}
