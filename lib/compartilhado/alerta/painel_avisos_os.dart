import 'package:flutter/material.dart';

import '../tema_cores.dart';
import 'aviso_sonoro.dart';

/// Caixas de aviso das OS que mudaram. Ficam sobre qualquer tela do app
/// até a base tocar nelas; enquanto isso o som continua tocando.
class PainelAvisosOS {
  static OverlayEntry? _entrada;

  static void instalar(BuildContext context) {
    if (_entrada != null) return;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    _entrada = OverlayEntry(builder: (_) => const _CaixasAviso());
    overlay.insert(_entrada!);
  }

  static void remover() {
    _entrada?.remove();
    _entrada = null;
    AvisoSonoro.reconhecerTodos();
  }
}

class _CaixasAviso extends StatelessWidget {
  const _CaixasAviso();

  static const int _maximoVisivel = 3;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<AvisoOS>>(
      valueListenable: AvisoSonoro.pendentes,
      builder: (context, lista, _) {
        if (lista.isEmpty) return const SizedBox.shrink();

        final visiveis = lista.take(_maximoVisivel).toList();
        final restantes = lista.length - visiveis.length;

        return Material(
          type: MaterialType.transparency,
          child: SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final aviso in visiveis) _Caixa(aviso: aviso),
                      if (restantes > 0 || lista.length > 1)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Row(
                            children: [
                              if (restantes > 0)
                                Expanded(
                                  child: Text(
                                    '+ $restantes aviso(s)',
                                    style: const TextStyle(
                                      color: AppCores.textoBranco,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                )
                              else
                                const Spacer(),
                              TextButton(
                                onPressed: AvisoSonoro.reconhecerTodos,
                                child: const Text('Dispensar todos'),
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
      },
    );
  }
}

class _Caixa extends StatelessWidget {
  const _Caixa({required this.aviso});

  final AvisoOS aviso;

  Color get _cor {
    if (aviso.nova) return AppCores.primaria;
    return switch (aviso.tipo) {
      'cancelada' || 'excluida' || 'orcamento_recusado' => AppCores.despesa,
      'concluida' || 'orcamento_aprovado' => AppCores.concluido,
      'alerta' => AppCores.alerta,
      _ => AppCores.secundaria,
    };
  }

  @override
  Widget build(BuildContext context) {
    final cor = _cor;
    final hora =
        '${aviso.quando.hour.toString().padLeft(2, '0')}:${aviso.quando.minute.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppCores.cardEscuro,
        elevation: 10,
        shadowColor: Colors.black,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => AvisoSonoro.reconhecer(aviso.id),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cor.withValues(alpha: 0.7), width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      aviso.nova
                          ? Icons.add_task_rounded
                          : switch (aviso.tipo) {
                              'cancelada' => Icons.cancel_rounded,
                              'excluida' => Icons.delete_forever_rounded,
                              _ => Icons.notifications_active_rounded,
                            },
                      color: cor,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        aviso.titulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: cor,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    Text(
                      hora,
                      style: const TextStyle(
                        color: AppCores.textoCinza,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                if (aviso.cliente.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    aviso.cliente,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppCores.textoBranco,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  aviso.mudanca,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Toque para dispensar e parar o som',
                  style: TextStyle(color: AppCores.textoCinza, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
