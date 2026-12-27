import 'package:flutter/material.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../../../rota/config_rotas.dart' as regras;
import 'operacao_base.dart';

/// Acesso à linha única de configuração de rotas da empresa.
/// Cada tela lê e grava apenas as suas colunas.
class ConfigRotas {
  static Future<(String, Map<String, dynamic>?)> carregar() async {
    final id = await OperacaoBase.empresaId();
    final r = await OperacaoBase.client
        .from('empresa_config_rotas')
        .select()
        .eq('empresa_id', id)
        .maybeSingle();
    return (id, r);
  }

  static Future<void> salvar(String empresaId, Map<String, dynamic> dados) async {
    await OperacaoBase.client.from('empresa_config_rotas').upsert({
      'empresa_id': empresaId,
      ...dados,
      'atualizado_em': DateTime.now().toUtc().toIso8601String(),
    });

    // O app passa a usar as novas regras na próxima rota calculada.
    regras.ConfigRotaEmpresa.invalidar();
  }

  static String erro(Object e) {
    final t = e.toString();
    if (t.contains('empresa_config_rotas') &&
        (t.contains('does not exist') ||
            t.contains('PGRST205') ||
            t.contains('42P01'))) {
      return 'A tabela de rotas ainda não existe. '
          'Rode o arquivo 10_config_rotas.sql no SQL Editor do Supabase.';
    }
    return OperacaoBase.mensagemErro(e);
  }
}

class ChaveConfig extends StatelessWidget {
  final String titulo;
  final String sub;
  final bool valor;
  final ValueChanged<bool> onChanged;

  const ChaveConfig({
    super.key,
    required this.titulo,
    required this.sub,
    required this.valor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(titulo,
          style: const TextStyle(
              color: AppCores.textoPrincipal, fontWeight: FontWeight.w600)),
      subtitle: Text(sub,
          style: const TextStyle(color: AppCores.textoCinza, fontSize: 12)),
      value: valor,
      onChanged: onChanged,
    );
  }
}

/// Controle deslizante com valor, unidade e explicação.
class DeslizanteConfig extends StatelessWidget {
  final String titulo;
  final String sub;
  final double valor;
  final double min;
  final double max;
  final int divisoes;
  final String unidade;
  final ValueChanged<double> onChanged;

  const DeslizanteConfig({
    super.key,
    required this.titulo,
    required this.sub,
    required this.valor,
    required this.min,
    required this.max,
    required this.divisoes,
    required this.unidade,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
            child: Text(titulo,
                style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontWeight: FontWeight.w600)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppCores.primaria.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text('${valor.round()} $unidade',
                style: const TextStyle(
                    color: AppCores.primaria, fontWeight: FontWeight.w800)),
          ),
        ]),
        Slider(
          value: valor.clamp(min, max),
          min: min,
          max: max,
          divisions: divisoes,
          onChanged: onChanged,
        ),
        Text(sub,
            style: const TextStyle(color: AppCores.textoCinza, fontSize: 12)),
        const SizedBox(height: 6),
      ],
    );
  }
}

/// Escolha única entre opções (chips).
class OpcoesConfig<T> extends StatelessWidget {
  final String titulo;
  final T valor;
  final List<(T, String, String)> opcoes; // valor, rótulo, descrição
  final ValueChanged<T> onChanged;

  const OpcoesConfig({
    super.key,
    required this.titulo,
    required this.valor,
    required this.opcoes,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final atual = opcoes.firstWhere((o) => o.$1 == valor,
        orElse: () => opcoes.first);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo,
            style: const TextStyle(
                color: AppCores.textoPrincipal, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in opcoes)
            ChoiceChip(
              label: Text(o.$2),
              selected: o.$1 == valor,
              onSelected: (_) => onChanged(o.$1),
            ),
        ]),
        const SizedBox(height: 6),
        Text(atual.$3,
            style: const TextStyle(color: AppCores.textoCinza, fontSize: 12)),
        const SizedBox(height: 6),
      ],
    );
  }
}
