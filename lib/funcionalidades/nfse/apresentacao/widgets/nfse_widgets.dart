// lib/funcionalidades/nfse/apresentacao/widgets/nfse_widgets.dart
//
// Peças visuais da NFS-e: tema escuro do sistema com o verde do modelo.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../dados/nfse_modelos.dart';

/// Verde da identidade da NFS-e (o mesmo do modelo, em tom que lê bem no escuro).
const Color kNfseVerde = AppCores.receita;
const Color kNfseVerdeEscuro = Color(0xFF16A34A);

void nfseAviso(BuildContext context, String texto, {bool erro = false}) {
  if (!context.mounted) return;

  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: erro ? const Color(0xFF7F1D1D) : AppCores.cardEscuro,
        content: Text(texto),
      ),
    );
}

// ============================================================
// CARTÃO
// ============================================================

class NfseCartao extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? corBorda;
  final Color? corFundo;

  const NfseCartao({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.corBorda,
    this.corFundo,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: corFundo ?? AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: corBorda ?? AppCores.bordaEscura),
      ),
      child: child,
    );
  }
}

class NfseTituloSecao extends StatelessWidget {
  final IconData icone;
  final String titulo;
  final Widget? acao;

  const NfseTituloSecao({
    super.key,
    required this.icone,
    required this.titulo,
    this.acao,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icone, color: kNfseVerde, size: 26),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            titulo,
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (acao != null) acao!,
      ],
    );
  }
}

// ============================================================
// SELO DE STATUS
// ============================================================

class NfseSelo extends StatelessWidget {
  final NfseStatus status;

  const NfseSelo(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: status.cor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: status.cor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icone, size: 14, color: status.cor),
          const SizedBox(width: 5),
          Text(
            status.rotuloCurto,
            style: TextStyle(
              color: status.cor,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// CAMPOS
// ============================================================

InputDecoration nfseDecoracao({
  String? dica,
  IconData? icone,
  Widget? sufixo,
  String? erro,
}) {
  OutlineInputBorder borda(Color cor, [double largura = 1]) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: cor, width: largura),
    );
  }

  return InputDecoration(
    hintText: dica,
    hintStyle: const TextStyle(color: AppCores.textoCinza),
    errorText: erro,
    prefixIcon: icone == null
        ? null
        : Icon(icone, color: AppCores.textoCinza, size: 20),
    suffixIcon: sufixo,
    filled: true,
    fillColor: AppCores.superficie,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: borda(AppCores.bordaEscura),
    enabledBorder: borda(AppCores.bordaEscura),
    focusedBorder: borda(kNfseVerde, 1.6),
    errorBorder: borda(AppCores.despesa),
    focusedErrorBorder: borda(AppCores.despesa, 1.6),
  );
}

class NfseRotulo extends StatelessWidget {
  final String texto;
  final bool obrigatorio;

  const NfseRotulo(this.texto, {super.key, this.obrigatorio = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text.rich(
        TextSpan(
          text: texto,
          children: [
            if (obrigatorio)
              const TextSpan(
                text: ' *',
                style: TextStyle(color: AppCores.despesa),
              ),
          ],
        ),
        style: const TextStyle(
          color: AppCores.textoPrincipal,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class NfseCampo extends StatelessWidget {
  final String rotulo;
  final TextEditingController? controller;
  final String? dica;
  final IconData? icone;
  final bool obrigatorio;
  final TextInputType? teclado;
  final int linhas;
  final ValueChanged<String>? aoMudar;
  final List<TextInputFormatter>? formatadores;
  final String? erro;
  final bool leitura;
  final VoidCallback? aoTocar;
  final Widget? sufixo;
  final TextCapitalization capitalizacao;
  final FocusNode? foco;

  const NfseCampo({
    super.key,
    required this.rotulo,
    this.controller,
    this.dica,
    this.icone,
    this.obrigatorio = false,
    this.teclado,
    this.linhas = 1,
    this.aoMudar,
    this.formatadores,
    this.erro,
    this.leitura = false,
    this.aoTocar,
    this.sufixo,
    this.capitalizacao = TextCapitalization.none,
    this.foco,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NfseRotulo(rotulo, obrigatorio: obrigatorio),
        TextField(
          controller: controller,
          focusNode: foco,
          readOnly: leitura,
          onTap: aoTocar,
          keyboardType: teclado,
          minLines: linhas,
          maxLines: linhas,
          textCapitalization: capitalizacao,
          inputFormatters: formatadores,
          onChanged: aoMudar,
          style: const TextStyle(color: AppCores.textoBranco, fontSize: 15),
          cursorColor: kNfseVerde,
          decoration: nfseDecoracao(
            dica: dica,
            icone: icone,
            sufixo: sufixo,
            erro: erro,
          ),
        ),
      ],
    );
  }
}

class NfseSeletor<T> extends StatelessWidget {
  final String rotulo;
  final T valor;
  final List<DropdownMenuItem<T>> itens;
  final ValueChanged<T?> aoMudar;
  final bool obrigatorio;

  const NfseSeletor({
    super.key,
    required this.rotulo,
    required this.valor,
    required this.itens,
    required this.aoMudar,
    this.obrigatorio = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NfseRotulo(rotulo, obrigatorio: obrigatorio),
        DropdownButtonFormField<T>(
          key: ValueKey<T>(valor),
          initialValue: valor,
          items: itens,
          onChanged: aoMudar,
          isExpanded: true,
          dropdownColor: AppCores.cardEscuro,
          iconEnabledColor: AppCores.textoSecundario,
          style: const TextStyle(color: AppCores.textoBranco, fontSize: 15),
          decoration: nfseDecoracao(),
        ),
      ],
    );
  }
}

// ============================================================
// BOTÕES
// ============================================================

class NfseBotao extends StatelessWidget {
  final String texto;
  final IconData? icone;
  final VoidCallback? aoPressionar;
  final bool primario;
  final bool carregando;
  final Color? cor;

  const NfseBotao({
    super.key,
    required this.texto,
    this.icone,
    this.aoPressionar,
    this.primario = true,
    this.carregando = false,
    this.cor,
  });

  @override
  Widget build(BuildContext context) {
    final destino = cor ?? kNfseVerdeEscuro;

    final conteudo = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (carregando)
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
        else if (icone != null)
          Icon(icone, size: 18),
        if (carregando || icone != null) const SizedBox(width: 8),
        Flexible(
          child: Text(
            texto,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );

    final acao = carregando ? null : aoPressionar;

    if (primario) {
      return FilledButton(
        onPressed: acao,
        style: FilledButton.styleFrom(
          backgroundColor: destino,
          foregroundColor: Colors.white,
          disabledBackgroundColor: destino.withValues(alpha: 0.5),
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: conteudo,
      );
    }

    return OutlinedButton(
      onPressed: acao,
      style: OutlinedButton.styleFrom(
        foregroundColor: cor ?? AppCores.textoPrincipal,
        side: BorderSide(color: cor ?? AppCores.bordaEscura),
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: conteudo,
    );
  }
}

// ============================================================
// LINHA "RÓTULO: VALOR" (detalhes e revisão)
// ============================================================

class NfseLinhaInfo extends StatelessWidget {
  final String rotulo;
  final String valor;
  final bool destaque;

  const NfseLinhaInfo(
    this.rotulo,
    this.valor, {
    super.key,
    this.destaque = false,
  });

  @override
  Widget build(BuildContext context) {
    if (valor.trim().isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              rotulo,
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              valor,
              style: TextStyle(
                color: destaque ? kNfseVerde : AppCores.textoBranco,
                fontSize: destaque ? 16 : 14,
                fontWeight: destaque ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
