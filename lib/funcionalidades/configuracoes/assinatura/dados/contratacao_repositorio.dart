import 'package:supabase_flutter/supabase_flutter.dart';

import 'contratacao_modelos.dart';

/// Fala com o servidor (Edge Functions + RPCs) para contratar um plano.
///
/// O app NUNCA envia preço: só o código do plano, a quantidade de técnicos
/// e a forma de pagamento (no cartão, também os dados do cartão, que o
/// servidor repassa direto ao Asaas sem guardar).
class ContratacaoRepositorio {
  ContratacaoRepositorio({SupabaseClient? cliente})
      : _db = cliente ?? Supabase.instance.client;

  final SupabaseClient _db;

  /// Transforma o erro de uma Edge Function em mensagem para a pessoa,
  /// sem depender do tipo exato do pacote.
  ErroContratacao _erroDaFuncao(Object e) {
    if (e is ErroContratacao) return e;

    dynamic detalhes;
    int? status;

    try {
      detalhes = (e as dynamic).details;
    } catch (_) {}

    try {
      status = (e as dynamic).status as int?;
    } catch (_) {}

    if (detalhes is Map && detalhes['erro'] != null) {
      return ErroContratacao(
        detalhes['erro'].toString(),
        codigo: detalhes['codigo']?.toString(),
      );
    }

    if (status == 401) {
      return const ErroContratacao(
        'Sua sessão expirou. Entre novamente para continuar.',
      );
    }

    return const ErroContratacao(
      'Não foi possível concluir agora. Verifique sua conexão e tente '
      'novamente.',
    );
  }

  Future<ResultadoContratacao> contratar({
    required String planoCodigo,
    required int tecnicos,
    required MetodoPagamento metodo,
    bool anual = false,
    DadosCartao? cartao,
  }) async {
    try {
      final resposta = await _db.functions.invoke(
        'contratar-plano',
        body: {
          'plano_codigo': planoCodigo,
          'tecnicos': tecnicos,
          'metodo': metodo.codigo,
          'periodicidade': anual ? 'anual' : 'mensal',
          if (cartao != null) 'cartao': cartao.paraEnvio(),
        },
      );

      final dados = resposta.data;
      if (dados is! Map) {
        throw const ErroContratacao(
          'Resposta inesperada do servidor. Tente novamente.',
        );
      }

      final mapa = Map<String, dynamic>.from(dados);
      if (mapa['ok'] != true) {
        throw ErroContratacao(
          (mapa['erro'] ?? 'Não foi possível iniciar a contratação.')
              .toString(),
          codigo: mapa['codigo']?.toString(),
        );
      }

      return ResultadoContratacao.fromMap(mapa);
    } catch (e) {
      throw _erroDaFuncao(e);
    }
  }

  /// Busca o QR Code Pix de novo (quando não veio na primeira resposta).
  Future<PixDados> atualizarPix() async {
    try {
      final resposta = await _db.functions.invoke('atualizar-pix');

      final dados = resposta.data;
      if (dados is Map && dados['ok'] == true && dados['pix'] is Map) {
        return PixDados.fromMap(Map<String, dynamic>.from(dados['pix']));
      }

      throw ErroContratacao(
        dados is Map && dados['erro'] != null
            ? dados['erro'].toString()
            : 'Não foi possível gerar o QR Code.',
      );
    } catch (e) {
      throw _erroDaFuncao(e);
    }
  }

  /// Cobrança em aberto (Pix/boleto) da empresa, se houver.
  Future<PagamentoGerado?> obterPagamentoPendente() async {
    try {
      final r = await _db.rpc('obter_pagamento_pendente');
      if (r is Map) {
        return PagamentoGerado.fromMap(Map<String, dynamic>.from(r));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Status atual de uma cobrança pelo id do gateway (null = não achou).
  Future<String?> statusDoPagamento(String idPagamento) async {
    try {
      final r = await _db.rpc('listar_meus_pagamentos', params: {
        'p_limite': 10,
      });
      if (r is List) {
        for (final item in r) {
          if (item is Map && item['id']?.toString() == idPagamento) {
            return item['status']?.toString();
          }
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Status da assinatura ('ativa', 'em_teste', 'inadimplente'...).
  Future<String?> statusDaAssinatura() async {
    try {
      final r = await _db.rpc('obter_minha_assinatura');
      Map? mapa;
      if (r is Map) {
        mapa = r;
      } else if (r is List && r.isNotEmpty && r.first is Map) {
        mapa = r.first as Map;
      }
      return mapa?['status']?.toString();
    } catch (_) {
      return null;
    }
  }

  /// Histórico de cobranças (mais recentes primeiro).
  Future<List<Map<String, dynamic>>> listarPagamentos({int limite = 12}) async {
    try {
      final r = await _db.rpc('listar_meus_pagamentos', params: {
        'p_limite': limite,
      });
      if (r is List) {
        return r
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }
}

/// Pago = confirmado ou recebido.
bool statusPago(String? status) =>
    status == 'confirmado' || status == 'recebido';