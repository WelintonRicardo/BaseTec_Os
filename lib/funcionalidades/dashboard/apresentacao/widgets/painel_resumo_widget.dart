import 'package:flutter/material.dart';
import '../../../../compartilhado/tema_cores.dart';
import '../../../../compartilhado/utils/cartao_os.dart';
import '../../../../compartilhado/utils/filtro_mes.dart';

/// Cards de resumo do mês. Com [onSelecionar], tocar em um card mostra as OS
/// dele; [selecionado] destaca o card aberto.
class PainelResumoWidget extends StatelessWidget {
  final List<Map<String, dynamic>> usuarios;
  final List<Map<String, dynamic>> ordensServico;
  final CartaoOS? selecionado;
  final ValueChanged<CartaoOS>? onSelecionar;

  /// Toque no card "Usuários" (null = card só informativo).
  final VoidCallback? onUsuarios;

  const PainelResumoWidget({
    super.key,
    required this.usuarios,
    required this.ordensServico,
    this.selecionado,
    this.onSelecionar,
    this.onUsuarios,
  });

  @override
  Widget build(BuildContext context) {
    final aoSelecionar = onSelecionar;

    // Os cards mostram apenas as OS do mês atual.
    final contagem = <CartaoOS, int>{};
    var totalOS = 0;

    for (final os in ordensServico) {
      if (!osDoMes(os)) continue;

      final cartao = cartaoDaOS(os);
      if (cartao == null) continue;

      contagem[cartao] = (contagem[cartao] ?? 0) + 1;
      totalOS++;
    }

    _ResumoCard card(
      CartaoOS cartao,
      String titulo,
      Color cor,
      IconData icone,
    ) {
      final valor =
          cartao == CartaoOS.total ? totalOS : (contagem[cartao] ?? 0);

      return _ResumoCard(
        titulo: titulo,
        valor: '$valor',
        cor: cor,
        icone: icone,
        selecionado: selecionado == cartao,
        onTap: aoSelecionar == null ? null : () => aoSelecionar(cartao),
      );
    }

    final cards = [
      _ResumoCard(
        titulo: 'Usuários',
        valor: '${usuarios.length}',
        legenda: 'Ativos',
        cor: AppCores.primaria,
        icone: Icons.people_alt_rounded,
        onTap: onUsuarios,
      ),
      card(
        CartaoOS.total,
        'Total OS do mês',
        Colors.deepPurpleAccent,
        Icons.assignment_rounded,
      ),
      card(
        CartaoOS.concluidas,
        'Concluídas',
        AppCores.concluido,
        Icons.check_circle_rounded,
      ),
      card(
        CartaoOS.pendentes,
        'Pendentes',
        AppCores.pendente,
        Icons.schedule_rounded,
      ),
      card(
        CartaoOS.aguardandoPeca,
        'Aguardando Peça',
        Colors.indigoAccent,
        Icons.hourglass_top_rounded,
      ),
      card(
        CartaoOS.clienteAusente,
        'Cliente Ausente',
        Colors.orangeAccent,
        Icons.person_off_rounded,
      ),
    ];

    // Usa a largura que sobrou para este painel (e não a da janela inteira):
    // cada cartão precisa de pelo menos ~170 px.
    return LayoutBuilder(
      builder: (context, restricoes) {
        const espaco = 12.0;
        const larguraMinima = 170.0;

        final disponivel = restricoes.maxWidth.isFinite
            ? restricoes.maxWidth
            : MediaQuery.of(context).size.width;

        var colunas = ((disponivel + espaco) / (larguraMinima + espaco)).floor();

        if (colunas < 1) colunas = 1;
        if (colunas > cards.length) colunas = cards.length;

        // Evita cartão sozinho na última linha.
        if (colunas == 5) colunas = 3;
        if (colunas == 4) colunas = 2;

        final larguraCartao = (disponivel - espaco * (colunas - 1)) / colunas;
        final compacto = larguraCartao < 215;

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cards.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: colunas,
            crossAxisSpacing: espaco,
            mainAxisSpacing: espaco,
            // Altura fixa: não depende da largura da janela.
            mainAxisExtent: compacto ? 96 : 112,
          ),
          itemBuilder: (context, index) {
            final c = cards[index];
            return _ResumoCard(
              titulo: c.titulo,
              valor: c.valor,
              legenda: c.legenda,
              cor: c.cor,
              icone: c.icone,
              selecionado: c.selecionado,
              onTap: c.onTap,
              compacto: compacto,
            );
          },
        );
      },
    );
  }
}

class _ResumoCard extends StatelessWidget {
  final String titulo;
  final String valor;
  final Color cor;
  final IconData icone;
  final bool compacto;
  final String legenda;
  final bool selecionado;
  final VoidCallback? onTap;

  const _ResumoCard({
    required this.titulo,
    required this.valor,
    required this.cor,
    required this.icone,
    this.compacto = false,
    this.legenda = 'Neste mês',
    this.selecionado = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppCores.cardEscuro, AppCores.cardEscuro.withOpacity(0.85)],
        ),
        border: Border.all(
          color: cor.withOpacity(selecionado ? 0.95 : 0.25),
          width: selecionado ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: cor.withOpacity(0.15),
            blurRadius: 25,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: EdgeInsets.all(compacto ? 10 : 16),
            child: Row(
              children: [
                // O conteúdo se reduz para caber no cartão, seja qual for a
                // largura, a altura ou o tamanho de letra (nunca estoura).
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: compacto ? 40 : 54,
                          height: compacto ? 40 : 54,
                          decoration: BoxDecoration(
                            color: cor.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(icone, color: cor, size: compacto ? 22 : 28),
                        ),
                        SizedBox(width: compacto ? 10 : 14),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              valor,
                              style: TextStyle(
                                color: cor,
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              titulo,
                              maxLines: 1,
                              softWrap: false,
                              style: const TextStyle(
                                color: AppCores.textoBranco,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              legenda,
                              style: const TextStyle(color: AppCores.textoCinza, fontSize: 11),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (onTap != null)
                  Icon(
                    selecionado
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.chevron_right_rounded,
                    color: cor.withOpacity(0.8),
                    size: 20,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
