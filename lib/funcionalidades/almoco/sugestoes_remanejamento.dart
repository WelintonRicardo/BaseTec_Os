import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../compartilhado/alerta/aviso_sonoro.dart';
import '../../compartilhado/tema_cores.dart';

/// Faixa fina no topo da tela da base: aparece só quando há sugestões de
/// passar uma OS para outro técnico por causa de um almoço.
/// Tocar em "Ver" abre a lista para aprovar ou recusar.
class BannerSugestoesRemanejamento extends StatefulWidget {
  const BannerSugestoesRemanejamento({super.key});

  @override
  State<BannerSugestoesRemanejamento> createState() =>
      _BannerSugestoesRemanejamentoState();
}

class _BannerSugestoesRemanejamentoState
    extends State<BannerSugestoesRemanejamento> {
  SupabaseClient get _c => Supabase.instance.client;

  RealtimeChannel? _canal;
  List<Map<String, dynamic>> _pendentes = [];

  @override
  void initState() {
    super.initState();
    _carregar();

    _canal = _c
        .channel('sugestoes-remanejamento-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'sugestoes_remanejamento',
          callback: (p) {
            if (p.eventType == PostgresChangeEvent.insert) {
              _avisar(p.newRecord);
            }
            _carregar();
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    final c = _canal;
    if (c != null) _c.removeChannel(c);
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final r = await _c
          .from('sugestoes_remanejamento')
          .select()
          .eq('status', 'pendente')
          .order('criado_em');

      if (!mounted) return;
      setState(() => _pendentes = [
            for (final e in r) Map<String, dynamic>.from(e),
          ]);
    } catch (_) {
      // Tabela ainda não criada ou sem permissão: simplesmente não mostra.
    }
  }

  void _avisar(Map<String, dynamic> s) {
    if (s.isEmpty) return;

    AvisoSonoro.registrar(
      AvisoOS(
        id: 'sug_${s['id']}',
        numero: (s['numero_os'] ?? '').toString(),
        cliente: (s['cliente'] ?? '').toString(),
        mudanca: 'Sugestão: passar a OS de ${s['de_tecnico_nome']} '
            'para ${s['para_tecnico_nome']} (almoço). Toque no aviso e abra a faixa laranja.',
        tipo: 'almoco',
        nova: false,
        quando: DateTime.now(),
      ),
    );
  }

  void _abrir() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppCores.cardEscuro,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _FolhaSugestoes(aoMudar: _carregar),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_pendentes.isEmpty) return const SizedBox.shrink();

    final n = _pendentes.length;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppCores.pendente.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.pendente.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          const Icon(Icons.swap_horiz_rounded, color: AppCores.pendente),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              n == 1
                  ? '1 sugestão de remanejamento (almoço)'
                  : '$n sugestões de remanejamento (almoço)',
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(onPressed: _abrir, child: const Text('Ver')),
        ],
      ),
    );
  }
}

class _FolhaSugestoes extends StatefulWidget {
  const _FolhaSugestoes({required this.aoMudar});

  final Future<void> Function() aoMudar;

  @override
  State<_FolhaSugestoes> createState() => _FolhaSugestoesState();
}

class _FolhaSugestoesState extends State<_FolhaSugestoes> {
  SupabaseClient get _c => Supabase.instance.client;

  List<Map<String, dynamic>> _lista = [];
  bool _carregando = true;
  String? _agindo;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final r = await _c
          .from('sugestoes_remanejamento')
          .select()
          .eq('status', 'pendente')
          .order('criado_em');

      if (!mounted) return;
      setState(() {
        _lista = [for (final e in r) Map<String, dynamic>.from(e)];
        _carregando = false;
      });

      if (_lista.isEmpty) Navigator.of(context).maybePop();
    } catch (_) {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _decidir(Map<String, dynamic> s, bool aprovar) async {
    if (_agindo != null) return;

    setState(() => _agindo = s['id'].toString());

    try {
      final r = await _c.rpc('decidir_sugestao_remanejamento', params: {
        'p_id': s['id'],
        'p_aprovar': aprovar,
      });

      final m = r is Map ? Map<String, dynamic>.from(r) : <String, dynamic>{};

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          m['sucesso'] == true
              ? (aprovar
                  ? 'OS passada para ${s['para_tecnico_nome']}.'
                  : 'Sugestão recusada.')
              : (m['mensagem'] ?? 'Não foi possível concluir.').toString(),
        ),
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível concluir: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _agindo = null);
      await _carregar();
      await widget.aoMudar();
    }
  }

  String _hora(dynamic v) {
    final d = DateTime.tryParse('${v ?? ''}')?.toLocal();
    if (d == null) return '--:--';
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Sugestões de remanejamento',
                style: TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Nada muda sem a sua aprovação. A janela do cliente continua sendo respeitada.',
                style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
              ),
              const SizedBox(height: 12),
              if (_carregando)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _lista.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => _cartao(_lista[i]),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cartao(Map<String, dynamic> s) {
    final ocupado = _agindo == s['id'].toString();
    final cliente = (s['cliente'] ?? '').toString().trim();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'OS ${s['numero_os'] ?? ''}${cliente.isEmpty ? '' : ' · $cliente'}',
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              Text('${s['de_tecnico_nome']}',
                  style: const TextStyle(color: AppCores.textoSecundario)),
              const Icon(Icons.arrow_forward_rounded,
                  size: 16, color: AppCores.pendente),
              Text('${s['para_tecnico_nome']}',
                  style: const TextStyle(
                      color: AppCores.concluido, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Com o almoço, ${s['de_tecnico_nome']} chegaria às '
            '${_hora(s['chegada_atual'])}, depois do fim da janela do cliente '
            '(${_hora(s['janela_fim'])}). '
            '${s['para_tecnico_nome']} tem horário livre e chegaria por volta das '
            '${_hora(s['nova_chegada'])}.',
            style: const TextStyle(color: AppCores.textoBranco, fontSize: 14),
          ),
          const SizedBox(height: 4),
          const Text(
            'Estimativa pela distância em linha reta; confirme se fizer sentido.',
            style: TextStyle(color: AppCores.textoSecundario, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: ocupado ? null : () => _decidir(s, false),
                child: const Text('Recusar'),
              ),
              FilledButton.icon(
                onPressed: ocupado ? null : () => _decidir(s, true),
                icon: ocupado
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text('Passar para ${s['para_tecnico_nome']}'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
