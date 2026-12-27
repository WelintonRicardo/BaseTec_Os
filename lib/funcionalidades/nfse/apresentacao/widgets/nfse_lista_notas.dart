// lib/funcionalidades/nfse/apresentacao/widgets/nfse_lista_notas.dart
//
// Lista de notas: tabela no computador, cartões no celular.

import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../dados/nfse_modelos.dart';
import 'nfse_acoes.dart';
import 'nfse_widgets.dart';

class NfseListaNotas extends StatelessWidget {
  final List<NfseNota> notas;
  final NfseAcoes acoes;
  final String textoVazio;

  const NfseListaNotas({
    super.key,
    required this.notas,
    required this.acoes,
    this.textoVazio = 'Nenhuma nota encontrada.',
  });

  @override
  Widget build(BuildContext context) {
    if (notas.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.description_outlined,
                size: 44,
                color: AppCores.textoCinza,
              ),
              const SizedBox(height: 10),
              Text(
                textoVazio,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppCores.textoSecundario),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 760) return _tabela(context);

        return _cartoes(context);
      },
    );
  }

  // ----------------------------------------------------------
  // AÇÕES (olho, baixar, ⋯)
  // ----------------------------------------------------------

  Widget _acoesDaNota(BuildContext context, NfseNota n) {
    Widget botao(
      IconData icone,
      String dica,
      VoidCallback? aoTocar,
    ) {
      return Tooltip(
        message: dica,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: aoTocar,
          child: Container(
            width: 36,
            height: 36,
            margin: const EdgeInsets.only(left: 6),
            decoration: BoxDecoration(
              color: AppCores.superficie,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppCores.bordaEscura),
            ),
            child: Icon(
              icone,
              size: 19,
              color: aoTocar == null
                  ? AppCores.textoCinza.withValues(alpha: 0.5)
                  : AppCores.textoPrincipal,
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        botao(
          Icons.visibility_outlined,
          'Ver detalhes',
          () => acoes.detalhes(context, n),
        ),
        botao(
          Icons.download_rounded,
          n.linkNota.isEmpty ? 'Sem arquivo guardado ainda' : 'Abrir nota',
          n.linkNota.isEmpty ? null : () => acoes.abrirLink(context, n),
        ),
        PopupMenuButton<NfseAcao>(
          tooltip: 'Mais ações',
          color: AppCores.cardEscuro,
          onSelected: (a) => acoes.executar(context, a, n),
          itemBuilder: (_) => acoes.itensMenu(n),
          child: Container(
            width: 36,
            height: 36,
            margin: const EdgeInsets.only(left: 6),
            decoration: BoxDecoration(
              color: AppCores.superficie,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppCores.bordaEscura),
            ),
            child: const Icon(
              Icons.more_horiz_rounded,
              size: 20,
              color: AppCores.textoPrincipal,
            ),
          ),
        ),
      ],
    );
  }

  // ----------------------------------------------------------
  // TABELA (computador)
  // ----------------------------------------------------------

  Widget _tabela(BuildContext context) {
    Widget cabecalho(String texto, int flex, {TextAlign? alinhar}) {
      return Expanded(
        flex: flex,
        child: Text(
          texto,
          textAlign: alinhar,
          style: const TextStyle(
            color: AppCores.textoPrincipal,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppCores.superficie,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              cabecalho('Nº da NFS-e', 14),
              cabecalho('Cliente', 24),
              cabecalho('Valor', 14),
              cabecalho('Data', 14),
              cabecalho('Status', 18),
              const SizedBox(width: 136, child: Text('')),
            ],
          ),
        ),
        for (final n in notas) ...[
          InkWell(
            onTap: () => acoes.detalhes(context, n),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: AppCores.bordaEscura),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 14,
                    child: Text(
                      n.rotuloNumero,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 24,
                    child: Text(
                      n.tomadorNome,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppCores.textoPrincipal),
                    ),
                  ),
                  Expanded(
                    flex: 14,
                    child: Text(
                      NfseFmt.moeda(n.valorServicos),
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 14,
                    child: Text(
                      NfseFmt.data(n.dataReferencia),
                      style: const TextStyle(color: AppCores.textoSecundario),
                    ),
                  ),
                  Expanded(
                    flex: 18,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: NfseSelo(n.status),
                    ),
                  ),
                  SizedBox(width: 136, child: _acoesDaNota(context, n)),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  // ----------------------------------------------------------
  // CARTÕES (celular)
  // ----------------------------------------------------------

  Widget _cartoes(BuildContext context) {
    return Column(
      children: [
        for (final n in notas)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppCores.superficie,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppCores.bordaEscura),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'NFS-e ${n.rotuloNumero}',
                        style: const TextStyle(
                          color: AppCores.textoBranco,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    NfseSelo(n.status),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  n.tomadorNome,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppCores.textoPrincipal),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      NfseFmt.moeda(n.valorServicos),
                      style: const TextStyle(
                        color: kNfseVerde,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      NfseFmt.data(n.dataReferencia),
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: _acoesDaNota(context, n),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
