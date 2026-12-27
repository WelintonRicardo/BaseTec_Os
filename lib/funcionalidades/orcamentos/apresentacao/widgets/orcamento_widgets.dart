// lib/funcionalidades/orcamentos/apresentacao/widgets/orcamento_widgets.dart
//
// Peças visuais dos orçamentos (tema escuro com verde).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../dados/orcamento_modelos.dart';

class OrcCores {
  const OrcCores._();

  static const Color fundo = Color(0xFF050816);
  static const Color menu = Color(0xFF0B1120);
  static const Color card = Color(0xFF0F172A);
  static const Color campo = Color(0xFF111827);
  static const Color borda = Color(0xFF263150);
  static const Color verde = Color(0xFF39E01A);
  static const Color lima = Color(0xFF8B5CF6);
  static const Color destaque = Color(0xFF3B82F6);
  static const Color verdeEscuro = Color(0xFF1E1B4B);
  static const Color texto = Colors.white;
  static const Color suave = Color(0xFFB4C4CB);
  static const Color azul = Color(0xFF2D9CFF);
  static const Color whatsapp = Color(0xFF25D366);

  static const LinearGradient botao = LinearGradient(
    colors: [Color(0xFF2563EB), Color(0xFF7C3AED)],
  );
}

void orcAviso(BuildContext context, String texto, {bool erro = false}) {
  if (!context.mounted) return;

  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: erro ? const Color(0xFF7F1D1D) : const Color(0xFF1E1B4B),
        content: Text(texto, style: const TextStyle(color: Colors.white)),
      ),
    );
}

class OrcCartao extends StatelessWidget {
  const OrcCartao({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF161F3D), OrcCores.card],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OrcCores.borda),
      ),
      child: child,
    );
  }
}

class OrcTitulo extends StatelessWidget {
  const OrcTitulo({
    super.key,
    required this.icone,
    required this.titulo,
    this.subtitulo,
    this.acao,
  });

  final IconData icone;
  final String titulo;
  final String? subtitulo;
  final Widget? acao;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icone, color: OrcCores.lima, size: 30),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titulo,
                style: const TextStyle(
                  color: OrcCores.texto,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (subtitulo != null)
                Text(
                  subtitulo!,
                  style: const TextStyle(color: OrcCores.suave, fontSize: 13),
                ),
            ],
          ),
        ),
        ?acao,
      ],
    );
  }
}

class OrcSelo extends StatelessWidget {
  const OrcSelo(this.status, {super.key});

  final StatusOrcamento status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: status.cor.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: status.cor.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icone, size: 16, color: status.cor),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              status.rotulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: OrcCores.texto,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class OrcBotao extends StatelessWidget {
  const OrcBotao({
    super.key,
    required this.texto,
    this.icone,
    required this.aoTocar,
    this.primario = true,
    this.carregando = false,
    this.cor,
  });

  final String texto;
  final IconData? icone;
  final VoidCallback? aoTocar;
  final bool primario;
  final bool carregando;

  /// Cor do contorno e do texto nos botões secundários.
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final ativo = aoTocar != null && !carregando;
    final corTexto = primario ? Colors.white : (cor ?? OrcCores.texto);

    return Opacity(
      opacity: ativo || carregando ? 1 : 0.45,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: primario ? OrcCores.botao : null,
          borderRadius: BorderRadius.circular(24),
          border: primario
              ? null
              : Border.all(color: cor ?? OrcCores.destaque.withValues(alpha: 0.7)),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: ativo ? aoTocar : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 46),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (carregando)
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: corTexto,
                        ),
                      )
                    else if (icone != null)
                      Icon(icone, size: 20, color: corTexto),
                    if (carregando || icone != null) const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        texto,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: corTexto,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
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

InputDecoration orcDecoracao({
  String? rotulo,
  String? dica,
  IconData? icone,
  Widget? sufixo,
  String? prefixo,
}) {
  OutlineInputBorder borda(Color cor, [double largura = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: cor, width: largura),
      );

  return InputDecoration(
    labelText: rotulo,
    labelStyle: const TextStyle(color: OrcCores.suave, fontSize: 14),
    floatingLabelStyle: const TextStyle(color: OrcCores.lima),
    hintText: dica,
    hintStyle: const TextStyle(color: Color(0xFF7D929B), fontSize: 14),
    prefixText: prefixo,
    prefixStyle: const TextStyle(color: OrcCores.suave),
    prefixIcon:
        icone == null ? null : Icon(icone, color: OrcCores.suave, size: 20),
    suffixIcon: sufixo,
    filled: true,
    fillColor: OrcCores.campo,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    border: borda(OrcCores.borda),
    enabledBorder: borda(OrcCores.borda),
    focusedBorder: borda(OrcCores.destaque, 1.6),
    errorBorder: borda(StatusOrcamento.recusado.cor),
    focusedErrorBorder: borda(StatusOrcamento.recusado.cor, 1.6),
    errorMaxLines: 2,
  );
}

class OrcCampo extends StatelessWidget {
  const OrcCampo({
    super.key,
    required this.rotulo,
    required this.controller,
    this.dica,
    this.icone,
    this.sufixo,
    this.prefixo,
    this.linhas = 1,
    this.teclado,
    this.formatadores,
    this.validar,
    this.aoMudar,
    this.leitura = false,
    this.aoTocar,
    this.maximo,
  });

  final String rotulo;
  final TextEditingController controller;
  final String? dica;
  final IconData? icone;
  final Widget? sufixo;
  final String? prefixo;
  final int linhas;
  final TextInputType? teclado;
  final List<TextInputFormatter>? formatadores;
  final FormFieldValidator<String>? validar;
  final ValueChanged<String>? aoMudar;
  final bool leitura;
  final VoidCallback? aoTocar;
  final int? maximo;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      readOnly: leitura,
      onTap: aoTocar,
      onChanged: aoMudar,
      validator: validar,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      minLines: linhas,
      maxLines: linhas == 1 ? 1 : linhas + 4,
      keyboardType: teclado ?? (linhas > 1 ? TextInputType.multiline : null),
      textCapitalization: TextCapitalization.sentences,
      inputFormatters: [
        ...?formatadores,
        if (maximo != null) LengthLimitingTextInputFormatter(maximo),
      ],
      style: const TextStyle(color: OrcCores.texto, fontSize: 15),
      cursorColor: OrcCores.destaque,
      decoration: orcDecoracao(
        rotulo: rotulo,
        dica: dica,
        icone: icone,
        sufixo: sufixo,
        prefixo: prefixo,
      ),
    );
  }
}

/// Coloca os campos lado a lado quando cabem; no celular, um embaixo do outro.
class OrcLinha extends StatelessWidget {
  const OrcLinha({
    super.key,
    required this.children,
    this.pesos,
    this.larguraMinima = 170,
  });

  final List<Widget> children;
  final List<int>? pesos;
  final double larguraMinima;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cabe = c.maxWidth >= larguraMinima * children.length;

        if (!cabe) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                children[i],
              ],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(flex: pesos?[i] ?? 1, child: children[i]),
            ],
          ],
        );
      },
    );
  }
}
