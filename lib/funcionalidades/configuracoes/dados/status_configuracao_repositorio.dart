import 'package:supabase_flutter/supabase_flutter.dart';

/// Situação de uma configuração da empresa.
enum SituacaoConfig { configurado, pendente, opcional }

/// Descobre, olhando o banco, quais configurações a empresa já preencheu.
///
/// Cada consulta é independente: se uma tabela não existir ou falhar, aquela
/// opção fica sem selo (nunca mostra "Pendente" por engano).
class StatusConfiguracaoRepositorio {
  final SupabaseClient _db = Supabase.instance.client;

  Future<Map<String, SituacaoConfig>> carregar() async {
    final usuario = _db.auth.currentUser;

    if (usuario == null) return {};

    String? empresaId;

    try {
      final perfil = await _db
          .from('perfis')
          .select('empresa_id')
          .eq('id', usuario.id)
          .maybeSingle();

      empresaId = perfil?['empresa_id']?.toString();
    } catch (_) {
      return {};
    }

    if (empresaId == null) return {};

    final idEmpresa = empresaId;

    Future<bool?> tem(String tabela) async {
      try {
        final r = await _db
            .from(tabela)
            .select()
            .eq('empresa_id', idEmpresa)
            .limit(1);

        return r.isNotEmpty;
      } catch (_) {
        return null;
      }
    }

    // id da opção -> (tabela, o que mostrar quando está vazio)
    const essenciais = {
      'horario': 'empresa_horarios',
      'equipamentos': 'empresa_equipamentos',
      'prazos': 'empresa_servicos',
      'formas_pagamento': 'empresa_formas_pagamento',
    };

    const opcionais = {
      'regras_os': 'empresa_regras_os',
      'status_os': 'empresa_status_os',
      'rotas': 'empresa_config_rotas',
    };

    final ids = [...essenciais.keys, ...opcionais.keys];
    final tabelas = [...essenciais.values, ...opcionais.values];

    final respostas = await Future.wait(tabelas.map(tem));

    final resultado = <String, SituacaoConfig>{};

    // --- Área Empresa ---
    try {
      final emp = await _db
          .from('empresas')
          .select('documento, logo_url')
          .eq('id', idEmpresa)
          .maybeSingle();

      if (emp != null) {
        final doc = (emp['documento'] ?? '').toString().trim();
        final logo = (emp['logo_url'] ?? '').toString().trim();

        resultado['dados_empresa'] = doc.isNotEmpty
            ? SituacaoConfig.configurado
            : SituacaoConfig.pendente;

        resultado['identidade'] = logo.isNotEmpty
            ? SituacaoConfig.configurado
            : SituacaoConfig.opcional;
      }
    } catch (_) {
      // Sem leitura da empresa: os cartões ficam sem selo.
    }

    final comercial = await tem('empresa_config_comercial');

    if (comercial != null) {
      resultado['comerciais'] = comercial
          ? SituacaoConfig.configurado
          : SituacaoConfig.pendente;
    }

    for (var i = 0; i < ids.length; i++) {
      final existe = respostas[i];

      if (existe == null) continue;

      if (existe) {
        resultado[ids[i]] = SituacaoConfig.configurado;
      } else {
        resultado[ids[i]] = essenciais.containsKey(ids[i])
            ? SituacaoConfig.pendente
            : SituacaoConfig.opcional;
      }
    }

    return resultado;
  }
}
