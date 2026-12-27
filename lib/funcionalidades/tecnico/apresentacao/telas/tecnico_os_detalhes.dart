import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:uuid/uuid.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../compartilhado/utils/dados_servico_os.dart';
import '../../../../compartilhado/dados/supabase_notifier.dart';
import '../../../../compartilhado/regras/regras_os.dart';
import '../../../../compartilhado/regras/status_os_empresa.dart';
import '../../../../compartilhado/tema_cores.dart';
import '../../../../compartilhado/whatsapp/whatsapp_cliente.dart';

import '../../../execucao_os/apresentacao/telas/tela_execucao_os.dart';
import '../../../execucao_os/controle/services/execucao_os_service.dart';
import '../../../execucao_os/dados/servicos/execucao_local_service.dart';
import '../../../cliente_ausente/apresentacao/telas/tela_cliente_ausente.dart';
import '../../../gastos/apresentacao/telas/tela_controle_gastos.dart';
import '../../../rota/config_rotas.dart';
import '../../../rota/servicos/rastreamento_deslocamento_service.dart';

import '../telas/tela_selecao_checklist.dart';
import '../widgets/detalhes_os_widgets.dart';
import '../widgets/painel_tecnico_novo.dart';

class TecnicoOSDetalhes extends StatelessWidget {
  final Map<String, dynamic> os;

  static final Set<int> _osEmProcessamento = <int>{};

  /// Avisa a tela ao vivo assim que o status muda, sem esperar o banco.
  final ValueChanged<String>? aoMudarStatus;

  const TecnicoOSDetalhes({super.key, required this.os, this.aoMudarStatus});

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

        modeloChecklist = TelaSelecaoChecklist.modeloParaEquipamento(
          DadosServicoOS.de(os).equipamento,
        );

        modeloChecklist ??= await Navigator.push<String>(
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

      await localService.salvar(
        execucaoId: execucaoId,
        dados: dadosLocais,
      );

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

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao abrir execução: $e')),
      );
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

    // Basta uma posição razoável para começar: o rastreamento refina o
    // trajeto depois, e esperar um GPS perfeito só atrasa a saída.
    const precisaoMaxima = 150.0;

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

    // Já temos uma leitura (mesmo imprecisa)? Espera pouco por uma melhor.
    // Sem nenhuma leitura ainda, espera mais.
    final espera = melhorPosicao != null
        ? const Duration(seconds: 2)
        : const Duration(seconds: 10);

    final temporizador = Timer(espera, () {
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
      assinatura = Geolocator.getPositionStream(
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

  String _hhmm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  /// Se a OS começa depois do fim do expediente da empresa, pede duas
  /// confirmações. O horário de funcionamento nunca impede o atendimento.
  Future<bool> _confirmarForaDoExpediente(BuildContext context) async {
    DateTime? fecha;
    DateTime? comecaEm;

    try {
      await ConfigRotaEmpresa.carregar();

      final agendado = DateTime.tryParse(
        '${os['janela_inicio_agendada'] ?? ''}',
      )?.toLocal();

      if (agendado == null) return true;

      final agora = DateTime.now();
      final base = agora.isAfter(agendado) ? agora : agendado;

      comecaEm = base.add(const Duration(minutes: 10));
      fecha = ConfigRotaEmpresa.atual.fimDoDia(base);
    } catch (_) {
      return true;
    }

    if (!comecaEm.isAfter(fecha)) return true;
    if (!context.mounted) return false;

    Future<bool> perguntar(String titulo, String texto, String confirmar) async {
      final r = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: AppCores.cardEscuro,
          title: Text(
            titulo,
            style: const TextStyle(color: AppCores.textoBranco),
          ),
          content: Text(
            texto,
            style: const TextStyle(color: AppCores.textoSecundario),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(confirmar),
            ),
          ],
        ),
      );
      return r == true;
    }

    final primeira = await perguntar(
      'Fora do expediente',
      'Esta OS começa depois do fim do expediente da empresa '
          '(fecha às ${_hhmm(fecha)}). Deseja iniciar o deslocamento '
          'mesmo assim?',
      'Continuar',
    );

    if (!primeira || !context.mounted) return false;

    return perguntar(
      'Confirmar novamente',
      'O deslocamento e o km serão registrados normalmente. '
          'Confirma que você está saindo para o cliente agora?',
      'Sim, estou saindo',
    );
  }

