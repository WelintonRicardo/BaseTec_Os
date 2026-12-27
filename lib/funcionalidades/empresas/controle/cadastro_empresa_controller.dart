import 'package:flutter/material.dart';
import '../repositorios/empresa_repository.dart';
import '../modelos/empresa_cadastro_model.dart';

class CadastroEmpresaController extends ChangeNotifier {
  bool isLoading = false;
  String? errorMessage;

  /// Preenchido quando o e-mail já tem cadastro (a tela pode sugerir login).
  bool emailJaCadastrado = false;

  final _repository = EmpresaRepository();

  bool _descartado = false;

  CadastroEmpresaController() {
    carregarContrato();
  }

  // =========================
  // DADOS EMPRESA
  // =========================

  final razaoSocialController = TextEditingController();
  final nomeFantasiaController = TextEditingController();
  final cnpjController = TextEditingController();
  final telefoneController = TextEditingController();
  final whatsappController = TextEditingController();

  // =========================
  // ENDEREÇO
  // =========================

  final cepController = TextEditingController();
  final estadoController = TextEditingController();
  final cidadeController = TextEditingController();
  final bairroController = TextEditingController();
  final ruaController = TextEditingController();
  final numeroController = TextEditingController();
  final complementoController = TextEditingController();

  // =========================
  // RESPONSÁVEL
  // =========================

  final nomeResponsavelController = TextEditingController();
  final emailController = TextEditingController();
  final telefoneResponsavelController = TextEditingController();
  final senhaController = TextEditingController();
  final confirmarSenhaController = TextEditingController();

  // =========================
  // PLANO
  // =========================

  /// Toda empresa nova começa com 30 dias grátis do plano Premium.
  String planoSelecionado = 'premium';

  void selecionarPlano(String plano) {
    planoSelecionado = plano;
    notifyListeners();
  }

  // =========================
  // CONTRATO
  // =========================

  bool carregandoContrato = false;
  String? erroContrato;
  String? contratoVersao;
  String? contratoTitulo;
  String? contratoTexto;

  /// A pessoa rolou o contrato até o fim.
  bool leuContrato = false;

  /// Marcou "Li e aceito".
  bool aceitouContrato = false;

  /// Assinatura: nome completo igual ao do responsável.
  final assinaturaController = TextEditingController();

  Future<void> carregarContrato() async {
    carregandoContrato = true;
    erroContrato = null;
    notifyListeners();

    try {
      final dados = await _repository.contratoVigente();

      if (_descartado) return;

      contratoVersao = dados['versao']?.toString();
      contratoTitulo = dados['titulo']?.toString();
      contratoTexto = dados['texto']?.toString();
      leuContrato = false;
      aceitouContrato = false;
    } catch (_) {
      if (_descartado) return;

      erroContrato = 'Não foi possível carregar o contrato. Verifique a '
          'internet e tente de novo.';
    } finally {
      if (!_descartado) {
        carregandoContrato = false;
        notifyListeners();
      }
    }
  }

  void marcarLeitura() {
    if (leuContrato) return;

    leuContrato = true;
    notifyListeners();
  }

  void aceitarContrato(bool valor) {
    aceitouContrato = valor;
    notifyListeners();
  }

