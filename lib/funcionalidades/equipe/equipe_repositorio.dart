import 'package:supabase_flutter/supabase_flutter.dart';

import 'equipe_modelos.dart';

class EquipeRepositorio {
  SupabaseClient get _c => Supabase.instance.client;

  /// Técnicos e administradores (o gestor não entra), com a marca de desligado.
  Future<List<FuncionarioEquipe>> funcionarios() async {
    final r = await _c.rpc('listar_usuarios_empresa');

    final desligados = <String, Map<String, dynamic>>{};

    try {
      final d = await _c.from('funcionarios_desligados').select();

      for (final l in d) {
        desligados['${l['user_id']}'] = Map<String, dynamic>.from(l);
      }
    } catch (_) {
      // Tabela ainda não criada (rode o 23_painel_equipe.sql).
    }

    final saida = <FuncionarioEquipe>[];

    for (final e in (r as List)) {
      final m = Map<String, dynamic>.from(e as Map);
      final tipo = (m['tipo'] ?? '').toString().toLowerCase();

      if (tipo.contains('gestor')) continue;

      final id = '${m['user_id']}';
      final deslig = desligados[id];

      saida.add(FuncionarioEquipe(
        userId: id,
        nome: (m['nome'] ?? m['email'] ?? 'Sem nome').toString(),
        email: m['email']?.toString(),
        tipo: tipo.contains('tec') ? 'tecnico' : 'administrador',
        desligadoEm: deslig == null
            ? null
            : DateTime.tryParse('${deslig['desligado_em']}')?.toLocal(),
        motivoDesligamento: deslig?['motivo']?.toString(),
      ));
    }

    saida.sort((a, b) {
      if (a.desligado != b.desligado) return a.desligado ? 1 : -1;
      return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
    });

    return saida;
  }

  Future<List<SessaoEquipe>> sessoes(DateTime desde) async {
    final saida = <SessaoEquipe>[];
    var de = 0;

    while (true) {
      final r = await _c
          .from('sessoes_trabalho')
          .select()
          .gte('login_em', desde.toUtc().toIso8601String())
          .order('login_em', ascending: false)
          .range(de, de + 999);

      saida.addAll(r.map((e) => SessaoEquipe.fromMap(Map<String, dynamic>.from(e))));

      if (r.length < 1000 || saida.length >= 20000) break;

      de += 1000;
    }

    return saida;
  }

  /// Desliga ou reativa. Retorna a mensagem de erro, ou null se deu certo.
  Future<String?> chamar(Map<String, dynamic> corpo) async {
    try {
      final r = await _c.functions.invoke('gerenciar-usuario', body: corpo);
      final d = r.data;

      if (d is Map && d['erro'] != null) return d['erro'].toString();

      return null;
    } on FunctionException catch (e) {
      final d = e.details;

      if (d is Map && d['erro'] != null) return d['erro'].toString();

      return 'Falha ao executar (${e.status}). A função gerenciar-usuario foi publicada?';
    } catch (e) {
      return e.toString();
    }
  }
}
