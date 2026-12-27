import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../compartilhado/upgrade/upgrade_global.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../../assinatura/dados/contratacao_modelos.dart';
import '../../assinatura/dados/contratacao_repositorio.dart';
import '../../assinatura/dados/empresa_modelos.dart';
import '../../assinatura/dados/empresa_repositorio.dart';
import '../../assinatura/dados/gestao_assinatura_repositorio.dart';
import '../../assinatura/dados/plano_assinatura.dart';
import '../../assinatura/dados/planos_repositorio.dart';
import 'tela_acompanhar_pagamento.dart';
import 'tela_planos_assinatura.dart';
import 'tela_tecnico_adicional.dart';
import 'tela_trocar_plano.dart';

/// ======================================================
/// PLANOS E ASSINATURA (página principal do Financeiro)
/// Situação da assinatura, uso da equipe, pagamento em aberto e histórico.
/// A vitrine com todos os planos continua em TelaPlanosAssinatura.
/// ======================================================
class TelaMinhaAssinatura extends StatefulWidget {
  const TelaMinhaAssinatura({super.key});

  @override
  State<TelaMinhaAssinatura> createState() => _TelaMinhaAssinaturaState();
}

class _TelaMinhaAssinaturaState extends State<TelaMinhaAssinatura> {
  bool _carregando = true;
  String? _erro;

  InfoAssinatura? _info;
  PlanoAssinatura? _plano;
  Map<String, dynamic>? _pendente;
  List<Map<String, dynamic>> _historico = const [];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final info = await EmpresaRepositorio().obterAssinatura();
      final planos = await PlanosRepositorio().listarAtivos();
      final historico = await ContratacaoRepositorio().listarPagamentos();

      Map<String, dynamic>? pendente;
      try {
        final r = await Supabase.instance.client.rpc('obter_pagamento_pendente');
        if (r is Map) pendente = Map<String, dynamic>.from(r);
      } catch (_) {}

      PlanoAssinatura? atual;
      for (final p in planos) {
        if (p.codigo == info?.planoCodigo) atual = p;
      }

