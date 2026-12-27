
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../aplicacao/regras_financeiras.dart';
import '../modelos/conta_recorrente_model.dart';
import '../modelos/pagamento_recorrente_model.dart';

class ContaRecorrenteSalvaSemVencimentosException
    implements Exception {
  final String detalhe;

  const ContaRecorrenteSalvaSemVencimentosException(
    this.detalhe,
  );

  @override
  String toString() =>
      'A conta foi salva, mas a geração dos vencimentos falhou: $detalhe';
}

class ContasRecorrentesRepository {
  final SupabaseClient _supabase;

  ContasRecorrentesRepository({
    SupabaseClient? supabase,
  }) : _supabase = supabase ?? Supabase.instance.client;

  // ==========================================================
  // EMPRESA
  // ==========================================================

  // ==========================================================
  // PRÓXIMAS CONTAS (painel do Financeiro)
  // Contas recorrentes ainda não pagas, vencidas ou a vencer
  // nos próximos [dias] dias.
  // ==========================================================

  Future<List<Map<String, dynamic>>> listarProximasContas({
    int dias = 30,
    int limite = 6,
  }) async {
    final empresaId = await obterEmpresaId();

    final hoje = DateTime.now();
    final inicioHoje = DateTime(hoje.year, hoje.month, hoje.day);
    final limiteData = inicioHoje.add(Duration(days: dias));

    String iso(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';

    final pagamentos = await _supabase
        .from('contas_recorrentes_pagamentos')
        .select(
          'conta_recorrente_id, data_vencimento, valor_previsto, valor_pago, status',
        )
        .eq('empresa_id', empresaId)
        .neq('status', 'pago')
        .neq('status', 'cancelado')
        .lte('data_vencimento', iso(limiteData))
        .order('data_vencimento', ascending: true)
        .limit(limite);

    final linhas = List<Map<String, dynamic>>.from(pagamentos as List);

    if (linhas.isEmpty) return [];

    final ids = linhas
        .map((l) => l['conta_recorrente_id']?.toString())
        .whereType<String>()
        .toSet()
        .toList();

    final contas = await _supabase
        .from('contas_recorrentes')
        .select('id, nome')
        .inFilter('id', ids);

    final nomes = <String, String>{
      for (final c in contas as List)
        c['id'].toString(): (c['nome'] ?? 'Conta').toString(),
    };

    final regras = await RegrasFinanceirasRepositorio.obterOuPadrao();

    return linhas.map((l) {
      final venc = DateTime.parse(l['data_vencimento'].toString());

      final previsto = (l['valor_previsto'] as num?)?.toDouble() ?? 0;
      final pago = (l['valor_pago'] as num?)?.toDouble() ?? 0;

      final restante = previsto - pago;
      final base = restante > 0 ? restante : previsto;

      // Conta vencida: soma multa e juros definidos nas configurações.
      final diasAtraso =
          inicioHoje.difference(DateTime(venc.year, venc.month, venc.day)).inDays;

      final comEncargos = regras.valorComEncargos(base, diasAtraso);

      return <String, dynamic>{
        'descricao': nomes[l['conta_recorrente_id'].toString()] ?? 'Conta',
        'valor': comEncargos,
        'encargos': comEncargos - base,
        'data': '${venc.day.toString().padLeft(2, '0')}/'
            '${venc.month.toString().padLeft(2, '0')}/${venc.year}',
        'atrasada': DateTime(venc.year, venc.month, venc.day)
            .isBefore(inicioHoje),
      };
    }).toList();
  }

  Future<String> obterEmpresaId() async {
    final usuario = _supabase.auth.currentUser;

    if (usuario == null) {
      throw Exception('Usuário não autenticado.');
    }

    final perfil = await _supabase
        .from('perfis')
        .select('empresa_id')
        .eq('id', usuario.id)
        .maybeSingle();

    final empresaId = perfil?['empresa_id']?.toString();

    if (empresaId == null || empresaId.isEmpty) {
      throw Exception(
        'Empresa não encontrada para este usuário.',
      );
    }

    return empresaId;
  }

  // ==========================================================
  // LISTAR CONTAS
  // ==========================================================

  Future<List<ContaRecorrenteModel>> listarContas() async {
    final empresaId = await obterEmpresaId();

    final resposta = await _supabase
        .from('contas_recorrentes')
        .select()
        .eq('empresa_id', empresaId)
        .eq('ativo', true)
        .order('proximo_vencimento');

    return (resposta as List)
        .map(
          (item) => ContaRecorrenteModel.fromMap(
            Map<String, dynamic>.from(item),
          ),
        )
        .toList();
  }

  // ==========================================================
  // CADASTRAR CONTA
  // ==========================================================

  Future<int> cadastrarConta(
    ContaRecorrenteModel conta,
  ) async {
    final empresaId = await obterEmpresaId();

    final dados = conta.toInsertMap();
    dados['empresa_id'] = empresaId;

    await _supabase
        .from('contas_recorrentes')
        .insert(dados);

    dynamic resultado;

    try {
      resultado = await _supabase.rpc(
        'gerar_vencimentos_contas_recorrentes',
      );
    } catch (e) {
      throw ContaRecorrenteSalvaSemVencimentosException(
        e.toString(),
      );
    }

    if (resultado is int) return resultado;
    if (resultado is num) return resultado.toInt();

    return 0;
  }

  // ==========================================================
  // ATUALIZAR CONTA - MÉTODO ANTIGO
  // ==========================================================

  Future<void> atualizarConta(
    String id,
    Map<String, dynamic> dados,
  ) async {
    final empresaId = await obterEmpresaId();

    await _supabase
        .from('contas_recorrentes')
        .update({
          ...dados,
          'atualizado_em': DateTime.now().toIso8601String(),
        })
        .eq('id', id)
        .eq('empresa_id', empresaId);
  }

  // ==========================================================
  // EDITAR CONTA RECORRENTE
  // ==========================================================

  Future<int> atualizarContaRecorrente(
    ContaRecorrenteModel conta,
  ) async {
    final id = conta.id;

    if (id == null || id.isEmpty) {
      throw Exception(
        'Não foi possível identificar a conta para edição.',
      );
    }

    final dados = {
      'nome': conta.nome,
      'descricao': conta.descricao,
      'categoria': conta.categoria,
      'valor': conta.valor,
      'frequencia': conta.frequencia,
      'quantidade_periodos': conta.quantidadePeriodos,
      'primeiro_vencimento': _formatarData(
        conta.primeiroVencimento,
      ),
      'forma_pagamento': conta.formaPagamento,
      'observacoes': conta.observacoes,
    };

    final resultado = await _supabase.rpc(
      'atualizar_conta_recorrente',
      params: {
        'p_conta_id': id,
        'p_dados': dados,
      },
    );

    if (resultado is int) {
      return resultado;
    }

    if (resultado is num) {
      return resultado.toInt();
    }

    return 0;
  }

  // ==========================================================
  // FORMATAR DATA
  // ==========================================================

  String _formatarData(DateTime data) {
    final ano = data.year.toString().padLeft(4, '0');
    final mes = data.month.toString().padLeft(2, '0');
    final dia = data.day.toString().padLeft(2, '0');

    return '$ano-$mes-$dia';
  }

  // ==========================================================
  // DESATIVAR CONTA
  // ==========================================================

  Future<void> desativarConta(String id) async {
    final empresaId = await obterEmpresaId();

    await _supabase
        .from('contas_recorrentes')
        .update({
          'ativo': false,
          'atualizado_em': DateTime.now().toIso8601String(),
        })
        .eq('id', id)
        .eq('empresa_id', empresaId);
  }

  // ==========================================================
  // EXCLUIR CONTA RECORRENTE
  // ==========================================================

  Future<void> excluirContaRecorrente(String id) async {
    await _supabase.rpc(
      'excluir_conta_recorrente',
      params: {
        'p_conta_id': id,
      },
    );
  }

  // ==========================================================
  // LISTAR VENCIMENTOS DA CONTA
  // ==========================================================

  Future<List<PagamentoRecorrenteModel>> listarPagamentos(
    String contaRecorrenteId,
  ) async {
    final empresaId = await obterEmpresaId();

    final resposta = await _supabase
        .from('contas_recorrentes_pagamentos')
        .select()
        .eq('empresa_id', empresaId)
        .eq('conta_recorrente_id', contaRecorrenteId)
        .order('data_vencimento');

    return (resposta as List)
        .map(
          (item) => PagamentoRecorrenteModel.fromMap(
            Map<String, dynamic>.from(item),
          ),
        )
        .toList();
  }

  // ==========================================================
  // HISTÓRICO DE PAGAMENTOS
  // ==========================================================

  Future<List<Map<String, dynamic>>> listarHistorico(
    String pagamentoId,
  ) async {
    final empresaId = await obterEmpresaId();

    final resposta = await _supabase
        .from('contas_recorrentes_movimentacoes')
        .select()
        .eq('empresa_id', empresaId)
        .eq('pagamento_id', pagamentoId)
        .order('data_pagamento', ascending: false);

    return (resposta as List)
        .map(
          (item) => Map<String, dynamic>.from(item),
        )
        .toList();
  }

  // ==========================================================
  // REGISTRAR PAGAMENTO TOTAL OU PARCIAL
  // ==========================================================

  Future<void> registrarPagamento({
    required String pagamentoId,
    required double valor,
    String? formaPagamento,
    String? observacoes,
  }) async {
    if (valor <= 0) {
      throw Exception(
        'O valor do pagamento deve ser maior que zero.',
      );
    }

    await _supabase.rpc(
      'registrar_pagamento_conta_recorrente',
      params: {
        'p_pagamento_id': pagamentoId,
        'p_valor': valor,
        'p_forma_pagamento': formaPagamento,
        'p_observacoes': observacoes,
      },
    );
  }

  // ==========================================================
  // ESTORNAR (DESFAZER) PAGAMENTO REGISTRADO POR ENGANO
  // ==========================================================

  Future<void> estornarPagamento(String movimentacaoId) async {
    await _supabase.rpc(
      'estornar_pagamento_conta_recorrente',
      params: {
        'p_movimentacao_id': movimentacaoId,
      },
    );
  }
}
