// lib/funcionalidades/dashboard/apresentacao/telas/tela_admin.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../dashboard/apresentacao/widgets/painel_resumo_widget.dart';
import '../../../../compartilhado/tema_cores.dart';
import '../../../../compartilhado/utils/responsive_layout.dart';

import 'package:basetec_os/funcionalidades/cadastro/apresentacao/telas/cadastro_os/tela_cadastro_os.dart';

import '../../dados/repositorios/admin_repository.dart';
import '../../../tecnico/dados/repositorios/tecnico_repository.dart';
import '../../../../compartilhado/dados/supabase_notifier.dart';
import '../widgets/admin_search_bar_widget.dart';

// ✅ novos widgets separados
import '../../../adm/apresentacao/widgets/appbar_acoes.dart';
import '../../../adm/apresentacao/widgets/calendario_br.dart';
import '../../../adm/apresentacao/widgets/lista_tecnicos.dart';
import '../../../adm/apresentacao/widgets/lista_os_dia.dart';

import 'package:flutter/services.dart';
import '../../../../compartilhado/pdf/servicos/servico_compartilhamento_os.dart';
import '../../../rota/planejamento/planejador_rota_service.dart';

class TelaAdmin extends StatefulWidget {
  const TelaAdmin({super.key});

  @override
  State<TelaAdmin> createState() => _TelaAdminState();
}

class _TelaAdminState extends State<TelaAdmin> {
  final AdminRepository _adminRepo = AdminRepository();
  final TecnicoRepository _tecnicoRepo = TecnicoRepository();
  final SupabaseNotifier _notifier = SupabaseNotifier();

  final TextEditingController _buscaController = TextEditingController();

  List<Map<String, dynamic>> _ordensServicoOriginal = [];

  StreamSubscription? _osSubscription;
  StreamSubscription? _perfilSubscription;
  StreamSubscription? _execucaoSubscription;

  bool _disposed = false;

  List<Map<String, dynamic>> _usuarios = [];
  List<Map<String, dynamic>> _tecnicos = [];
  List<Map<String, dynamic>> _ordensServico = [];

  String? _empresaId;
  DateTime _dataSelecionada = DateTime.now();

  @override
  void initState() {
    super.initState();
    _carregarEmpresaId();
    _escutarMudancas();
  }

