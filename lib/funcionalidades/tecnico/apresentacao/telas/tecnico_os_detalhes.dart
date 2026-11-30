import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:uuid/uuid.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../compartilhado/regras/regras_os.dart';
import '../../../../compartilhado/tema_cores.dart';

import '../../../execucao_os/apresentacao/telas/tela_execucao_os.dart';
import '../../../execucao_os/dados/servicos/execucao_local_service.dart';
import '../../../cliente_ausente/apresentacao/telas/tela_cliente_ausente.dart';
import '../../../rota/servicos/rastreamento_deslocamento_service.dart';

import '../telas/tela_selecao_checklist.dart';

class TecnicoOSDetalhes extends StatelessWidget {
  final Map<String, dynamic> os;

  const TecnicoOSDetalhes({super.key, required this.os});

  // =====================================================
  // ABRIR EXECUÇÃO COM MODELO DE CHECKLIST
  // =====================================================

  Future<void> _abrirExecucao(BuildContext context, String execucaoId) async {
    try {
      final localService = ExecucaoLocalService();

      final dadosLocaisBrutos = await localService.carregar(execucaoId);

      final Map<String, dynamic> dadosLocais = dadosLocaisBrutos == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(dadosLocaisBrutos);

      String? modeloChecklist = dadosLocais['modelo_checklist']?.toString();

      if (modeloChecklist != 'tradicional' &&
          modeloChecklist != 'inteligente') {
        if (!context.mounted) return;

        modeloChecklist = await Navigator.push<String>(
          context,
          MaterialPageRoute(builder: (_) => const TelaSelecaoChecklist()),
        );
      }

      if (modeloChecklist == null || !context.mounted) return;

      if (modeloChecklist != 'tradicional' &&
          modeloChecklist != 'inteligente') {
        throw Exception('Modelo de checklist inválido.');
      }

      dadosLocais['modelo_checklist'] = modeloChecklist;

      await localService.salvar(execucaoId: execucaoId, dados: dadosLocais);

      if (!context.mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TelaExecucaoOS(
            ordemServico: os,
            execucaoId: execucaoId,
            modeloChecklist: modeloChecklist!,
          ),
        ),
      );
    } catch (e, stack) {
      debugPrint('ERRO AO ABRIR EXECUÇÃO: $e');
      debugPrint(stack.toString());

      if (!context.mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erro ao abrir execução: $e')));
    }
  }

  // =====================================================
  // ESCOLHER APLICATIVO DE NAVEGAÇÃO
  // =====================================================

  Future<String?> _selecionarAplicativo(BuildContext context) async {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppCores.cardEscuro,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Escolha o aplicativo de navegação',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                ListTile(
                  leading: const Icon(Icons.map, color: AppCores.primaria),
                  title: const Text(
                    'Google Maps',
                    style: TextStyle(color: AppCores.textoBranco),
                  ),
                  onTap: () {
                    Navigator.pop(context, 'google');
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.navigation,
                    color: AppCores.primaria,
                  ),
                  title: const Text(
                    'Waze',
                    style: TextStyle(color: AppCores.textoBranco),
                  ),
                  onTap: () {
                    Navigator.pop(context, 'waze');
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // =====================================================
  // OBTER LOCALIZAÇÃO GPS
  // =====================================================

  Future<Position> _obterLocalizacaoGPS() async {
    final servicoAtivo = await Geolocator.isLocationServiceEnabled();

    if (!servicoAtivo) {
      throw Exception(
        'O GPS está desativado. Ative a localização do dispositivo.',
      );
    }

    LocationPermission permissao = await Geolocator.checkPermission();

    if (permissao == LocationPermission.denied) {
      permissao = await Geolocator.requestPermission();
    }

    if (permissao == LocationPermission.denied) {
      throw Exception('Permissão de localização negada.');
    }

    if (permissao == LocationPermission.deniedForever) {
      throw Exception(
        'A permissão de localização está bloqueada. '
        'Libere o acesso nas configurações do dispositivo.',
      );
    }

    const precisaoMaxima = 100.0;

    Position? melhorPosicao;

    // -----------------------------------------------------
    // 1. PRIMEIRA TENTATIVA
    // -----------------------------------------------------

    try {
      final posicao = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 15),
        ),
      );

      if (posicao.latitude != 0 || posicao.longitude != 0) {
        melhorPosicao = posicao;

        debugPrint('GPS PRIMEIRA LEITURA: ${posicao.accuracy} metros');

        if (posicao.accuracy <= precisaoMaxima) {
          return posicao;
        }
      }
    } catch (e) {
      debugPrint('PRIMEIRA LEITURA GPS: $e');
    }

