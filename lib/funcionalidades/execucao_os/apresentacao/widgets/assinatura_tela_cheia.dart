import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:signature/signature.dart';

/// Abre a assinatura em tela cheia (fundo branco, caneta preta) para o
/// cliente ter bastante espaço. Tenta deitar a tela; se o navegador não
/// permitir, pede para girar o celular. Devolve os pontos desenhados
/// ou null se cancelar.
Future<List<Point>?> abrirAssinaturaTelaCheia(
  BuildContext context, {
  required String titulo,
  String? nome,
}) {
  return Navigator.of(context).push<List<Point>>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _AssinaturaTelaCheia(titulo: titulo, nome: nome),
    ),
  );
}

/// Ajusta os pontos para caber (com margem) em uma área menor, mantendo a
/// proporção do desenho. Usado ao levar a assinatura da tela cheia para o
/// campo pequeno do formulário.
List<Point> ajustarPontosAoCampo(List<Point> pontos, Size campo) {
  if (pontos.isEmpty || campo.width <= 0 || campo.height <= 0) return pontos;

  var minX = double.infinity, minY = double.infinity;
  var maxX = -double.infinity, maxY = -double.infinity;

  for (final p in pontos) {
    minX = math.min(minX, p.offset.dx);
    minY = math.min(minY, p.offset.dy);
    maxX = math.max(maxX, p.offset.dx);
    maxY = math.max(maxY, p.offset.dy);
  }

  const margem = 14.0;
  final larguraDesenho = math.max(1.0, maxX - minX);
  final alturaDesenho = math.max(1.0, maxY - minY);

  final escala = math.min(
    (campo.width - margem * 2) / larguraDesenho,
    (campo.height - margem * 2) / alturaDesenho,
  );

  final deslocX = (campo.width - larguraDesenho * escala) / 2;
  final deslocY = (campo.height - alturaDesenho * escala) / 2;

  return [
    for (final p in pontos)
      Point(
        Offset(
          (p.offset.dx - minX) * escala + deslocX,
          (p.offset.dy - minY) * escala + deslocY,
        ),
        p.type,
        p.pressure,
      ),
  ];
}

class _AssinaturaTelaCheia extends StatefulWidget {
  const _AssinaturaTelaCheia({required this.titulo, this.nome});

  final String titulo;
  final String? nome;

  @override
  State<_AssinaturaTelaCheia> createState() => _AssinaturaTelaCheiaState();
}

class _AssinaturaTelaCheiaState extends State<_AssinaturaTelaCheia> {
  final SignatureController _controller = SignatureController(
    penStrokeWidth: 4,
    penColor: Colors.black,
    exportBackgroundColor: Colors.white,
  );

  @override
  void initState() {
    super.initState();
    // Em app instalado/tela cheia isso deita a tela; no navegador comum o
    // sistema pode recusar. Por isso não dependemos disso.
    try {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]).catchError((_) {});
    } catch (_) {}
  }

  @override
  void dispose() {
    try {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values)
          .catchError((_) {});
    } catch (_) {}
    _controller.dispose();
    super.dispose();
  }

  void _confirmar() {
    if (_controller.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Faça a assinatura antes de confirmar.')),
      );
      return;
    }

    Navigator.of(context).pop(List<Point>.from(_controller.points));
  }

  @override
  Widget build(BuildContext context) {
    final emPe =
        MediaQuery.of(context).orientation == Orientation.portrait;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: const Color(0xFF123D62),
        foregroundColor: Colors.white,
        toolbarHeight: 52,
        title: Text(
          widget.titulo,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Cancelar',
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          TextButton.icon(
            onPressed: _controller.clear,
            icon: const Icon(Icons.delete_outline, color: Colors.white),
            label: const Text('Limpar', style: TextStyle(color: Colors.white)),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: _confirmar,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
              ),
              icon: const Icon(Icons.check),
              label: const Text('Confirmar'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (emPe)
              Container(
                width: double.infinity,
                color: const Color(0xFFFEF3C7),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: const Row(
                  children: [
                    Icon(Icons.screen_rotation_alt_rounded,
                        size: 20, color: Color(0xFF92400E)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Para ter mais espaço, gire o celular na horizontal.',
                        style: TextStyle(
                            color: Color(0xFF92400E),
                            fontWeight: FontWeight.w600,
                            fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            if ((widget.nome ?? '').trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    widget.nome!.trim(),
                    style: const TextStyle(
                        color: Colors.black87,
                        fontWeight: FontWeight.w700,
                        fontSize: 15),
                  ),
                ),
              ),
            Expanded(
              child: Container(
                margin: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.black26, width: 1.5),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    Positioned(
                      left: 24,
                      right: 24,
                      bottom: 36,
                      child: Container(height: 1, color: Colors.black26),
                    ),
                    const Positioned(
                      left: 24,
                      bottom: 12,
                      child: Text('Assine acima da linha',
                          style:
                              TextStyle(color: Colors.black38, fontSize: 12)),
                    ),
                    Signature(
                      controller: _controller,
                      backgroundColor: Colors.transparent,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
