import 'package:supabase_flutter/supabase_flutter.dart';

import '../dominio/modelos/despesa_model.dart';

class DespesasRepository {
  final SupabaseClient _supabase = Supabase.instance.client;

  // ==========================================================
  // IDENTIFICAR EMPRESA DO USUÁRIO LOGADO
  // ==========================================================

  Future<String?> obterEmpresaId() async {
    final user = _supabase.auth.currentUser;

    if (user == null) return null;

    final perfil = await _supabase
        .from('perfis')
        .select('empresa_id')
        .eq('id', user.id)
        .maybeSingle();

    return perfil?['empresa_id']?.toString();
  }

  // ==========================================================
  // BUSCAR NOMES OFICIAIS DOS TÉCNICOS
  // ==========================================================

  Future<Map<String, String>> _buscarNomesTecnicos(String empresaId) async {
    final resposta = await _supabase
        .from('tecnicos')
        .select('id, nome')
        .eq('empresa_id', empresaId);

    final nomes = <String, String>{};

    for (final tecnico in resposta) {
      final id = tecnico['id']?.toString().trim();
      final nome = tecnico['nome']?.toString().trim();

      if (id == null || id.isEmpty || nome == null || nome.isEmpty) {
        continue;
      }

      nomes[id] = nome;
    }

    return nomes;
  }

  // ==========================================================
  // BUSCAR GASTOS TÉCNICOS DA EMPRESA
  // ==========================================================

  Future<List<DespesaModel>> listarDespesas() async {
    final empresaId = await obterEmpresaId();

    if (empresaId == null || empresaId.isEmpty) {
      return [];
    }

    // Buscar gastos técnicos.
    final respostaGastos = await _supabase
        .from('gastos_tecnicos')
        .select(
          'id, empresa_id, tecnico_id, ordem_servico_id, '
          'categoria, descricao, valor, forma_pagamento, '
          'data_gasto, comprovante_url, status, '
          'observacao_revisao, revisado_por, '
          'revisado_em, criado_em',
        )
        .eq('empresa_id', empresaId)
        .order('data_gasto', ascending: false);

    // Buscar nomes oficiais dos técnicos.
    final nomesTecnicos = await _buscarNomesTecnicos(empresaId);

    final despesas = <DespesaModel>[];

    for (final item in respostaGastos) {
      final mapa = Map<String, dynamic>.from(item);

      final tecnicoId = mapa['tecnico_id']?.toString() ?? '';

      final nomeTecnico =
          nomesTecnicos[tecnicoId] ?? 'Técnico não identificado';

      try {
        despesas.add(DespesaModel.fromMap(mapa, tecnicoNome: nomeTecnico));
      } catch (e) {
        // Ignora registros com dados inválidos.
      }
    }

    return despesas;
  }
}
