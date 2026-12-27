import 'package:supabase_flutter/supabase_flutter.dart';

/// Escolha da pessoa sobre o tutorial.
class EstadoTutorial {
  /// false quando a tabela ainda não existe (SQL 39 não rodou): nesse caso
  /// o tutorial não aparece sozinho.
  final bool disponivel;
  final String status; // novo | em_andamento | adiado | concluido | dispensado
  final DateTime? adiarAte;

  /// Quando a pessoa fez a última escolha (para voltar a oferecer o tutorial
  /// a quem nunca criou uma OS).
  final DateTime? atualizadoEm;

  const EstadoTutorial({
    required this.disponivel,
    this.status = 'novo',
    this.adiarAte,
    this.atualizadoEm,
  });
}

class TutorialRepositorio {
  static SupabaseClient get _db => Supabase.instance.client;

  static Future<String?> _empresaId() async {
    final u = _db.auth.currentUser;
    if (u == null) return null;
    final p = await _db
        .from('perfis')
        .select('empresa_id')
        .eq('id', u.id)
        .maybeSingle();
    return p?['empresa_id']?.toString();
  }

  static Future<EstadoTutorial> carregarEstado() async {
    final u = _db.auth.currentUser;
    if (u == null) return const EstadoTutorial(disponivel: false);

    try {
      final r = await _db
          .from('tutorial_primeiros_passos')
          .select('status, adiar_ate, atualizado_em')
          .eq('usuario_id', u.id)
          .maybeSingle();

      if (r == null) return const EstadoTutorial(disponivel: true);

      return EstadoTutorial(
        disponivel: true,
        status: (r['status'] ?? 'novo').toString(),
        adiarAte: r['adiar_ate'] == null
            ? null
            : DateTime.tryParse(r['adiar_ate'].toString()),
        atualizadoEm: r['atualizado_em'] == null
            ? null
            : DateTime.tryParse(r['atualizado_em'].toString())?.toLocal(),
      );
    } catch (_) {
      return const EstadoTutorial(disponivel: false);
    }
  }

  static String _data(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static Future<void> salvarStatus(String status, {DateTime? adiarAte}) async {
    final u = _db.auth.currentUser;
    if (u == null) return;

    try {
      await _db.from('tutorial_primeiros_passos').upsert({
        'usuario_id': u.id,
        'empresa_id': await _empresaId(),
        'status': status,
        'adiar_ate': adiarAte == null ? null : _data(adiarAte),
        'atualizado_em': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'usuario_id');
    } catch (_) {
      // Guardar a escolha é só conveniência: se falhar, o app segue normal.
    }
  }

  /// Quantas OS a empresa precisa ter para o tutorial ser considerado
  /// cumprido: se a base já atende com o sistema, não há o que ensinar.
  static const int osParaDarPorConcluido = 5;

  /// true quando a empresa já usa o sistema de verdade.
  static Future<bool> empresaJaUsaSistema() async {
    try {
      final id = await _empresaId();
      if (id == null) return false;

      final r = await _db
          .from('ordens_servico')
          .select('id')
          .eq('empresa_id', id)
          .limit(osParaDarPorConcluido);

      return (r as List).length >= osParaDarPorConcluido;
    } catch (_) {
      return false;
    }
  }

  /// Confere nos dados reais da empresa quais passos já foram feitos.
  /// Só os passos que importam para começar a atender:
  /// horario, servicos, tecnico, os.
  static Future<Map<String, bool>> carregarFeitos() async {
    final u = _db.auth.currentUser;
    final feitos = <String, bool>{
      'horario': false,
      'servicos': false,
      'tecnico': false,
      'os': false,
    };

    if (u == null) return feitos;

    String? empresaId;
    try {
      empresaId = await _empresaId();
    } catch (_) {}

    if (empresaId == null) return feitos;
    final id = empresaId;

    Future<bool> tem(String tabela, {String coluna = 'empresa_id'}) async {
      try {
        final r = await _db.from(tabela).select().eq(coluna, id).limit(1);
        return (r as List).isNotEmpty;
      } catch (_) {
        return false;
      }
    }

    feitos['horario'] = await tem('empresa_horarios');
    feitos['servicos'] = await tem('empresa_servicos');
    feitos['os'] = await tem('ordens_servico');

    // Técnico cadastrado = existe outra pessoa além de você na empresa.
    try {
      final r = await _db
          .from('perfis')
          .select('id')
          .eq('empresa_id', id)
          .neq('id', u.id)
          .limit(1);
      feitos['tecnico'] = (r as List).isNotEmpty;
    } catch (_) {}

    return feitos;
  }
}
