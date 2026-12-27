import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../compartilhado/upgrade/upgrade_global.dart';
import 'package:basetec_os/funcionalidades/autenticacao/sessao_unica/sessao_unica.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import 'tela_minha_assinatura.dart';

/// ======================================================
/// ACESSO SUSPENSO
/// Mostrada no lugar do app quando o teste grátis terminou, a assinatura
/// foi cancelada ou há pagamento em atraso além da tolerância.
/// O gestor consegue abrir "Planos e assinatura" para regularizar.
/// Quem não é gestor vê apenas o aviso e a opção de sair.
/// ======================================================
class TelaBloqueioAcesso extends StatelessWidget {
  const TelaBloqueioAcesso({
    super.key,
    required this.mensagem,
    required this.podePagar,
    required this.aoVerificar,
  });

  final String mensagem;
  final bool podePagar;

  /// Chamado quando a pessoa volta e quer checar de novo (ex.: depois de pagar).
  final VoidCallback aoVerificar;

  @override
  Widget build(BuildContext context) {
    return OcultarUpgrade(
      child: Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline_rounded,
                      size: 60, color: Colors.orange),
                  const SizedBox(height: 16),
                  const Text('Acesso suspenso',
                      style: TextStyle(
                          color: AppCores.textoPrincipal,
                          fontSize: 22,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  Text(
                    podePagar
                        ? mensagem
                        : 'O acesso da sua empresa está suspenso. '
                            'Avise o responsável pela conta para regularizar a assinatura.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: AppCores.textoSecundario, height: 1.5),
                  ),
                  const SizedBox(height: 8),
                  const Text('Seus dados continuam guardados com segurança.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppCores.textoCinza, fontSize: 12)),
                  const SizedBox(height: 24),
                  if (podePagar)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          await Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => const TelaMinhaAssinatura(),
                          ));
                          aoVerificar();
                        },
                        icon: const Icon(Icons.workspace_premium_rounded),
                        label: const Text('Planos e pagamento'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppCores.primaria,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: aoVerificar,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Já paguei, verificar de novo'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () async {
                      await SessaoUnica.instancia.liberar();
                      await Supabase.instance.client.auth.signOut();
                    },
                    child: const Text('Sair'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ));
  }
}
