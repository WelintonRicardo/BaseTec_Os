// lib/funcionalidades/tecnico/apresentacao/widgets/detalhes_os_widgets.dart
//
// Peças da tela de detalhes da OS do técnico (azul + roxo).

import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import 'painel_tecnico_novo.dart';

/// Etapas: A caminho, No local, Execução, Finalizada.
class EtapasOS extends StatelessWidget {
  const EtapasOS({super.key, required this.atual});

  /// -1 = ainda não saiu; 0..3 = etapa em andamento.
  final int atual;

  static int deStatus(String status, {required bool finalizada}) {
    final s = status
        .trim()
        .toUpperCase()
        .replaceAll('_', ' ')
        .replaceAll('-', ' ');
    if (finalizada) return 3;
    if (s == 'EM EXECUCAO') return 2;
    if (s == 'NO LOCAL' || s == 'CHEGOU' || s == 'EM ATENDIMENTO') return 1;
    if (s == 'EM DESLOCAMENTO' || s == 'A CAMINHO') return 0;
    return -1;
  }

  @override
  Widget build(BuildContext context) {
    const nomes = ['A caminho', 'No local', 'Execução', 'Finalizada'];

    return Row(
      children: [
        for (var i = 0; i < nomes.length; i++)
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 2,
                        color: i == 0
                            ? Colors.transparent
                            : (i <= atual
                                ? TecnicoCores.azul
                                : AppCores.bordaEscura),
                      ),
                    ),
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i <= atual
                            ? TecnicoCores.azul
                            : AppCores.fundoEscuro,
                        border: Border.all(
                          color: i <= atual || i == atual + 1
                              ? TecnicoCores.azul
                              : AppCores.textoCinza,
                          width: 2,
                        ),
                      ),
                      child: i < atual
                          ? const Icon(Icons.check,
                              size: 12, color: Colors.white)
                          : null,
                    ),
                    Expanded(
                      child: Container(
                        height: 2,
                        color: i == nomes.length - 1
                            ? Colors.transparent
                            : (i < atual
                                ? TecnicoCores.azul
                                : AppCores.bordaEscura),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  nomes[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: i == atual || (atual < 0 && i == 0)
                        ? FontWeight.w800
                        : FontWeight.w400,
                    color: i <= atual || (atual < 0 && i == 0)
                        ? TecnicoCores.azul
                        : AppCores.textoSecundario,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class CartaoDetalhe extends StatelessWidget {
  const CartaoDetalhe({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: child,
    );
  }
}

class BlocoInfo extends StatelessWidget {
  const BlocoInfo({
    super.key,
    required this.icone,
    required this.titulo,
    required this.texto,
    this.etiqueta,
  });

  final IconData icone;
  final String titulo;
  final String texto;
  final String? etiqueta;

  @override
  Widget build(BuildContext context) {
    return CartaoDetalhe(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, color: AppCores.textoSecundario, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      titulo,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (etiqueta != null && etiqueta!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: TecnicoCores.azul.withValues(alpha: .2),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          etiqueta!,
                          style: const TextStyle(
                            color: TecnicoCores.azul,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  texto,
                  style: const TextStyle(color: Colors.white70, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class FichaInfo extends StatelessWidget {
  const FichaInfo({
    super.key,
    required this.icone,
    required this.rotulo,
    required this.valor,
  });

  final IconData icone;
  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return CartaoDetalhe(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Icon(icone, color: AppCores.textoSecundario, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rotulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 11.5,
                  ),
                ),
                Text(
                  valor,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class BotaoContato extends StatelessWidget {
  const BotaoContato({
    super.key,
    required this.icone,
    required this.texto,
    required this.aoTocar,
    this.cor,
  });

  final IconData icone;
  final String texto;
  final VoidCallback aoTocar;
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final c = cor ?? Colors.white;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: aoTocar,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: AppCores.superficie,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppCores.bordaEscura),
        ),
        child: Column(
          children: [
            Icon(icone, color: c, size: 24),
            const SizedBox(height: 3),
            Text(texto, style: TextStyle(color: c, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}
