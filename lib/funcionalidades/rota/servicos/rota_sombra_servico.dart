import 'package:supabase_flutter/supabase_flutter.dart';

/// Erro com mensagem pronta para mostrar ao gestor.
class ErroRotaSombra implements Exception {
  final String mensagem;
  final String? codigo;

  ErroRotaSombra(this.mensagem, {this.codigo});

  @override
  String toString() => mensagem;
}

/// Chama a Edge Function `planejar-rota` (modo sombra).
///
/// Ela calcula a rota do técnico no dia com o motor novo e guarda o
/// resultado em `rota_calculos_sombra`. NÃO altera nenhuma OS.
/// Só o gestor consegue usar (o servidor confere).
class RotaSombraServico {
  RotaSombraServico._();

  static Future<Map<String, dynamic>> comparar({
    required String tecnicoId,
    required DateTime data,
    String? modo,
    List<Map<String, dynamic>>? planoAtual,
    bool incluirConcluidas = false,
  }) async {
    final dia =
        '${data.year.toString().padLeft(4, '0')}-'
        '${data.month.toString().padLeft(2, '0')}-'
        '${data.day.toString().padLeft(2, '0')}';

    try {
      final resposta = await Supabase.instance.client.functions
          .invoke(
            'planejar-rota',
            body: {
              'tecnico_id': tecnicoId,
              'data': dia,
              if (modo != null) 'modo': modo,
              if (planoAtual != null) 'plano_atual': planoAtual,
              if (incluirConcluidas) 'incluir_concluidas': true,
            },
          )
          .timeout(const Duration(seconds: 45));

      final dados = resposta.data;

      if (dados is Map) return Map<String, dynamic>.from(dados);

      throw ErroRotaSombra('Resposta inesperada do servidor.');
    } on ErroRotaSombra {
      rethrow;
    } on FunctionException catch (e) {
      final detalhes = e.details;

      if (detalhes is Map && detalhes['erro'] != null) {
        throw ErroRotaSombra(
          detalhes['erro'].toString(),
          codigo: detalhes['codigo']?.toString(),
        );
      }

      throw ErroRotaSombra(
        'O servidor não conseguiu calcular (código ${e.status}).',
      );
    } catch (_) {
      throw ErroRotaSombra(
        'Não foi possível calcular agora. Verifique a internet e tente de novo.',
      );
    }
  }
}