  static String _erroLimpo(Object e) =>
      e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');

  Future<bool> _abrirNoAplicativo(String aplicativo, String endereco) {
    final query = Uri.encodeComponent(endereco);

    return launchUrl(
      aplicativo == 'waze'
          ? Uri.parse('https://waze.com/ul?q=$query&navigate=yes')
          : Uri.parse(
              'https://www.google.com/maps/dir/?api=1&destination=$query',
            ),
      mode: LaunchMode.externalApplication,
    );
  }

  /// Só abre o mapa: não mexe no status nem no km.
  Future<void> _soVerMapa(BuildContext context, String endereco) async {
    final aplicativo = await _selecionarAplicativo(context);
    if (aplicativo == null || !context.mounted) return;

    var abriu = false;
    try {
      abriu = await _abrirNoAplicativo(aplicativo, endereco);
    } catch (e) {
      debugPrint('ERRO AO ABRIR O MAPA: $e');
    }

    if (!abriu && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível abrir o aplicativo de navegação.'),
        ),
      );
    }
  }

  /// Botão "Navegar". Antes de sair, pergunta se já é para iniciar o
  /// deslocamento; depois disso, apenas abre o mapa.
  Future<void> _navegar(
    BuildContext context,
    String endereco, {
    required bool precisaDeslocar,
  }) async {
    if (precisaDeslocar) {
      final iniciar = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          backgroundColor: AppCores.cardEscuro,
          title: const Text(
            'Você está saindo agora?',
            style: TextStyle(color: AppCores.textoBranco),
          ),
          content: const Text(
            'Ao iniciar o deslocamento, o km começa a ser registrado e a base '
            'vê que você está a caminho.',
            style: TextStyle(color: AppCores.textoSecundario),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Só ver o mapa'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Iniciar deslocamento'),
            ),
          ],
        ),
      );

      if (iniciar == null || !context.mounted) return;

      return iniciar
          ? _iniciarDeslocamento(context, endereco)
          : _soVerMapa(context, endereco);
    }

    // A caminho, mas o registro do km parou (app fechado, por exemplo):
    // inicia de novo para não perder o trajeto.
    if (RegrasOS.isEmDeslocamento(os['status']?.toString())) {
      var registrando = true;
      try {
        final estado =
            await RastreamentoDeslocamentoService.instancia.obterEstadoAtual();
        registrando = estado?['os_id']?.toString() == os['id']?.toString();
      } catch (e) {
        debugPrint('NAVEGAR: não foi possível ler o rastreamento: $e');
      }

      if (!context.mounted) return;
      if (!registrando) return _iniciarDeslocamento(context, endereco);
    }

    return _soVerMapa(context, endereco);
  }

  Future<void> _iniciarDeslocamento(
    BuildContext context,
    String endereco,
  ) async {
    final aplicativo = await _selecionarAplicativo(context);

    if (aplicativo == null || !context.mounted) return;

    // Fora do expediente: não impede, mas pede dupla confirmação.
    if (!await _confirmarForaDoExpediente(context)) return;
    if (!context.mounted) return;

    final rastreamento = RastreamentoDeslocamentoService.instancia;

    // Cronômetro de cada etapa (aparece no console e no aviso final).
    final cron = Stopwatch()..start();
    final tempos = <String, int>{};
    var ultimaMarca = 0;
    void marcar(String etapa) {
      final agora = cron.elapsedMilliseconds;
      tempos[etapa] = agora - ultimaMarca;
      ultimaMarca = agora;
    }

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
      marcar('permissões');

      // -------------------------------------------------
      // 2. OBTER POSIÇÃO INICIAL
      // -------------------------------------------------

      // O estado do trecho anterior é lido ao mesmo tempo que o GPS.
      final estadoFuturo = rastreamento.obterEstadoAtual();

      final posicao = await _obterLocalizacaoGPS();
      marcar('GPS');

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

      final Map<String, dynamic>? estadoAnterior = await estadoFuturo;
      marcar('trecho anterior');

      if (!context.mounted) return;

      final idOSAnteriorValor = estadoAnterior?['os_id'];

      final int? idOSAnterior = idOSAnteriorValor is num
          ? idOSAnteriorValor.toInt()
          : int.tryParse(idOSAnteriorValor?.toString() ?? '');

      if (idOSAnterior != null && idOSAnterior != ordemServicoId) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Finalizando trecho GPS anterior...'),
          ),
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
      marcar('banco (muda o status)');

      if (resultado['sucesso'] != true) {
        throw Exception('O Supabase não confirmou o início do deslocamento.');
      }

      deslocamentoId = resultado['deslocamento_id']?.toString();

      if (deslocamentoId == null ||
          deslocamentoId.isEmpty ||
          deslocamentoId == 'null') {
        debugPrint('RESPOSTA iniciar_deslocamento_os_com_gps: $resultado');

        if (resultado['apos_expediente'] == true) {
          throw Exception(
            'Esta OS começa depois do fim do expediente da empresa, então o '
            'deslocamento não foi iniciado. Peça à base para ajustar o '
            'horário da OS ou o horário de funcionamento.',
          );
        }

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
      aoMudarStatus?.call(RegrasOS.statusDeslocamento);

      // Detecta a chegada ao cliente (raio e encerramento automático
      // configurados pela empresa).
      final latCliente = double.tryParse('${os['latitude_local'] ?? ''}');
      final lngCliente = double.tryParse('${os['longitude_local'] ?? ''}');

      if (latCliente != null && lngCliente != null && context.mounted) {
        final avisador = ScaffoldMessenger.of(context);

        await rastreamento.definirDestino(
          latitude: latCliente,
          longitude: lngCliente,
          aoChegar: () {
            avisador.showSnackBar(
              SnackBar(
                content: Text(
                  ConfigRotaEmpresa.atual.encerrarAoChegar
                      ? 'Você chegou ao cliente. O deslocamento foi encerrado '
                          'e o km salvo. Toque em "Iniciar execução" quando começar o atendimento.'
                      : 'Você chegou ao cliente. Toque em "Iniciar execução" quando '
                          'começar o atendimento.',
                ),
                duration: const Duration(seconds: 8),
              ),
            );
          },
        );
      }

      marcar('rastreamento');
      debugPrint('RASTREAMENTO GPS INICIADO');
      debugPrint('OS: $ordemServicoId');
      debugPrint('ID DESLOCAMENTO: $deslocamentoId');

      // -------------------------------------------------
      // 6. ABRIR A NAVEGAÇÃO
      // -------------------------------------------------
      // O km já está sendo registrado: se o mapa não abrir, só avisa.

      var abriu = false;
      try {
        abriu = await _abrirNoAplicativo(aplicativo, endereco);
      } catch (e) {
        debugPrint('ERRO AO ABRIR O MAPA: $e');
      }

      marcar('abrir mapa');

      // -------------------------------------------------
      // 7. RESULTADO DO RECÁLCULO
      // -------------------------------------------------

      final quantidade =
          (resultado['os_recalculadas'] as num?)?.toInt() ?? 0;

      debugPrint('DESLOCAMENTO REGISTRADO');
      debugPrint('OS: $ordemServicoId');
      debugPrint('Resultado: $resultado');

      if (!context.mounted) return;

      String mensagem =
          'Deslocamento iniciado. O km está sendo registrado.';

      if (quantidade > 1) {
        mensagem += ' Os horários das próximas OS foram atualizados.';
      }

      if (!abriu) {
        mensagem += ' O mapa não abriu: toque em "Navegar" para tentar de novo.';
      }

      if (osAnteriorRedefinida) {
        mensagem += ' A OS anterior voltou para Pendente.';
      }

      // Medição de desempenho: só no console, nunca para o técnico.
      final detalhe = tempos.entries
          .map((e) => '${e.key} ${(e.value / 1000).toStringAsFixed(1)}s')
          .join(' · ');
      final total = (cron.elapsedMilliseconds / 1000).toStringAsFixed(1);
      debugPrint('TEMPOS DO DESLOCAMENTO: $detalhe · total ${total}s');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(mensagem),
          duration: const Duration(seconds: 6),
        ),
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
          content: Text(
            'Não foi possível iniciar o deslocamento: ${_erroLimpo(e)}',
          ),
          duration: const Duration(seconds: 7),
        ),
      );
    }
  }

  void _avisarSemTelefone(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Esta OS não tem telefone do cliente. Peça o número à base.',
        ),
      ),
    );
  }

  Future<void> _clienteAusente(BuildContext context) async {
    final resultado = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => TelaClienteAusente(ordemServico: os)),
    );

    if (resultado == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cliente ausente registrado com sucesso.'),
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
  // INICIAR OU RETOMAR EXECUÇÃO
  // =====================================================

  Future<void> _iniciarExecucao(BuildContext context) async {
    final statusAtual = (os['status'] ?? '').toString().trim().toUpperCase();

    final retomando = statusAtual == 'EM_EXECUCAO';

    // Regra da empresa: só começa o atendimento depois de iniciar o deslocamento.
    if (!retomando) {
      final config = await ConfigRotaEmpresa.carregar();

      if (config.exigirDeslocamentoAntesExecucao &&
          statusAtual != 'EM_DESLOCAMENTO') {
        if (!context.mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'A empresa exige iniciar o deslocamento antes do atendimento. '
              'Toque em "Iniciar deslocamento" primeiro.',
            ),
          ),
        );
        return;
      }
    }

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(retomando ? 'Retomar Execução' : 'Iniciar Execução'),
          content: Text(
            retomando
                ? 'Já existe um atendimento em andamento para esta OS. '
                    'Deseja continuar de onde parou?'
                : RegrasOS.isEmDeslocamento(statusAtual)
                    ? 'Deseja iniciar a execução desta OS agora?'
                    : 'Você não iniciou o deslocamento desta OS, então o km '
                        'até o cliente não será registrado. '
                        'Iniciar o atendimento mesmo assim?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(retomando ? 'Retomar' : 'Iniciar'),
            ),
          ],
        );
      },
    );

    if (confirmar != true || !context.mounted) return;

    final ordemServicoId = os['id'];

    if (ordemServicoId is! num) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ID da ordem de serviço inválido.'),
        ),
      );
      return;
    }

    final ordemServicoIdInt = ordemServicoId.toInt();

    // Impede dois inícios simultâneos para a mesma OS.
    if (!_osEmProcessamento.add(ordemServicoIdInt)) {
      return;
    }

    try {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Verificando atendimento existente...'),
        ),
      );

      // -------------------------------------------------
      // 1. IDENTIFICAR O TÉCNICO
      // -------------------------------------------------

      final tecnicoIdValor = os['tecnico_id'] ?? os['tecnicoId'];

      final tecnicoId = tecnicoIdValor?.toString();

      if (tecnicoId == null || tecnicoId.trim().isEmpty) {
        throw Exception(
          'O ID do técnico não está disponível nos dados desta OS.',
        );
      }

      // -------------------------------------------------
      // 1.1 ENCERRAR O DESLOCAMENTO GPS DESTA OS
      // -------------------------------------------------
      //
      // O técnico chegou e vai iniciar o atendimento. Fecha o trecho de
      // deslocamento e envia o km ao Supabase sem depender só do Realtime.
      // Uma falha aqui não impede o atendimento.

      try {
        await RastreamentoDeslocamentoService.instancia.finalizarParaOS(
          osId: ordemServicoIdInt,
          tecnicoId: tecnicoId,
        );
      } catch (e) {
        debugPrint('DESLOCAMENTO GPS NÃO FOI ENCERRADO AQUI: $e');
      }

      final localService = ExecucaoLocalService();
      final execucaoService = ExecucaoOSService();

      // -------------------------------------------------
      // 2. PROCURAR EXECUÇÃO NO SUPABASE
      // -------------------------------------------------

      Map<String, dynamic>? execucaoRemota;
      bool falhaConsultaRemota = false;

      try {
        execucaoRemota = await execucaoService.buscarExecucaoAtiva(
          ordemServicoId: ordemServicoIdInt,
          tecnicoId: tecnicoId,
        );
      } catch (e, stack) {
        falhaConsultaRemota = true;

        debugPrint('NÃO FOI POSSÍVEL CONSULTAR EXECUÇÃO REMOTA: $e');
        debugPrint('$stack');
      }

      // -------------------------------------------------
      // 3. PROCURAR EXECUÇÃO NO SEMBAST
      // -------------------------------------------------

      final execucaoLocal = await localService.buscarExecucaoAtiva(
        ordemServicoId: ordemServicoIdInt,
        tecnicoId: tecnicoId,
      );

      String execucaoId;
      bool sincronizada = false;

      // -------------------------------------------------
      // 4. PRIORIDADE: EXECUÇÃO REMOTA EXISTENTE
      // -------------------------------------------------

      if (execucaoRemota != null) {
        execucaoId = execucaoRemota['id']?.toString() ?? '';

        if (execucaoId.isEmpty) {
          throw Exception(
            'O Supabase encontrou uma execução sem identificador.',
          );
        }

        final dadosLocais = await localService.carregar(execucaoId);

        // Se o registro remoto existe, mas não existe localmente,
        // recriamos o registro local com o mesmo UUID.
        if (dadosLocais == null) {
          final inicioRemoto = DateTime.tryParse(
                execucaoRemota['inicio_execucao']?.toString() ?? '',
              ) ??
              DateTime.now();

          final modeloRemoto =
              execucaoRemota['modelo_checklist']?.toString() ?? '';

          await localService.criarExecucaoLocal(
            execucaoId: execucaoId,
            ordemServicoId: ordemServicoIdInt,
            tecnicoId: tecnicoId,
            modeloChecklist: modeloRemoto,
            inicioExecucao: inicioRemoto,
          );

          await localService.salvar(
            execucaoId: execucaoId,
            dados: {
              'solicitacao':
                  execucaoRemota['solicitacao_cliente'] ?? '',
              'defeito':
                  execucaoRemota['defeito_constatado'] ?? '',
              'solucao':
                  execucaoRemota['solucao_aplicada'] ?? '',
              'observacao_final':
                  execucaoRemota['observacao_final'],
              'status_final':
                  execucaoRemota['status_final'],
              'reparo_efetuado':
                  execucaoRemota['reparo_efetuado'] ?? false,
              'modelo_checklist': modeloRemoto,
              'checklist': execucaoRemota['checklist'],
              'dados_tecnicos': execucaoRemota['dados_tecnicos'],
              'foto_inicio_url': execucaoRemota['foto_inicio_url'],
              'foto_fim_url': execucaoRemota['foto_fim_url'],
            },
          );
        }

        sincronizada = true;

        debugPrint('REUTILIZANDO EXECUÇÃO DO SUPABASE');
        debugPrint('UUID: $execucaoId');
      }

      // -------------------------------------------------
      // 5. SE NÃO ESTIVER NO SUPABASE, REUTILIZAR LOCAL
      // -------------------------------------------------

      else if (execucaoLocal != null) {
        execucaoId =
            execucaoLocal['execucao_id']?.toString() ??
            execucaoLocal['id']?.toString() ??
            '';

        if (execucaoId.isEmpty) {
          throw Exception('A execução local foi encontrada sem UUID.');
        }

        debugPrint('REUTILIZANDO EXECUÇÃO LOCAL');
        debugPrint('UUID: $execucaoId');

        final inicioExecucao = DateTime.tryParse(
              execucaoLocal['inicio_execucao']?.toString() ?? '',
            ) ??
            DateTime.now();

        // Se a consulta remota falhou, não tentamos sincronizar agora.
        // Mantemos os dados locais e permitimos a retomada.
        if (!falhaConsultaRemota) {
          try {
            await execucaoService.iniciarExecucaoRemota(
              execucaoId: execucaoId,
              ordemServicoId: ordemServicoIdInt,
              tecnicoId: tecnicoId,
              inicioExecucao: inicioExecucao.toUtc().toIso8601String(),
            );

            sincronizada = true;
          } catch (e) {
            debugPrint(
              'EXECUÇÃO LOCAL MANTIDA. SINCRONIZAÇÃO PENDENTE: $e',
            );
          }
        } else {
          debugPrint(
            'CONSULTA REMOTA INDISPONÍVEL. '
            'EXECUÇÃO LOCAL PRESERVADA.',
          );
        }
      }

      // -------------------------------------------------
      // 6. SOMENTE SE NÃO EXISTIR, CRIAR NOVA EXECUÇÃO
      // -------------------------------------------------

      else {
        // Proteção contra duplicidade:
        // não cria UUID novo quando não foi possível confirmar
        // se já existe uma execução no Supabase.
        if (falhaConsultaRemota) {
          throw Exception(
            'Não foi possível verificar se já existe um atendimento '
            'no servidor e não há execução local para recuperar. '
            'Verifique sua conexão com a internet e tente novamente. '
            'Nenhuma nova execução foi criada.',
          );
        }

        execucaoId = const Uuid().v4();

        final inicioExecucao = DateTime.now();

        await localService.criarExecucaoLocal(
          execucaoId: execucaoId,
          ordemServicoId: ordemServicoIdInt,
          tecnicoId: tecnicoId,
          modeloChecklist: '',
          inicioExecucao: inicioExecucao,
        );

        debugPrint('NOVA EXECUÇÃO CRIADA LOCALMENTE');
        debugPrint('UUID: $execucaoId');

        try {
          await execucaoService.iniciarExecucaoRemota(
            execucaoId: execucaoId,
            ordemServicoId: ordemServicoIdInt,
            tecnicoId: tecnicoId,
            inicioExecucao: inicioExecucao.toUtc().toIso8601String(),
          );

          sincronizada = true;
        } catch (e, stack) {
          debugPrint('ERRO AO SINCRONIZAR NOVA EXECUÇÃO: $e');
          debugPrint('$stack');
          debugPrint('EXECUÇÃO MANTIDA LOCALMENTE.');
        }
      }

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            sincronizada
                ? 'Atendimento recuperado/iniciado com sucesso.'
                : 'Atendimento salvo localmente. Sincronização pendente.',
          ),
          duration: const Duration(seconds: 5),
        ),
      );

      // -------------------------------------------------
      // 7. ABRIR A MESMA EXECUÇÃO
      // -------------------------------------------------

      await _abrirExecucao(context, execucaoId);
    } catch (e, stack) {
      debugPrint('ERRO AO INICIAR/RETOMAR EXECUÇÃO: $e');
      debugPrint('$stack');

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Não foi possível abrir o atendimento: ${_erroLimpo(e)}',
          ),
          duration: const Duration(seconds: 7),
        ),
      );
    } finally {
      _osEmProcessamento.remove(ordemServicoIdInt);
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

    final segurado =
        os['nome_segurado'] ?? os['cliente'] ?? 'Não informado';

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

    final dadosServico = DadosServicoOS.de(os);

    final podeIniciar = RegrasOS.podeIniciarExecucao(status);

    final emExecucao = status.trim().toUpperCase() == 'EM_EXECUCAO';

    final podeAbrirExecucao = podeIniciar || emExecucao;

    final isFinalizada = RegrasOS.isStatusFinal(status);

    final etapa = EtapasOS.deStatus(status, finalizada: isFinalizada);

    // Ainda não saiu para o cliente: o próximo passo é o deslocamento.
    final precisaDeslocar = podeIniciar && !emExecucao && etapa < 0;

    final previsao = _formatarHorario(os['previsao_chegada']);

    final temPrevisao = os['previsao_chegada'] != null &&
        os['apos_expediente'] != true &&
        !emExecucao &&
        !isFinalizada;

    final statusTxt = StatusOsEmpresa.atual.nome(status);

    final enderecoLinha = [
      '$rua, $numero${complemento.toString().isNotEmpty ? ' - $complemento' : ''}',
      '$cidade${cep.toString() != 'Não informado' ? ' - CEP $cep' : ''}',
    ];

    final temTel = telefone.trim().isNotEmpty;

    final rotuloBotao = emExecucao
        ? 'Retomar execução'
        : precisaDeslocar
            ? 'Iniciar deslocamento'
            : podeIniciar
                ? 'Iniciar execução'
                : 'OS finalizada';

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.fundoEscuro,
        elevation: 0,
        titleSpacing: 0,
        title: Text(
          'OS ${os['numero_os'] ?? ''}',
          style: const TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 14),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: (isFinalizada ? Colors.white : TecnicoCores.amarelo)
                  .withValues(alpha: .12),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: isFinalizada ? Colors.white54 : TecnicoCores.amarelo,
              ),
            ),
            child: Text(
              statusTxt,
              style: TextStyle(
                color: isFinalizada ? Colors.white70 : TecnicoCores.amarelo,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                EtapasOS(atual: etapa),
                const SizedBox(height: 14),

                // ---------- cliente + endereço + contatos ----------
                CartaoDetalhe(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.person_rounded,
                              color: AppCores.textoSecundario),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              segurado.toString(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.location_on_rounded,
                              color: AppCores.textoSecundario),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final l in enderecoLinha)
                                  Text(
                                    l,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      height: 1.35,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: BotaoContato(
                              icone: Icons.phone_rounded,
                              texto: 'Ligar',
                              aoTocar: () {
                                if (temTel) {
                                  _ligarCliente(telefone);
                                } else {
                                  _avisarSemTelefone(context);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: BotaoContato(
                              icone: Icons.chat_rounded,
                              texto: 'WhatsApp',
                              cor: const Color(0xFF25D366),
                              aoTocar: () {
                                if (temTel) {
                                  WhatsappCliente.mostrarRapidas(context, os);
                                } else {
                                  _avisarSemTelefone(context);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: BotaoContato(
                              icone: Icons.near_me_rounded,
                              texto: 'Navegar',
                              cor: TecnicoCores.azul,
                              aoTocar: () => _navegar(
                                context,
                                enderecoCompleto,
                                precisaDeslocar: precisaDeslocar,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // ---------- equipamento / serviço / observações ----------
                if (dadosServico.equipamento != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: BlocoInfo(
                      icone: Icons.kitchen_rounded,
                      titulo: 'Equipamento',
                      texto: dadosServico.equipamento!,
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: BlocoInfo(
                    icone: Icons.build_rounded,
                    titulo: 'Serviço',
                    etiqueta: tipoServico.toString() == 'Não informado'
                        ? null
                        : tipoServico.toString(),
                    texto: descricao.toString(),
                  ),
                ),
                if (dadosServico.observacoes != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: BlocoInfo(
                      icone: Icons.sticky_note_2_outlined,
                      titulo: 'Observações',
                      texto: dadosServico.observacoes!,
                    ),
                  ),

                // ---------- gastos desta OS ----------
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            TelaControleGastos(ordemServicoInicial: os),
                      ),
                    ),
                    child: CartaoDetalhe(
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: TecnicoCores.roxo.withValues(alpha: .25),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.receipt_long_rounded,
                                color: Colors.white),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Gastos desta OS',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Registrar peça ou gasto com a OS já preenchida',
                                  style: TextStyle(
                                    color: AppCores.textoSecundario,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.add_circle_rounded,
                              color: TecnicoCores.roxo, size: 30),
                        ],
                      ),
                    ),
                  ),
                ),

                // ---------- horário, seguradora, nº da assistência ----------
                LayoutBuilder(
                  builder: (context, c) {
                    final fichas = <Widget>[
                      FichaInfo(
                        icone: Icons.event_rounded,
                        rotulo: 'Agendado com o cliente',
                        valor: horario,
                      ),
                      if (temPrevisao)
                        FichaInfo(
                          icone: Icons.near_me_outlined,
                          rotulo: 'Chegada prevista',
                          valor: previsao,
                        ),
                      FichaInfo(
                        icone: Icons.verified_user_outlined,
                        rotulo: 'Seguradora',
                        valor: seguradora.toString(),
                      ),
                      if (dadosServico.numeroAssistencia != null)
                        FichaInfo(
                          icone: Icons.confirmation_number_outlined,
                          rotulo: 'Nº da assistência',
                          valor: dadosServico.numeroAssistencia!,
                        ),
                    ];
                    final colunas = c.maxWidth < 420
                        ? 1
                        : c.maxWidth < 640
                            ? 2
                            : fichas.length;
                    final larg = (c.maxWidth - 8 * (colunas - 1)) / colunas;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final f in fichas) SizedBox(width: larg, child: f),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),

      // ---------- barra fixa: ação principal + mais ----------
      bottomNavigationBar: Material(
        color: AppCores.navbar,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient:
                            podeAbrirExecucao ? TecnicoCores.gradiente : null,
                        color:
                            podeAbrirExecucao ? null : Colors.grey.shade800,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                          foregroundColor: Colors.white,
                          disabledForegroundColor: Colors.white54,
                          textStyle: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        onPressed: !podeAbrirExecucao
                            ? null
                            : precisaDeslocar
                                ? () => _iniciarDeslocamento(
                                      context,
                                      enderecoCompleto,
                                    )
                                : () => _iniciarExecucao(context),
                        icon: Icon(
                          !podeAbrirExecucao
                              ? Icons.lock_rounded
                              : precisaDeslocar
                                  ? Icons.directions_car_rounded
                                  : Icons.play_arrow_rounded,
                          size: 26,
                        ),
                        label: Text(rotuloBotao),
                      ),
                    ),
                    if (podeAbrirExecucao) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        alignment: WrapAlignment.spaceEvenly,
                        children: [
                          if (precisaDeslocar)
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white70,
                              ),
                              onPressed: () => _iniciarExecucao(context),
                              icon: const Icon(Icons.home_rounded, size: 20),
                              label: const Text('Já estou no local'),
                            ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white70,
                            ),
                            onPressed: () => _clienteAusente(context),
                            icon:
                                const Icon(Icons.person_off_rounded, size: 20),
                            label: const Text('Cliente ausente'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


// ===========================================================
// DETALHES DA OS AO VIVO
// Atualiza sozinha quando a base altera a OS e fecha a tela (com aviso)
// se a OS for cancelada ou excluída.
// ===========================================================

class TecnicoOSDetalhesAoVivo extends StatefulWidget {
  final Map<String, dynamic> os;

  const TecnicoOSDetalhesAoVivo({super.key, required this.os});

  @override
  State<TecnicoOSDetalhesAoVivo> createState() =>
      _TecnicoOSDetalhesAoVivoState();
}

class _TecnicoOSDetalhesAoVivoState extends State<TecnicoOSDetalhesAoVivo> {
  late Map<String, dynamic> _os;
  StreamSubscription? _assinatura;
  Timer? _conferencia;
  bool _encerrada = false;

  @override
  void initState() {
    super.initState();

    _os = Map<String, dynamic>.from(widget.os);

    _assinatura = SupabaseNotifier().onOrdensServicoChange().listen(
      _aoReceberEvento,
      onError: (e) => debugPrint('ERRO REALTIME DETALHES OS: $e'),
    );

    // Rede de segurança: se a conexão em tempo real cair, confere de tempos
    // em tempos direto no banco.
    _conferencia = Timer.periodic(
      const Duration(seconds: 45),
      (_) => _conferirNoBanco(),
    );
  }

  @override
  void dispose() {
    _assinatura?.cancel();
    _conferencia?.cancel();
    super.dispose();
  }

  bool _eCancelada(dynamic status) {
    return (status ?? '').toString().trim().toUpperCase().contains('CANCELAD');
  }

  void _aoReceberEvento(Map<String, dynamic> evento) {
    if (!mounted || _encerrada) return;

    final novo = Map<String, dynamic>.from(evento['new'] ?? {});
    final antigo = Map<String, dynamic>.from(evento['old'] ?? {});

    final id = (novo['id'] ?? antigo['id'])?.toString();

    if (id == null || id != _os['id']?.toString()) return;

    if (evento['event'] == 'delete') {
      _encerrar('Esta OS foi excluída pela base.');
      return;
    }

    if (novo.isEmpty) return;

    if (_eCancelada(novo['status']) || novo['deletado'] == true) {
      _encerrar('Esta OS foi cancelada pela base.');
      return;
    }

    setState(() => _os = {..._os, ...novo});
  }

  Future<void> _conferirNoBanco() async {
    if (!mounted || _encerrada) return;

    try {
      final linha = await Supabase.instance.client
          .from('ordens_servico')
          .select('id, status')
          .eq('id', _os['id'])
          .maybeSingle();

      if (!mounted || _encerrada) return;

      if (linha == null) {
        _encerrar('Esta OS foi excluída pela base.');
        return;
      }

      if (_eCancelada(linha['status'])) {
        _encerrar('Esta OS foi cancelada pela base.');
        return;
      }

      if (linha['status']?.toString() != _os['status']?.toString()) {
        setState(() => _os = {..._os, 'status': linha['status']});
      }
    } catch (e) {
      debugPrint('ERRO AO CONFERIR OS: $e');
    }
  }

  void _encerrar(String mensagem) {
    if (_encerrada || !mounted) return;

    _encerrada = true;

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensagem)));

    final rota = ModalRoute.of(context);

    if (rota != null) {
      Navigator.of(context).removeRoute(rota);
    }
  }

  @override
  Widget build(BuildContext context) {
    return TecnicoOSDetalhes(
      os: _os,
      aoMudarStatus: (status) {
        if (mounted) setState(() => _os = {..._os, 'status': status});
      },
    );
  }
}