      if (!mounted) return;
      setState(() {
        _info = info;
        _plano = atual;
        _pendente = pendente;
        _historico = historico;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Não foi possível carregar sua assinatura.';
        _carregando = false;
      });
    }
  }

  Future<void> _abrir(Widget tela) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => tela));
    if (mounted) _carregar();
  }

  void _continuarPagamento() {
    final p = _pendente;
    if (p == null) return;

    final resultado = ResultadoContratacao(
      metodo: MetodoPagamentoInfo.deCodigo(p['metodo']?.toString()),
      planoNome: _plano?.nome ?? 'Pagamento pendente',
      valor: (p['valor'] as num?)?.toDouble() ?? 0,
      vencimento: DateTime.tryParse(p['vencimento']?.toString() ?? ''),
      pagamento: PagamentoGerado.fromMap(p),
      checkoutUrl: null,
      tecnicoAdicional: p['tipo']?.toString() == 'tecnico_adicional',
    );

    _abrir(TelaAcompanharPagamento(resultado: resultado));
  }

  Future<bool> _confirmar(String titulo, String texto, String botao) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: Text(titulo,
            style: const TextStyle(color: AppCores.textoPrincipal)),
        content: Text(texto,
            style: const TextStyle(color: AppCores.textoSecundario)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Voltar')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              child: Text(botao)),
        ],
      ),
    );
    return r == true;
  }

  void _aviso(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _cancelarAssinatura() async {
    final fim = _info?.cicloFim;
    final ok = await _confirmar(
      'Cancelar assinatura?',
      'As próximas cobranças serão interrompidas.'
          '${fim != null ? ' Você continua usando o sistema até ${DateFormat('dd/MM/yyyy').format(fim.toLocal())}.' : ''}'
          ' Depois dessa data o acesso é suspenso (seus dados ficam guardados).',
      'Cancelar assinatura',
    );
    if (!ok) return;

    try {
      final msg = await GestaoAssinaturaRepositorio().cancelar();
      _aviso(msg);
    } on ErroContratacao catch (e) {
      _aviso(e.mensagem);
    }
    if (mounted) _carregar();
  }

  Future<void> _reduzirTecnicos() async {
    final info = _info;
    if (info == null || info.tecnicosAdicionais < 1) return;

    int qtd = 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppCores.cardEscuro,
          title: const Text('Remover técnicos adicionais',
              style: TextStyle(color: AppCores.textoPrincipal)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
              'A redução vale a partir da próxima renovação. Os técnicos '
              'cadastrados precisam caber no novo limite.',
              style: TextStyle(color: AppCores.textoSecundario),
            ),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(
                onPressed: qtd > 1 ? () => setLocal(() => qtd--) : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text('$qtd',
                  style: const TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 20,
                      fontWeight: FontWeight.w800)),
              IconButton(
                onPressed: qtd < info.tecnicosAdicionais
                    ? () => setLocal(() => qtd++)
                    : null,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ]),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Voltar')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Confirmar')),
          ],
        ),
      ),
    );
    if (ok != true) return;

    try {
      final msg = await GestaoAssinaturaRepositorio().reduzirTecnicos(qtd);
      _aviso(msg);
    } on ErroContratacao catch (e) {
      _aviso(e.mensagem);
    }
    if (mounted) _carregar();
  }

  Future<void> _abrirUrl(String? url) async {
    if (url == null || url.isEmpty) return;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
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
        title: const Text('Planos e assinatura'),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: _carregando ? null : _carregar,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: _carregando
            ? const Center(child: CircularProgressIndicator())
            : _erro != null
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.cloud_off_rounded,
                          color: Colors.orange, size: 48),
                      const SizedBox(height: 12),
                      Text(_erro!,
                          style: const TextStyle(
                              color: AppCores.textoPrincipal)),
                      const SizedBox(height: 12),
                      OutlinedButton(
                          onPressed: _carregar,
                          child: const Text('Tentar de novo')),
                    ]),
                  )
                : RefreshIndicator(
                    onRefresh: _carregar,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 800),
                          child: _corpo(),
                        ),
                      ),
                    ),
                  ),
      ),
    ));
  }

  Widget _corpo() {
    final info = _info;

    if (info == null) {
      return _caixa(
        child: const Text('Não encontramos a assinatura da sua empresa.',
            style: TextStyle(color: AppCores.textoPrincipal)),
      );
    }

    return Column(children: [
      if (_pendente != null) ...[_bannerPendente(), const SizedBox(height: 16)],
      if (info.cancelamentoAgendado) ...[
        _bannerInfo(
          Icons.event_busy_rounded,
          Colors.redAccent,
          'Assinatura cancelada',
          'Você continua com acesso até '
              '${DateFormat('dd/MM/yyyy').format(info.cancelaEm!.toLocal())}. '
              'Para continuar depois dessa data, contrate um plano novamente.',
        ),
        const SizedBox(height: 16),
      ],
      if (info.mudancaAgendada != null) ...[
        _bannerInfo(
          Icons.schedule_rounded,
          AppCores.primaria,
          'Mudança agendada',
          'Na próxima renovação${info.cicloFim != null ? ' (${DateFormat('dd/MM/yyyy').format(info.cicloFim!.toLocal())})' : ''} '
              'seu plano passa a ser ${info.mudancaAgendada!['plano_nome'] ?? ''} '
              'com ${(info.mudancaAgendada!['tecnicos_adicionais'] ?? 0)} técnico(s) adicional(is).',
        ),
        const SizedBox(height: 16),
      ],
      _cardPlano(info),
      const SizedBox(height: 16),
      if (!info.acessoIlimitado) ...[
        _cardEquipe(info),
        const SizedBox(height: 16),
      ],
      _cardHistorico(),
    ]);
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

  Color _corStatus(String s) {
    switch (s) {
      case 'ativa':
        return AppCores.concluido;
      case 'em_teste':
        return AppCores.primaria;
      case 'inadimplente':
      case 'cancelada':
      case 'expirada':
      case 'teste_expirado':
        return Colors.redAccent;
      default:
        return AppCores.textoCinza;
    }
  }

  Widget _bannerInfo(IconData icone, Color cor, String titulo, String texto) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cor.withValues(alpha: 0.6)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icone, color: cor),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo,
                style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(texto,
                style: const TextStyle(
                    color: AppCores.textoSecundario, fontSize: 13, height: 1.4)),
          ]),
        ),
      ]),
    );
  }

  Widget _bannerPendente() {
    final p = _pendente!;
    final valor = (p['valor'] as num?)?.toDouble() ?? 0;
    final venc = DateTime.tryParse(p['vencimento']?.toString() ?? '');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.6)),
      ),
      child: Row(children: [
        const Icon(Icons.hourglass_top_rounded, color: Colors.orange),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Pagamento em aberto',
                style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontWeight: FontWeight.w800)),
            Text(
              '${formatarMoeda(valor)}'
              '${venc != null ? ' · vence ${DateFormat('dd/MM').format(venc)}' : ''}',
              style: const TextStyle(
                  color: AppCores.textoSecundario, fontSize: 13),
            ),
          ]),
        ),
        ElevatedButton(
          onPressed: _continuarPagamento,
          style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange, foregroundColor: Colors.black),
          child: const Text('Pagar'),
        ),
      ]),
    );
  }

  Widget _cardPlano(InfoAssinatura info) {
    final plano = _plano;
    final cor = _corStatus(info.status);
    final fmt = DateFormat('dd/MM/yyyy');

    double? mensal;
    if (plano != null && info.status == 'ativa') {
      mensal = plano.precoMensal +
          (plano.permiteTecnicoAdicional
              ? info.tecnicosAdicionais * plano.precoTecnicoAdicional
              : 0);
    }

    String? linhaData;
    if (info.acessoIlimitado) {
      linhaData = 'Acesso ilimitado liberado pela plataforma.';
    } else if (info.emTeste && info.diasRestantesTeste != null) {
      linhaData = info.testeExpirado
          ? 'Seu teste grátis terminou.'
          : '${info.diasRestantesTeste} dia(s) restantes de teste grátis.';
    } else if (info.status == 'ativa' && info.anual && info.anualFim != null) {
      linhaData = 'Plano anual: válido até ${fmt.format(info.anualFim!.toLocal())}.';
    } else if (info.status == 'ativa' && info.cicloFim != null) {
      linhaData = 'Próxima renovação em ${fmt.format(info.cicloFim!.toLocal())}.';
    } else if (info.status == 'inadimplente') {
      linhaData = 'Há um pagamento em atraso. Regularize para evitar bloqueio.';
    }

    final contratar = info.status != 'ativa' && !info.acessoIlimitado;

    return _caixa(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppCores.primaria.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(plano?.iconeData ?? Icons.layers_rounded,
                color: AppCores.primaria),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(info.planoNome ?? 'Sem plano',
                  style: const TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 20,
                      fontWeight: FontWeight.w800)),
              if (plano != null)
                Text(
                  plano.ilimitado
                      ? 'Ordens de serviço ilimitadas'
                      : '${plano.limiteOs} OS por ciclo',
                  style: const TextStyle(
                      color: AppCores.textoCinza, fontSize: 13),
                ),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: cor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(info.statusTexto,
                style: TextStyle(
                    color: cor, fontWeight: FontWeight.w800, fontSize: 12)),
          ),
        ]),
        if (mensal != null) ...[
          const SizedBox(height: 16),
          Text.rich(TextSpan(children: [
            TextSpan(
              text: formatarMoeda(mensal),
              style: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 28,
                  fontWeight: FontWeight.w800),
            ),
            const TextSpan(
              text: ' /mês',
              style: TextStyle(color: AppCores.textoCinza, fontSize: 14),
            ),
          ])),
        ],
        if (linhaData != null) ...[
          const SizedBox(height: 8),
          Text(linhaData,
              style: const TextStyle(
                  color: AppCores.textoSecundario, fontSize: 13)),
        ],
        const SizedBox(height: 16),
        Wrap(spacing: 10, runSpacing: 10, children: [
          ElevatedButton.icon(
            onPressed: () => _abrir(
                TelaPlanosAssinatura(codigoPlanoAtual: info.planoCodigo)),
            icon: Icon(contratar
                ? Icons.workspace_premium_rounded
                : Icons.compare_arrows_rounded, size: 18),
            label: Text(contratar ? 'Contratar um plano' : 'Ver e comparar planos'),
            style: ElevatedButton.styleFrom(
              backgroundColor: contratar ? AppCores.primaria : AppCores.fundoEscuro,
              foregroundColor: contratar ? Colors.white : AppCores.textoPrincipal,
              side: contratar
                  ? null
                  : const BorderSide(color: AppCores.bordaEscura),
            ),
          ),
          if (info.status == 'ativa' &&
              !info.acessoIlimitado &&
              !info.cancelamentoAgendado)
            OutlinedButton.icon(
              onPressed: () => _abrir(const TelaTrocarPlano()),
              icon: const Icon(Icons.swap_vert_rounded, size: 18),
              label: const Text('Trocar de plano'),
            ),
          if ((info.status == 'ativa' || info.status == 'inadimplente') &&
              !info.acessoIlimitado &&
              !info.cancelamentoAgendado)
            TextButton.icon(
              onPressed: _cancelarAssinatura,
              icon: const Icon(Icons.cancel_outlined,
                  size: 18, color: Colors.redAccent),
              label: const Text('Cancelar assinatura',
                  style: TextStyle(color: Colors.redAccent)),
            ),
        ]),
      ]),
    );
  }

  Widget _cardEquipe(InfoAssinatura info) {
    final plano = _plano;
    final incluidos = info.tecnicosIncluidos ?? 0;
    final limite = incluidos + info.tecnicosAdicionais;
    final usados = info.tecnicosCadastrados;
    final cheio = usados >= limite;
    final pct = limite == 0 ? 1.0 : (usados / limite).clamp(0.0, 1.0);
    final pode = plano?.permiteTecnicoAdicional ?? false;

    return _caixa(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.groups_rounded, color: AppCores.primaria),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('Equipe técnica',
                style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontWeight: FontWeight.w800,
                    fontSize: 16)),
          ),
          Text('$usados / $limite',
              style: TextStyle(
                  color: cheio ? Colors.orange : AppCores.textoPrincipal,
                  fontWeight: FontWeight.w800,
                  fontSize: 16)),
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
          '$incluidos incluído(s) no plano'
          '${info.tecnicosAdicionais > 0 ? ' + ${info.tecnicosAdicionais} adicional(is)' : ''}.',
          style: const TextStyle(color: AppCores.textoCinza, fontSize: 13),
        ),
        const SizedBox(height: 14),
        if (info.status == 'ativa' &&
            info.tecnicosAdicionais > 0 &&
            !info.cancelamentoAgendado) ...[
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _reduzirTecnicos,
              icon: const Icon(Icons.person_remove_alt_1_rounded, size: 18),
              label: const Text('Remover técnicos adicionais'),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (info.status == 'ativa' && pode && !info.cancelamentoAgendado)
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _abrir(const TelaTecnicoAdicional()),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: Text(
                  'Adicionar técnico · ${formatarMoeda(plano!.precoTecnicoAdicional)}/mês cada'),
              style: ElevatedButton.styleFrom(
                backgroundColor: cheio ? AppCores.primaria : AppCores.fundoEscuro,
                foregroundColor: cheio ? Colors.white : AppCores.textoPrincipal,
                padding: const EdgeInsets.symmetric(vertical: 14),
                side: cheio
                    ? null
                    : const BorderSide(color: AppCores.bordaEscura),
              ),
            ),
          )
        else if (info.status == 'ativa' && !pode)
          const Text(
            'Seu plano não permite técnicos adicionais. Para ter mais técnicos, '
            'faça upgrade para um plano maior.',
            style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
          )
        else
          const Text(
            'Depois de contratar um plano, você poderá adicionar mais técnicos '
            'por aqui quando precisar.',
            style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
          ),
      ]),
    );
  }

  Widget _cardHistorico() {
    final fmt = DateFormat('dd/MM/yyyy');

    return _caixa(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.receipt_long_rounded, color: AppCores.primaria),
          SizedBox(width: 10),
          Text('Histórico de pagamentos',
              style: TextStyle(
                  color: AppCores.textoPrincipal,
                  fontWeight: FontWeight.w800,
                  fontSize: 16)),
        ]),
        const SizedBox(height: 12),
        if (_historico.isEmpty)
          const Text('Nenhum pagamento registrado ainda.',
              style: TextStyle(color: AppCores.textoCinza, fontSize: 13))
        else
          for (final h in _historico) _linhaHistorico(h, fmt),
      ]),
    );
  }

  void _mostrarMotivoCancelamento(Map<String, dynamic> h) {
    final motivo = (h['motivo_cancelamento'] ?? '').toString();

    final String titulo;
    final String texto;

    if (motivo == 'Cobrança substituída') {
      titulo = 'Cobrança substituída';
      texto = 'Você gerou um novo pagamento, então esta cobrança foi '
          'cancelada e substituída pela nova.';
    } else if (motivo == 'Planos atualizados') {
      titulo = 'Planos atualizados';
      texto = 'Os valores dos planos foram atualizados enquanto este '
          'pagamento estava em aberto, por isso ele foi cancelado. '
          'Para contratar, gere um novo pagamento com os valores atuais.';
    } else if (motivo.isNotEmpty) {
      titulo = 'Pagamento não confirmado';
      texto = 'Não recebemos a confirmação deste pagamento em até 24 horas, '
          'por isso a cobrança foi cancelada. '
          'Para contratar, gere um novo pagamento.';
    } else {
      titulo = 'Cobrança substituída';
      texto = 'Esta cobrança foi cancelada e substituída por uma nova.';
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(children: [
          const Icon(Icons.info_outline_rounded, color: AppCores.primaria),
          const SizedBox(width: 10),
          Expanded(
            child: Text(titulo,
                style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontWeight: FontWeight.w800,
                    fontSize: 17)),
          ),
        ]),
        content: Text(texto,
            style: const TextStyle(
                color: AppCores.textoSecundario, fontSize: 13, height: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Entendi'),
          ),
        ],
      ),
    );
  }

  Widget _linhaHistorico(Map<String, dynamic> h, DateFormat fmt) {
    final status = (h['status'] ?? '').toString();
    final valor = (h['valor'] as num?)?.toDouble() ?? 0;
    final data = DateTime.tryParse(h['vencimento']?.toString() ?? '');
    final extra = h['tipo'] == 'tecnico_adicional';
    final troca = h['tipo'] == 'troca_plano';
    final recibo = (h['recibo_url'] ?? h['fatura_url'])?.toString();
    final qtd = (h['tecnicos_incrementais'] as num?)?.toInt() ?? 0;

    final pago = statusPago(status);
    final cancelado = status == 'cancelado';
    final cor = pago
        ? AppCores.concluido
        : cancelado
            ? AppCores.textoCinza
            : (status == 'pendente' ? Colors.orange : Colors.redAccent);
    final rotulo = const {
          'pendente': 'Pendente',
          'confirmado': 'Pago',
          'recebido': 'Pago',
          'vencido': 'Vencido',
          'recusado': 'Recusado',
          'cancelado': 'Cancelado',
          'estornado': 'Estornado',
        }[status] ??
        status;

    return InkWell(
      onTap: () => cancelado
          ? _mostrarMotivoCancelamento(h)
          : _abrirUrl((pago ? recibo : h['fatura_url']?.toString())),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: cor.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(
                extra ? Icons.person_add_alt_1_rounded : Icons.autorenew_rounded,
                size: 16,
                color: cor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                troca
                    ? 'Troca de plano'
                    : extra
                        ? 'Técnico adicional${qtd > 0 ? ' (+$qtd)' : ''}'
                        : 'Mensalidade',
                style: const TextStyle(
                    color: AppCores.textoPrincipal, fontWeight: FontWeight.w700),
              ),
              Text(data == null ? '' : fmt.format(data),
                  style: const TextStyle(
                      color: AppCores.textoCinza, fontSize: 12)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(formatarMoeda(valor),
                style: const TextStyle(
                    color: AppCores.textoPrincipal, fontWeight: FontWeight.w700)),
            Text(rotulo,
                style: TextStyle(
                    color: cor, fontSize: 12, fontWeight: FontWeight.w700)),
            if (cancelado)
              const Text('Ver motivo',
                  style: TextStyle(
                      color: AppCores.primaria,
                      fontSize: 11,
                      decoration: TextDecoration.underline)),
            if (pago && recibo != null && recibo.isNotEmpty)
              const Text('Ver recibo',
                  style: TextStyle(
                      color: AppCores.primaria,
                      fontSize: 11,
                      decoration: TextDecoration.underline)),
          ]),
        ]),
      ),
    );
  }
}
