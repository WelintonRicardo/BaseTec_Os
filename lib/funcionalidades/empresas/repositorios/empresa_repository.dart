import 'package:supabase_flutter/supabase_flutter.dart';

import '../modelos/empresa_cadastro_model.dart';

class EmpresaRepository {
  final _supabase = Supabase.instance.client;

  /// Contrato vigente (texto que a pessoa lê e assina). Funciona sem login.
  Future<Map<String, dynamic>> contratoVigente() async {
    final r = await _supabase.rpc('contrato_vigente');

    if (r is Map && (r['texto'] ?? '').toString().trim().isNotEmpty) {
      return Map<String, dynamic>.from(r);
    }

    throw Exception('Contrato indisponível.');
  }

  /// Cria usuário + empresa + perfil de gestor no servidor (Edge Function
  /// "cadastrar-empresa") e já deixa a pessoa logada.
  Future<void> cadastrarEmpresa(EmpresaCadastroModel empresa) async {
    try {
      final resposta = await _supabase.functions.invoke(
        'cadastrar-empresa',
        body: {
          'nome': empresa.razaoSocial,
          'nome_fantasia': empresa.nomeFantasia,
          'documento': empresa.cnpj,
          'responsavel': empresa.responsavel,
          'telefone': empresa.telefone,
          'telefone_responsavel': empresa.telefoneResponsavel,
          'whatsapp': empresa.whatsapp,
          'email': empresa.email,
          'senha': empresa.senha,
          'cep': empresa.cep,
          'estado': empresa.estado,
          'cidade': empresa.cidade,
          'bairro': empresa.bairro,
          'rua': empresa.rua,
          'numero': empresa.numero,
          'complemento': empresa.complemento,
          'aceite': true,
          'contrato_versao': empresa.contratoVersao,
          'assinatura': empresa.assinatura,
        },
      );

      final dados = resposta.data;
      if (dados is! Map || dados['ok'] != true) {
        throw Exception(
          dados is Map && dados['erro'] != null
              ? dados['erro'].toString()
              : 'Resposta inesperada do servidor.',
        );
      }
    } catch (e) {
      // Erro HTTP da função: lê a mensagem sem depender do tipo do pacote.
      dynamic detalhes;
      try {
        detalhes = (e as dynamic).details;
      } catch (_) {}

      if (detalhes is Map && detalhes['erro'] != null) {
        final codigo = detalhes['codigo']?.toString() ?? '';
        throw Exception('$codigo ${detalhes['erro']}');
      }

      rethrow;
    }

    // Conta criada: entra direto no sistema.
    await _supabase.auth.signInWithPassword(
      email: empresa.email,
      password: empresa.senha,
    );
  }
}