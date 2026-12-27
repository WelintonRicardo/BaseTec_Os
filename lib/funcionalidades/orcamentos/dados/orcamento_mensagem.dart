// lib/funcionalidades/orcamentos/dados/orcamento_mensagem.dart
//
// Texto do orçamento que vai pelo WhatsApp, a partir de um modelo com
// campos entre chaves ({cliente}, {total}...). A empresa edita o modelo em
// Configurações > Informações comerciais, e a base ainda pode ajustar o
// texto de cada envio antes de mandar.

import 'orcamento_modelos.dart';

class MensagemOrcamento {
  const MensagemOrcamento._();

  /// Campos que a empresa pode usar nos modelos.
  static const variaveis = <String, String>{
    '{cliente}': 'primeiro nome do cliente',
    '{empresa}': 'nome da empresa',
    '{codigo}': 'número do orçamento',
    '{servico}': 'serviço',
    '{equipamento}': 'equipamento, marca e modelo',
    '{itens}': 'lista de itens com valores',
    '{total}': 'valor total',
    '{validade}': 'data de validade',
    '{prazo}': 'frase da validade (muda perto do vencimento)',
    '{garantia}': 'garantia em dias',
    '{link}': 'link do orçamento',
  };

  static const modeloPadrao = '''✨ *ORÇAMENTO {codigo}* ✨

Olá, *{cliente}*! 👋
Aqui é da *{empresa}*. Conforme solicitado, segue o seu orçamento de serviço:

🔧 *{servico}*
📦 {equipamento}

📋 *O que está incluído*
{itens}

💰 *TOTAL: {total}*
🛡️ Garantia de *{garantia}*
{prazo}

👇 *Toque para ver o orçamento completo e aprovar:*
{link}

✅ É só abrir o link e tocar em *Aprovar orçamento*.
💬 Ficou com alguma dúvida? Responda esta mensagem, será um prazer ajudar!''';

  /// Enviada pelo cliente à empresa depois de aprovar.
  static const modeloAprovado = '''✅ *Orçamento {codigo} aprovado!*

Olá, {empresa}! Aqui é {cliente}.
Aprovei o orçamento de *{servico}* no valor de *{total}*.

Podemos combinar o atendimento?''';

  static Map<String, String> _valores(
    Orcamento o,
    String empresa,
    String link,
  ) {
    final nome = o.cliente.trim().split(RegExp(r'\s+')).first;

    const maxItens = 8;
    final itens = [
      for (final i in o.itens.take(maxItens))
        '▫️ ${i.quantidade == 1 ? '' : '${OrcFmt.quantidade(i.quantidade)}x '}'
            '${i.titulo} — ${OrcFmt.moeda(i.total)}',
      if (o.itens.length > maxItens)
        '▫️ e mais ${o.itens.length - maxItens} '
            '${o.itens.length - maxItens == 1 ? 'item' : 'itens'}',
    ];

    final dias = o.diasParaVencer;
    final prazo = o.validade == null
        ? ''
        : dias == null || dias > 3
            ? '⏳ Válido até *${OrcFmt.data(o.validade)}*'
            : dias <= 0
                ? '⏳ *Válido só até hoje!*'
                : '⏳ Últimos dias: válido até *${OrcFmt.data(o.validade)}*';

    return {
      'cliente': nome.isEmpty
          ? ''
          : nome[0].toUpperCase() + nome.substring(1).toLowerCase(),
      'empresa': empresa,
      'codigo': o.codigo,
      'servico': o.servico,
      'equipamento': o.equipamentoCompleto,
      'itens': itens.join('\n'),
      'total': OrcFmt.moeda(o.total),
      'validade': o.validade == null ? '' : OrcFmt.data(o.validade),
      'prazo': prazo,
      'garantia': o.garantiaDias > 0 ? '${o.garantiaDias} dias' : '',
      'link': link,
    };
  }

  /// Troca os campos do modelo. Linha cujos campos ficaram todos vazios some
  /// (por exemplo, "📦 {equipamento}" quando não há equipamento).
  static String montar(
    String modelo,
    Orcamento o,
    String empresa, {
    String link = '',
  }) {
    final v = _valores(o, empresa, link);
    final campo = RegExp(r'\{(\w+)\}');
    final saida = <String>[];

    for (final linha in modelo.replaceAll('\r\n', '\n').split('\n')) {
      final campos = campo.allMatches(linha).toList();

      if (campos.isEmpty) {
        saida.add(linha);
        continue;
      }

      final todosVazios =
          campos.every((m) => (v[m.group(1)] ?? '').trim().isEmpty);
      if (todosVazios) continue;

      saida.add(
        linha.replaceAllMapped(campo, (m) => v[m.group(1)] ?? m.group(0)!),
      );
    }

    // No máximo uma linha em branco seguida.
    final limpa = <String>[];
    for (final l in saida) {
      if (l.trim().isEmpty && limpa.isNotEmpty && limpa.last.trim().isEmpty) {
        continue;
      }
      limpa.add(l);
    }

    return limpa.join('\n').trim();
  }
}
