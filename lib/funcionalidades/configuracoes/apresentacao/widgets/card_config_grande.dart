import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../dados/status_configuracao_repositorio.dart';

/// Cartão grande da Central de Configurações: ícone, selo de situação,
/// título, explicação, botão "Configurar" e uma onda decorativa no rodapé.
/// A cor muda com a situação (azul = pronto, roxo = opcional,
/// âmbar = pendente).
class CardConfigGrande extends StatefulWidget {
  final String titulo;
  final String descricao;
  final IconData icone;
  final SituacaoConfig? situacao;
  final bool emBreve;
  final VoidCallback onTap;

  /// Altura mínima do cartão (telas largas deixam o cartão mais alto).
  final double alturaMinima;

  const CardConfigGrande({
    super.key,
    required this.titulo,
    required this.descricao,
    required this.icone,
    required this.onTap,
    this.situacao,
    this.emBreve = false,
    this.alturaMinima = 0,
  });

  @override
  State<CardConfigGrande> createState() => _CardConfigGrandeState();
}

class _CardConfigGrandeState extends State<CardConfigGrande> {
  bool _sobre = false;

  Color get _cor {
    switch (widget.situacao) {
      case SituacaoConfig.opcional:
        return const Color(0xFF8B5CF6);
      case SituacaoConfig.pendente:
        return const Color(0xFFF59E0B);
      case SituacaoConfig.configurado:
      case null:
        return const Color(0xFF3B82F6);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cor = _cor;
    final destaque = _sobre && !widget.emBreve;
    const raio = 26.0;

    return Opacity(
      opacity: widget.emBreve ? 0.6 : 1,
      child: MouseRegion(
        onEnter: (_) => setState(() => _sobre = true),
        onExit: (_) => setState(() => _sobre = false),
        cursor: widget.emBreve
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          transform: Matrix4.translationValues(0, destaque ? -3 : 0, 0),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.alphaBlend(
                  cor.withValues(alpha: 0.10),
                  const Color(0xFF111A3D),
                ),
                Color.alphaBlend(
                  cor.withValues(alpha: 0.20),
                  const Color(0xFF0C1330),
                ),
              ],
            ),
            borderRadius: BorderRadius.circular(raio),
            border: Border.all(
              color: cor.withValues(alpha: destaque ? 0.95 : 0.55),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: cor.withValues(alpha: destaque ? 0.35 : 0.16),
                blurRadius: destaque ? 30 : 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(raio),
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 96,
                  child: IgnorePointer(
                    child: CustomPaint(painter: _OndaPainter(cor)),
                  ),
                ),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: widget.onTap,
                    child: ConstrainedBox(
                      constraints:
                          BoxConstraints(minHeight: widget.alturaMinima),
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 60,
                                  height: 60,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Color.alphaBlend(
                                          Colors.white.withValues(alpha: 0.18),
                                          cor,
                                        ),
                                        cor.withValues(alpha: 0.75),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(18),
                                    boxShadow: [
                                      BoxShadow(
                                        color: cor.withValues(alpha: 0.45),
                                        blurRadius: 16,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    widget.icone,
                                    color: Colors.white,
                                    size: 30,
                                  ),
                                ),
                                const Spacer(),
                                if (widget.emBreve)
                                  const _Selo(
                                    texto: 'Em breve',
                                    cor: Color(0xFF94A3B8),
                                    icone: Icons.schedule_rounded,
                                  )
                                else if (widget.situacao != null)
                                  _seloDaSituacao(widget.situacao!),
                              ],
                            ),
                            const SizedBox(height: 22),
                            Text(
                              widget.titulo,
                              style: const TextStyle(
                                color: AppCores.textoPrincipal,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              widget.descricao,
                              style: const TextStyle(
                                color: AppCores.textoSecundario,
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                            const Spacer(),
                            const SizedBox(height: 22),
                            Container(
                              width: double.infinity,
                              padding:
                                  const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                color: destaque
                                    ? cor.withValues(alpha: 0.22)
                                    : const Color(0xFF0B1030)
                                        .withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: cor.withValues(alpha: 0.95),
                                  width: 1.5,
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    'Configurar',
                                    style: TextStyle(
                                      color: AppCores.textoPrincipal,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  SizedBox(width: 10),
                                  Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 19,
                                    color: AppCores.textoPrincipal,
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
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _seloDaSituacao(SituacaoConfig s) {
    switch (s) {
      case SituacaoConfig.configurado:
        return const _Selo(
          texto: 'Configurado',
          cor: Color(0xFF22C55E),
          icone: Icons.check_rounded,
        );
      case SituacaoConfig.pendente:
        return const _Selo(
          texto: 'Pendente',
          cor: Color(0xFFF59E0B),
          icone: Icons.circle_outlined,
        );
      case SituacaoConfig.opcional:
        return const _Selo(
          texto: 'Opcional',
          cor: Color(0xFFCBD5E1),
          icone: Icons.info_outline_rounded,
        );
    }
  }
}

class _Selo extends StatelessWidget {
  final String texto;
  final Color cor;
  final IconData icone;

  const _Selo({required this.texto, required this.cor, required this.icone});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1030).withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cor.withValues(alpha: 0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 13, color: cor),
          const SizedBox(width: 5),
          Text(
            texto,
            style: TextStyle(
              color: cor,
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

/// Ondas decorativas no rodapé do cartão.
class _OndaPainter extends CustomPainter {
  final Color cor;

  _OndaPainter(this.cor);

  @override
  void paint(Canvas canvas, Size s) {
    Path curva(double deslocamento) {
      return Path()
        ..moveTo(0, s.height * (0.80 + deslocamento))
        ..cubicTo(
          s.width * 0.28,
          s.height * (0.30 + deslocamento),
          s.width * 0.55,
          s.height * (1.15 + deslocamento),
          s.width,
          s.height * (0.40 + deslocamento),
        );
    }

    // Preenchimento suave sob a primeira onda.
    final base = curva(0.0)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();

    canvas.drawPath(
      base,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [cor.withValues(alpha: 0.22), cor.withValues(alpha: 0.02)],
        ).createShader(Offset.zero & s),
    );

    canvas.drawPath(
      curva(0.0),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = cor.withValues(alpha: 0.85),
    );

    canvas.drawPath(
      curva(0.16),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = cor.withValues(alpha: 0.40),
    );
  }

  @override
  bool shouldRepaint(covariant _OndaPainter antigo) => antigo.cor != cor;
}
