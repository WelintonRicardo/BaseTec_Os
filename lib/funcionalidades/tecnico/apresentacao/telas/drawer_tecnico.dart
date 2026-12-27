import '../../../../compartilhado/alerta/aviso_sonoro.dart';
import '../../../../compartilhado/alerta/push_notificacoes.dart';
import 'package:basetec_os/funcionalidades/configuracoes/apresentacao/telas/tela_avisos_sonoros.dart';
import 'package:basetec_os/funcionalidades/autenticacao/sessao_unica/sessao_unica.dart';
import 'package:basetec_os/funcionalidades/equipe/sessao_trabalho_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../compartilhado/tema/theme_controller.dart';

import 'package:basetec_os/funcionalidades/almoco/almoco_service.dart';
import 'package:basetec_os/funcionalidades/almoco/tela_almoco_tecnico.dart';
import 'package:basetec_os/funcionalidades/gastos/apresentacao/telas/tela_controle_gastos.dart';

import '../../../../compartilhado/tema_cores.dart';

/// Menu lateral do técnico. Só mostra o que realmente funciona.
class DrawerTecnico extends StatelessWidget {
  final String nomeTecnico;

  const DrawerTecnico({super.key, this.nomeTecnico = 'Técnico'});

  Future<void> _sair(BuildContext context) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text(
          'Sair do BaseTec OS?',
          style: TextStyle(color: AppCores.textoBranco),
        ),
        content: const Text(
          'Você precisará entrar novamente para ver suas ordens.',
          style: TextStyle(color: AppCores.textoSecundario),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Sair',
              style: TextStyle(color: AppCores.despesa),
            ),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    final navigator = Navigator.of(context);

    await SessaoTrabalhoService.instancia.encerrarSessao();
    await PushNotificacoes.cancelarDesteAparelho();
    AvisoSonoro.definirUsuario(null);
    AlmocoMonitor.instancia.parar();
    AlmocoService.esquecer();
    await SessaoUnica.instancia.liberar();
    await Supabase.instance.client.auth.signOut();

    // A tela de entrada reage ao logout; isto só limpa telas empilhadas.
    navigator.popUntil((rota) => rota.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final email = Supabase.instance.client.auth.currentUser?.email ?? '';
    final escuro = context.watch<ThemeController>().isDark;
    final inicial = nomeTecnico.trim().isEmpty
        ? 'T'
        : nomeTecnico.trim()[0].toUpperCase();

    return Drawer(
      backgroundColor: AppCores.navbar,
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
              decoration: BoxDecoration(
                gradient: AppCores.gradienteCard,
                border: const Border(
                  bottom: BorderSide(color: AppCores.bordaEscura),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: AppCores.primaria,
                    child: Text(
                      inicial,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    nomeTecnico,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppCores.textoBranco,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (email.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 10),

            _item(
              icone: Icons.dashboard_rounded,
              titulo: 'Meu painel',
              ativo: true,
              onTap: () => Navigator.pop(context),
            ),

            _item(
              icone: Icons.account_balance_wallet_outlined,
              titulo: 'Controle de gastos',
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const TelaControleGastos(),
                  ),
                );
              },
            ),

            _item(
              icone: Icons.restaurant_rounded,
              titulo: 'Almoço',
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const TelaAlmocoTecnico(),
                  ),
                );
              },
            ),

            _item(
              icone: Icons.volume_up_outlined,
              titulo: 'Avisos sonoros',
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const TelaAvisosSonoros(tecnico: true),
                  ),
                );
              },
            ),

            const Spacer(),

            const Divider(color: AppCores.bordaEscura, height: 1),

            _item(
              icone: escuro ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              titulo: escuro ? 'Modo claro' : 'Modo escuro',
              cor: AppCores.alerta,
              onTap: () => context.read<ThemeController>().toggleTheme(),
            ),

            _item(
              icone: Icons.logout_rounded,
              titulo: 'Sair',
              cor: AppCores.despesa,
              onTap: () => _sair(context),
            ),

            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _item({
    required IconData icone,
    required String titulo,
    required VoidCallback onTap,
    bool ativo = false,
    Color? cor,
  }) {
    final corItem =
        cor ?? (ativo ? AppCores.primaria : AppCores.textoPrincipal);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Material(
        color: ativo ? AppCores.primaria.withOpacity(0.12) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          leading: Icon(icone, color: corItem),
          title: Text(
            titulo,
            style: TextStyle(
              color: corItem,
              fontWeight: ativo ? FontWeight.bold : FontWeight.w500,
            ),
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}