
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../controle/tecnico_controller.dart';

import 'tecnico_header_card.dart';
import 'tecnico_agenda_card.dart';
import 'tecnico_os_card.dart';
import '../widgets/tecnico_resumo_rota_card.dart';
import '../widgets/dashboard/tecnico_atalhos_widget.dart';
import '../widgets/drawer_tecnico.dart';

import 'package:basetec_os/funcionalidades/gastos/apresentacao/telas/tela_controle_gastos.dart';

/// ======================================================
/// TELA PRINCIPAL DO TÉCNICO
/// ======================================================

class TelaTecnico extends StatelessWidget {
  const TelaTecnico({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) {
        final controller = TecnicoController();
        controller.inicializar();
        return controller;
      },
      child: const _TelaTecnicoBody(),
    );
  }
}

class _TelaTecnicoBody extends StatelessWidget {
  const _TelaTecnicoBody();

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

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      drawer: const DrawerTecnico(),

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
          // =================================================
          // CONTROLE DE GASTOS
          // =================================================

          TextButton.icon(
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
              size: 22,
            ),
            label: const Text(
              'Gastos',
              style: TextStyle(
                color: AppCores.textoBranco,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),

          // =================================================
          // NOTIFICAÇÕES
          // =================================================

          IconButton(
            tooltip: 'Notificações',
            onPressed: () {},
            icon: const Icon(
              Icons.notifications_none,
              color: AppCores.textoBranco,
            ),
          ),

          // =================================================
          // PERFIL
          // =================================================

          const Padding(
            padding: EdgeInsets.only(right: 12),
            child: CircleAvatar(
              radius: 16,
              child: Icon(Icons.person),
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const TecnicoHeaderCard(),

              const SizedBox(height: 20),

              const TecnicoAtalhosWidget(),

              const SizedBox(height: 20),

              TecnicoResumoRotaCard(
                totalAtendimentos: controller.totalAtendimentosDia,
                minutosEstimados: controller.minutosEstimadosDia,
                kmEstimados: controller.kmEstimadosDia,
                rotaOtimizada: controller.rotaOtimizada,
              ),

              const SizedBox(height: 20),

              TecnicoAgendaCard(
                selectedDate: controller.selectedDate,
                dataCadastro: controller.dataCadastro ?? DateTime.now(),
                onDateSelected: controller.alterarData,
              ),

              const SizedBox(height: 20),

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
    );
  }
}
