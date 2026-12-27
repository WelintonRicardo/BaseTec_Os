// lib/funcionalidades/cadastro/apresentacao/telas/cadastro_os/tela_cadastro_os.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:basetec_os/compartilhado/formularios/form_template.dart';

import '../../../controle/cadastro_os_controller.dart';
import 'widgets/mapa_ponto_os.dart';
import 'widgets/painel_agendamento.dart';

class TelaCadastroOS extends StatelessWidget {
  const TelaCadastroOS({Key? key, this.iniciais}) : super(key: key);

  /// Dados para já abrir preenchida (ex.: um orçamento aprovado). Quando
  /// informado, a tela devolve o id da OS criada ao fechar.
  final Map<String, String>? iniciais;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) {
        final controller = CadastroOsController();
        final dados = iniciais;
        if (dados != null) controller.preencherIniciais(dados);
        return controller;
      },
      child: _TelaCadastroOsBody(devolverId: iniciais != null),
    );
  }
}

class _TelaCadastroOsBody extends StatefulWidget {
  const _TelaCadastroOsBody({Key? key, this.devolverId = false})
    : super(key: key);

  final bool devolverId;

  @override
  State<_TelaCadastroOsBody> createState() => _TelaCadastroOsBodyState();
}

class _TelaCadastroOsBodyState extends State<_TelaCadastroOsBody> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  // Âncoras das seções (usadas pelos atalhos do topo).
  // Cada layout (largo e estreito) tem o seu próprio conjunto: a mesma
  // GlobalKey nunca fica em duas árvores ao mesmo tempo quando a janela muda
  // de tamanho (isso travava a tela).
  final _Ancoras _ancorasLargo = _Ancoras();
  final _Ancoras _ancorasEstreito = _Ancoras();

  // Os nomes abaixo são gravados no banco e usados em filtros e relatórios.
  // Se mudar algum, é preciso mudar também onde ele é lido.
  static const List<String> _tiposServico = [
    'Serviço novo',
    'Retorno',
    'Conclusão',
    'Garantia',
    'Emergencial',
  ];

  static const double _larguraDuasColunas = 1000;

  // =========================================================
  // AÇÕES
  // =========================================================

  Future<void> _enviar() async {
    final c = context.read<CadastroOsController>();

    if (c.isLoading) {
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    // Avisa quando a busca do endereço terminar (ela roda depois de salvar a
    // OS). Usa o messenger guardado, que continua valendo depois de fechar a tela.
    c.aoLocalizarEndereco = (mensagem, atencao) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(mensagem),
          backgroundColor: atencao ? Colors.orange.shade800 : null,
          duration: Duration(seconds: atencao ? 9 : 4),
        ),
      );
    };

    setState(() => _tentouEnviar = true);

    final ok = await c.enviar(_formKey);

    if (!mounted) {
      return;
    }

    if (ok) {
      if (widget.devolverId) {
        navigator.pop<int>(c.ultimaOsId);
      } else {
        navigator.pop();
      }

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            c.ultimaOsJaLocalizada
                ? 'OS criada com sucesso. Endereço localizado e salvo no sistema.'
                : 'OS criada com sucesso. Localizando o endereço…',
          ),
        ),
      );
    } else {
      final falta = _secoesIncompletas(c);

      // Leva até a primeira parte que ficou incompleta.
      if (falta.isNotEmpty) _irPara(falta.first.$2);

      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              falta.isEmpty
                  ? c.errorMessage ?? 'Confira os campos destacados em vermelho.'
                  : 'Falta preencher: ${falta.map((f) => f.$1).join(', ')}.',
            ),
          ),
        );
    }
  }

  // Marca em vermelho a data e o início só depois da primeira tentativa.
  bool _tentouEnviar = false;

  /// Partes com campo obrigatório vazio, na ordem da tela.
  List<(String, GlobalKey)> _secoesIncompletas(CadastroOsController c) {
    final a = _ancorasLargo.cliente.currentContext != null
        ? _ancorasLargo
        : _ancorasEstreito;

    bool vazio(TextEditingController t) => t.text.trim().isEmpty;

    return [
      if (vazio(c.osController) || vazio(c.clienteController))
        ('Cliente', a.cliente),
      if ([
        c.cepController,
        c.estadoController,
        c.cidadeController,
        c.ruaController,
        c.bairroController,
        c.numeroController,
      ].any(vazio))
        ('Endereço', a.endereco),
      if (c.tipoServico == null) ('Serviço', a.servico),
      if (c.dataAgendamento == null ||
          c.horaInicio == null ||
          c.tecnicoSelecionado == null)
        ('Agendamento e técnico', a.agenda),
    ];
  }

  void _irPara(GlobalKey chave) {
    final contexto = chave.currentContext;

    if (contexto != null) {
      Scrollable.ensureVisible(
        contexto,
        duration: const Duration(milliseconds: 300),
        alignment: 0.02,
      );
    }
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    final c = Provider.of<CadastroOsController>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nova ordem de serviço'),
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Limpar tudo',
            onPressed: c.isLoading
                ? null
                : () {
                    setState(() => _tentouEnviar = false);
                    c.limpar();
                  },
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, restricoes) {
          final duasColunas = restricoes.maxWidth >= _larguraDuasColunas;

          return Form(
            key: _formKey,
            child: duasColunas ? _layoutLargo(c) : _layoutEstreito(c),
          );
        },
      ),
    );
  }

  // =========================================================
  // LAYOUTS
  // =========================================================

  Widget _layoutLargo(CadastroOsController c) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1400),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(right: 8, bottom: 24),
                  child: _colunaFormulario(c, larga: true),
                ),
              ),
              const SizedBox(width: 20),
              SizedBox(
                width: 340,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ResumoOs(controller: c),
                      const SizedBox(height: 14),
                      _botaoCriar(c),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: c.isLoading
                            ? null
                            : () => Navigator.of(context).maybePop(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('Cancelar'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _layoutEstreito(CadastroOsController c) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _colunaFormulario(c, larga: false),
                const SizedBox(height: 12),
                _ResumoOs(controller: c, recolhivel: true),
              ],
            ),
          ),
        ),
        // Botão sempre visível, mesmo com o teclado aberto.
        Material(
          elevation: 8,
          color: Theme.of(context).scaffoldBackgroundColor,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: _botaoCriar(c),
            ),
          ),
        ),
      ],
    );
  }

  Widget _botaoCriar(CadastroOsController c) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: c.isLoading ? null : _enviar,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF7C3AED),
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFF4C2A8C),
          disabledForegroundColor: Colors.white70,
          padding: const EdgeInsets.symmetric(vertical: 16),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: c.isLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.check_circle_outline),
        label: Text(c.isLoading ? 'Criando...' : 'Criar OS'),
      ),
    );
  }

  // =========================================================
  // COLUNA DO FORMULÁRIO
  // =========================================================

  Widget _colunaFormulario(CadastroOsController c, {required bool larga}) {
    final a = larga ? _ancorasLargo : _ancorasEstreito;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _cabecalho(c, larga),
        const SizedBox(height: 12),
        _etapas(c, a),
        const SizedBox(height: 14),
        _secaoCliente(c, a),
        const SizedBox(height: 14),
        _secaoEndereco(c, a),
        const SizedBox(height: 14),
        _secaoServico(c, a),
        const SizedBox(height: 14),
        _secaoAgenda(c, a),
        if (!c.modoRapido) ...[
          const SizedBox(height: 14),
          _secaoExtras(c),
        ],
      ],
    );
  }

  Widget _cabecalho(CadastroOsController c, bool larga) {
    final tema = Theme.of(context);

    final textos = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Nova Ordem de Serviço',
          style: tema.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          c.modoRapido
              ? 'Modo rápido: só o que é preciso para criar a OS.'
              : 'Preencha os dados do atendimento. Os campos com * são '
                    'obrigatórios.',
          style: tema.textTheme.bodyMedium?.copyWith(
            color: tema.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );

    final botao = OutlinedButton.icon(
      onPressed: c.alternarModoRapido,
      icon: Icon(c.modoRapido ? Icons.tune : Icons.bolt, size: 18),
      label: Text(c.modoRapido ? 'Ver todos os campos' : 'Criar OS rapidamente'),
    );

    if (larga) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Expanded(child: textos), const SizedBox(width: 12), botao],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        textos,
        const SizedBox(height: 10),
        botao,
      ],
    );
  }

  // =========================================================
  // ETAPAS (atalhos que mostram o que já foi preenchido)
  // =========================================================

  Widget _etapas(CadastroOsController c, _Ancoras a) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        c,
        c.osController,
        c.clienteController,
        c.cepController,
        c.estadoController,
        c.cidadeController,
        c.ruaController,
        c.bairroController,
        c.numeroController,
      ]),
      builder: (context, _) {
        // Os mesmos números e nomes dos cartões de baixo.
        final falta = {for (final f in _secoesIncompletas(c)) f.$1};

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _Etapa(
                numero: 1,
                titulo: 'Cliente',
                feito: !falta.contains('Cliente'),
                onTap: () => _irPara(a.cliente),
              ),
              const SizedBox(width: 8),
              _Etapa(
                numero: 2,
                titulo: 'Endereço',
                feito: !falta.contains('Endereço'),
                onTap: () => _irPara(a.endereco),
              ),
              const SizedBox(width: 8),
              _Etapa(
                numero: 3,
                titulo: 'Serviço',
                feito: !falta.contains('Serviço'),
                onTap: () => _irPara(a.servico),
              ),
              const SizedBox(width: 8),
              _Etapa(
                numero: 4,
                titulo: 'Agendamento e técnico',
                feito: !falta.contains('Agendamento e técnico'),
                onTap: () => _irPara(a.agenda),
              ),
            ],
          ),
        );
      },
    );
  }

  // =========================================================
  // SEÇÃO 1: CLIENTE E EQUIPAMENTO
  // =========================================================

  Widget _secaoCliente(CadastroOsController c, _Ancoras a) {
    return _SecaoCard(
      chave: a.cliente,
      numero: 1,
      titulo: 'Cliente',
      icone: Icons.person_outline,
      children: [
        _Linha(
          flex: const [2, 3],
          children: [
            _texto(
              c.osController,
              'Número da OS *',
              hint: 'Número do chamado ou da seguradora',
              ajuda: c.numeroSugerido
                  ? 'Próximo número da sua sequência. Pode trocar.'
                  : null,
              sufixo: c.proximoNumero == null || c.numeroSugerido
                  ? null
                  : TextButton(
                      onPressed: c.usarProximoNumero,
                      child: Text('Usar ${c.proximoNumero}'),
                    ),
              onChanged: (_) => c.atualizar(),
              validator: c.validarObrigatorio,
            ),
            _clienteTypeAhead(c),
          ],
        ),
        _Linha(
          flex: const [2, 3],
          children: [
            _texto(
              c.telefoneController,
              'Telefone do cliente',
              hint: '(11) 91234-5678',
              teclado: TextInputType.phone,
              opcional: true,
            ),
            if (!c.modoRapido)
              _texto(
                c.seguradoraController,
                'Seguradora',
                hint: 'Deixe em branco se for cliente particular',
                opcional: true,
              )
            else
              const SizedBox.shrink(),
          ],
        ),
        if (!c.modoRapido)
          _Linha(
            flex: const [3, 2, 2],
            children: [
              DropdownField<String>(
                value: c.equipamentos.contains(c.equipamentoController.text)
                    ? c.equipamentoController.text
                    : null,
                label: 'Equipamento (opcional)',
                items: c.equipamentos
                    .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                    .toList(),
                onChanged: (v) {
                  c.equipamentoController.text = v ?? '';
                  c.atualizar();
                },
                validator: (_) => null,
              ),
              _texto(c.marcaController, 'Marca', opcional: true),
              _texto(c.modeloController, 'Modelo', opcional: true),
            ],
          ),
      ],
    );
  }

  Widget _clienteTypeAhead(CadastroOsController c) {
    return TypeAheadField<Map<String, dynamic>>(
      controller: c.clienteController,
      suggestionsCallback: (pattern) async {
        return await c.buscarClientes(pattern);
      },
      itemBuilder: (context, cliente) {
        final telefone = (cliente['telefone'] ?? '').toString();
        final cidade = (cliente['cidade'] ?? '').toString();

        return ListTile(
          leading: const Icon(Icons.person),
          title: Text(cliente['nome_segurado'] ?? ''),
          subtitle: Text(
            [cidade, telefone].where((t) => t.isNotEmpty).join(' · '),
          ),
        );
      },
      onSelected: (cliente) {
        c.preencherCliente(cliente);
      },
      builder: (context, textController, focusNode) {
        return TextFormField(
          controller: textController,
          focusNode: focusNode,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Nome do cliente *',
            hintText: 'Digite para buscar quem já é cliente',
            border: OutlineInputBorder(),
            suffixIcon: Icon(Icons.search),
          ),
          validator: c.validarObrigatorio,
        );
      },
    );
  }

  // =========================================================
  // SEÇÃO 2: ENDEREÇO E MAPA
  // =========================================================

  Widget _secaoEndereco(CadastroOsController c, _Ancoras a) {
    return _SecaoCard(
      chave: a.endereco,
      numero: 2,
      titulo: 'Endereço',
      icone: Icons.location_on_outlined,
      children: [
        _Linha(
          flex: const [2, 1, 3],
          children: [
            _texto(
              c.cepController,
              'CEP *',
              hint: 'Só números',
              teclado: TextInputType.number,
              formatadores: [FilteringTextInputFormatter.digitsOnly],
              validator: c.validarObrigatorio,
              onChanged: (_) => c.buscarCep(),
            ),
            _texto(
              c.estadoController,
              'UF *',
              capitalizacao: TextCapitalization.characters,
              validator: c.validarObrigatorio,
              onChanged: (_) => c.agendarBuscaPonto(),
            ),
            _texto(
              c.cidadeController,
              'Cidade *',
              validator: c.validarObrigatorio,
              onChanged: (_) => c.agendarBuscaPonto(),
            ),
          ],
        ),
        _Linha(
          flex: const [3, 3],
          children: [
            _texto(
              c.ruaController,
              'Rua ou avenida *',
              validator: c.validarObrigatorio,
              onChanged: (_) => c.agendarBuscaPonto(),
            ),
            _texto(
              c.bairroController,
              'Bairro *',
              validator: c.validarObrigatorio,
            ),
          ],
        ),
        _Linha(
          flex: const [2, 3],
          children: [
            _texto(
              c.numeroController,
              'Número *',
              hint: 'Use S/N se não tiver',
              validator: c.validarObrigatorio,
              onChanged: (_) => c.agendarBuscaPonto(),
            ),
            _texto(
              c.complementoController,
              'Complemento',
              hint: 'Apto, bloco, casa dos fundos',
              opcional: true,
            ),
          ],
        ),
        if (!c.modoRapido)
          MapaPontoOs(
            latitude: c.latitude,
            longitude: c.longitude,
            exato: c.pontoExato,
            buscando: c.buscandoPonto,
            aviso: c.avisoPonto,
            centralizar: !c.pontoAjustadoManual,
            onPonto: c.definirPonto,
            onUsarMinhaLocalizacao: c.usarMinhaLocalizacao,
            onRemover: c.removerPonto,
          ),
      ],
    );
  }

  // =========================================================
  // SEÇÃO 3: SERVIÇO
  // =========================================================

  Widget _secaoServico(CadastroOsController c, _Ancoras a) {
    return _SecaoCard(
      chave: a.servico,
      numero: 3,
      titulo: 'Serviço',
      icone: Icons.build_outlined,
      children: [
        DropdownField<String>(
          value: c.tipoServico,
          label: 'Tipo de serviço *',
          items: _tiposServico
              .map((t) => DropdownMenuItem(value: t, child: Text(t)))
              .toList(),
          onChanged: (v) {
            c.tipoServico = v;
          },
          validator: (v) {
            if (v == null) {
              return 'Escolha o tipo de serviço';
            }

            return null;
          },
        ),
        if (c.catalogoServicos.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownField<String>(
                value: c.servicoCatalogo?.nome,
                label: 'Serviço (define o tempo previsto)',
                items: c.catalogoServicos
                    .map((s) => DropdownMenuItem(
                          value: s.nome,
                          child: Text(
                            s.nome,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: c.definirServicoCatalogo,
              ),
              if (c.servicoCatalogo != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Tempo previsto: ${c.servicoCatalogo!.tempoTexto}'
                  '${c.servicoCatalogo!.prazoDias > 0 ? ' · Prazo para atender: até ${c.servicoCatalogo!.prazoDias} dia(s)' : ''}. '
                  'O término do agendamento é preenchido sozinho.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (c.avisoPrazoServico != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      c.avisoPrazoServico!,
                      style: const TextStyle(
                        color: Color(0xFFB45309),
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Prioridade', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: CadastroOsController.prioridades.map((p) {
                return ChoiceChip(
                  label: Text(p),
                  selected: c.prioridade == p,
                  onSelected: (_) => c.definirPrioridade(p),
                );
              }).toList(),
            ),
          ],
        ),
        TextFormField(
          controller: c.servicoController,
          maxLines: 3,
          maxLength: 500,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'O que precisa ser feito (opcional)',
            hintText: 'Ex.: ar-condicionado não gela, verificar o gás',
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
          ),
        ),
      ],
    );
  }

  // =========================================================
  // SEÇÃO 4: AGENDAMENTO E TÉCNICO
  // =========================================================

  /// Dia, horário e técnico livre em um painel só.
  Future<void> _abrirAgendamento(
    CadastroOsController c, {
    bool periodo = false,
  }) async {
    final escolha = await mostrarPainelAgendamento(
      context,
      data: c.dataAgendamento,
      inicio: c.horaInicio,
      fim: c.horaFim,
      // Tempo do serviço escolhido ou o padrão de 1h10 do sistema.
      duracaoMin: c.servicoCatalogo?.tempoMin ?? 70,
      tecnicos: c.tecnicos,
      tecnico: c.tecnicoSelecionado,
      abrirPeriodo: periodo,
    );

    if (escolha == null || !mounted) return;

    c.dataAgendamento = escolha.data;
    c.horaInicio = escolha.inicio;
    c.horaFim = escolha.fim;
    if (escolha.tecnico != null) c.tecnicoSelecionado = escolha.tecnico;
    c.atualizar();
  }

  Widget _secaoAgenda(CadastroOsController c, _Ancoras a) {
    return _SecaoCard(
      chave: a.agenda,
      numero: 4,
      titulo: 'Agendamento e técnico',
      icone: Icons.event_outlined,
      children: [
        _Linha(
          flex: const [3, 2, 2],
          minimo: 440,
          children: [
            _campoToque(
              rotulo: 'Data *',
              erro: _tentouEnviar && c.dataAgendamento == null
                  ? 'Escolha a data'
                  : null,
              valor: c.dataAgendamento == null
                  ? null
                  : DateFormat('dd/MM/yyyy').format(c.dataAgendamento!),
              icone: Icons.calendar_today_outlined,
              onTap: () => _abrirAgendamento(c),
            ),
            _campoToque(
              rotulo: 'Início *',
              erro: _tentouEnviar && c.horaInicio == null
                  ? 'Escolha o horário'
                  : null,
              valor: c.horaInicio?.format(context),
              icone: Icons.schedule,
              onTap: () => _abrirAgendamento(c),
            ),
            _campoToque(
              rotulo: 'Término',
              valor: c.horaFim?.format(context),
              icone: Icons.schedule,
              onTap: () => _abrirAgendamento(c, periodo: true),
            ),
          ],
        ),
        DropdownField<String>(
          // Mostra na hora o técnico escolhido no painel de agendamento.
          key: ValueKey('tecnico-${c.tecnicoSelecionado}'),
          value: c.tecnicoSelecionado,
          label: 'Técnico responsável *',
          items: c.tecnicos.map((tecnico) {
            return DropdownMenuItem<String>(
              value: tecnico['nome'],
              child: Text(tecnico['nome']),
            );
          }).toList(),
          onChanged: (v) {
            c.tecnicoSelecionado = v;
            c.atualizar();
          },
          validator: (v) {
            if (v == null) {
              return 'Escolha o técnico responsável';
            }

            return null;
          },
        ),
      ],
    );
  }

  // =========================================================
  // SEÇÃO 5: OBSERVAÇÕES E VALORES
  // =========================================================

  Widget _secaoExtras(CadastroOsController c) {
    final formatadorValor = [
      FilteringTextInputFormatter.allow(RegExp(r'[\d\.,]')),
    ];

    const tecladoValor = TextInputType.numberWithOptions(decimal: true);

    return _SecaoCard(
      numero: 5,
      titulo: 'Observações e valores (opcional)',
      icone: Icons.notes_outlined,
      children: [
        _texto(
          c.infoAdicionaisController,
          'Observações para o técnico',
          hint: 'Ex.: portão azul, cachorro bravo, falar com a Dona Maria',
          opcional: true,
          linhas: 3,
        ),
        _Linha(
          flex: const [1, 1, 1],
          children: [
            _texto(
              c.valorMaoObraController,
              'Mão de obra (R\$)',
              hint: 'Ex.: 150,00',
              teclado: tecladoValor,
              formatadores: formatadorValor,
              opcional: true,
            ),
            _texto(
              c.valorDeslocamentoController,
              'Deslocamento (R\$)',
              hint: 'Valor do deslocamento',
              teclado: tecladoValor,
              formatadores: formatadorValor,
              opcional: true,
            ),
            _texto(
              c.valorPecasController,
              'Peças e outros (R\$)',
              hint: 'Ex.: 80,00',
              teclado: tecladoValor,
              formatadores: formatadorValor,
              opcional: true,
            ),
          ],
        ),
      ],
    );
  }

  // =========================================================
  // CAMPOS
  // =========================================================

  Widget _texto(
    TextEditingController controller,
    String rotulo, {
    String? hint,
    String? ajuda,
    Widget? sufixo,
    bool opcional = false,
    String? Function(String?)? validator,
    TextInputType? teclado,
    List<TextInputFormatter>? formatadores,
    int linhas = 1,
    ValueChanged<String>? onChanged,
    TextCapitalization capitalizacao = TextCapitalization.none,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: teclado,
      inputFormatters: formatadores,
      maxLines: linhas,
      onChanged: onChanged,
      textCapitalization: capitalizacao,
      decoration: InputDecoration(
        labelText: opcional ? '$rotulo (opcional)' : rotulo,
        hintText: hint,
        helperText: ajuda,
        suffixIcon: sufixo,
        border: const OutlineInputBorder(),
        alignLabelWithHint: linhas > 1,
      ),
      validator: validator,
    );
  }

  Widget _campoToque({
    required String rotulo,
    required String? valor,
    required IconData icone,
    required VoidCallback onTap,
    String? erro,
  }) {
    final tema = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: rotulo,
          errorText: erro,
          border: const OutlineInputBorder(),
          suffixIcon: Icon(icone, size: 20),
        ),
        child: Text(
          valor ?? 'Escolher',
          style: valor == null
              ? tema.textTheme.bodyLarge?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                )
              : tema.textTheme.bodyLarge,
        ),
      ),
    );
  }
}