  Future<List<Map<String, dynamic>>> _planejarOrdensAdministrador(
    List<Map<String, dynamic>> ordens,
    List<Map<String, dynamic>> tecnicos,
  ) async {
    final planejador = PlanejadorRotaService();

    // Mantém uma cópia independente das OS recebidas do banco.
    final resultado = ordens
        .map((os) => Map<String, dynamic>.from(os))
        .toList();

    for (final tecnico in tecnicos) {
      final tecnicoId = tecnico['id']?.toString();

      if (tecnicoId == null) continue;

      final indicesDoTecnico = <int>[];

      for (int i = 0; i < resultado.length; i++) {
        if (resultado[i]['tecnico_id']?.toString() == tecnicoId) {
          indicesDoTecnico.add(i);
        }
      }

      // Agrupa as OS desse técnico por dia.
      final gruposPorDia = <String, List<int>>{};

      for (final indice in indicesDoTecnico) {
        final valorData = resultado[indice]['janela_inicio_agendada'];

        if (valorData == null) continue;

        try {
          final data = DateTime.parse(valorData.toString()).toLocal();

          final chave = '${data.year}-${data.month}-${data.day}';

          gruposPorDia.putIfAbsent(chave, () => []);
          gruposPorDia[chave]!.add(indice);
        } catch (_) {
          continue;
        }
      }

      // Executa o mesmo planejamento para cada dia do técnico.
      for (final indicesDoDia in gruposPorDia.values) {
        final ordensDoDia = indicesDoDia
            .map((indice) => Map<String, dynamic>.from(resultado[indice]))
            .toList();

        final planejamento = await planejador.organizar(
          tecnico: tecnico,
          ordens: ordensDoDia,
        );

        // Atualiza a lista geral com os resultados calculados.
        for (final ordemPlanejada in planejamento.ordens) {
          final id = ordemPlanejada['id']?.toString();

          if (id == null) continue;

          final indiceOriginal = resultado.indexWhere(
            (item) => item['id']?.toString() == id,
          );

          if (indiceOriginal != -1) {
            resultado[indiceOriginal] = Map<String, dynamic>.from(
              ordemPlanejada,
            );
          }
        }
      }
    }

    // Organiza os blocos por técnico e mantém a sequência da rota
    // dentro de cada técnico.
    resultado.sort((a, b) {
      final tecnicoA = (a['tecnico_id'] ?? '').toString();
      final tecnicoB = (b['tecnico_id'] ?? '').toString();

      final comparacaoTecnico = tecnicoA.compareTo(tecnicoB);

      if (comparacaoTecnico != 0) {
        return comparacaoTecnico;
      }

      final ordemA = int.tryParse(a['ordem_rota']?.toString() ?? '');
      final ordemB = int.tryParse(b['ordem_rota']?.toString() ?? '');

      if (ordemA != null && ordemB != null) {
        return ordemA.compareTo(ordemB);
      }

      if (ordemA != null) return -1;
      if (ordemB != null) return 1;

      final dataA = DateTime.tryParse(
        a['janela_inicio_agendada']?.toString() ?? '',
      );

      final dataB = DateTime.tryParse(
        b['janela_inicio_agendada']?.toString() ?? '',
      );

      if (dataA == null) return 1;
      if (dataB == null) return -1;

      return dataA.compareTo(dataB);
    });

    return resultado;
  }

  //=========================================@override
  ///Métodos de carregamento e escuta
  //==========================================
  Future<void> _carregarEmpresaId() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    final res = await Supabase.instance.client
        .from('perfis')
        .select('empresa_id')
        .eq('id', user.id)
        .maybeSingle();

    if (res != null && res['empresa_id'] != null) {
      setState(() {
        _empresaId = res['empresa_id'].toString();
      });
    }

