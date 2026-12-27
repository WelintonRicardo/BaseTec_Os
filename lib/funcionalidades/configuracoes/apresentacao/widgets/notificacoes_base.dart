import 'package:flutter/material.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import 'operacao_base.dart';

/// Linha única de configuração de notificações da empresa.
/// Cada tela lê e grava apenas as suas colunas.
class NotifBase {
  static Future<(String, Map<String, dynamic>?)> carregar() async {
    final id = await OperacaoBase.empresaId();
    final r = await OperacaoBase.client
        .from('empresa_config_notificacoes')
        .select()
        .eq('empresa_id', id)
        .maybeSingle();
    return (id, r);
  }

  static Future<void> salvar(String empresaId, Map<String, dynamic> dados) {
    return OperacaoBase.client.from('empresa_config_notificacoes').upsert({
      'empresa_id': empresaId,
      ...dados,
      'atualizado_em': DateTime.now().toUtc().toIso8601String(),
    });
  }

  static String erro(Object e) {
    final t = e.toString();
    if (t.contains('does not exist') ||
        t.contains('PGRST205') ||
        t.contains('42P01')) {
      return 'A tabela de notificações ainda não existe. '
          'Rode o arquivo 12_notificacoes.sql no SQL Editor do Supabase.';
    }
    return OperacaoBase.mensagemErro(e);
  }

  static bool emailValido(String s) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s.trim());

  static Future<String?> escolherHora(BuildContext context, String atual) async {
    final p = atual.split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: w!,
      ),
    );
    if (t == null) return null;
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }
}

/// Botão de horário (abre o seletor de hora).
class CampoHora extends StatelessWidget {
  final String rotulo;
  final String valor;
  final ValueChanged<String> onChanged;

  const CampoHora({
    super.key,
    required this.rotulo,
    required this.valor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final h = await NotifBase.escolherHora(context, valor);
        if (h != null) onChanged(h);
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppCores.fundoEscuro,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppCores.bordaEscura),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.schedule_rounded,
              size: 16, color: AppCores.textoCinza),
          const SizedBox(width: 8),
          Text('$rotulo ',
              style: const TextStyle(color: AppCores.textoCinza, fontSize: 12)),
          Text(valor,
              style: const TextStyle(
                  color: AppCores.textoPrincipal, fontWeight: FontWeight.w800)),
        ]),
      ),
    );
  }
}

/// Faixa informativa.
class AvisoInfo extends StatelessWidget {
  final String texto;
  final IconData icone;
  const AvisoInfo(this.texto, {super.key, this.icone = Icons.info_outline_rounded});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.primaria.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icone, size: 18, color: AppCores.primaria),
        const SizedBox(width: 8),
        Expanded(
          child: Text(texto,
              style: const TextStyle(
                  color: AppCores.textoSecundario, fontSize: 12.5)),
        ),
      ]),
    );
  }
}
