import 'package:supabase_flutter/supabase_flutter.dart';

import 'lancamento.dart';
import 'plano_assinatura.dart';

/// Lê os planos de assinatura da tabela `planos_assinatura`.
class PlanosRepositorio {
  PlanosRepositorio({SupabaseClient? cliente})
      : _cliente = cliente ?? Supabase.instance.client;

  final SupabaseClient _cliente;

  /// Oferta de lançamento. Qualquer falha = sem oferta (nunca bloqueia).
  Future<Lancamento> lancamento() async {
    try {
      final r = await _cliente.rpc('vagas_lancamento');

      if (r is Map) {
        return Lancamento.fromMap(Map<String, dynamic>.from(r));
      }
    } catch (_) {}

    return Lancamento.inativo;
  }

  Future<List<PlanoAssinatura>> listarAtivos() async {
    final dados = await _cliente
        .from('planos_assinatura')
        .select()
        .eq('ativo', true)
        .order('ordem', ascending: true);

    return (dados as List)
        .map(
          (item) => PlanoAssinatura.fromMap(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
  }
}