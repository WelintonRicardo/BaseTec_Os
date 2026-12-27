import 'package:flutter/material.dart';

import '../../compartilhado/tema_cores.dart';
import 'sessao_trabalho_service.dart';

/// Aviso mostrado uma vez a cada funcionário (por aparelho) explicando
/// o registro de jornada e de local.
class AvisoJornada {
  static Future<void> mostrarSeNecessario(BuildContext context) async {
    final servico = SessaoTrabalhoService.instancia;

    if (await servico.avisoAceito()) return;
    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text('Registro de jornada',
            style: TextStyle(color: AppCores.textoPrincipal)),
        content: const SingleChildScrollView(
          child: Text(
            'Para a empresa acompanhar a jornada de trabalho, o BaseTec registra:\n\n'
            '• o horário em que você entra e sai do sistema;\n'
            '• sua localização aproximada nesses momentos e, a cada minuto, '
            'enquanto o app estiver aberto (o gestor vê onde você está '
            'durante o expediente).\n\n'
            'Somente o gestor da sua empresa vê esses dados. Eles são apagados '
            'automaticamente após 90 dias. Para registrar o local, permita a '
            'localização quando o aparelho pedir.',
            style: TextStyle(color: AppCores.textoSecundario, height: 1.4),
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Entendi'),
          ),
        ],
      ),
    );

    await servico.aceitarAviso();
  }
}
