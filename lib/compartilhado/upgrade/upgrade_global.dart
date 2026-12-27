import 'package:flutter/material.dart';

import '../../funcionalidades/configuracoes/apresentacao/telas/tela_minha_assinatura.dart';
import '../../funcionalidades/configuracoes/assinatura/dados/empresa_repositorio.dart';
import '../tema_cores.dart';

/// Botão "Fazer upgrade" que acompanha todas as telas do sistema.
///
/// Só aparece para o GESTOR (dono da empresa). Técnicos, administradores
/// e telas de login nunca mostram o botão. Ele também some nas telas de
/// assinatura/pagamento para não cobrir os botões de contratar.
class UpgradeGlobal {
  UpgradeGlobal._();

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static final ValueNotifier<bool> _gestor = ValueNotifier(false);
  static final ValueNotifier<bool> _ilimitado = ValueNotifier(false);
  static final ValueNotifier<int> _ocultos = ValueNotifier(0);

  /// Chamado após o login: informa se o usuário é o gestor.
  static void definirUsuario({required bool ehGestor}) {
    _gestor.value = ehGestor;

    if (!ehGestor) {
      _ilimitado.value = false;
      return;
    }

    _atualizarPlano();
  }

  static Future<void> _atualizarPlano() async {
    try {
      final info = await EmpresaRepositorio().obterAssinatura();

      _ilimitado.value = info?.acessoIlimitado == true;
    } catch (_) {
      // Sem a consulta, o botão continua visível.
    }
  }

  static void _abrir() {
    navigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => const TelaMinhaAssinatura()),
    );
  }

  static void _mudarOcultos(int delta) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ocultos.value = (_ocultos.value + delta).clamp(0, 999);
    });
  }
}

/// Envolva telas de assinatura/pagamento com este widget para o botão
/// de upgrade não aparecer nelas.
class OcultarUpgrade extends StatefulWidget {
  const OcultarUpgrade({super.key, required this.child});

  final Widget child;

  @override
  State<OcultarUpgrade> createState() => _OcultarUpgradeState();
}

class _OcultarUpgradeState extends State<OcultarUpgrade> {
  @override
  void initState() {
    super.initState();
    UpgradeGlobal._mudarOcultos(1);
  }

  @override
  void dispose() {
    UpgradeGlobal._mudarOcultos(-1);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Botão "Fazer upgrade" para colocar na AppBar / cabeçalho das telas.
/// Fica invisível para quem não é gestor (e para empresas ilimitadas).
class BotaoUpgradeAppBar extends StatelessWidget {
  const BotaoUpgradeAppBar({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: UpgradeGlobal._gestor,
      builder: (context, gestor, _) {
        return ValueListenableBuilder<bool>(
          valueListenable: UpgradeGlobal._ilimitado,
          builder: (context, ilimitado, _) {
            if (!gestor || ilimitado) return const SizedBox.shrink();

            final compacto = MediaQuery.of(context).size.width < 760;

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Center(
                child: _Pilula(
                  compacto: compacto,
                  onTap: UpgradeGlobal._abrir,
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _Pilula extends StatelessWidget {
  const _Pilula({required this.onTap, this.compacto = false});

  final VoidCallback onTap;
  final bool compacto;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Tooltip(
        message: 'Fazer upgrade do plano',
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppCores.primaria, AppCores.secundaria],
            ),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: AppCores.primaria.withValues(alpha: 0.45),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compacto ? 10 : 16,
                vertical: 9,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.rocket_launch_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  if (!compacto) ...[
                    const SizedBox(width: 8),
                    const Text(
                      'Fazer upgrade',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