class _Ancoras {
  final GlobalKey cliente = GlobalKey();
  final GlobalKey endereco = GlobalKey();
  final GlobalKey servico = GlobalKey();
  final GlobalKey agenda = GlobalKey();
}

// ===========================================================
// CARTÃO DE SEÇÃO
// ===========================================================

class _SecaoCard extends StatelessWidget {
  final GlobalKey? chave;
  final int numero;
  final String titulo;
  final IconData icone;
  final List<Widget> children;

  const _SecaoCard({
    this.chave,
    required this.numero,
    required this.titulo,
    required this.icone,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    final itens = <Widget>[];

    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        itens.add(const SizedBox(height: 12));
      }

      itens.add(children[i]);
    }

    return Card(
      key: chave,
      margin: EdgeInsets.zero,
      elevation: 0,
      color: tema.cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: tema.dividerColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: tema.colorScheme.primary,
                  child: Text(
                    '$numero',
                    style: TextStyle(
                      color: tema.colorScheme.onPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    titulo,
                    style: tema.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(icone, color: tema.colorScheme.onSurfaceVariant),
              ],
            ),
            const SizedBox(height: 14),
            ...itens,
          ],
        ),
      ),
    );
  }
}

// ===========================================================
// LINHA RESPONSIVA: lado a lado quando cabe, empilhada no celular
// ===========================================================

