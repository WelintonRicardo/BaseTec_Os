// lib/funcionalidades/nfse/apresentacao/telas/tela_nfse.dart
//
// Página completa de NFS-e: Emitir · Minhas Notas · Status de Envio · Relatório.

import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/nfse_controller.dart';
import '../../dados/nfse_modelos.dart';
import '../widgets/nfse_acoes.dart';
import '../widgets/nfse_lista_notas.dart';
import '../widgets/nfse_widgets.dart';
import '../widgets/nfse_wizard.dart';
import '../widgets/nfse_wizard_seguradora.dart';
import 'tela_nfse_config.dart';

enum _Aba { emitir, notas, status, relatorio }

class TelaNfse extends StatefulWidget {
  const TelaNfse({super.key});

  @override
  State<TelaNfse> createState() => _TelaNfseState();
}

class _TelaNfseState extends State<TelaNfse> {
  final NfseController _c = NfseController();
  late final NfseAcoes _acoes;

  _Aba _aba = _Aba.emitir;

  // Edição / duplicação em andamento (reinicia o wizard).
  NfseNota? _inicial;
  String? _idEdicao;
  int _versaoWizard = 0;
  bool _modoSeguradora = false;

  // Filtros
  final _busca = TextEditingController();
  NfseStatus? _filtroStatus;
  PeriodoNfse _filtroPeriodo = PeriodoNfse.tudo;
  NfseStatus? _statusSelecionado;
  PeriodoNfse _periodoRelatorio = PeriodoNfse.esteMes;

  @override
  void initState() {
    super.initState();

    _acoes = NfseAcoes(
      controller: _c,
      aoEditar: (n) => _abrirWizard(n, editar: true),
      aoDuplicar: (n) => _abrirWizard(n, editar: false),
    );

    _c.addListener(_aoMudar);
    _c.carregar();
  }

  @override
  void dispose() {
    _c.removeListener(_aoMudar);
    _c.dispose();
    _busca.dispose();
    super.dispose();
  }

  void _aoMudar() {
    if (mounted) setState(() {});
  }

  void _abrirWizard(NfseNota? nota, {bool editar = false}) {
    setState(() {
      _inicial = nota;
      _idEdicao = editar ? nota?.id : null;
      _versaoWizard++;
      if (nota != null) _modoSeguradora = nota.ehSeguradora;
      _aba = _Aba.emitir;
    });
  }

  void _fecharWizard() {
    setState(() {
      _inicial = null;
      _idEdicao = null;
      _versaoWizard++;
    });
  }

