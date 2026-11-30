import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import 'maquina_lavar_top_load/marcas/brastemp/bwl11/diagnosticos/diagnosticos_bwl11.dart';
import 'maquina_lavar_top_load/modelos/fluxo_diagnostico.dart';
import 'maquina_lavar_top_load/modelos/opcao_resposta.dart';
import 'maquina_lavar_top_load/motor/motor_diagnostico.dart';
import 'maquina_lavar_top_load/widgets/painel_diagnostico.dart';

class ChecklistMaquinaLavarTopLoad extends StatefulWidget {
  final Map<String, dynamic>? dadosIniciais;
  final ValueChanged<Map<String, dynamic>> onChanged;

  final Uint8List? fotoInicio;
  final String? fotoInicioUrl;
  final VoidCallback onCapturarFotoInicio;
  final VoidCallback onSelecionarFotoInicio;

  const ChecklistMaquinaLavarTopLoad({
    super.key,
    this.dadosIniciais,
    required this.onChanged,
    required this.fotoInicio,
    required this.fotoInicioUrl,
    required this.onCapturarFotoInicio,
    required this.onSelecionarFotoInicio,
  });

  @override
  State<ChecklistMaquinaLavarTopLoad> createState() =>
      _ChecklistMaquinaLavarTopLoadState();
}