class _Linha extends StatelessWidget {
  final List<Widget> children;
  final List<int> flex;
  final double minimo;

  const _Linha({
    required this.children,
    required this.flex,
    this.minimo = 520,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, restricoes) {
        final visiveis = <int>[];

        for (var i = 0; i < children.length; i++) {
          if (children[i] is! SizedBox) {
            visiveis.add(i);
          }
        }

        if (restricoes.maxWidth < minimo) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var n = 0; n < visiveis.length; n++) ...[
                if (n > 0) const SizedBox(height: 12),
                children[visiveis[n]],
              ],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var n = 0; n < visiveis.length; n++) ...[
              if (n > 0) const SizedBox(width: 12),
              Expanded(flex: flex[visiveis[n]], child: children[visiveis[n]]),
            ],
          ],
        );
      },
    );
  }
}

// ===========================================================
// ETAPA (chip de atalho no topo)
// ===========================================================

class _Etapa extends StatelessWidget {
  final int numero;
  final String titulo;
  final bool feito;
  final VoidCallback onTap;

  const _Etapa({
    required this.numero,
    required this.titulo,
    required this.feito,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    final cor = feito ? Colors.green : tema.colorScheme.primary;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: cor.withOpacity(0.10),
          border: Border.all(color: cor.withOpacity(0.45)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 11,
              backgroundColor: cor,
              child: feito
                  ? const Icon(Icons.check, size: 14, color: Colors.white)
                  : Text(
                      '$numero',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
            const SizedBox(width: 8),
            Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

// ===========================================================
// RESUMO DA OS (atualiza sozinho enquanto o gestor digita)
// ===========================================================

class _ResumoOs extends StatelessWidget {
  final CadastroOsController controller;
  final bool recolhivel;

  const _ResumoOs({required this.controller, this.recolhivel = false});

  String _ou(String texto) => texto.trim().isEmpty ? '—' : texto.trim();

  @override
  Widget build(BuildContext context) {
    final c = controller;

    return ListenableBuilder(
      listenable: Listenable.merge([
        c,
        c.clienteController,
        c.telefoneController,
        c.equipamentoController,
        c.marcaController,
        c.modeloController,
        c.ruaController,
        c.numeroController,
        c.bairroController,
        c.cidadeController,
        c.estadoController,
      ]),
      builder: (context, _) {
        final equipamento = [
          c.equipamentoController.text,
          c.marcaController.text,
          c.modeloController.text,
        ].where((t) => t.trim().isNotEmpty).join(' · ');

        final rua = c.ruaController.text.trim();
        final numero = c.numeroController.text.trim();

        final endereco = [
          [rua, numero].where((t) => t.isNotEmpty).join(', '),
          c.bairroController.text.trim(),
          [
            c.cidadeController.text.trim(),
            c.estadoController.text.trim(),
          ].where((t) => t.isNotEmpty).join('/'),
        ].where((t) => t.isNotEmpty).join(' - ');

        final inicio = c.montarAgendamentoInicio();
        final fim = c.montarAgendamentoFim();

        String agenda = '—';

        if (inicio != null) {
          agenda = DateFormat('dd/MM/yyyy HH:mm').format(inicio);

          if (fim != null) {
            agenda += ' às ${DateFormat('HH:mm').format(fim)}';
          }
        }

        final linhas = <Widget>[
          _linha('Cliente', _ou(c.clienteController.text)),
          _linha('Telefone', _ou(c.telefoneController.text)),
          _linha('Equipamento', _ou(equipamento)),
          _linha('Endereço', _ou(endereco)),
          _linha(
            'Ponto no mapa',
            !c.temPonto
                ? '—'
                : (c.pontoExato ? 'Confirmado' : 'Aproximado'),
          ),
          _linha('Técnico', _ou(c.tecnicoSelecionado ?? '')),
          _linha('Agendamento', agenda),
          _linha('Tipo', _ou(c.tipoServico ?? '')),
          _linha('Prioridade', c.prioridade),
          _linha('Status', 'Pendente'),
        ];

        const fundo = Color(0xFF0F172A);

        final conteudo = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: linhas,
        );

        if (recolhivel) {
          return Container(
            decoration: BoxDecoration(
              color: fundo,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                iconColor: Colors.white,
                collapsedIconColor: Colors.white70,
                tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                title: const Text(
                  'Resumo da OS',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                children: [conteudo],
              ),
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: fundo,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Resumo da OS',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              conteudo,
            ],
          ),
        );
      },
    );
  }

  Widget _linha(String rotulo, String valor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(
              rotulo,
              style: const TextStyle(color: Colors.white60, fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              valor,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
