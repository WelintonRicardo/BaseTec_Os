import '../../../../compartilhado/atualizacao/atualizacao_app.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../controle/tecnico_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../compartilhado/alerta/aviso_sonoro.dart';
import '../../../../compartilhado/alerta/banner_aviso_sonoro.dart';
import '../../../../compartilhado/alerta/painel_avisos_os.dart';
import '../../../../compartilhado/alerta/push_notificacoes.dart';

import '../widgets/painel_tecnico_novo.dart';
import 'tecnico_agenda_card.dart';
import 'tecnico_os_card.dart';
import '../widgets/tecnico_resumo_rota_card.dart';
import 'drawer_tecnico.dart';

import 'package:basetec_os/funcionalidades/almoco/almoco_service.dart';
import 'package:basetec_os/funcionalidades/almoco/card_almoco.dart';
import 'package:basetec_os/funcionalidades/gastos/apresentacao/telas/tela_controle_gastos.dart';
import 'tecnico_os_detalhes.dart';
import 'package:basetec_os/funcionalidades/rota/config_rotas.dart';
import 'package:basetec_os/funcionalidades/rota/servicos/rastreamento_deslocamento_service.dart';

/// ======================================================
/// TELA PRINCIPAL DO TÉCNICO
/// ======================================================

class TelaTecnico extends StatelessWidget {
  const TelaTecnico({super.key});

  // ===================================================
  // RECUPERAR RASTREAMENTO GPS
  // ===================================================
  //
  // Envia ao Supabase os trechos que ficaram pendentes e retoma
  // a coleta do GPS se o app foi fechado no meio de um deslocamento.
  // Qualquer falha aqui é apenas registrada e não afeta a tela.

  static Future<void> _recuperarRastreamento() async {
    try {
      final rastreamento = RastreamentoDeslocamentoService.instancia;

      await rastreamento.sincronizarPendentes();
      await rastreamento.retomarSeNecessario();
    } catch (e) {
      debugPrint('ERRO AO RECUPERAR RASTREAMENTO: $e');
    }
  }

  // ===================================================
  // ALMOÇO: AVISO DE FIM E RETOMADA DO DESLOCAMENTO
  // ===================================================

  static void _iniciarAlmoco(BuildContext context) {
    final monitor = AlmocoMonitor.instancia;

    monitor.aoRetomarOS = (osId, numero) async {
      if (!context.mounted) return;

      final retomar = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Bom retorno!'),
          content: Text(
            'A OS ${numero ?? osId} voltou para "pendente" quando você '
            'foi almoçar. Quer retomar o deslocamento para ela agora?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Depois'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Abrir a OS'),
            ),
          ],
        ),
      );

      if (retomar != true || !context.mounted) return;

      try {
        final os = await Supabase.instance.client
            .from('ordens_servico')
            .select()
            .eq('id', osId)
            .maybeSingle();

        if (os == null || !context.mounted) return;

        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                TecnicoOSDetalhesAoVivo(os: Map<String, dynamic>.from(os)),
          ),
        );
      } catch (e) {
        debugPrint('ALMOÇO: não foi possível abrir a OS $osId: $e');
      }
    };

    monitor.iniciar();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) {
        // Carrega as regras de rota da empresa (custo do km, etc.).
        ConfigRotaEmpresa.carregar();
        final controller = TecnicoController();
        controller.inicializar();

        // Não bloqueia a abertura da tela.
        _recuperarRastreamento();

        // Caixas de aviso quando a base mexer nas OS do técnico.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) PainelAvisosOS.instalar(context);
        });

        // Ajustes e avisos são de cada usuário (técnico A não vê os do B).
        AvisoSonoro.definirUsuario(
          Supabase.instance.client.auth.currentUser?.id,
        );

        // Se já deu permissão antes, mantém este aparelho cadastrado no push.
        PushNotificacoes.sincronizarSePermitido();

        // Almoço: vigia o fim do intervalo (aviso em volume máximo).
        _iniciarAlmoco(context);

        // APK Android: avisa quando existe versão nova (a web se atualiza sozinha).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) AtualizacaoApp.verificar(context);
        });

        return controller;
      },
      child: const _TelaTecnicoBody(),
    );
  }
}

class _TelaTecnicoBody extends StatefulWidget {
  const _TelaTecnicoBody();

  @override
  State<_TelaTecnicoBody> createState() => _TelaTecnicoBodyState();
}

class _TelaTecnicoBodyState extends State<_TelaTecnicoBody> {
  final _chaveAgenda = GlobalKey();