  Future<void> _abrirConfig() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => TelaNfseConfig(controller: _c)),
    );

    if (mounted) setState(() {});
  }

  // ----------------------------------------------------------
  // BUILD
  // ----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.fundoEscuro,
        elevation: 0,
        title: const Text(
          'NFS-e',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: _c.carregando ? null : _c.carregar,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: _c.carregando
            ? const Center(child: CircularProgressIndicator())
            : _c.erro != null
                ? _erroTela()
                : RefreshIndicator(
                    onRefresh: _c.carregar,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1100),
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(16),
                          children: [
                            _cabecalho(),
                            const SizedBox(height: 16),
                            if (!_c.configCompleta) ...[
                              _avisoConfig(),
                              const SizedBox(height: 16),
                            ],
                            if (!_c.configAtual.emissorConectado) ...[
                              _avisoEmissor(),
                              const SizedBox(height: 16),
                            ],
                            _atalhos(),
                            const SizedBox(height: 16),
                            _conteudo(),
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
                  ),
      ),
    );
  }

  Widget _erroTela() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded,
                size: 48, color: AppCores.alerta),
            const SizedBox(height: 12),
            Text(
              _c.erro!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppCores.textoPrincipal,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            NfseBotao(
              texto: 'Tentar de novo',
              icone: Icons.refresh_rounded,
              aoPressionar: _c.carregar,
            ),
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------------
  // CABEÇALHO
  // ----------------------------------------------------------

  Widget _cabecalho() {
    final icone = Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: kNfseVerde.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kNfseVerde.withValues(alpha: 0.4)),
      ),
      child: const Icon(Icons.description_rounded, color: kNfseVerde, size: 28),
    );

    final textos = const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'NFS-e',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontSize: 24,
            fontWeight: FontWeight.w900,
          ),
        ),
        SizedBox(height: 2),
        Text(
          'Emita, consulte e gerencie suas Notas Fiscais de Serviços',
          style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
        ),
      ],
    );

    final botao = NfseBotao(
      texto: 'Configurar NFS-e',
      icone: Icons.settings_outlined,
      primario: false,
      aoPressionar: _abrirConfig,
    );

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 640) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  icone,
                  const SizedBox(width: 12),
                  Expanded(child: textos),
                ],
              ),
              const SizedBox(height: 12),
              botao,
            ],
          );
        }

        return Row(
          children: [
            icone,
            const SizedBox(width: 14),
            Expanded(child: textos),
            botao,
          ],
        );
      },
    );
  }

  /// Deixa claro, já na abertura, que a nota ainda não sai sozinha daqui.
  Widget _avisoEmissor() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.primaria.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.primaria.withValues(alpha: 0.4)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: AppCores.primaria),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'A nota ainda não é enviada sozinha',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Aqui você prepara e confere a nota. Depois, emite no Emissor '
                  'Nacional (gratuito) com os dados prontos para copiar e '
                  'registra o número no sistema.',
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _avisoConfig() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.alerta.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.alerta.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppCores.alerta),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Complete a configuração fiscal para emitir',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Falta: ${_c.configAtual.pendencias.join(', ')}. '
                  'Você já pode salvar rascunhos.',
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 10),
                NfseBotao(
                  texto: 'Configurar agora',
                  icone: Icons.settings_outlined,
                  aoPressionar: _abrirConfig,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------
  // ATALHOS
  // ----------------------------------------------------------

  Widget _atalhos() {
    final itens = <(_Aba, IconData, String, String)>[
      (_Aba.emitir, Icons.note_add_outlined, 'Emitir NFS-e',
          _c.configAtual.emissorConectado
              ? 'Emita uma nova nota'
              : 'Prepare e emita no portal'),
      (_Aba.notas, Icons.folder_open_rounded, 'Minhas Notas',
          'Consulte e gerencie'),
      (_Aba.status, Icons.published_with_changes_rounded, 'Status de Envio',
          'Acompanhe o andamento'),
      (_Aba.relatorio, Icons.bar_chart_rounded, 'Relatório de Notas',
          'Veja seus números'),
    ];

    Widget cartao((_Aba, IconData, String, String) i) {
      final ativo = _aba == i.$1;

      return InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(() => _aba = i.$1),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: ativo
                ? kNfseVerde.withValues(alpha: 0.12)
                : AppCores.cardEscuro,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: ativo ? kNfseVerde : AppCores.bordaEscura,
              width: ativo ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: kNfseVerde.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(i.$2, color: kNfseVerde),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      i.$3,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      i.$4,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
      );
    }

    return LayoutBuilder(
      builder: (context, c) {
        final colunas = c.maxWidth >= 820 ? 4 : 2;
        const espaco = 12.0;
        final largura = (c.maxWidth - espaco * (colunas - 1)) / colunas;

        return Wrap(
          spacing: espaco,
          runSpacing: espaco,
          children: [
            for (final i in itens) SizedBox(width: largura, child: cartao(i)),
          ],
        );
      },
    );
  }

  // ----------------------------------------------------------
  // CONTEÚDO DAS ABAS
  // ----------------------------------------------------------

  Widget _conteudo() {
    switch (_aba) {
      case _Aba.emitir:
        return _abaEmitir();
      case _Aba.notas:
        return _abaNotas();
      case _Aba.status:
        return _abaStatus();
      case _Aba.relatorio:
        return _abaRelatorio();
    }
  }

  // ---- EMITIR ----

  Widget _abaEmitir() {
    return Column(
      children: [
        if (_inicial == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  avatar: const Icon(Icons.person_outline_rounded, size: 18),
                  label: const Text('Para um cliente'),
                  selected: !_modoSeguradora,
                  onSelected: (_) => setState(() {
                    _modoSeguradora = false;
                    _versaoWizard++;
                  }),
                  selectedColor: kNfseVerde.withValues(alpha: 0.2),
                  backgroundColor: AppCores.superficie,
                  showCheckmark: false,
                  side: BorderSide(
                    color: !_modoSeguradora ? kNfseVerde : AppCores.bordaEscura,
                  ),
                  labelStyle: TextStyle(
                    color: !_modoSeguradora
                        ? kNfseVerde
                        : AppCores.textoPrincipal,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                ChoiceChip(
                  avatar: const Icon(Icons.apartment_rounded, size: 18),
                  label: const Text('Para seguradora (várias OS)'),
                  selected: _modoSeguradora,
                  onSelected: (_) => setState(() {
                    _modoSeguradora = true;
                    _versaoWizard++;
                  }),
                  selectedColor: kNfseVerde.withValues(alpha: 0.2),
                  backgroundColor: AppCores.superficie,
                  showCheckmark: false,
                  side: BorderSide(
                    color: _modoSeguradora ? kNfseVerde : AppCores.bordaEscura,
                  ),
                  labelStyle: TextStyle(
                    color: _modoSeguradora
                        ? kNfseVerde
                        : AppCores.textoPrincipal,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        if (_modoSeguradora)
          NfseWizardSeguradora(
            key: ValueKey('wizard-seg-$_versaoWizard'),
            controller: _c,
            inicial: _inicial,
            idEdicao: _idEdicao,
            aoAbrirConfig: _abrirConfig,
            aoCancelar: _fecharWizard,
            aoConcluir: () {
              _fecharWizard();
              setState(() => _aba = _Aba.notas);
            },
          )
        else
          NfseWizard(
            key: ValueKey('wizard-$_versaoWizard'),
            controller: _c,
            inicial: _inicial,
            idEdicao: _idEdicao,
            aoAbrirConfig: _abrirConfig,
            aoCancelar: _fecharWizard,
            aoConcluir: () {
              _fecharWizard();
              setState(() => _aba = _Aba.notas);
            },
          ),
        const SizedBox(height: 16),
        NfseCartao(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NfseTituloSecao(
                icone: Icons.history_rounded,
                titulo: 'Notas Recentes',
                acao: TextButton(
                  onPressed: () => setState(() => _aba = _Aba.notas),
                  child: const Text('Ver todas'),
                ),
              ),
              const SizedBox(height: 12),
              NfseListaNotas(
                notas: _c.recentes,
                acoes: _acoes,
                textoVazio: 'Você ainda não criou nenhuma nota.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _dica(),
      ],
    );
  }

  Widget _dica() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kNfseVerde.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kNfseVerde.withValues(alpha: 0.3)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lightbulb_outline_rounded, color: kNfseVerde),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Dica: mantenha os dados fiscais e o certificado digital da '
              'empresa sempre atualizados para evitar rejeições na emissão.',
              style: TextStyle(
                color: AppCores.textoPrincipal,
                height: 1.4,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---- MINHAS NOTAS ----

  Widget _abaNotas() {
    final lista = _c.filtrar(
      busca: _busca.text,
      status: _filtroStatus,
      periodo: _filtroPeriodo,
    );

    return NfseCartao(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NfseTituloSecao(
            icone: Icons.folder_open_rounded,
            titulo: 'Minhas Notas (${lista.length})',
            acao: NfseBotao(
              texto: 'Nova nota',
              icone: Icons.add_rounded,
              aoPressionar: () => _abrirWizard(null),
            ),
          ),
          const SizedBox(height: 14),
          NfseCampo(
            rotulo: 'Buscar',
            controller: _busca,
            dica: 'Cliente, número, CPF/CNPJ, OS...',
            icone: Icons.search_rounded,
            aoMudar: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('Todos', _filtroStatus == null,
                    () => setState(() => _filtroStatus = null)),
                for (final s in NfseStatus.values)
                  _chip(s.rotuloCurto, _filtroStatus == s,
                      () => setState(() => _filtroStatus = s)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final p in PeriodoNfse.values)
                  _chip(p.rotulo, _filtroPeriodo == p,
                      () => setState(() => _filtroPeriodo = p)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NfseListaNotas(
            notas: lista,
            acoes: _acoes,
            textoVazio: _c.notas.isEmpty
                ? 'Nenhuma nota ainda. Toque em "Nova nota" para começar.'
                : 'Nenhuma nota com esses filtros.',
          ),
        ],
      ),
    );
  }

  Widget _chip(String texto, bool ativo, VoidCallback aoTocar) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(texto),
        selected: ativo,
        onSelected: (_) => aoTocar(),
        selectedColor: kNfseVerde.withValues(alpha: 0.2),
        backgroundColor: AppCores.superficie,
        side: BorderSide(
          color: ativo ? kNfseVerde : AppCores.bordaEscura,
        ),
        labelStyle: TextStyle(
          color: ativo ? kNfseVerde : AppCores.textoPrincipal,
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
        ),
        showCheckmark: false,
      ),
    );
  }

  // ---- STATUS DE ENVIO ----

  Widget _abaStatus() {
    final lista = _c.filtrar(status: _statusSelecionado);

    return Column(
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final colunas = c.maxWidth >= 820 ? 6 : (c.maxWidth >= 480 ? 3 : 2);
            const espaco = 10.0;
            final largura = (c.maxWidth - espaco * (colunas - 1)) / colunas;

            return Wrap(
              spacing: espaco,
              runSpacing: espaco,
              children: [
                for (final s in NfseStatus.values)
                  SizedBox(
                    width: largura,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setState(() => _statusSelecionado =
                          _statusSelecionado == s ? null : s),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: s.cor.withValues(
                              alpha: _statusSelecionado == s ? 0.2 : 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _statusSelecionado == s
                                ? s.cor
                                : s.cor.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(s.icone, color: s.cor, size: 20),
                            const SizedBox(height: 6),
                            Text(
                              '${_c.contar(s)}',
                              style: const TextStyle(
                                color: AppCores.textoBranco,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              s.rotuloCurto,
                              style: TextStyle(
                                color: s.cor,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        NfseCartao(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NfseTituloSecao(
                icone: Icons.published_with_changes_rounded,
                titulo: _statusSelecionado == null
                    ? 'Todas as notas'
                    : 'Notas: ${_statusSelecionado!.rotulo}',
              ),
              const SizedBox(height: 12),
              if (_statusSelecionado == NfseStatus.pronta ||
                  (_statusSelecionado == null &&
                      _c.contar(NfseStatus.pronta) > 0))
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppCores.alerta.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _c.configAtual.emissorConectado
                        ? 'Notas prontas entram na fila de envio do emissor.'
                        : 'Notas "Prontas" aguardam emissão no portal da '
                            'Emissor Nacional. Depois, use ⋯ > "Registrar emissão".',
                    style: const TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ),
              NfseListaNotas(notas: lista, acoes: _acoes),
              for (final n in lista.where((n) =>
                  n.status == NfseStatus.rejeitada &&
                  n.motivoRejeicao.isNotEmpty))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Nota ${n.rotuloNumero} rejeitada: ${n.motivoRejeicao}',
                    style: const TextStyle(
                      color: AppCores.despesa,
                      fontSize: 12.5,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  // ---- RELATÓRIO ----

  Widget _abaRelatorio() {
    final r = _c.relatorio(_periodoRelatorio);
    final maximo = r.meses.fold<double>(0, (a, m) => m.valor > a ? m.valor : a);

    Widget kpi(String rotulo, String valor, IconData icone, Color cor) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppCores.bordaEscura),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icone, color: cor, size: 22),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                valor,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              rotulo,
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    }

    final kpis = [
      kpi('Notas emitidas', '${r.emitidas}', Icons.check_circle_outline_rounded,
          kNfseVerde),
      kpi('Faturamento', NfseFmt.moeda(r.faturamento), Icons.payments_outlined,
          kNfseVerde),
      kpi('ISS total', NfseFmt.moeda(r.iss), Icons.account_balance_outlined,
          AppCores.graficoAzul),
      kpi('Ticket médio', NfseFmt.moeda(r.ticketMedio),
          Icons.receipt_long_outlined, AppCores.graficoAzul),
      kpi('Canceladas', '${r.canceladas}', Icons.block_rounded,
          AppCores.textoCinza),
      kpi('Pendentes', '${r.pendentes}', Icons.hourglass_bottom_rounded,
          AppCores.alerta),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final p in PeriodoNfse.values)
                _chip(p.rotulo, _periodoRelatorio == p,
                    () => setState(() => _periodoRelatorio = p)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, c) {
            final colunas = c.maxWidth >= 820 ? 3 : 2;
            const espaco = 12.0;
            final largura = (c.maxWidth - espaco * (colunas - 1)) / colunas;

            return Wrap(
              spacing: espaco,
              runSpacing: espaco,
              children: [for (final k in kpis) SizedBox(width: largura, child: k)],
            );
          },
        ),
        const SizedBox(height: 16),
        NfseCartao(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const NfseTituloSecao(
                icone: Icons.bar_chart_rounded,
                titulo: 'Faturamento por mês (emitidas)',
              ),
              const SizedBox(height: 14),
              if (r.meses.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Sem notas emitidas neste período.',
                    style: TextStyle(color: AppCores.textoSecundario),
                  ),
                )
              else
                for (final m in r.meses)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 64,
                          child: Text(
                            '${m.mes.month.toString().padLeft(2, '0')}/${m.mes.year}',
                            style: const TextStyle(
                              color: AppCores.textoSecundario,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, c) {
                              final f = maximo <= 0 ? 0.0 : m.valor / maximo;

                              return Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  height: 18,
                                  width: (c.maxWidth * f).clamp(4.0, c.maxWidth),
                                  decoration: BoxDecoration(
                                    color: kNfseVerde,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          NfseFmt.moeda(m.valor),
                          style: const TextStyle(
                            color: AppCores.textoBranco,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        NfseCartao(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const NfseTituloSecao(
                icone: Icons.people_alt_outlined,
                titulo: 'Principais clientes',
              ),
              const SizedBox(height: 10),
              if (r.topClientes.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Sem dados neste período.',
                    style: TextStyle(color: AppCores.textoSecundario),
                  ),
                )
              else
                for (var i = 0; i < r.topClientes.length; i++)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      radius: 14,
                      backgroundColor: kNfseVerde.withValues(alpha: 0.18),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: kNfseVerde,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    title: Text(
                      r.topClientes[i].nome,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppCores.textoBranco),
                    ),
                    subtitle: Text(
                      '${r.topClientes[i].quantidade} nota(s)',
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 12,
                      ),
                    ),
                    trailing: Text(
                      NfseFmt.moeda(r.topClientes[i].valor),
                      style: const TextStyle(
                        color: kNfseVerde,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}