class _ChecklistMaquinaLavarTopLoadState
    extends State<ChecklistMaquinaLavarTopLoad> {
  final marcas = const [
    'Brastemp',
    'Consul',
    'Electrolux',
    'GE',
    'LG',
    'Samsung',
    'Midea',
    'Panasonic',
    'Colormaq',
    'Outra marca',
  ];

  final List<String> defeitos = [
    // Sintomas que já existiam
    'Máquina não liga',
    'Liga, mas não inicia o ciclo',
    'Não abastece com água',
    'Abastece lentamente',
    'Não realiza a agitação',
    'Não realiza a drenagem',
    'Não centrifuga',
    'Faz barulho excessivo',
    'Apresenta vazamento de água',
    'Apresenta código de erro',
    'Não completa o ciclo',
    'Outros defeitos',

    // Novos sintomas ligados aos diagnósticos guiados
    'A lavadora não lava',
    'Resíduo de sabão no dispenser',
    'Água entrando continuamente',
    'Aquecimento do painel',
    'Agita e para durante o ciclo',
    'Agitação lenta',
    'Manchas nas roupas após a lavagem',
  ];

  String? marca;
  String? defeito;

  final modeloController = TextEditingController();
  final serieController = TextEditingController();
  final outraMarcaController = TextEditingController();
  final outroDefeitoController = TextEditingController();
  final pecasController = TextEditingController();

  // Respostas do checklist antigo (booleanas). Mantidas para compatibilidade.
  final Map<String, dynamic> respostas = {};

  // Respostas do novo diagnóstico, separadas por fluxo para não misturar
  // os IDs novos com as respostas antigas já salvas no aparelho.
  final Map<String, Map<String, dynamic>> respostasGuiadasPorFluxo = {};

  FluxoDiagnostico? fluxoAtivo;
  MotorDiagnostico? motorDiagnostico;

  bool? reparoPossivel;
  int etapa = 0;

  @override
  void initState() {
    super.initState();

    final dados = widget.dadosIniciais ?? {};

    marca = dados['marca']?.toString();
    defeito = dados['defeito_reclamado']?.toString();

    modeloController.text = dados['modelo']?.toString() ?? '';
    serieController.text = dados['numero_serie']?.toString() ?? '';
    outraMarcaController.text = dados['marca_outro']?.toString() ?? '';
    outroDefeitoController.text = dados['outro_defeito']?.toString() ?? '';
    pecasController.text = dados['pecas_necessarias']?.toString() ?? '';

    if (dados['respostas_diagnostico'] is Map) {
      respostas.addAll(
        Map<String, dynamic>.from(dados['respostas_diagnostico']),
      );
    }

    final dadosGuiados = dados['respostas_diagnostico_guiado'];
    if (dadosGuiados is Map) {
      for (final entrada in dadosGuiados.entries) {
        if (entrada.value is Map) {
          respostasGuiadasPorFluxo[entrada.key.toString()] =
              Map<String, dynamic>.from(entrada.value as Map);
        }
      }
    }

    reparoPossivel = dados['reparo_possivel'] as bool?;

    _atualizarEtapa();
    _configurarDiagnostico();
  }

  @override
  void dispose() {
    modeloController.dispose();
    serieController.dispose();
    outraMarcaController.dispose();
    outroDefeitoController.dispose();
    pecasController.dispose();
    super.dispose();
  }

  void _notificar() {
    // Recupera as respostas do fluxo ativo.
    final respostasFluxo = fluxoAtivo == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(
            respostasGuiadasPorFluxo[fluxoAtivo!.id] ?? <String, dynamic>{},
          );

    // Monta o histórico textual seguindo o caminho percorrido.
    final List<Map<String, dynamic>> historicoDiagnostico = [];

    if (fluxoAtivo != null) {
      String perguntaId = fluxoAtivo!.perguntaInicialId;
      final Set<String> perguntasVisitadas = {};

      while (perguntaId.isNotEmpty &&
          !perguntasVisitadas.contains(perguntaId)) {
        perguntasVisitadas.add(perguntaId);

        final pergunta = fluxoAtivo!.obterPergunta(perguntaId);

        if (pergunta == null) break;

        final respostaId = respostasFluxo[pergunta.id]?.toString();

        // Só registra perguntas efetivamente respondidas.
        if (respostaId == null || respostaId.isEmpty) break;

        dynamic opcaoSelecionada;

        for (final opcao in pergunta.opcoes) {
          if (opcao.id == respostaId) {
            opcaoSelecionada = opcao;
            break;
          }
        }

        if (opcaoSelecionada == null) break;

        historicoDiagnostico.add({
          'pergunta_id': pergunta.id,
          'pergunta': pergunta.titulo,
          'resposta_id': opcaoSelecionada.id,
          'resposta': opcaoSelecionada.titulo,
          if (pergunta.descricao != null &&
              pergunta.descricao!.trim().isNotEmpty)
            'descricao': pergunta.descricao,
          if (opcaoSelecionada.orientacao != null &&
              opcaoSelecionada.orientacao!.trim().isNotEmpty)
            'orientacao': opcaoSelecionada.orientacao,
          if (pergunta.alertaSeguranca != null &&
              pergunta.alertaSeguranca!.trim().isNotEmpty)
            'alerta_seguranca': pergunta.alertaSeguranca,
          'exige_teste_tecnico': pergunta.exigeTesteTecnico,
        });

        // Encerra quando a opção determina o fim do diagnóstico.
        if (opcaoSelecionada.encerraDiagnostico) break;

        // Avança para a próxima pergunta.
        final proximaPergunta = opcaoSelecionada.proximaPerguntaId;

        if (proximaPergunta == null || proximaPergunta.isEmpty) {
          break;
        }

        perguntaId = proximaPergunta;
      }
    }

    widget.onChanged({
      'versao': 3,
      'equipamento': 'maquina_lavar',
      'modelo_equipamento': 'top_load',

      'marca': marca,
      'marca_outro': outraMarcaController.text.trim(),
      'modelo': modeloController.text.trim(),
      'numero_serie': serieController.text.trim(),

      'defeito_reclamado': defeito,
      'outro_defeito': outroDefeitoController.text.trim(),

      // Mantém o formato antigo para compatibilidade.
      'respostas_diagnostico': Map<String, dynamic>.from(respostas),

      // Respostas separadas por fluxo.
      'respostas_diagnostico_guiado': {
        for (final entrada in respostasGuiadasPorFluxo.entries)
          entrada.key: Map<String, dynamic>.from(entrada.value),
      },

      // Identificação do diagnóstico.
      'diagnostico_guiado_id': fluxoAtivo?.id,
      'diagnostico_guiado_titulo': fluxoAtivo?.titulo,
      'diagnostico_fabricante': fluxoAtivo?.fabricante,
      'diagnostico_familia': fluxoAtivo?.familia,

      // Histórico legível para o PDF.
      'historico_diagnostico': historicoDiagnostico,

      'reparo_possivel': reparoPossivel,
      'pecas_necessarias': pecasController.text.trim(),
    });
  }

  String _normalizarModelo(String valor) {
    return valor.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  }

  FluxoDiagnostico? _obterFluxoCompativel() {
    if (marca != 'Brastemp') return null;

    final Map<String, String> diagnosticos = {
      'Máquina não liga': 'bwl11_nao_liga',
      'Liga, mas não inicia o ciclo': 'bwl11_nao_inicia_ciclo',
      'Não abastece com água': 'bwl11_nao_entra_agua',
      'Abastece lentamente': 'bwl11_abastece_lentamente',
      'Não realiza a agitação': 'bwl11_nao_agita',
      'Não realiza a drenagem': 'bwl11_nao_solta_agua',
      'Não centrifuga': 'bwl11_nao_centrifuga',
      'Faz barulho excessivo': 'bwl11_barulho_trepidacao',
      'Apresenta vazamento de água': 'bwl11_vazamento',
      'Apresenta código de erro': 'bwl11_codigo_erro',
      'Não completa o ciclo': 'bwl11_nao_completa_ciclo',
      'Outros defeitos': 'bwl11_outros_defeitos',

      'A lavadora não lava': 'bwl11_nao_lava',
      'Resíduo de sabão no dispenser': 'bwl11_residuo_sabao',
      'Água entrando continuamente': 'bwl11_entrando_agua_direto',
      'Aquecimento do painel': 'bwl11_aquecimento_painel',
      'Agita e para durante o ciclo': 'bwl11_agita_e_para',
      'Agitação lenta': 'bwl11_agitacao_lenta',
      'Manchas nas roupas após a lavagem': 'bwl11_manchas_roupas',
    };

    final diagnosticoId = diagnosticos[defeito];

    if (diagnosticoId == null) return null;

    return DiagnosticosBwl11.buscarPorId(diagnosticoId);
  }

  void _configurarDiagnostico() {
    fluxoAtivo = _obterFluxoCompativel();

    if (fluxoAtivo == null) {
      motorDiagnostico = null;
      return;
    }

    motorDiagnostico = MotorDiagnostico(
      fluxo: fluxoAtivo!,
      respostasIniciais: respostasGuiadasPorFluxo[fluxoAtivo!.id],
    );

    respostasGuiadasPorFluxo[fluxoAtivo!.id] = motorDiagnostico!
        .exportarRespostas();
  }

  void _selecionarOpcaoDiagnostico(String opcaoId) {
    final motor = motorDiagnostico;
    final fluxo = fluxoAtivo;
    final pergunta = motor?.perguntaAtual;

    if (motor == null || fluxo == null || pergunta == null) return;

    setState(() {
      motor.responder(pergunta.id, opcaoId);
      respostasGuiadasPorFluxo[fluxo.id] = motor.exportarRespostas();
      reparoPossivel = null;
      pecasController.clear();
    });

    _notificar();
  }

  void _voltarParaEtapa(String perguntaId) {
    final motor = motorDiagnostico;
    final fluxo = fluxoAtivo;
    if (motor == null || fluxo == null) return;

    // Descobre o caminho respondido até agora antes de remover as respostas.
    final caminho = <String>[];
    var idAtual = fluxo.perguntaInicialId;
    final visitadas = <String>{};

    while (!visitadas.contains(idAtual)) {
      visitadas.add(idAtual);
      caminho.add(idAtual);

      final pergunta = fluxo.obterPergunta(idAtual);
      if (pergunta == null) break;

      final resposta = motor.respostas[idAtual];
      if (resposta == null) break;

      OpcaoResposta? opcao;
      for (final item in pergunta.opcoes) {
        if (item.id == resposta.toString()) {
          opcao = item;
          break;
        }
      }

      if (opcao == null ||
          opcao.encerraDiagnostico ||
          opcao.proximaPerguntaId == null) {
        break;
      }

      idAtual = opcao.proximaPerguntaId!;
    }

    final indice = caminho.indexOf(perguntaId);
    if (indice < 0) return;

    setState(() {
      for (final id in caminho.skip(indice)) {
        motor.respostas.remove(id);
      }
      respostasGuiadasPorFluxo[fluxo.id] = motor.exportarRespostas();
      reparoPossivel = null;
      pecasController.clear();
    });

    _notificar();
  }

  void _responder(String chave, bool resposta) {
    setState(() {
      respostas[chave] = resposta;

      // Descarta respostas posteriores que possam deixar
      // de fazer sentido após alterar uma resposta anterior.
      if (chave == 'energia_tomada') {
        respostas.remove('outra_tomada');
        respostas.remove('cabo_energia');
      }

      if (chave == 'outra_tomada') {
        respostas.remove('cabo_energia');
      }

      reparoPossivel = null;
      pecasController.clear();
      etapa = 0;
      _atualizarEtapa();
    });

    _notificar();
  }

  void _atualizarEtapa() {
    if (defeito != 'Máquina não liga') {
      etapa = 0;
      return;
    }

    if (!respostas.containsKey('energia_tomada')) {
      etapa = 0;
    } else if (respostas['energia_tomada'] == false &&
        !respostas.containsKey('outra_tomada')) {
      etapa = 1;
    } else if (respostas['energia_tomada'] == true &&
        !respostas.containsKey('cabo_energia')) {
      etapa = 1;
    } else {
      etapa = 2;
    }
  }

  Widget _campo(
    String titulo,
    TextEditingController controller, {
    String? dica,
    int linhas = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(titulo),
        const SizedBox(height: 7),
        TextField(
          controller: controller,
          maxLines: linhas,
          style: const TextStyle(color: AppCores.textoPrincipal),
          decoration: _decoracao(dica ?? ''),
          onChanged: (_) {
            if (identical(controller, modeloController)) {
              setState(_configurarDiagnostico);
            }
            _notificar();
          },
        ),
      ],
    );
  }

  Widget _label(String texto) {
    return Text(
      texto,
      style: const TextStyle(
        color: AppCores.textoPrincipal,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
    );
  }

  InputDecoration _decoracao(String dica) {
    return InputDecoration(
      hintText: dica,
      hintStyle: const TextStyle(color: AppCores.textoCinza),
      filled: true,
      fillColor: AppCores.superficie,
      contentPadding: const EdgeInsets.all(14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppCores.bordaEscura),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppCores.bordaEscura),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppCores.primaria),
      ),
    );
  }

  Widget _titulo(String texto, String descricao, IconData icone) {
    return Row(
      children: [
        Icon(icone, color: AppCores.primaria, size: 23),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                texto,
                style: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                descricao,
                style: const TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _fotoInicial() {
    Widget imagem;

    if (widget.fotoInicio != null) {
      imagem = Image.memory(
        widget.fotoInicio!,
        width: double.infinity,
        height: 190,
        fit: BoxFit.cover,
      );
    } else if (widget.fotoInicioUrl != null &&
        widget.fotoInicioUrl!.isNotEmpty) {
      imagem = Image.network(
        widget.fotoInicioUrl!,
        width: double.infinity,
        height: 190,
        fit: BoxFit.cover,
      );
    } else {
      imagem = Container(
        height: 150,
        color: AppCores.fundoEscuro,
        child: const Center(
          child: Icon(
            Icons.camera_alt_outlined,
            color: AppCores.textoSecundario,
            size: 42,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Foto inicial do equipamento'),
        const SizedBox(height: 8),
        ClipRRect(borderRadius: BorderRadius.circular(12), child: imagem),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: widget.onCapturarFotoInicio,
                icon: const Icon(Icons.camera_alt),
                label: const Text('Tirar foto'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: widget.onSelecionarFotoInicio,
                icon: const Icon(Icons.photo_library),
                label: const Text('Galeria'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _pergunta({required String titulo, required String chave}) {
    final resposta = respostas[chave];

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.superficie,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: const TextStyle(
              color: AppCores.textoPrincipal,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _botaoResposta(
                  texto: 'Sim',
                  selecionado: resposta == true,
                  onTap: () => _responder(chave, true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _botaoResposta(
                  texto: 'Não',
                  selecionado: resposta == false,
                  onTap: () => _responder(chave, false),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _botaoResposta({
    required String texto,
    required bool selecionado,
    required VoidCallback onTap,
  }) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppCores.textoBranco,
        backgroundColor: selecionado ? AppCores.primaria : AppCores.cardEscuro,
        side: BorderSide(
          color: selecionado ? AppCores.primaria : AppCores.bordaEscura,
        ),
        padding: const EdgeInsets.symmetric(vertical: 13),
      ),
      child: Text(texto),
    );
  }

  Widget _blocoReparo() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.primaria),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Próxima etapa',
            style: TextStyle(
              color: AppCores.textoPrincipal,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Com os testes registrados, é possível realizar o reparo durante esta visita?',
            style: TextStyle(color: AppCores.textoSecundario),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _botaoResposta(
                  texto: 'Sim',
                  selecionado: reparoPossivel == true,
                  onTap: () {
                    setState(() => reparoPossivel = true);
                    _notificar();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _botaoResposta(
                  texto: 'Não',
                  selecionado: reparoPossivel == false,
                  onTap: () {
                    setState(() => reparoPossivel = false);
                    _notificar();
                  },
                ),
              ),
            ],
          ),
          if (reparoPossivel == false) ...[
            const SizedBox(height: 14),
            _campo(
              'Quais peças são necessárias para substituição?',
              pecasController,
              dica: 'Descreva as peças necessárias',
              linhas: 3,
            ),
          ],
        ],
      ),
    );
  }

  Widget _diagnosticoGuiado() {
    final fluxo = fluxoAtivo!;
    final motor = motorDiagnostico!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _titulo(
          'Diagnóstico guiado - ${fluxo.modeloReferencia ?? 'BWL11'}',
          fluxo.titulo,
          Icons.account_tree_outlined,
        ),
        const SizedBox(height: 12),
        PainelDiagnostico(
          fluxo: fluxo,
          perguntaAtual: motor.perguntaAtual,
          respostas: motor.exportarRespostas(),
          onSelecionarOpcao: _selecionarOpcaoDiagnostico,
          onSelecionarEtapa: _voltarParaEtapa,
        ),
        if (motor.diagnosticoConcluido) ...[
          const SizedBox(height: 16),
          _blocoReparo(),
        ],
      ],
    );
  }

  Widget _diagnosticoTradicional() {
    if (defeito != 'Máquina não liga') {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppCores.superficie,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text(
          'O roteiro inteligente deste defeito ainda não está disponível '
          'para este fabricante ou modelo. Por enquanto, registre o defeito reclamado.',
          style: TextStyle(color: AppCores.textoSecundario),
        ),
      );
    }

    final energiaRespondida = respostas.containsKey('energia_tomada');
    final energia = respostas['energia_tomada'];

    final outraTomadaRespondida = respostas.containsKey('outra_tomada');
    final caboRespondido = respostas.containsKey('cabo_energia');

    final diagnosticoBasicoConcluido =
        energiaRespondida &&
        ((energia == false && outraTomadaRespondida) ||
            (energia == true && caboRespondido));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _titulo(
          'Investigação do defeito',
          'Responda aos testes para avançar no diagnóstico.',
          Icons.account_tree_outlined,
        ),
        const SizedBox(height: 8),
        _pergunta(
          titulo: '1. Existe energia elétrica na tomada?',
          chave: 'energia_tomada',
        ),
        if (energiaRespondida && energia == false)
          _pergunta(
            titulo: '2.1. Testou a máquina em outra tomada?',
            chave: 'outra_tomada',
          ),
        if (energiaRespondida && energia == true)
          _pergunta(
            titulo: '2.2. O cabo de alimentação está funcionando normalmente?',
            chave: 'cabo_energia',
          ),
        if (diagnosticoBasicoConcluido) ...[
          const SizedBox(height: 14),
          _blocoReparo(),
        ],
      ],
    );
  }

  Widget _diagnostico() {
    if (fluxoAtivo != null && motorDiagnostico != null) {
      return _diagnosticoGuiado();
    }

    return _diagnosticoTradicional();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _titulo(
            'Laudo técnico - Máquina de lavar',
            'Identificação e diagnóstico do equipamento.',
            Icons.local_laundry_service_outlined,
          ),
          const SizedBox(height: 22),

          _label('Fabricante *'),
          const SizedBox(height: 7),
          DropdownButtonFormField<String>(
            value: marca,
            dropdownColor: AppCores.superficie,
            style: const TextStyle(color: AppCores.textoPrincipal),
            decoration: _decoracao('Selecione o fabricante'),
            items: marcas.map((item) {
              return DropdownMenuItem(value: item, child: Text(item));
            }).toList(),
            onChanged: (valor) {
              setState(() {
                marca = valor;
                if (valor != 'Outra marca') {
                  outraMarcaController.clear();
                }
                _configurarDiagnostico();
              });
              _notificar();
            },
          ),

          if (marca == 'Outra marca') ...[
            const SizedBox(height: 14),
            _campo('Informe o fabricante', outraMarcaController),
          ],

          const SizedBox(height: 16),
          _campo('Modelo *', modeloController, dica: 'Modelo da máquina'),

          const SizedBox(height: 16),
          _campo(
            'Número de série (opcional)',
            serieController,
            dica: 'Número de série',
          ),

          const SizedBox(height: 20),
          _fotoInicial(),

          const SizedBox(height: 28),
          _titulo(
            'Defeito reclamado',
            'Selecione o problema informado pelo cliente.',
            Icons.report_problem_outlined,
          ),
          const SizedBox(height: 12),

          ...defeitos.map((item) {
            final selecionado = defeito == item;

            return RadioListTile<String>(
              value: item,
              groupValue: defeito,
              activeColor: AppCores.primaria,
              contentPadding: EdgeInsets.zero,
              title: Text(
                item,
                style: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 13,
                ),
              ),
              onChanged: (valor) {
                setState(() {
                  defeito = valor;
                  respostas.clear();
                  reparoPossivel = null;
                  pecasController.clear();
                  _configurarDiagnostico();
                });
                _notificar();
              },
            );
          }),

          if (defeito == 'Outros defeitos') ...[
            const SizedBox(height: 8),
            _campo(
              'Descreva o defeito reclamado',
              outroDefeitoController,
              dica: 'Explique o problema informado pelo cliente',
              linhas: 3,
            ),
          ],

          if (defeito != null) ...[const SizedBox(height: 24), _diagnostico()],
        ],
      ),
    );
  }
}
