import 'package:flutter/material.dart';
import '../../../../compartilhado/tema_cores.dart';

Widget buildListaTecnicos(
  List<Map<String, dynamic>> tecnicos, {
  void Function(Map<String, dynamic> tecnico)? aoAbrir,
  double? alturaMaxima,
  Map<String, Map<String, dynamic>> almocos = const {},
}) {
  return ListaTecnicosPainel(
    tecnicos: tecnicos,
    aoAbrir: aoAbrir,
    alturaMaxima: alturaMaxima,
    almocos: almocos,
  );
}

/// Quadro de técnicos que se adapta à quantidade:
/// - até 4: mostra todos, o quadro cresce conforme o número;
/// - mais de 4: ganha busca por nome e uma lista com rolagem.
class ListaTecnicosPainel extends StatefulWidget {
  const ListaTecnicosPainel({
    super.key,
    required this.tecnicos,
    this.aoAbrir,
    this.alturaMaxima,
    this.almocos = const {},
  });

  /// Almoços em andamento, por id do técnico.
  final Map<String, Map<String, dynamic>> almocos;

  final List<Map<String, dynamic>> tecnicos;
  final void Function(Map<String, dynamic> tecnico)? aoAbrir;

  /// Limite de altura do quadro. Sem ele, com mais de 4 técnicos a lista
  /// usa uma altura padrão e rola por dentro.
  final double? alturaMaxima;

  @override
  State<ListaTecnicosPainel> createState() => _ListaTecnicosPainelState();
}

class _ListaTecnicosPainelState extends State<ListaTecnicosPainel> {
  static const int _limiteSemBusca = 4;
  static const double _alturaPadraoMuitos = 520;

  String _busca = '';

  DateTime? _fimAlmoco(Map<String, dynamic>? a) =>
      DateTime.tryParse('${a?['fim_previsto'] ?? ''}')?.toLocal();

  bool _almocoAtrasado(Map<String, dynamic>? a) {
    final fim = _fimAlmoco(a);
    return fim != null && DateTime.now().isAfter(fim);
  }

  String? _textoAlmoco(Map<String, dynamic>? a) {
    if (a == null) return null;

    final fim = _fimAlmoco(a);
    if (fim == null) return 'Em almoço';

    final hora = '${fim.hour.toString().padLeft(2, '0')}:'
        '${fim.minute.toString().padLeft(2, '0')}';

    return _almocoAtrasado(a)
        ? 'Almoço passou do horário ($hora)'
        : 'Em almoço até $hora';
  }

  @override
  Widget build(BuildContext context) {
    final todos = widget.tecnicos;
    final muitos = todos.length > _limiteSemBusca;

    final termo = _busca.trim().toLowerCase();
    final lista = termo.isEmpty
        ? todos
        : todos
            .where((t) =>
                (t['nome'] ?? '').toString().toLowerCase().contains(termo))
            .toList();

    final maximo = widget.alturaMaxima ?? (muitos ? _alturaPadraoMuitos : null);

    final itens = [
      for (final t in lista)
        buildItemTecnico(
          aoAbrir: widget.aoAbrir == null ? null : () => widget.aoAbrir!(t),
          nome: t['nome']?.toString() ?? 'Sem nome',
          totalOsMes: int.tryParse(t['total_os_mes']?.toString() ?? '0') ?? 0,
          concluidas: int.tryParse(t['concluidas']?.toString() ?? '0') ?? 0,
          pendentes: int.tryParse(t['pendentes']?.toString() ?? '0') ?? 0,
          aguardandoPeca:
              int.tryParse(t['aguardando_peca']?.toString() ?? '0') ?? 0,
          clienteAusente:
              int.tryParse(t['cliente_ausente']?.toString() ?? '0') ?? 0,
          almocoTexto: _textoAlmoco(widget.almocos[t['id']?.toString()]),
          almocoAtrasado: _almocoAtrasado(widget.almocos[t['id']?.toString()]),
        ),
    ];

    final vazio = Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: Text(
          todos.isEmpty
              ? 'Nenhum técnico encontrado'
              : 'Nenhum técnico com esse nome',
          style: const TextStyle(color: AppCores.textoCinza),
        ),
      ),
    );

    final cabecalho = Row(
      children: [
        const Icon(Icons.engineering_rounded,
            color: AppCores.primaria, size: 24),
        const SizedBox(width: 10),
        const Expanded(
          child: Text(
            'Técnicos',
            style: TextStyle(
              color: AppCores.textoBranco,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        if (todos.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppCores.primaria.withOpacity(0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${todos.length}',
              style: const TextStyle(
                color: AppCores.primaria,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
      ],
    );

    final busca = muitos
        ? Padding(
            padding: const EdgeInsets.only(top: 14),
            child: TextField(
              onChanged: (v) => setState(() => _busca = v),
              style: const TextStyle(color: AppCores.textoBranco),
              decoration: InputDecoration(
                hintText: 'Buscar técnico pelo nome',
                hintStyle: const TextStyle(color: AppCores.textoCinza),
                prefixIcon: const Icon(Icons.search_rounded,
                    color: AppCores.textoCinza),
                isDense: true,
                filled: true,
                fillColor: AppCores.fundoEscuro,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          )
        : const SizedBox.shrink();

    final corpo = lista.isEmpty
        ? vazio
        : (maximo != null
            ? Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: itens,
                ),
              )
            : Column(children: itens));

    final cartao = Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppCores.cardEscuro, AppCores.cardEscuro.withOpacity(0.85)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppCores.primaria.withOpacity(0.15)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.30),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cabecalho,
          busca,
          const SizedBox(height: 18),
          if (lista.isEmpty) vazio else corpo,
        ],
      ),
    );

    if (maximo == null) return cartao;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maximo),
      child: cartao,
    );
  }
}