    // -----------------------------------------------------
    // 2. AGUARDAR UMA POSIÇÃO MAIS PRECISA
    // -----------------------------------------------------

    final resultado = Completer<Position>();

    StreamSubscription<Position>? assinatura;

    final temporizador = Timer(const Duration(seconds: 20), () {
      if (!resultado.isCompleted) {
        if (melhorPosicao != null) {
          resultado.complete(melhorPosicao);
        } else {
          resultado.completeError(
            Exception(
              'O GPS não conseguiu uma localização. '
              'Verifique o sinal GPS e tente novamente.',
            ),
          );
        }
      }
    });

    try {
      assinatura =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.best,
              distanceFilter: 0,
            ),
          ).listen(
            (posicao) {
              if (posicao.latitude == 0 && posicao.longitude == 0) {
                return;
              }

              debugPrint('NOVA LEITURA GPS: ${posicao.accuracy} metros');

              if (melhorPosicao == null ||
                  posicao.accuracy < melhorPosicao!.accuracy) {
                melhorPosicao = posicao;
              }

              if (posicao.accuracy <= precisaoMaxima &&
                  !resultado.isCompleted) {
                resultado.complete(posicao);
              }
            },
            onError: (erro) {
              if (!resultado.isCompleted) {
                resultado.completeError(
                  Exception('Erro ao obter localização GPS: $erro'),
                );
              }
            },
          );

      return await resultado.future;
    } finally {
      temporizador.cancel();
      await assinatura?.cancel();
    }
  }

  // =====================================================
  // ABRIR MAPA E INICIAR RASTREAMENTO GPS
  // =====================================================

  Future<void> _abrirMapa(BuildContext context, String endereco) async {
    final aplicativo = await _selecionarAplicativo(context);

    if (aplicativo == null || !context.mounted) return;

    final rastreamento = RastreamentoDeslocamentoService.instancia;

    String? deslocamentoId;
    bool rastreamentoIniciado = false;
    bool osAnteriorRedefinida = false;

    try {
      final idOS = os['id'];

      if (idOS == null) {
        throw Exception('ID da OS não encontrado.');
      }

      final ordemServicoId = (idOS as num).toInt();

      // -------------------------------------------------
      // 1. PREPARAR PERMISSÕES GPS
      // -------------------------------------------------

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Preparando rastreamento GPS...')),
      );

      await rastreamento.prepararPermissoes();

      // -------------------------------------------------
      // 2. OBTER POSIÇÃO INICIAL
      // -------------------------------------------------

      final posicao = await _obterLocalizacaoGPS();

      final latitude = posicao.latitude;
      final longitude = posicao.longitude;

      debugPrint('GPS DO TÉCNICO');
      debugPrint('Latitude: $latitude');
      debugPrint('Longitude: $longitude');
      debugPrint('Precisão: ${posicao.accuracy} metros');

      if (!context.mounted) return;

      // -------------------------------------------------
      // 3. IDENTIFICAR E FINALIZAR OS ANTERIOR
      // -------------------------------------------------

      final Map<String, dynamic>? estadoAnterior = await rastreamento
          .obterEstadoAtual();

      if (!context.mounted) return;

      final idOSAnteriorValor = estadoAnterior?['os_id'];

      final int? idOSAnterior = idOSAnteriorValor is num
          ? idOSAnteriorValor.toInt()
          : int.tryParse(idOSAnteriorValor?.toString() ?? '');

      if (idOSAnterior != null && idOSAnterior != ordemServicoId) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Finalizando trecho GPS anterior...')),
        );

        final usuario = Supabase.instance.client.auth.currentUser;

        if (usuario == null) {
          throw Exception(
            'Usuário não autenticado para finalizar o deslocamento anterior.',
          );
        }

        final tecnico = await Supabase.instance.client
            .from('tecnicos')
            .select('id')
            .eq('user_id', usuario.id)
            .single();

        if (!context.mounted) return;

        final tecnicoId = tecnico['id'].toString();

        await rastreamento.finalizarParaOS(
          osId: idOSAnterior,
          tecnicoId: tecnicoId,
        );

        if (!context.mounted) return;

        osAnteriorRedefinida = true;

        debugPrint('TRECHO GPS ANTERIOR FINALIZADO. OS: $idOSAnterior');
      }

      // -------------------------------------------------
      // 4. INICIAR NOVO DESLOCAMENTO E REGISTRAR GPS
      // -------------------------------------------------

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Registrando deslocamento e recalculando rota...'),
        ),
      );

      final resposta = await Supabase.instance.client.rpc(
        'iniciar_deslocamento_os_com_gps',
        params: {
          'p_os_id': ordemServicoId,
          'p_latitude': latitude,
          'p_longitude': longitude,
        },
      );

      if (resposta is! Map) {
        throw Exception('Resposta inválida ao iniciar deslocamento.');
      }

      final resultado = Map<String, dynamic>.from(resposta);

      if (resultado['sucesso'] != true) {
        throw Exception('O Supabase não confirmou o início do deslocamento.');
      }

      deslocamentoId = resultado['deslocamento_id']?.toString();

      if (deslocamentoId == null ||
          deslocamentoId.isEmpty ||
          deslocamentoId == 'null') {
        throw Exception('Não foi possível obter o ID do registro GPS.');
      }

      // -------------------------------------------------
      // 5. INICIAR RASTREAMENTO CONTÍNUO
      // -------------------------------------------------

      await rastreamento.iniciar(
        deslocamentoId: deslocamentoId,
        osId: ordemServicoId,
        posicaoInicial: posicao,
      );

      rastreamentoIniciado = true;

      debugPrint('RASTREAMENTO GPS INICIADO');
      debugPrint('OS: $ordemServicoId');
      debugPrint('ID DESLOCAMENTO: $deslocamentoId');

      // -------------------------------------------------
      // 6. PREPARAR ENDEREÇO DO DESTINO
      // -------------------------------------------------

      final query = Uri.encodeComponent(endereco);

      final url = aplicativo == 'waze'
          ? Uri.parse('https://waze.com/ul?q=$query&navigate=yes')
          : Uri.parse(
              'https://www.google.com/maps/dir/?api=1&destination=$query',
            );

      // -------------------------------------------------
      // 7. ABRIR A NAVEGAÇÃO
      // -------------------------------------------------

      final abriu = await launchUrl(url, mode: LaunchMode.externalApplication);

      if (!abriu) {
        throw Exception('Não foi possível abrir o aplicativo de navegação.');
      }

      // -------------------------------------------------
      // 8. RESULTADO DO RECÁLCULO
      // -------------------------------------------------

      final quantidade = (resultado['os_recalculadas'] as num?)?.toInt() ?? 0;

      debugPrint('DESLOCAMENTO REGISTRADO');
      debugPrint('OS: $ordemServicoId');
      debugPrint('Resultado: $resultado');

      if (!context.mounted) return;

      String mensagem =
          'Deslocamento iniciado! Rastreamento GPS ativo. '
          '$quantidade assistências tiveram suas previsões atualizadas.';

      if (osAnteriorRedefinida) {
        mensagem += ' A OS anterior voltou para PENDENTE.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mensagem), duration: const Duration(seconds: 6)),
      );
    } catch (e, stackTrace) {
      debugPrint('ERRO AO INICIAR DESLOCAMENTO: $e');
      debugPrint('$stackTrace');

      if (rastreamentoIniciado) {
        try {
          await rastreamento.finalizar();
        } catch (erroFinalizacao) {
          debugPrint('ERRO AO ENCERRAR REGISTRO GPS: $erroFinalizacao');
        }
      } else if (deslocamentoId != null) {
        debugPrint(
          'ATENÇÃO: o registro GPS foi criado, '
          'mas o rastreamento não foi iniciado. ID: $deslocamentoId',
        );
      }

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Não foi possível iniciar o deslocamento: $e'),
          duration: const Duration(seconds: 7),
        ),
      );
    }
  }

  // =====================================================
  // LIGAÇÃO
  // =====================================================

  Future<void> _ligarCliente(String telefone) async {
    try {
      if (telefone.trim().isEmpty) return;

      final url = Uri.parse('tel:$telefone');

      if (await canLaunchUrl(url)) {
        await launchUrl(url);
      }
    } catch (e) {
      debugPrint('ERRO AO LIGAR: $e');
    }
  }

  // =====================================================
  // WHATSAPP
  // =====================================================

  Future<void> _abrirWhatsApp(String telefone) async {
    try {
      final numero = telefone.replaceAll(RegExp(r'[^0-9]'), '');

      if (numero.isEmpty) return;

      final url = Uri.parse('https://wa.me/$numero');

      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('ERRO AO ABRIR WHATSAPP: $e');
    }
  }

  // =====================================================
  // FORMATAR HORÁRIO LOCAL
  // =====================================================

  String _formatarHorario(dynamic data) {
    if (data == null) {
      return '--:--';
    }

    try {
      final dt = DateTime.parse(data.toString()).toLocal();

      final hora = dt.hour.toString().padLeft(2, '0');
      final minuto = dt.minute.toString().padLeft(2, '0');

      return '$hora:$minuto';
    } catch (e) {
      return '--:--';
    }
  }

  // =====================================================
  // INICIAR EXECUÇÃO LOCAL
  // =====================================================

  Future<void> _iniciarExecucao(BuildContext context) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Iniciar Execução'),
          content: const Text('Deseja iniciar a execução desta OS agora?'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context, false);
              },
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context, true);
              },
              child: const Text('Iniciar'),
            ),
          ],
        );
      },
    );

    if (confirmar != true || !context.mounted) return;

    try {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Preparando atendimento localmente...')),
      );

      // -------------------------------------------------
      // 1. IDENTIFICAR A OS
      // -------------------------------------------------

      final ordemServicoId = os['id'];

      if (ordemServicoId == null) {
        throw Exception('ID da ordem de serviço não encontrado.');
      }

      if (ordemServicoId is! num) {
        throw Exception('ID da ordem de serviço inválido.');
      }

      final ordemServicoIdInt = ordemServicoId.toInt();

      // -------------------------------------------------
      // 2. IDENTIFICAR O TÉCNICO SEM CONSULTA REMOTA
      // -------------------------------------------------

      // O mapa da OS precisa conter o ID real da tabela tecnicos.
      // Não usar o ID do usuário autenticado como tecnico_id.
      final tecnicoIdValor = os['tecnico_id'] ?? os['tecnicoId'];

      final tecnicoId = tecnicoIdValor?.toString();

      if (tecnicoId == null || tecnicoId.trim().isEmpty) {
        throw Exception(
          'O ID do técnico não está disponível nos dados desta OS. '
          'Precisamos carregar e manter o tecnico_id localmente '
          'antes de iniciar o atendimento offline.',
        );
      }

      // -------------------------------------------------
      // 3. CRIAR UUID LOCAL
      // -------------------------------------------------

      final execucaoId = const Uuid().v4();

      // -------------------------------------------------
      // 4. GRAVAR EXECUÇÃO NO SEMBAST
      // -------------------------------------------------

      final localService = ExecucaoLocalService();

      await localService.criarExecucaoLocal(
        execucaoId: execucaoId,
        ordemServicoId: ordemServicoIdInt,
        tecnicoId: tecnicoId,
        modeloChecklist: '',
        inicioExecucao: DateTime.now(),
      );

      debugPrint('================================');
      debugPrint('EXECUÇÃO CRIADA LOCALMENTE');
      debugPrint('EXECUÇÃO ID: $execucaoId');
      debugPrint('OS ID: $ordemServicoIdInt');
      debugPrint('TÉCNICO ID: $tecnicoId');
      debugPrint('================================');

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Atendimento iniciado localmente. '
            'Os dados serão sincronizados posteriormente.',
          ),
        ),
      );

      // -------------------------------------------------
      // 5. ABRIR CHECKLIST IMEDIATAMENTE
      // -------------------------------------------------

      await _abrirExecucao(context, execucaoId);
    } catch (e, stack) {
      debugPrint('ERRO AO INICIAR EXECUÇÃO LOCAL: $e');
      debugPrint(stack.toString());

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Não foi possível iniciar o atendimento: $e'),
          duration: const Duration(seconds: 7),
        ),
      );
    }
  }

  // =====================================================
  // TELA
  // =====================================================

  @override
  Widget build(BuildContext context) {
    // ===================================================
    // DADOS DA OS
    // ===================================================

    final segurado = os['nome_segurado'] ?? os['cliente'] ?? 'Não informado';

    final seguradora = os['seguradora'] ?? 'Não informado';

    final tipoServico = os['tipo_servico'] ?? 'Não informado';

    final status = os['status']?.toString() ?? 'PENDENTE';

    final telefone = os['telefone']?.toString() ?? '';

    final cidade = os['cidade'] ?? 'Não informado';

    final cep = os['cep'] ?? 'Não informado';

    final rua = os['rua'] ?? 'Não informado';

    final numero = os['numero'] ?? 'S/N';

    final complemento = os['complemento'] ?? '';

    final descricao =
        os['descricao_servico'] ?? os['descricao'] ?? 'Sem descrição';

    final horario =
        '${_formatarHorario(os['janela_inicio_agendada'])}'
        ' - '
        '${_formatarHorario(os['janela_fim_agendada'])}';

    final enderecoCompleto = '$rua, $numero, $cidade';

    // ===================================================
    // REGRAS
    // ===================================================

    final podeIniciar = RegrasOS.podeIniciarExecucao(status);

    final isFinalizada = RegrasOS.isStatusFinal(status);

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.cardEscuro,
        title: Text(
          'OS ${os['numero_os'] ?? ''}',
          style: const TextStyle(color: AppCores.textoBranco),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // =============================================
            // CARD PRINCIPAL
            // =============================================
            Card(
              color: isFinalizada ? Colors.white10 : AppCores.cardEscuro,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cliente: $segurado',
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Seguradora: $seguradora',
                      style: const TextStyle(color: AppCores.textoBranco),
                    ),
                    Text(
                      'Tipo Serviço: $tipoServico',
                      style: const TextStyle(color: AppCores.textoBranco),
                    ),
                    Text(
                      'Status: $status',
                      style: TextStyle(
                        color: isFinalizada
                            ? Colors.white54
                            : AppCores.textoBranco,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Horário: $horario',
                      style: const TextStyle(color: AppCores.textoBranco),
                    ),
                    const Divider(color: AppCores.bordaEscura, height: 24),
                    Text(
                      'Cidade: $cidade',
                      style: const TextStyle(color: AppCores.textoBranco),
                    ),
                    Text(
                      'CEP: $cep',
                      style: const TextStyle(color: AppCores.textoBranco),
                    ),
                    Text(
                      'Rua: $rua',
                      style: const TextStyle(color: AppCores.textoBranco),
                    ),
                    Text(
                      'Número: $numero',
                      style: const TextStyle(color: AppCores.textoBranco),
                    ),
                    if (complemento.toString().isNotEmpty)
                      Text(
                        'Complemento: $complemento',
                        style: const TextStyle(color: AppCores.textoBranco),
                      ),
                    const Divider(color: AppCores.bordaEscura, height: 24),
                    const Text(
                      'Descrição:',
                      style: TextStyle(
                        color: AppCores.primaria,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      descricao.toString(),
                      style: const TextStyle(color: AppCores.textoBranco),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // =============================================
            // MAPA
            // =============================================
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppCores.primaria,
                minimumSize: const Size(double.infinity, 48),
              ),
              onPressed: () {
                _abrirMapa(context, enderecoCompleto);
              },
              icon: const Icon(Icons.map, color: AppCores.textoBranco),
              label: const Text(
                'Leve-me ao cliente',
                style: TextStyle(color: AppCores.textoBranco),
              ),
            ),

            const SizedBox(height: 12),

            // =============================================
            // CONTATOS
            // =============================================
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppCores.emAndamento,
                    ),
                    onPressed: () {
                      _ligarCliente(telefone);
                    },
                    icon: const Icon(Icons.phone, color: AppCores.textoBranco),
                    label: const Text(
                      'Ligar',
                      style: TextStyle(color: AppCores.textoBranco),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppCores.concluido,
                    ),
                    onPressed: () {
                      _abrirWhatsApp(telefone);
                    },
                    icon: const Icon(Icons.chat, color: AppCores.textoBranco),
                    label: const Text(
                      'WhatsApp',
                      style: TextStyle(color: AppCores.textoBranco),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // =============================================
            // CLIENTE AUSENTE
            // =============================================
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppCores.ausente,
                minimumSize: const Size(double.infinity, 48),
              ),
              onPressed: () async {
                final resultado = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TelaClienteAusente(ordemServico: os),
                  ),
                );

                if (resultado == true && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Cliente ausente registrado com sucesso.'),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.person_off, color: AppCores.textoBranco),
              label: const Text(
                'Cliente Ausente',
                style: TextStyle(color: AppCores.textoBranco),
              ),
            ),

            const SizedBox(height: 20),

            // =============================================
            // INICIAR EXECUÇÃO
            // =============================================
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: podeIniciar
                    ? AppCores.primaria
                    : Colors.grey.shade700,
                minimumSize: const Size(double.infinity, 48),
              ),
              onPressed: podeIniciar ? () => _iniciarExecucao(context) : null,
              icon: Icon(
                podeIniciar ? Icons.play_arrow : Icons.lock,
                color: AppCores.textoBranco,
              ),
              label: Text(
                podeIniciar ? 'Iniciar Execução do Serviço' : 'OS Finalizada',
                style: const TextStyle(color: AppCores.textoBranco),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
