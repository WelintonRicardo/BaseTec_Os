import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tema_cores.dart';

enum ArteBanner { barras, moedas }

/// Banner de topo das telas do Financeiro (título, subtítulo e uma arte
/// decorativa à direita, que some no celular).
class BannerFinanceiro extends StatelessWidget {
  const BannerFinanceiro({
    super.key,
    required this.titulo,
    required this.subtitulo,
    required this.icone,
    required this.altura,
    required this.mobile,
    this.arte = ArteBanner.barras,
  });

  final String titulo;
  final String subtitulo;
  final IconData icone;
  final double altura;
  final bool mobile;
  final ArteBanner arte;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: altura,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.primaria.withOpacity(0.45)),
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF0B1B45), Color(0xFF2B1A6B), Color(0xFF4A1D8F)],
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: LayoutBuilder(
          builder: (context, c) {
            // A arte só aparece quando sobra espaço para o texto.
            final mostrarArte = !mobile && c.maxWidth >= 820;

            return Stack(
          children: [
            if (mostrarArte)
              Positioned(
                right: 18,
                top: 6,
                bottom: 0,
                width: 240,
                child: CustomPaint(
                  painter: arte == ArteBanner.barras
                      ? _ArteBarras()
                      : _ArteMoedas(),
                ),
              ),
            Padding(
              padding: EdgeInsets.only(
                left: mobile ? 14 : 22,
                right: mostrarArte ? 270 : (mobile ? 14 : 22),
              ),
              child: Row(
                children: [
                  Container(
                    width: altura * 0.62,
                    height: altura * 0.62,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: const LinearGradient(
                        colors: [AppCores.primaria, AppCores.secundaria],
                      ),
                    ),
                    child: Icon(icone, color: Colors.white, size: altura * 0.34),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titulo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: mobile ? 19 : (altura < 80 ? 21 : 27),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitulo,
                          maxLines: mobile ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.85),
                            fontSize: mobile ? 11.5 : 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
            );
          },
        ),
      ),
    );
  }
}

class _ArteBarras extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const alturas = [0.30, 0.48, 0.68, 0.92];
    final larguraBarra = size.width * 0.13;

    for (int i = 0; i < alturas.length; i++) {
      final h = size.height * alturas[i] * 0.85;
      final x = size.width * 0.42 + i * (larguraBarra + 8);

      final r = RRect.fromRectAndCorners(
        Rect.fromLTWH(x, size.height - h, larguraBarra, h),
        topLeft: const Radius.circular(5),
        topRight: const Radius.circular(5),
      );

      canvas.drawRRect(
        r,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF38BDF8), Color(0xFF6D28D9)],
          ).createShader(r.outerRect),
      );
    }

    final seta = Path()
      ..moveTo(size.width * 0.05, size.height * 0.80)
      ..quadraticBezierTo(
        size.width * 0.45,
        size.height * 0.65,
        size.width * 0.98,
        size.height * 0.05,
      );

    canvas.drawPath(
      seta,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF60A5FA),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter antigo) => false;
}

/// Calculadora, pilha de moedas e comprovante.
class _ArteMoedas extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Comprovante (atrás).
    final doc = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.52, size.height * 0.04, size.width * 0.38,
          size.height * 0.92),
      const Radius.circular(10),
    );

    canvas.drawRRect(
      doc,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF93C5FD), Color(0xFF6366F1)],
        ).createShader(doc.outerRect),
    );

    final linha = Paint()
      ..color = Colors.white.withOpacity(0.8)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < 3; i++) {
      final y = doc.top + 16 + i * 13;

      canvas.drawLine(
        Offset(doc.left + 12, y),
        Offset(doc.right - 14 - (i == 2 ? 24 : 0), y),
        linha,
      );
    }

    canvas.drawCircle(
      Offset(doc.right - 14, doc.bottom - 16),
      11,
      Paint()..color = const Color(0xFF38BDF8),
    );

    final check = Path()
      ..moveTo(doc.right - 19, doc.bottom - 16)
      ..lineTo(doc.right - 15, doc.bottom - 12)
      ..lineTo(doc.right - 8, doc.bottom - 21);

    canvas.drawPath(
      check,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..color = Colors.white,
    );

    // Calculadora.
    final calc = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.04, size.height * 0.10, size.width * 0.36,
          size.height * 0.84),
      const Radius.circular(10),
    );

    canvas.drawRRect(
      calc,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF60A5FA), Color(0xFF4338CA)],
        ).createShader(calc.outerRect),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(calc.left + 8, calc.top + 8, calc.width - 16, 14),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFF1E1B4B),
    );

    for (int l = 0; l < 3; l++) {
      for (int c = 0; c < 3; c++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              calc.left + 8 + c * ((calc.width - 16) / 3),
              calc.top + 30 + l * 13,
              (calc.width - 16) / 3 - 4,
              9,
            ),
            const Radius.circular(3),
          ),
          Paint()
            ..color = (l + c) % 2 == 0
                ? const Color(0xFFF472B6)
                : const Color(0xFFC7D2FE),
        );
      }
    }

    // Moedas.
    final cx = size.width * 0.42;
    final base = size.height * 0.96;

    for (int i = 0; i < 4; i++) {
      final y = base - i * 8.0;
      final elipse = Rect.fromCenter(
        center: Offset(cx + (i.isEven ? 0 : 4), y),
        width: math.min(70, size.width * 0.30),
        height: 18,
      );

      canvas.drawOval(
        elipse,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFFFBBF24), Color(0xFFD97706)],
          ).createShader(elipse),
      );

      canvas.drawOval(
        elipse.deflate(4),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white.withOpacity(0.35),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter antigo) => false;
}