    if (_empresaId != null) {
      await _carregarDados();
    }
  }

  Future<void> _carregarDados() async {
    try {
      final usuarios = await _adminRepo.listarUsuarios();
      final tecnicos = await _tecnicoRepo.listarTecnicos();

      final os = await Supabase.instance.client
          .from('ordens_servico')
          .select('''
                *,
                execucoes_os (
                  id,
                  checklist,
                  observacoes,
                  observacao_final,
                  status_final,
                  inicio_execucao,
                  fim_execucao
                )
              ''')
          .eq('empresa_id', _empresaId!)
          .order('numero_assistencia', ascending: false);

      // calcular estatísticas dos técnicos
      for (var tecnico in tecnicos) {
        final tecnicoId = tecnico['id'].toString();

        final osDoTecnico = os.where((item) {
          return item['tecnico_id']?.toString() == tecnicoId;
        }).toList();

        int concluidas = 0;
        int pendentes = 0;
        int aguardandoPeca = 0;
        int clienteAusente = 0;

        for (final ordem in osDoTecnico) {
          final status = (ordem['status'] ?? '')
              .toString()
              .trim()
              .toLowerCase();

          switch (status) {
            case 'concluido':
            case 'concluida':
              concluidas++;
              break;

            case 'pendente':
              pendentes++;
              break;

            case 'aguardando_peca':
              aguardandoPeca++;
              break;

            case 'cliente ausente':
              clienteAusente++;
              break;
          }
        }

        tecnico['concluidas'] = concluidas;
        tecnico['pendentes'] = pendentes;
        tecnico['aguardando_peca'] = aguardandoPeca;
        tecnico['cliente_ausente'] = clienteAusente;

        tecnico['total_os_mes'] =
            concluidas + pendentes + aguardandoPeca + clienteAusente;
      }

      final ordensCarregadas = List<Map<String, dynamic>>.from(
        os.map((item) => Map<String, dynamic>.from(item)),
      );

      final ordensPlanejadas = await _planejarOrdensAdministrador(
        ordensCarregadas,
        List<Map<String, dynamic>>.from(
          tecnicos.map((item) => Map<String, dynamic>.from(item)),
        ),
      );

      if (!mounted || _disposed) {
        return;
      }

      setState(() {
        _usuarios = usuarios;
        _tecnicos = tecnicos;

        _ordensServicoOriginal = ordensPlanejadas;

        _ordensServico = List<Map<String, dynamic>>.from(ordensPlanejadas);
      });
    } catch (e, s) {
      debugPrint("ERRO: $e");
      debugPrint(s.toString());
    }
  }

  // ======================================================
  // PLANEJA AS OS DO ADMINISTRADOR
  // Utiliza o mesmo serviço da tela do técnico.
  // Separa por técnico e por dia.
  // ======================================================

  Future<List<Map<String, dynamic>>> _planejarOrdensDoAdmin({
    required List<dynamic> ordens,
    required List<Map<String, dynamic>> tecnicos,
  }) async {
    final planejador = PlanejadorRotaService();

    // Localiza os dados de cada técnico.
    final tecnicosPorId = <String, Map<String, dynamic>>{};

    for (final tecnico in tecnicos) {
      final id = tecnico['id']?.toString();

      if (id != null && id.isNotEmpty) {
        tecnicosPorId[id] = tecnico;
      }
    }

    // Agrupa as OS por técnico e data agendada.
    final grupos = <String, List<Map<String, dynamic>>>{};

    // Guarda as informações do técnico de cada grupo.
    final tecnicosDosGrupos = <String, Map<String, dynamic>>{};

    // Mantém uma cópia das OS originais.
    final ordensOriginais = ordens
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();

    for (final ordem in ordensOriginais) {
      final tecnicoId = ordem['tecnico_id']?.toString();
      final dataAgendada = ordem['janela_inicio_agendada']?.toString();

      if (tecnicoId == null || dataAgendada == null) {
        continue;
      }

      final tecnico = tecnicosPorId[tecnicoId];

      if (tecnico == null) {
        continue;
      }

      final data = DateTime.tryParse(dataAgendada)?.toLocal();

      if (data == null) {
        continue;
      }

      final dataKey =
          '${data.year}-${data.month.toString().padLeft(2, '0')}-${data.day.toString().padLeft(2, '0')}';

      final chaveGrupo = '${tecnicoId}_$dataKey';

      grupos.putIfAbsent(chaveGrupo, () => []);
      grupos[chaveGrupo]!.add(ordem);

      tecnicosDosGrupos[chaveGrupo] = tecnico;
    }

    // Guarda as OS já planejadas pelo mesmo serviço do técnico.
    final ordensPlanejadasPorId = <String, Map<String, dynamic>>{};

    for (final entrada in grupos.entries) {
      final tecnico = tecnicosDosGrupos[entrada.key];

      if (tecnico == null) continue;

      final resultado = await planejador.organizar(
        tecnico: tecnico,
        ordens: entrada.value,
      );

      for (final ordemPlanejada in resultado.ordens) {
        final id = ordemPlanejada['id']?.toString();

        if (id != null) {
          ordensPlanejadasPorId[id] = ordemPlanejada;
        }
      }
    }

    // Reaproveita as OS planejadas e mantém as demais sem alteração.
    final resultadoFinal = <Map<String, dynamic>>[];

    for (final ordemOriginal in ordensOriginais) {
      final id = ordemOriginal['id']?.toString();

      final ordemPlanejada = id == null ? null : ordensPlanejadasPorId[id];

      resultadoFinal.add(ordemPlanejada ?? ordemOriginal);
    }

    // Ordena por data, técnico e sequência da rota.
    resultadoFinal.sort((a, b) {
      final dataA = DateTime.tryParse(
        a['janela_inicio_agendada']?.toString() ?? '',
      )?.toLocal();

      final dataB = DateTime.tryParse(
        b['janela_inicio_agendada']?.toString() ?? '',
      )?.toLocal();

      if (dataA != null && dataB != null) {
        final comparacaoData = DateTime(
          dataA.year,
          dataA.month,
          dataA.day,
        ).compareTo(DateTime(dataB.year, dataB.month, dataB.day));

        if (comparacaoData != 0) return comparacaoData;
      }

      final tecnicoA = a['tecnico_id']?.toString() ?? '';
      final tecnicoB = b['tecnico_id']?.toString() ?? '';

      final comparacaoTecnico = tecnicoA.compareTo(tecnicoB);

      if (comparacaoTecnico != 0) return comparacaoTecnico;

      final ordemA = (a['ordem_rota'] as num?)?.toInt() ?? 999999;
      final ordemB = (b['ordem_rota'] as num?)?.toInt() ?? 999999;

      if (ordemA != ordemB) {
        return ordemA.compareTo(ordemB);
      }

      final horarioA = DateTime.tryParse(
        a['janela_inicio_agendada']?.toString() ?? '',
      );

      final horarioB = DateTime.tryParse(
        b['janela_inicio_agendada']?.toString() ?? '',
      );

      if (horarioA == null || horarioB == null) return 0;

      return horarioA.compareTo(horarioB);
    });

    return resultadoFinal;
  }

  void _escutarMudancas() {
    _perfilSubscription = _notifier.onProfilesChange().listen(
      _processarEventoRealtime,
    );

    _osSubscription = _notifier.onOrdensServicoChange().listen(
      _processarEventoRealtime,
    );

    _execucaoSubscription = _notifier.onExecucoesOSChange().listen(
      _processarEventoRealtime,
    );
  }

  Future<void> _processarEventoRealtime(Map<String, dynamic> dados) async {
    if (_empresaId == null) {
      return;
    }

    final novo = dados['new'] as Map<String, dynamic>? ?? {};

    final antigo = dados['old'] as Map<String, dynamic>? ?? {};

    final empresaEvento = novo['empresa_id'] ?? antigo['empresa_id'];

    if (empresaEvento == null) {
      return;
    }

    if (empresaEvento.toString() != _empresaId) {
      return;
    }

    debugPrint('Realtime recebido: ${dados['event']}');

    await _carregarDados();
  }

  // COMPARTILHAR PDF
  void compartilharOS(int osId) async {
    try {
      final servico = ServicoCompartilhamentoOS();

      final link = await ServicoCompartilhamentoOS().obterOuCriarLink(osId);

      if (!mounted) return;

      showDialog(
        context: context,
        builder: (_) {
          return AlertDialog(
            title: const Text("Compartilhar OS"),
            content: SelectableText(link),
            actions: [
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: link));
                },
                child: const Text("Copiar link"),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Fechar"),
              ),
            ],
          );
        },
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Erro ao gerar link de compartilhamento")),
      );
    }
  }

  //===========================================================@override
  //Build da tela (Scaffold + Layouts)
  //============================================================@override
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.cardEscuro,
        title: AdminSearchBarWidget(
          controller: _buscaController,
          onChanged: _filtrarOrdensServico,
        ),
        actions: buildAppBarActions(context), // ✅ agora vem do arquivo separado
      ),
      body: ResponsiveLayout(
        builder: (context, size, w, h, isMobile, isTablet, isDesktop) {
          if (isMobile) {
            return SingleChildScrollView(
              padding: EdgeInsets.all(w * 4),
              child: Column(
                children: [
                  buildCalendarioBR(
                    selectedDay: _dataSelecionada,
                    onDaySelected: (date) {
                      setState(() => _dataSelecionada = date);
                    },
                  ),
                  SizedBox(height: h * 2),
                  buildListaTecnicos(_tecnicos),
                  SizedBox(height: h * 2),
                  PainelResumoWidget(
                    usuarios: _usuarios,
                    ordensServico: _ordensServico,
                  ),
                  SizedBox(height: h * 2),
                  buildListaOSDia(_ordensServico, _dataSelecionada),
                ],
              ),
            );
          }

          if (isTablet) {
            return Row(
              children: [
                Expanded(
                  flex: 4,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(w * 3),
                    child: Column(
                      children: [
                        buildCalendarioBR(
                          selectedDay: _dataSelecionada,
                          onDaySelected: (date) {
                            setState(() => _dataSelecionada = date);
                          },
                        ),
                        SizedBox(height: h * 2),
                        buildListaTecnicos(_tecnicos),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  flex: 6,
                  child: Padding(
                    padding: EdgeInsets.all(w * 3),
                    child: Column(
                      children: [
                        PainelResumoWidget(
                          usuarios: _usuarios,
                          ordensServico: _ordensServico,
                        ),
                        SizedBox(height: h * 2),
                        buildListaOSDia(_ordensServico, _dataSelecionada),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }
          ;
          //======================================================================
          //=========Layout Desktop + FAB===================================context
          //=======================================================================
          // DESKTOP
          return SingleChildScrollView(
            padding: EdgeInsets.all(w * 2.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // KPI
                PainelResumoWidget(
                  usuarios: _usuarios,
                  ordensServico: _ordensServico,
                ),

                SizedBox(height: h * 3),

                // CALENDÁRIO + TÉCNICOS
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 4,
                      child: buildCalendarioBR(
                        selectedDay: _dataSelecionada,
                        onDaySelected: (date) {
                          setState(() => _dataSelecionada = date);
                        },
                      ),
                    ),

                    SizedBox(width: w * 2),

                    Expanded(flex: 6, child: buildListaTecnicos(_tecnicos)),
                  ],
                ),

                SizedBox(height: h * 3),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppCores.cardEscuro,
                        AppCores.cardEscuro.withOpacity(0.85),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: AppCores.primaria.withOpacity(0.15),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.assignment_rounded,
                            color: AppCores.primaria,
                          ),
                          SizedBox(width: 10),
                          Text(
                            "Ordens de Serviço do Dia",
                            style: TextStyle(
                              color: AppCores.textoBranco,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),

                      SizedBox(height: h * 2),

                      buildListaOSDia(_ordensServico, _dataSelecionada),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const TelaCadastroOS()),
          );
        },
        backgroundColor: AppCores.primaria,
        icon: const Icon(Icons.add),
        label: const Text("Nova O.S"),
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;

    _osSubscription?.cancel();
    _perfilSubscription?.cancel();
    _execucaoSubscription?.cancel();

    super.dispose();
  }

  void _filtrarOrdensServico(String texto) {
    final busca = texto.trim().toLowerCase();

    if (busca.isEmpty) {
      setState(() {
        _ordensServico = List<Map<String, dynamic>>.from(
          _ordensServicoOriginal,
        );
      });
      return;
    }

    setState(() {
      _ordensServico = _ordensServicoOriginal.where((os) {
        final nomeSegurado = (os['nome_segurado'] ?? '')
            .toString()
            .toLowerCase();

        final numeroOs = (os['numero_os'] ?? os['numero_assistencia'] ?? '')
            .toString()
            .toLowerCase();

        final telefone = (os['telefone'] ?? '').toString().replaceAll(
          RegExp(r'[^0-9]'),
          '',
        );

        final buscaTelefone = busca.replaceAll(RegExp(r'[^0-9]'), '');

        final encontrouNome = nomeSegurado.contains(busca);
        final encontrouOs = numeroOs.contains(busca);

        final encontrouTelefone =
            buscaTelefone.isNotEmpty && telefone.contains(buscaTelefone);

        return encontrouNome || encontrouOs || encontrouTelefone;
      }).toList();
    });
  }
}
