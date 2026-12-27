import 'package:flutter/material.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';

/// Blocos visuais reutilizados pelas telas de configuração:
/// banner, painel "Como funciona?", "Dicas" e linha com chave liga/desliga.
/// Todos se adaptam ao celular (conteúdo empilha em telas estreitas).

/// Banner no topo da tela.
class HeroConfig extends StatelessWidget {
  final IconData icone;
  final String titulo;
  final String descricao;

  const HeroConfig({
    super.key,
    required this.icone,
    required this.titulo,
    required this.descricao,
  });

  @override
  Widget build(BuildContext context) {
    final estreito = MediaQuery.of(context).size.width < 520;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(estreito ? 14 : 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppCores.primaria.withValues(alpha: 0.22),
            AppCores.secundaria.withValues(alpha: 0.10),
            AppCores.cardEscuro,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppCores.primaria.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Container(
            width: estreito ? 44 : 52,
            height: estreito ? 44 : 52,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppCores.primaria, AppCores.secundaria],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icone, color: Colors.white, size: estreito ? 22 : 26),
          ),
          SizedBox(width: estreito ? 12 : 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: estreito ? 17 : 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  descricao,
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13,
                    height: 1.4,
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

/// Conteúdo principal + painel lateral. Em telas largas ficam lado a lado;
/// no celular o painel lateral desce para baixo.
class LayoutConfig extends StatelessWidget {
  final Widget hero;
  final Widget principal;
  final Widget lateral;

  const LayoutConfig({
    super.key,
    required this.hero,
    required this.principal,
    required this.lateral,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final largo = c.maxWidth >= 900;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            hero,
            const SizedBox(height: 16),
            if (largo)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: principal),
                  const SizedBox(width: 16),
                  SizedBox(width: 300, child: lateral),
                ],
              )
            else ...[
              principal,
              const SizedBox(height: 6),
              lateral,
            ],
          ],
        );
      },
    );
  }
}

/// Painel lateral: "Como funciona?" + "Dicas".
class PainelLateralConfig extends StatelessWidget {
  final String comoFunciona;
  final String tituloDicas;
  final List<String> dicas;

  const PainelLateralConfig({
    super.key,
    required this.comoFunciona,
    this.tituloDicas = 'Dicas para configuração',
    required this.dicas,
  });

  Widget _cartao({required Widget filho}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: filho,
    );
  }

  Widget _titulo(IconData icone, Color cor, String texto) {
    return Row(
      children: [
        Icon(icone, color: cor, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            texto,
            style: const TextStyle(
              color: AppCores.textoPrincipal,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _cartao(
          filho: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _titulo(
                Icons.info_outline_rounded,
                AppCores.primaria,
                'Como funciona?',
              ),
              const SizedBox(height: 10),
              Text(
                comoFunciona,
                style: const TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 12.5,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _cartao(
          filho: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _titulo(
                Icons.lightbulb_outline_rounded,
                AppCores.alerta,
                tituloDicas,
              ),
              const SizedBox(height: 12),
              for (final d in dicas)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.check_rounded,
                        color: AppCores.concluido,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          d,
                          style: const TextStyle(
                            color: AppCores.textoSecundario,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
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
  }
}

/// Linha de configuração com ícone, texto e chave liga/desliga.
/// Tocar em qualquer parte da linha alterna a chave (bom para o celular).
class LinhaChaveConfig extends StatelessWidget {
  final IconData icone;
  final String titulo;
  final String subtitulo;
  final bool valor;
  final ValueChanged<bool> onChanged;

  const LinhaChaveConfig({
    super.key,
    required this.icone,
    required this.titulo,
    required this.subtitulo,
    required this.valor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onChanged(!valor),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppCores.bordaEscura),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppCores.primaria.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icone, size: 20, color: AppCores.primaria),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: const TextStyle(
                          color: AppCores.textoPrincipal,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitulo,
                        style: const TextStyle(
                          color: AppCores.textoCinza,
                          fontSize: 12,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Switch(value: valor, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Campo numérico ao lado do outro em telas largas e um sobre o outro
/// no celular.
class LinhaCamposConfig extends StatelessWidget {
  final List<Widget> campos;

  const LinhaCamposConfig({super.key, required this.campos});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 520) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < campos.length; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(child: campos[i]),
              ],
            ],
          );
        }

        return Column(
          children: [
            for (var i = 0; i < campos.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              campos[i],
            ],
          ],
        );
      },
    );
  }
}