  static String _semAcento(String texto) {
    const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
    const para = 'aaaaaeeeeiiiiooooouuuucn';

    final buffer = StringBuffer();

    for (final letra in texto.toLowerCase().split('')) {
      final i = de.indexOf(letra);
      buffer.write(i >= 0 ? para[i] : letra);
    }

    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Mensagem de erro do aceite (null se está tudo certo).
  String? get erroAceiteContrato {
    if (contratoTexto == null) return 'Contrato indisponível';
    if (!aceitouContrato) return 'Leia e marque que aceita o contrato';

    return null;
  }

  String? get erroAssinatura {
    final assinatura = assinaturaController.text.trim();

    if (assinatura.isEmpty) return 'Digite seu nome completo para assinar';

    if (_semAcento(assinatura) !=
        _semAcento(nomeResponsavelController.text)) {
      return 'Digite o nome igual ao do responsável';
    }

    return null;
  }

  // =========================
  // CRIAR CONTA
  // =========================

  Future<bool> criarConta(GlobalKey<FormState> formKey) async {
    if (isLoading) return false;

    if (!(formKey.currentState?.validate() ?? false)) {
      return false;
    }

    if (senhaController.text != confirmarSenhaController.text) {
      errorMessage = 'As senhas não conferem.';
      emailJaCadastrado = false;
      notifyListeners();
      return false;
    }

    final erroContratoAtual = erroAceiteContrato ?? erroAssinatura;

    if (erroContratoAtual != null) {
      errorMessage = erroContratoAtual;
      emailJaCadastrado = false;
      notifyListeners();
      return false;
    }

    isLoading = true;
    errorMessage = null;
    emailJaCadastrado = false;
    notifyListeners();

    try {
      final empresa = EmpresaCadastroModel(
        razaoSocial: razaoSocialController.text.trim(),
        nomeFantasia: nomeFantasiaController.text.trim(),
        cnpj: cnpjController.text.trim(),
        telefone: telefoneController.text.trim(),
        whatsapp: whatsappController.text.trim(),
        cep: cepController.text.trim(),
        estado: estadoController.text.trim(),
        cidade: cidadeController.text.trim(),
        bairro: bairroController.text.trim(),
        rua: ruaController.text.trim(),
        numero: numeroController.text.trim(),
        complemento: complementoController.text.trim(),
        responsavel: nomeResponsavelController.text.trim(),
        email: emailController.text.trim().toLowerCase(),
        senha: senhaController.text,
        telefoneResponsavel: telefoneResponsavelController.text.trim(),
        plano: planoSelecionado,
        contratoVersao: contratoVersao ?? '',
        assinatura: assinaturaController.text.trim(),
      );

      await _repository.cadastrarEmpresa(empresa);

      return true;
    } catch (e) {
      errorMessage = _traduzirErro(e);
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Transforma erros técnicos em mensagens claras.
  String _traduzirErro(Object erro) {
    final texto = erro.toString().toLowerCase();

    if (texto.contains('email_existente') ||
        texto.contains('user_already_exists') ||
        texto.contains('user already registered') ||
        texto.contains('already been registered')) {
      emailJaCadastrado = true;
      return 'Este e-mail já tem cadastro. Volte para o login e entre com '
          'ele, ou use outro e-mail.';
    }

    if (texto.contains('contrato_desatualizado')) {
      carregarContrato();
      return 'O contrato foi atualizado. Leia a versão nova e assine de novo.';
    }

    if (texto.contains('assinatura_invalida')) {
      return 'Na assinatura, digite o nome completo igual ao do responsável.';
    }

    if (texto.contains('contrato_nao_aceito')) {
      return 'É preciso ler e aceitar o contrato para criar a conta.';
    }

    if (texto.contains('contrato_indisponivel')) {
      return 'O contrato não está disponível agora. Tente em instantes.';
    }

    if (texto.contains('cnpj_duplicado')) {
      return 'Já existe uma empresa cadastrada com este CNPJ/CPF.';
    }

    if (texto.contains('cnpj') &&
        (texto.contains('duplicate') ||
            texto.contains('unique') ||
            texto.contains('já'))) {
      return 'Já existe uma empresa cadastrada com este CNPJ/CPF.';
    }

    if (texto.contains('weak_password') ||
        texto.contains('password should be')) {
      return 'A senha é muito fraca. Use ao menos 8 caracteres, com letras '
          'e números.';
    }

    if (texto.contains('over_email_send_rate_limit') ||
        texto.contains('rate limit')) {
      return 'Muitas tentativas seguidas. Aguarde alguns minutos e tente '
          'novamente.';
    }

    if (texto.contains('invalid') && texto.contains('email')) {
      return 'O e-mail informado não é válido.';
    }

    if (texto.contains('socketexception') ||
        texto.contains('failed host lookup') ||
        texto.contains('clientexception')) {
      return 'Sem conexão com o servidor. Verifique a internet e tente '
          'novamente.';
    }

    return 'Não foi possível criar a conta. Tente novamente. '
        '(${erro.toString().replaceFirst('Exception: ', '')})';
  }

  @override
  void dispose() {
    _descartado = true;
    assinaturaController.dispose();

    razaoSocialController.dispose();
    nomeFantasiaController.dispose();
    cnpjController.dispose();
    telefoneController.dispose();
    whatsappController.dispose();

    cepController.dispose();
    estadoController.dispose();
    cidadeController.dispose();
    bairroController.dispose();
    ruaController.dispose();
    numeroController.dispose();
    complementoController.dispose();

    nomeResponsavelController.dispose();
    emailController.dispose();
    telefoneResponsavelController.dispose();
    senhaController.dispose();
    confirmarSenhaController.dispose();

    super.dispose();
  }
}