Widget buildItemTecnico({
  VoidCallback? aoAbrir,
  required String nome,
  required int totalOsMes,
  required int concluidas,
  required int pendentes,
  required int aguardandoPeca,
  required int clienteAusente,
  String? almocoTexto,
  bool almocoAtrasado = false,
}) {
  final emAlmoco = almocoTexto != null;
  const cinzaCard = Color(0xFF1E2433);
  final corAlmoco = almocoAtrasado ? Colors.redAccent : Colors.white70;

  return Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: aoAbrir,
      child: Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: emAlmoco ? cinzaCard : AppCores.fundoEscuro,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: emAlmoco
            ? (almocoAtrasado
                ? Colors.redAccent.withOpacity(0.7)
                : Colors.white.withOpacity(0.18))
            : Colors.white.withOpacity(0.05),
      ),
    ),
    child: Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: emAlmoco
                ? Colors.white.withOpacity(0.10)
                : AppCores.primaria.withOpacity(0.15),
          ),
          child: Center(
            child: Text(
              nome.isNotEmpty ? nome.substring(0, 1).toUpperCase() : "T",
              style: TextStyle(
                color: emAlmoco ? Colors.white54 : AppCores.primaria,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ),
        ),

        const SizedBox(width: 14),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nome,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: emAlmoco ? Colors.white60 : AppCores.textoBranco,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 8),

              if (emAlmoco) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.restaurant_rounded, size: 15, color: corAlmoco),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          almocoTexto,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: corAlmoco,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],

              Opacity(
                opacity: emAlmoco ? 0.45 : 1,
                child: ColorFiltered(
                  colorFilter: emAlmoco
                      ? const ColorFilter.matrix(<double>[
                          0.2126, 0.7152, 0.0722, 0, 0,
                          0.2126, 0.7152, 0.0722, 0, 0,
                          0.2126, 0.7152, 0.0722, 0, 0,
                          0, 0, 0, 1, 0,
                        ])
                      : const ColorFilter.mode(
                          Colors.transparent, BlendMode.dst),
                  child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _badge(
                    'Pendentes: $pendentes',
                    AppCores.pendente,
                    AppCores.pendente.withOpacity(0.15),
                  ),
                  _badge(
                    'Aguard. peça: $aguardandoPeca',
                    Colors.indigoAccent,
                    Colors.indigoAccent.withOpacity(0.15),
                  ),
                  _badge(
                    'Ausente: $clienteAusente',
                    AppCores.ausente,
                    AppCores.ausente.withOpacity(0.15),
                  ),
                  _badge(
                    'Concluídas: $concluidas',
                    AppCores.concluido,
                    AppCores.concluido.withOpacity(0.15),
                  ),
                ],
              ),
                ),
              ),
            ],
          ),
        ),

        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.04),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.arrow_forward_ios_rounded,
            size: 14,
            color: AppCores.textoCinza,
          ),
        ),
      ],
    ),
      ),
    ),
  );
}

Widget _badge(String texto, Color corTexto, Color corFundo) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: corFundo,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      texto,
      style: TextStyle(
        color: corTexto,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
