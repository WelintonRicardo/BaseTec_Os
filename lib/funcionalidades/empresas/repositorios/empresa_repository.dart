import 'package:supabase_flutter/supabase_flutter.dart';

import '../modelos/empresa_cadastro_model.dart';

class EmpresaRepository {
  final _supabase = Supabase.instance.client;

  Future<void> cadastrarEmpresa(EmpresaCadastroModel empresa) async {
    //------------------------------------
    // 1 - CRIAR USUÁRIO AUTH
    //------------------------------------

    // 1 - cria usuário auth
final authResponse = await _supabase.auth.signUp(
  email: empresa.email,
  password: empresa.senha,
);

final userId = authResponse.user?.id;

if (userId == null) {
  throw Exception('Não foi possível criar usuário');
}

// 2 - cria empresa
final empresaResponse = await _supabase
    .from('empresas')
    .insert({
      'auth_user_id': userId,
      'nome': empresa.razaoSocial,
      'nome_fantasia': empresa.nomeFantasia,
      'documento': empresa.cnpj,
      'responsavel': empresa.responsavel,
      'telefone': empresa.telefone,
      'telefone_responsavel': empresa.telefoneResponsavel,
      'whatsapp': empresa.whatsapp,
      'email': empresa.email,
      'cep': empresa.cep,
      'estado': empresa.estado,
      'cidade': empresa.cidade,
      'bairro': empresa.bairro,
      'rua': empresa.rua,
      'numero': empresa.numero,
      'complemento': empresa.complemento,
      'plano': empresa.plano,
      'ativo': true,
    })
    .select('id')
    .single();

final empresaId = empresaResponse['id'];

// 3 - cria perfil gestor
await _supabase.from('perfis').insert({
  'empresa_id': empresaId,
  'nome': empresa.responsavel,
  'telefone': empresa.telefoneResponsavel,
  'email': empresa.email,
  'nome_empresa': empresa.nomeFantasia,
  'acesso': 'GESTOR',
  //'ativo': true,
});
  }
}
