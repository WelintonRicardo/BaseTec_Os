import 'package:flutter/material.dart';
import '../repositorios/empresa_repository.dart';
import '../modelos/empresa_cadastro_model.dart';

class CadastroEmpresaController extends ChangeNotifier {
  bool isLoading = false;
  String? errorMessage;
  final _repository = EmpresaRepository();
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

  String planoSelecionado = 'professional';

  void selecionarPlano(String plano) {
    planoSelecionado = plano;
    notifyListeners();
  }

  Future<bool> criarConta(GlobalKey<FormState> formKey) async {
    if (!(formKey.currentState?.validate() ?? false)) {
      return false;
    }

    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      if (senhaController.text != confirmarSenhaController.text) {
        errorMessage = 'As senhas não conferem';

        notifyListeners();

        return false;
      }
      print('================================');
      print('EMAIL CONTROLLER: ${emailController.text}');
      print('SENHA CONTROLLER: ${senhaController.text}');
      print('================================');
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

        email: emailController.text.trim(),
        senha: senhaController.text.trim(),
        telefoneResponsavel: telefoneResponsavelController.text.trim(),

        plano: planoSelecionado,
      );
      print('================================');
      print('================ cadastro empresa controller ================');
      print('EMAIL CONTROLLER: ${emailController.text}');
      print('SENHA CONTROLLER: ${senhaController.text}');
      print('CEP: ${cepController.text}');
      print('ESTADO: ${estadoController.text}');
      print('CIDADE: ${cidadeController.text}');
      print('BAIRRO: ${bairroController.text}');
      print('RUA: ${ruaController.text}');
      print('COMPLEMENTO: ${complementoController.text}');
      print('================================');
      await _repository.cadastrarEmpresa(empresa);
      return true;
    } catch (e) {
      errorMessage = e.toString();

      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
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
