import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:signature/signature.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../compartilhado/tema_cores.dart';

import '../../controle/services/execucao_os_service.dart';
import '../../controle/services/execucao_formulario_service.dart';

import '../../dados/servicos/execucao_local_service.dart';

import '../widgets/card_assinaturas.dart';
import '../widgets/card_defeito.dart';
import '../widgets/card_fotos.dart';
import '../widgets/card_observacao_final.dart';
import '../widgets/card_solicitacao.dart';
import '../widgets/card_solucao.dart';
import '../widgets/card_status.dart';

import '../widgets/checklist/maquina_lavar_top_load.dart';
import '../widgets/checklist/checklist_tradicional.dart';

import '../../controle/services/cronometro_atendimento_service.dart';
import '../widgets/cronometro_atendimento_card.dart';

class TelaExecucaoOS extends StatefulWidget {
  final Map<String, dynamic> ordemServico;
  final String execucaoId;
  final String modeloChecklist;

  const TelaExecucaoOS({
    super.key,
    required this.ordemServico,
    required this.execucaoId,
    required this.modeloChecklist,
  });

  @override
  State<TelaExecucaoOS> createState() => _TelaExecucaoOSState();
}

class _TelaExecucaoOSState extends State<TelaExecucaoOS>
    with WidgetsBindingObserver {
  static const String modeloTradicional = 'tradicional';
  static const String modeloInteligente = 'inteligente';

  final execucaoService = ExecucaoOSService();
  final formularioService = ExecucaoFormularioService();
  final localService = ExecucaoLocalService();

  final picker = ImagePicker();
  final supabase = Supabase.instance.client;

  late final CronometroAtendimentoService cronometroAtendimento;

  Timer? timer;
  Timer? debounceSalvamento;

  int segundos = 0;

  bool carregando = false;
  bool inicializando = true;
  bool restaurando = false;

  final solicitacaoController = TextEditingController();
  final defeitoController = TextEditingController();
  final solucaoController = TextEditingController();
  final observacaoFinalController = TextEditingController();

  bool reparoEfetuado = false;
  String statusFinal = 'concluido';

  Uint8List? fotoInicio;
  Uint8List? fotoFim;

  String? fotoInicioUrl;
  String? fotoFimUrl;

  String fotoInicioExt = 'jpg';
  String fotoFimExt = 'jpg';

  final assinaturaClienteController = SignatureController(
    penStrokeWidth: 3,
    penColor: Colors.white,
  );

  final assinaturaTecnicoController = SignatureController(
    penStrokeWidth: 3,
    penColor: Colors.white,
  );

  // =========================================================
  // MODELO DE CHECKLIST
  // =========================================================

  late String modeloChecklistAtual;

  // Dados exclusivos do checklist tradicional.
  List<Map<String, dynamic>> checklistItens = [
    {'titulo': 'Reparo executado', 'checked': false},
    {'titulo': 'Segurado acompanhou serviços', 'checked': false},
    {
      'titulo':
          'Todas as informações foram passadas ao segurado e ele está de acordo',
      'checked': false,
    },
  ];

  // Dados exclusivos do checklist inteligente.
  Map<String, dynamic> dadosTecnicos = {};

  String get chaveArmazenamentoWeb => 'basetec_execucao_${widget.execucaoId}';

  bool get checklistTradicionalAtivo =>
      modeloChecklistAtual == modeloTradicional;

  bool get checklistInteligenteAtivo =>
      modeloChecklistAtual == modeloInteligente;

  // =========================================================
  // INICIALIZAÇÃO
  // =========================================================

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    modeloChecklistAtual = widget.modeloChecklist;

    if (modeloChecklistAtual != modeloTradicional &&
        modeloChecklistAtual != modeloInteligente) {
      modeloChecklistAtual = modeloInteligente;
    }

    cronometroAtendimento = CronometroAtendimentoService(
      execucaoId: widget.execucaoId,
      ordemServico: widget.ordemServico,
    );

    solicitacaoController.addListener(agendarSalvamento);
    defeitoController.addListener(agendarSalvamento);
    solucaoController.addListener(agendarSalvamento);
    observacaoFinalController.addListener(agendarSalvamento);

    assinaturaClienteController.addListener(agendarSalvamento);
    assinaturaTecnicoController.addListener(agendarSalvamento);

    inicializarExecucao();
  }

  // =========================================================
  // CARREGAR DADOS LOCAIS E MIGRAR DADOS ANTIGOS DO CHROME
  // =========================================================

  Future<Map<String, dynamic>?> carregarDadosLocais() async {
    final dadosExistentes = await localService.carregar(widget.execucaoId);

    if (dadosExistentes != null) {
      return Map<String, dynamic>.from(dadosExistentes);
    }

    if (!kIsWeb) return null;

    final preferencias = await SharedPreferences.getInstance();

    final jsonSalvo = preferencias.getString(chaveArmazenamentoWeb);

    if (jsonSalvo == null || jsonSalvo.isEmpty) {
      return null;
    }

    final resultado = jsonDecode(jsonSalvo);

    if (resultado is! Map) {
      return null;
    }

    final dados = Map<String, dynamic>.from(resultado);

    final fotoInicioBase64 = dados['foto_inicio_base64']?.toString();

    final fotoFimBase64 = dados['foto_fim_base64']?.toString();

    if (fotoInicioBase64 != null && fotoInicioBase64.isNotEmpty) {
      await localService.salvarMidia(
        execucaoId: widget.execucaoId,
        nomeArquivo: 'foto_inicio.${dados['foto_inicio_ext'] ?? 'jpg'}',
        bytes: base64Decode(fotoInicioBase64),
      );
    }

    if (fotoFimBase64 != null && fotoFimBase64.isNotEmpty) {
      await localService.salvarMidia(
        execucaoId: widget.execucaoId,
        nomeArquivo: 'foto_fim.${dados['foto_fim_ext'] ?? 'jpg'}',
        bytes: base64Decode(fotoFimBase64),
      );
    }

    dados.remove('foto_inicio_base64');
    dados.remove('foto_fim_base64');

    dados['execucao_id'] = widget.execucaoId;
    dados['ordem_servico_id'] ??= widget.ordemServico['id'];

    await localService.salvar(execucaoId: widget.execucaoId, dados: dados);

    await preferencias.remove(chaveArmazenamentoWeb);

    debugPrint('Rascunho antigo do Chrome migrado para Sembast.');

    return dados;
  }

  // =========================================================
  // INICIALIZAR EXECUÇÃO
  // =========================================================

  Future<void> inicializarExecucao() async {
    try {
      restaurando = true;

      final dados = await carregarDadosLocais();

      if (dados != null) {
        // Recupera o modelo anteriormente salvo.
        final modeloSalvo = dados['modelo_checklist']?.toString();

        if (modeloSalvo == modeloTradicional ||
            modeloSalvo == modeloInteligente) {
          modeloChecklistAtual = modeloSalvo!;
        }

        solicitacaoController.text = dados['solicitacao']?.toString() ?? '';

        defeitoController.text = dados['defeito']?.toString() ?? '';

        solucaoController.text = dados['solucao']?.toString() ?? '';

        observacaoFinalController.text =
            dados['observacao_final']?.toString() ?? '';

        reparoEfetuado = dados['reparo_efetuado'] == true;

        statusFinal = dados['status_final']?.toString() ?? 'concluido';

        segundos = (dados['segundos'] as num?)?.toInt() ?? 0;

        // Restaura somente os dados do modelo selecionado.
        if (checklistTradicionalAtivo) {
          final checklistSalvo = dados['checklist'];

          if (checklistSalvo is List) {
            checklistItens = checklistSalvo
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList();
          }

          dadosTecnicos = {};
        } else {
          checklistItens = [];

          final dadosTecnicosSalvos = dados['dados_tecnicos'];

          if (dadosTecnicosSalvos is Map) {
            dadosTecnicos = Map<String, dynamic>.from(dadosTecnicosSalvos);
          } else {
            dadosTecnicos = {};
          }
        }

        // Restaura assinaturas.
        formularioService.restaurarAssinatura(
          assinaturaClienteController,
          dados['assinatura_cliente'],
        );

        formularioService.restaurarAssinatura(
          assinaturaTecnicoController,
          dados['assinatura_tecnico'],
        );

        // Restaura fotos.
        fotoInicioExt = dados['foto_inicio_ext']?.toString() ?? 'jpg';

        fotoFimExt = dados['foto_fim_ext']?.toString() ?? 'jpg';

        fotoInicio = await localService.carregarMidia(
          execucaoId: widget.execucaoId,
          nomeArquivo: 'foto_inicio.$fotoInicioExt',
        );

        fotoFim = await localService.carregarMidia(
          execucaoId: widget.execucaoId,
          nomeArquivo: 'foto_fim.$fotoFimExt',
        );

        fotoInicioUrl = dados['foto_inicio_url']?.toString();
        fotoFimUrl = dados['foto_fim_url']?.toString();
      } else {
        // Primeira abertura da execução.
        if (checklistTradicionalAtivo) {
          dadosTecnicos = {};
        } else {
          checklistItens = [];
          dadosTecnicos = {};
        }

        await localService.salvar(
          execucaoId: widget.execucaoId,
          dados: {
            'execucao_id': widget.execucaoId,
            'ordem_servico_id': widget.ordemServico['id'],
            'modelo_checklist': modeloChecklistAtual,
            'checklist': checklistTradicionalAtivo ? checklistItens : [],
            'dados_tecnicos': checklistInteligenteAtivo ? dadosTecnicos : {},
          },
        );
      }
    } catch (e, stackTrace) {
      debugPrint('Erro ao restaurar execução local: $e');
      debugPrint('$stackTrace');
    } finally {
      restaurando = false;

      if (mounted) {
        setState(() {
          inicializando = false;
        });
      }

      iniciarTimer();
    }
  }

  // =========================================================
  // CRONÔMETRO
  // =========================================================

  void iniciarTimer() {
    timer?.cancel();

    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || inicializando) return;

      setState(() {
        segundos++;
      });

      agendarSalvamento();
    });
  }

  // =========================================================
  // SALVAMENTO AUTOMÁTICO LOCAL
  // =========================================================

  void agendarSalvamento() {
    if (restaurando || inicializando || carregando) return;

    debounceSalvamento?.cancel();

    debounceSalvamento = Timer(const Duration(milliseconds: 600), () {
      salvarLocalmente();
    });
  }

  Future<void> salvarLocalmente() async {
    if (restaurando || inicializando) return;

    try {
      final dados = formularioService.prepararDados(
        execucaoId: widget.execucaoId,
        ordemServicoId: widget.ordemServico['id'],
        solicitacaoController: solicitacaoController,
        defeitoController: defeitoController,
        solucaoController: solucaoController,
        observacaoFinalController: observacaoFinalController,
        reparoEfetuado: reparoEfetuado,
        statusFinal: statusFinal,
        segundos: segundos,
        checklist: checklistTradicionalAtivo
            ? checklistItens
            : <Map<String, dynamic>>[],
        assinaturaClienteController: assinaturaClienteController,
        assinaturaTecnicoController: assinaturaTecnicoController,
        fotoInicioUrl: fotoInicioUrl,
        fotoFimUrl: fotoFimUrl,
        fotoInicioExt: fotoInicioExt,
        fotoFimExt: fotoFimExt,
      );

      // Mantém o modelo escolhido no armazenamento local.
      dados['modelo_checklist'] = modeloChecklistAtual;

      // Persiste somente o checklist selecionado.
      dados['checklist'] = checklistTradicionalAtivo ? checklistItens : [];

      dados['dados_tecnicos'] = checklistInteligenteAtivo ? dadosTecnicos : {};

      await localService.salvar(execucaoId: widget.execucaoId, dados: dados);

      debugPrint('Execução salva localmente no Sembast.');
    } catch (e) {
      debugPrint('Erro ao salvar execução localmente: $e');
    }
  }

  // =========================================================
  // ALTERAÇÃO DO CHECKLIST INTELIGENTE
  // =========================================================

  void atualizarDadosTecnicos(Map<String, dynamic> dados) {
    if (!checklistInteligenteAtivo) return;

    dadosTecnicos = Map<String, dynamic>.from(dados);

    // Apenas salvamento local.
    agendarSalvamento();
  }

  // =========================================================
  // ALTERAÇÃO DO CHECKLIST TRADICIONAL
  // =========================================================

  void atualizarChecklistTradicional(List<Map<String, dynamic>> novosItens) {
    if (!checklistTradicionalAtivo) return;

    setState(() {
      checklistItens = novosItens;
    });

    agendarSalvamento();
  }

  // =========================================================
  // CICLO DE VIDA
  // =========================================================

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      debounceSalvamento?.cancel();
      salvarLocalmente();
    }
  }

  // =========================================================
  // FOTOS
  // =========================================================

  Future<void> capturarFotoInicio() async {
    await adicionarFoto(tipo: 'inicio', origem: ImageSource.camera);
  }

  Future<void> capturarFotoFim() async {
    await adicionarFoto(tipo: 'fim', origem: ImageSource.camera);
  }

  Future<void> selecionarFotoInicio() async {
    await adicionarFoto(tipo: 'inicio', origem: ImageSource.gallery);
  }

  Future<void> selecionarFotoFim() async {
    await adicionarFoto(tipo: 'fim', origem: ImageSource.gallery);
  }

  String obterExtensao(XFile imagem) {
    final nome = imagem.name;
    final indice = nome.lastIndexOf('.');

    if (indice < 0) return 'jpg';

    final extensao = nome.substring(indice + 1).toLowerCase();

    if (['jpg', 'jpeg', 'png', 'webp'].contains(extensao)) {
      return extensao;
    }

    return 'jpg';
  }

  Future<void> adicionarFoto({
    required String tipo,
    required ImageSource origem,
  }) async {
    try {
      final imagem = await picker.pickImage(
        source: origem,
        imageQuality: 70,
        maxWidth: 1600,
        maxHeight: 1600,
      );

      if (imagem == null) return;

      final bytes = await imagem.readAsBytes();
      final extensao = obterExtensao(imagem);

      await localService.salvarMidia(
        execucaoId: widget.execucaoId,
        nomeArquivo: tipo == 'inicio'
            ? 'foto_inicio.$extensao'
            : 'foto_fim.$extensao',
        bytes: bytes,
      );

      if (!mounted) return;

      setState(() {
        if (tipo == 'inicio') {
          fotoInicio = bytes;
          fotoInicioExt = extensao;
          fotoInicioUrl = null;
        } else {
          fotoFim = bytes;
          fotoFimExt = extensao;
          fotoFimUrl = null;
        }
      });

      await salvarLocalmente();

      debugPrint('Foto $tipo salva localmente no Sembast.');
    } catch (e) {
      mostrarErro('Erro ao adicionar foto: $e');
    }
  }

  // =========================================================
  // ENVIO DAS FOTOS AO SUPABASE
  // =========================================================

  Future<void> salvarFotoSupabase({
    required Uint8List? bytes,
    required String tipo,
    required String extensao,
  }) async {
    if (bytes == null || bytes.isEmpty) return;

    final path = 'execucoes/${widget.execucaoId}_$tipo.$extensao';

    await supabase.storage
        .from('execucoes-os')
        .uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: true),
        );

    final url = supabase.storage.from('execucoes-os').getPublicUrl(path);

    final coluna = tipo == 'inicio' ? 'foto_inicio' : 'foto_fim';

    await supabase
        .from('execucoes_os')
        .update({coluna: url})
        .eq('id', widget.execucaoId);

    if (!mounted) return;

    setState(() {
      if (tipo == 'inicio') {
        fotoInicioUrl = url;
      } else {
        fotoFimUrl = url;
      }
    });

    await salvarLocalmente();
  }

  // =========================================================
  // SALVAR EXECUÇÃO NO SUPABASE
  // =========================================================

  Future<void> salvarExecucao() async {
    await execucaoService.salvarExecucaoCompleta(
      execucaoId: widget.execucaoId,
      solicitacao: solicitacaoController.text.trim(),
      defeito: defeitoController.text.trim(),
      solucao: solucaoController.text.trim(),
      observacaoFinal: observacaoFinalController.text.trim(),
      statusFinal: statusFinal,
      reparoEfetuado: reparoEfetuado,

      // Modelo selecionado pelo técnico.
      modeloChecklist: modeloChecklistAtual,

      // Envia somente o checklist tradicional.
      checklist: checklistTradicionalAtivo ? checklistItens : null,

      // Envia somente o checklist inteligente.
      dadosTecnicos: checklistInteligenteAtivo ? dadosTecnicos : null,
    );
  }

  // =========================================================
  // ENVIO DAS ASSINATURAS AO SUPABASE
  // =========================================================

  Future<void> salvarAssinatura({
    required SignatureController controller,
    required String nome,
    required String coluna,
  }) async {
    final bytes = await controller.toPngBytes();

    if (bytes == null || bytes.isEmpty) {
      throw Exception('Assinatura $nome vazia.');
    }

    final path = 'assinaturas/${widget.execucaoId}_$nome.png';

    await supabase.storage
        .from('execucoes-os')
        .uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: true),
        );

    final url = supabase.storage.from('execucoes-os').getPublicUrl(path);

    await supabase
        .from('execucoes_os')
        .update({coluna: url})
        .eq('id', widget.execucaoId);
  }

  // =========================================================
  // FINALIZAR EXECUÇÃO
  // =========================================================

  Future<void> finalizarExecucao() async {
    if (carregando) return;

    try {
      setState(() {
        carregando = true;
      });

      debounceSalvamento?.cancel();

      // Garante que os dados estejam salvos localmente.
      await salvarLocalmente();

      // Envia os dados da execução e somente o checklist escolhido.
      await salvarExecucao();

      // Envia fotos.
      await salvarFotoSupabase(
        bytes: fotoInicio,
        tipo: 'inicio',
        extensao: fotoInicioExt,
      );

      await salvarFotoSupabase(
        bytes: fotoFim,
        tipo: 'fim',
        extensao: fotoFimExt,
      );

      // Envia assinaturas.
      await salvarAssinatura(
        controller: assinaturaClienteController,
        nome: 'cliente',
        coluna: 'assinatura_cliente_url',
      );

      await salvarAssinatura(
        controller: assinaturaTecnicoController,
        nome: 'tecnico',
        coluna: 'assinatura_tecnico_url',
      );

      // Finaliza a execução.
      await execucaoService.finalizarExecucao(
        execucaoId: widget.execucaoId,
        ordemServicoId: widget.ordemServico['id'],
        duracaoSegundos: segundos,
        statusFinal: statusFinal,
      );
      
      timer?.cancel();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Execução finalizada com sucesso')),
      );
      await cronometroAtendimento.finalizar();
      Navigator.pop(context);
    } catch (e) {
      mostrarErro('Erro ao finalizar execução: $e');
    } finally {
      if (mounted) {
        setState(() {
          carregando = false;
        });
      }
    }
  }

  // =========================================================
  // ERROS
  // =========================================================

  void mostrarErro(String erro) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(erro)));
  }

  // =========================================================
  // INTERFACE
  // =========================================================

  @override
  Widget build(BuildContext context) {
    final os = widget.ordemServico;

    if (inicializando) {
      return Scaffold(
        backgroundColor: AppCores.fundoEscuro,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.cardEscuro,
        title: Text(
          'Execução OS ${os['numero_os'] ?? ''}',
          style: const TextStyle(color: AppCores.textoBranco),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            CronometroAtendimentoCard(
  service: cronometroAtendimento,
),

const SizedBox(height: 20),
            if (checklistTradicionalAtivo) ...[
              CardSolicitacao(solicitacaoController: solicitacaoController),

              const SizedBox(height: 20),

              CardDefeito(controller: defeitoController),

              const SizedBox(height: 20),

              CardSolucao(controller: solucaoController),

              const SizedBox(height: 20),

              CardObservacaoFinal(controller: observacaoFinalController),

              const SizedBox(height: 20),

              CardFotos(
                fotoInicio: fotoInicio,
                fotoFim: fotoFim,
                fotoInicioUrl: fotoInicioUrl,
                fotoFimUrl: fotoFimUrl,
                onCapturarFotoInicio: capturarFotoInicio,
                onCapturarFotoFim: capturarFotoFim,
                onSelecionarFotoInicio: selecionarFotoInicio,
                onSelecionarFotoFim: selecionarFotoFim,
              ),

              const SizedBox(height: 20),

              CardStatus(
                reparoEfetuado: reparoEfetuado,
                statusFinal: statusFinal,
                onReparoAlterado: (value) {
                  setState(() {
                    reparoEfetuado = value;
                  });
                  agendarSalvamento();
                },
                onStatusAlterado: (value) {
                  setState(() {
                    statusFinal = value;
                  });
                  agendarSalvamento();
                },
              ),

              const SizedBox(height: 20),

              ChecklistTradicional(
                itens: checklistItens,
                onChanged: atualizarChecklistTradicional,
              ),
            ],

            if (checklistInteligenteAtivo) ...[
              ChecklistMaquinaLavarTopLoad(
                dadosIniciais: dadosTecnicos,
                onChanged: atualizarDadosTecnicos,
                fotoInicio: fotoInicio,
                fotoInicioUrl: fotoInicioUrl,
                onCapturarFotoInicio: capturarFotoInicio,
                onSelecionarFotoInicio: selecionarFotoInicio,
              ),

              const SizedBox(height: 20),

              CardObservacaoFinal(controller: observacaoFinalController),

              const SizedBox(height: 20),

              CardFotos(
                fotoInicio: fotoInicio,
                fotoFim: fotoFim,
                fotoInicioUrl: fotoInicioUrl,
                fotoFimUrl: fotoFimUrl,
                onCapturarFotoInicio: capturarFotoInicio,
                onCapturarFotoFim: capturarFotoFim,
                onSelecionarFotoInicio: selecionarFotoInicio,
                onSelecionarFotoFim: selecionarFotoFim,
                exibirFotoInicial: false,
              ),

              const SizedBox(height: 20),

              CardStatus(
                reparoEfetuado: reparoEfetuado,
                statusFinal: statusFinal,
                onReparoAlterado: (value) {
                  setState(() {
                    reparoEfetuado = value;
                  });
                  agendarSalvamento();
                },
                onStatusAlterado: (value) {
                  setState(() {
                    statusFinal = value;
                  });
                  agendarSalvamento();
                },
              ),
            ],

            const SizedBox(height: 20),

            CardAssinaturas(
              assinaturaClienteController: assinaturaClienteController,
              assinaturaTecnicoController: assinaturaTecnicoController,
              onLimparCliente: () {
                assinaturaClienteController.clear();
                agendarSalvamento();
              },
              onLimparTecnico: () {
                assinaturaTecnicoController.clear();
                agendarSalvamento();
              },
            ),

            const SizedBox(height: 20),

            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppCores.concluido,
                minimumSize: const Size(double.infinity, 50),
              ),
              onPressed: carregando ? null : finalizarExecucao,
              icon: carregando
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_circle, color: AppCores.textoBranco),
              label: Text(
                carregando ? 'Finalizando...' : 'Finalizar Execução',
                style: const TextStyle(color: AppCores.textoBranco),
              ),
            ),

            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  // =========================================================
  // DESCARTE
  // =========================================================

  @override
  void dispose() {
    debounceSalvamento?.cancel();
    timer?.cancel();

    WidgetsBinding.instance.removeObserver(this);

    solicitacaoController.removeListener(agendarSalvamento);
    defeitoController.removeListener(agendarSalvamento);
    solucaoController.removeListener(agendarSalvamento);
    observacaoFinalController.removeListener(agendarSalvamento);

    assinaturaClienteController.removeListener(agendarSalvamento);
    assinaturaTecnicoController.removeListener(agendarSalvamento);

    solicitacaoController.dispose();
    defeitoController.dispose();
    solucaoController.dispose();
    observacaoFinalController.dispose();

    assinaturaClienteController.dispose();
    assinaturaTecnicoController.dispose();
    cronometroAtendimento.dispose();

    super.dispose();
  }
}
