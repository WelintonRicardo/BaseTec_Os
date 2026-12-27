import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../dados/status_configuracao_repositorio.dart';

class CardConfiguracaoWidget extends StatefulWidget {
  final String titulo;
  final String descricao;
  final IconData icone;
  final VoidCallback onTap;

  /// Opção ainda não disponível: aparece esmaecida com a etiqueta.
  final bool emBreve;

  /// Situação da configuração (selo Configurado / Pendente / Opcional).
  final SituacaoConfig? situacao;

  const CardConfiguracaoWidget({
    super.key,
    required this.titulo,
    required this.descricao,
    required this.icone,
    required this.onTap,
    this.emBreve = false,
    this.situacao,
  });

  @override
  State<CardConfiguracaoWidget> createState() =>
      _CardConfiguracaoWidgetState();
}

class _CardConfiguracaoWidgetState extends State<CardConfiguracaoWidget> {
  bool _sobre = false;

  @override
  Widget build(BuildContext context) {
    final destaque = _sobre && !widget.emBreve;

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
          transform: Matrix4.translationValues(0, destaque ? -2 : 0, 0),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF111B33), AppCores.cardEscuro],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: destaque
                  ? AppCores.primaria.withValues(alpha: 0.55)
                  : AppCores.bordaEscura,
            ),
            boxShadow: [
              BoxShadow(
                color: destaque
                    ? AppCores.primaria.withValues(alpha: 0.18)
                    : Colors.black.withValues(alpha: 0.25),
                blurRadius: destaque ? 22 : 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AppCores.primaria.withValues(alpha: 0.30),
                            AppCores.secundaria.withValues(alpha: 0.18),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        widget.icone,
                        color: AppCores.primaria,
                        size: 23,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.titulo,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppCores.textoPrincipal,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            widget.descricao,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppCores.textoSecundario,
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                          if (widget.situacao != null) ...[
                            const SizedBox(height: 8),
                            _SeloSituacao(situacao: widget.situacao!),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (widget.emBreve)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppCores.textoCinza.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Em breve',
                          style: TextStyle(
                            color: AppCores.textoSecundario,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      )
                    else
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: destaque
                              ? AppCores.primaria
                              : AppCores.glass,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          color: destaque
                              ? Colors.white
                              : AppCores.textoCinza,
                          size: 16,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SeloSituacao extends StatelessWidget {
  final SituacaoConfig situacao;

  const _SeloSituacao({required this.situacao});

  @override
  Widget build(BuildContext context) {
    final Color cor;
    final String texto;
    final IconData icone;

    switch (situacao) {
      case SituacaoConfig.configurado:
        cor = AppCores.concluido;
        texto = 'Configurado';
        icone = Icons.check_rounded;
        break;
      case SituacaoConfig.pendente:
        cor = AppCores.pendente;
        texto = 'Pendente';
        icone = Icons.circle_outlined;
        break;
      case SituacaoConfig.opcional:
        cor = AppCores.textoSecundario;
        texto = 'Opcional';
        icone = Icons.info_outline_rounded;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 12, color: cor),
          const SizedBox(width: 5),
          Text(
            texto,
            style: TextStyle(
              color: cor,
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