  void _abrir(Widget tela) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => tela));
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<TecnicoController>();

    // ===================================================
    // CARREGAMENTO INICIAL
    // ===================================================

    if (controller.loading) {
      return const Scaffold(
        backgroundColor: AppCores.fundoEscuro,
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    // ===================================================
    // ERRO NA INICIALIZAÇÃO
    // ===================================================

    if (controller.erroInicializacao != null) {
      return Scaffold(
        backgroundColor: AppCores.fundoEscuro,
        appBar: AppBar(
          elevation: 0,
          backgroundColor: AppCores.cardEscuro,
          title: const Text(
            'BaseTec OS',
            style: TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.orange,
                  size: 54,
                ),

                const SizedBox(height: 20),

                const Text(
                  'Não foi possível carregar sua área técnica.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 12),

                Text(
                  controller.erroInicializacao!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                  ),
                ),

                const SizedBox(height: 24),

                ElevatedButton.icon(
                  onPressed: controller.inicializar,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // ===================================================
    // TELA PRINCIPAL
    // ===================================================

    final doDia = osDoDia(controller.osList, controller.selectedDate);
    // Na ordem da rota, igual à lista de cartões logo abaixo.
    int parada(Map<String, dynamic> o) =>
        int.tryParse('${o['ordem_rota'] ?? ''}') ?? 9999;
    final pendentes = doDia.where((o) => !osConcluida(o)).toList()
      ..sort((a, b) {
        final p = parada(a).compareTo(parada(b));
        return p != 0
            ? p
            : '${a['janela_inicio_agendada']}'
                .compareTo('${b['janela_inicio_agendada']}');
      });
    final proxima = pendentes.isEmpty
        ? null
        : (pendentes.firstWhere(osEmServico, orElse: () => pendentes.first));
    final nomeTecnico = controller.dadosTecnico?['nome']?.toString() ?? '';

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      drawer: DrawerTecnico(
        nomeTecnico: controller.dadosTecnico?['nome']?.toString() ?? 'Técnico',
      ),

      // ===================================================
      // APP BAR
      // ===================================================

      appBar: AppBar(
        elevation: 0,
        backgroundColor: AppCores.cardEscuro,

        leading: Builder(
          builder: (context) {
            return IconButton(
              icon: const Icon(
                Icons.menu,
                color: AppCores.textoBranco,
              ),
              onPressed: () {
                Scaffold.of(context).openDrawer();
              },
            );
          },
        ),

        title: const Text(
          'BaseTec OS',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.bold,
          ),
        ),

        actions: [
          IconButton(
            tooltip: 'Controle de gastos',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const TelaControleGastos(),
                ),
              );
            },
            icon: const Icon(
              Icons.account_balance_wallet_outlined,
              color: AppCores.textoBranco,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: CircleAvatar(
              radius: 16,
              backgroundColor: AppCores.secundaria,
              child: Text(
                (controller.dadosTecnico?['nome']?.toString() ?? 'T')
                    .trim()
                    .padRight(1)[0]
                    .toUpperCase(),
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ],
      ),

      // ===================================================
      // BODY
      // ===================================================

      body: RefreshIndicator(
        onRefresh: controller.inicializar,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const BannerAvisoSonoro(),

              const CardAlmocoTecnico(),

              SaudacaoTecnico(nome: nomeTecnico),

              const SizedBox(height: 12),

              IndicadoresDoDia(
                km: controller.kmEstimadosDia,
                minutos: controller.minutosEstimadosDia,
                atendimentos: doDia.length,
                emServico: doDia.where(osEmServico).length,
                concluidos: doDia
                    .where((o) => osConcluida(o) &&
                        (o['status'] ?? '').toString().toUpperCase().startsWith('CONCLU'))
                    .length,
              ),

              const SizedBox(height: 12),

              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: const Text(
                    'Detalhes da rota do dia',
                    style: TextStyle(color: AppCores.textoSecundario, fontSize: 14),
                  ),
                  iconColor: AppCores.textoSecundario,
                  collapsedIconColor: AppCores.textoSecundario,
                  children: [
              TecnicoResumoRotaCard(
                totalAtendimentos: controller.totalAtendimentosDia,
                minutosEstimados: controller.minutosEstimadosDia,
                kmEstimados: controller.kmEstimadosDia,
                rotaOtimizada: controller.rotaOtimizada,
                minutosDeslocamentoEstimado: controller.tempoDeslocamentoDia,
                minutosServico: controller.tempoServicoDia,
                kmRodado: controller.kmRodadoDia,
                kmEstimadoNoRealizado: controller.kmEstimadoNoRealizadoDia,
                trechosSemRotaReal: controller.trechosSemRotaRealDia,
                minutosDeslocados: controller.minutosDeslocadosDia,
                emDeslocamento: controller.deslocamentoEmAndamento,
                valorPorKm: ConfigRotaEmpresa.atual.valorKm,
              ),
                  ],
                ),
              ),

              const SizedBox(height: 8),

              KeyedSubtree(
                key: _chaveAgenda,
                child: TecnicoAgendaCard(
                selectedDate: controller.selectedDate,
                dataCadastro: controller.dataCadastro ?? DateTime.now(),
                onDateSelected: controller.alterarData,
                ),
              ),

              const SizedBox(height: 14),

              // Com uma OS só, o cartão logo abaixo já mostra tudo.
              if (pendentes.length > 1) ...[
                ProximoAtendimento(
                  os: proxima,
                  aoAbrir: (os) => _abrir(TecnicoOSDetalhesAoVivo(os: os)),
                ),
                const SizedBox(height: 14),
              ],

              TecnicoOSCard(
                selectedDate: controller.selectedDate,
                osList: controller.osList,
              ),

              if (controller.osList.isEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 30),
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppCores.cardEscuro,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppCores.bordaEscura,
                    ),
                  ),
                  child: const Column(
                    children: [
                      Icon(
                        Icons.assignment_outlined,
                        color: Colors.white54,
                        size: 48,
                      ),
                      SizedBox(height: 14),
                      Text(
                        'Nenhuma OS encontrada',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
            ),
          ),
        ),
      ),
    );
  }
}