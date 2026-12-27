import 'package:supabase_flutter/supabase_flutter.dart';

import '../rota/config_rotas.dart';
import 'painel_modelos.dart';

/// Carrega do Supabase tudo que o painel precisa para um período.
/// O isolamento por empresa é garantido pelo banco (RLS); aqui filtramos
/// por empresa também para não depender só disso.
class PainelServico {
  final SupabaseClient _c = Supabase.instance.client;

  Future<List<Map<String, dynamic>>> _paginar(
    Future<List<dynamic>> Function(int de, int ate) pagina,
  ) async {
    final saida = <Map<String, dynamic>>[];
    var de = 0;
    while (true) {
      final r = await pagina(de, de + 999);
      saida.addAll(r.map((e) => Map<String, dynamic>.from(e as Map)));
      if (r.length < 1000 || saida.length >= 20000) break;
      de += 1000;
    }
    return saida;
  }

  Future<PainelDados> carregar({
    required DateTime inicio,
    required DateTime fim,
    required bool incluirGastos,
  }) async {
    final user = _c.auth.currentUser;
    if (user == null) throw 'Sessão expirada. Entre novamente.';

    final perfil = await _c
        .from('perfis')
        .select('empresa_id')
        .eq('id', user.id)
        .maybeSingle();
    final empresaId = perfil?['empresa_id']?.toString();
    if (empresaId == null) throw 'Empresa não encontrada para este usuário.';

    final ini = DateTime(inicio.year, inicio.month, inicio.day);
    final fi = DateTime(fim.year, fim.month, fim.day, 23, 59, 59);
    final iniIso = ini.toUtc().toIso8601String();
    final fimIso = fi.toUtc().toIso8601String();

    // Regras de rota da empresa (ponto de partida, retorno, velocidade...).
    await ConfigRotaEmpresa.carregar();

    // Empresa
    var empresaNome = 'Empresa';
    try {
      final e = await _c.from('empresas').select().eq('id', empresaId).maybeSingle();
      for (final k in ['nome_fantasia', 'razao_social', 'nome']) {
        final v = e?[k]?.toString().trim();
        if (v != null && v.isNotEmpty) {
          empresaNome = v;
          break;
        }
      }
    } catch (_) {}

    // Técnicos
    final tecRows = await _paginar((a, b) async => await _c
        .from('tecnicos')
        .select()
        .eq('empresa_id', empresaId)
        .order('nome')
        .range(a, b));

    final tecnicos = [
      for (final t in tecRows)
        TecnicoPainel(
          id: t['id'].toString(),
          userId: t['user_id']?.toString(),
          nome: (t['nome'] ?? 'Sem nome').toString(),
          email: t['email']?.toString(),
          telefone: t['telefone']?.toString(),
          cidade: t['cidade']?.toString(),
          cadastro: DateTime.tryParse(
              (t['criado_em'] ?? t['created_at'] ?? '').toString())?.toLocal(),
          latResidencia: double.tryParse('${t['latitude_residencia'] ?? ''}'),
          lngResidencia: double.tryParse('${t['longitude_residencia'] ?? ''}'),
        ),
    ];

    // Ordens de serviço (data de referência: agendamento; senão, criação)
    List<Map<String, dynamic>> osRows;
    try {
      osRows = await _paginar((a, b) async => await _c
          .from('ordens_servico')
          .select()
          .eq('empresa_id', empresaId)
          .or('and(janela_inicio_agendada.gte.$iniIso,janela_inicio_agendada.lte.$fimIso),'
              'and(janela_inicio_agendada.is.null,criado_em.gte.$iniIso,criado_em.lte.$fimIso)')
          .order('id')
          .range(a, b));
    } catch (_) {
      osRows = await _paginar((a, b) async => await _c
          .from('ordens_servico')
          .select()
          .eq('empresa_id', empresaId)
          .gte('criado_em', iniIso)
          .lte('criado_em', fimIso)
          .order('id')
          .range(a, b));
    }

    final os = [
      for (final r in osRows)
        if (r['deletado'] != true) OsPainel.fromMap(r),
    ];

    // Tempo de atendimento (execuções finalizadas)
    final tempos = <String, double>{};
    final ids = os
        .where((o) => o.status == CatStatus.concluida)
        .map((o) => o.id)
        .where((i) => i.isNotEmpty)
        .toList();

    for (var i = 0; i < ids.length; i += 150) {
      final lote = ids.sublist(i, i + 150 > ids.length ? ids.length : i + 150);
      try {
        final r = await _c
            .from('execucoes_os')
            .select('ordem_servico_id, inicio_execucao, fim_execucao')
            .inFilter('ordem_servico_id',
                lote.map((e) => int.tryParse(e) ?? e).toList())
            .not('fim_execucao', 'is', null);
        for (final e in r) {
          final ini = DateTime.tryParse('${e['inicio_execucao']}');
          final fi2 = DateTime.tryParse('${e['fim_execucao']}');
          if (ini == null || fi2 == null) continue;
          final min = fi2.difference(ini).inSeconds / 60;
          if (min < 1 || min > 720) continue; // descarta valores absurdos
          tempos['${e['ordem_servico_id']}'] = min;
        }
      } catch (_) {
        break; // tempo médio é opcional
      }
    }

    // Gastos dos técnicos (só se o usuário puder ver)
    var gastos = <GastoPainel>[];
    var gastosOk = false;
    if (incluirGastos) {
      try {
        final rows = await _paginar((a, b) async => await _c
            .from('gastos_tecnicos')
            .select()
            .eq('empresa_id', empresaId)
            .gte('data_gasto', iniIso)
            .lte('data_gasto', fimIso)
            .order('data_gasto')
            .range(a, b));
        gastos = rows.map(GastoPainel.fromMap).toList();
        gastosOk = true;
      } catch (_) {
        gastosOk = false;
      }
    }

    return PainelDados(
      empresaNome: empresaNome,
      inicio: ini,
      fim: fi,
      tecnicos: tecnicos,
      os: os,
      tempos: tempos,
      gastos: gastos,
      gastosDisponiveis: gastosOk,
    );
  }
}
