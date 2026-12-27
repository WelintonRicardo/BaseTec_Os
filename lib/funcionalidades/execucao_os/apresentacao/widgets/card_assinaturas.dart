import 'package:flutter/material.dart';

import 'package:signature/signature.dart';

import '../../../../compartilhado/tema_cores.dart';
import 'assinatura_tela_cheia.dart';

class CardAssinaturas extends StatefulWidget {
  final SignatureController assinaturaClienteController;

  final SignatureController assinaturaTecnicoController;

  final VoidCallback onLimparCliente;

  final VoidCallback onLimparTecnico;

  /// Nome de quem acompanhou o atendimento (sai impresso com a assinatura).
  final TextEditingController? nomeClienteController;

  /// Avisa que a assinatura mudou (para salvar o rascunho).
  final VoidCallback? aoAssinar;

  const CardAssinaturas({
    super.key,
    required this.assinaturaClienteController,
    required this.assinaturaTecnicoController,
    required this.onLimparCliente,
    required this.onLimparTecnico,
    this.nomeClienteController,
    this.aoAssinar,
  });

  @override
  State<CardAssinaturas> createState() => _CardAssinaturasState();
}

class _CardAssinaturasState extends State<CardAssinaturas> {
  Size _campoCliente = const Size(300, 220);
  Size _campoTecnico = const Size(300, 220);

  Future<void> _telaCheia({
    required String titulo,
    required SignatureController controller,
    required Size campo,
    String? nome,
  }) async {
    final pontos = await abrirAssinaturaTelaCheia(
      context,
      titulo: titulo,
      nome: nome,
    );

    if (pontos == null || pontos.isEmpty) return;

    controller.points = ajustarPontosAoCampo(pontos, campo);
    widget.aoAssinar?.call();
  }

  Widget _buildAssinatura({
    required String titulo,
    required SignatureController controller,
    required VoidCallback onLimpar,
    required ValueChanged<Size> aoMedir,
    required Size campo,
    Widget? antes,
    String? nomeNaTelaCheia,
  }) {
    return Card(
      color: AppCores.cardEscuro,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titulo,
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            if (antes != null) ...[
              const SizedBox(height: 12),
              antes,
            ],
            const SizedBox(height: 16),
            Container(
              height: 220,
              decoration: BoxDecoration(
                color: AppCores.fundoEscuro,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white24),
              ),
              child: LayoutBuilder(builder: (context, c) {
                final tamanho = Size(c.maxWidth, c.maxHeight);
                if (tamanho != campo) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) aoMedir(tamanho);
                  });
                }

                return Signature(
                  controller: controller,
                  backgroundColor: Colors.transparent,
                );
              }),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppCores.primaria,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => _telaCheia(
                      titulo: titulo,
                      controller: controller,
                      campo: campo,
                      nome: nomeNaTelaCheia,
                    ),
                    icon: const Icon(Icons.fullscreen_rounded),
                    label: const Text('Assinar em tela cheia'),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: onLimpar,
                  icon: const Icon(Icons.delete, color: AppCores.textoBranco),
                  label: const Text(
                    'Limpar',
                    style: TextStyle(color: AppCores.textoBranco),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nomeController = widget.nomeClienteController;

    return Column(
      children: [
        _buildAssinatura(
          titulo: 'Assinatura do Segurado',
          controller: widget.assinaturaClienteController,
          onLimpar: widget.onLimparCliente,
          campo: _campoCliente,
          aoMedir: (s) => setState(() => _campoCliente = s),
          nomeNaTelaCheia: nomeController?.text,
          antes: nomeController == null
              ? null
              : TextField(
                  controller: nomeController,
                  textCapitalization: TextCapitalization.words,
                  style: const TextStyle(color: AppCores.textoBranco),
                  decoration: InputDecoration(
                    labelText: 'Nome de quem acompanhou o atendimento',
                    labelStyle:
                        const TextStyle(color: AppCores.textoSecundario),
                    prefixIcon: const Icon(Icons.person_outline,
                        color: AppCores.textoSecundario),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Colors.white24),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppCores.primaria),
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 20),
        _buildAssinatura(
          titulo: 'Assinatura do Técnico',
          controller: widget.assinaturaTecnicoController,
          onLimpar: widget.onLimparTecnico,
          campo: _campoTecnico,
          aoMedir: (s) => setState(() => _campoTecnico = s),
        ),
      ],
    );
  }
}
