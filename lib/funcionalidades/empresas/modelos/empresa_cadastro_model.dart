class EmpresaCadastroModel {
  final String razaoSocial;
  final String nomeFantasia;
  final String cnpj;
  final String telefone;
  final String whatsapp;

  final String cep;
  final String estado;
  final String cidade;
  final String bairro;
  final String rua;
  final String numero;
  final String complemento;

  final String responsavel;
  final String email;
  final String telefoneResponsavel;
  final String senha;
  final String plano;

  /// Contrato assinado no cadastro.
  final String contratoVersao;
  final String assinatura;

  const EmpresaCadastroModel({
    required this.razaoSocial,
    required this.nomeFantasia,
    required this.cnpj,
    required this.telefone,
    required this.whatsapp,
    required this.cep,
    required this.estado,
    required this.cidade,
    required this.bairro,
    required this.rua,
    required this.numero,
    required this.complemento,
    required this.responsavel,
    required this.email,
    required this.senha,
    required this.telefoneResponsavel,
    required this.plano,
    this.contratoVersao = '',
    this.assinatura = '',
  });
}