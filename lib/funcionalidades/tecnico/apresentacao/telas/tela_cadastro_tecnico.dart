import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../dados/servicos/tecnico_controller.dart';

import '../widgets/cadastro_tecnico/header_tecnico_widget.dart';
import '../widgets/cadastro_tecnico/card_secao_widget.dart';
import '../widgets/cadastro_tecnico/campo_tecnico_widget.dart';
import '../widgets/cadastro_tecnico/botao_cadastro_tecnico.dart';
import '../widgets/cadastro_tecnico/mensagem_erro_widget.dart';
import '../widgets/cadastro_tecnico/mensagem_sucesso_widget.dart';

import '../../../../compartilhado/tema_cores.dart';

class TelaCadastroTecnico extends StatefulWidget {
  final TecnicoController controller;

  const TelaCadastroTecnico({super.key, required this.controller});

  @override
  State<TelaCadastroTecnico> createState() => _TelaCadastroTecnicoState();
}

enum _EstadoCep { vazio, buscando, encontrado, naoEncontrado, falhou }

class _TelaCadastroTecnicoState extends State<TelaCadastroTecnico> {
  final _formKey = GlobalKey<FormState>();

  final nomeCtrl = TextEditingController();
  final emailCtrl = TextEditingController();
  final senhaCtrl = TextEditingController();
  final cpfCtrl = TextEditingController();
  final telefoneCtrl = TextEditingController();
  final cepCtrl = TextEditingController();
  final cidadeCtrl = TextEditingController();
  final ruaCtrl = TextEditingController();
  final numeroCtrl = TextEditingController();
  final complementoCtrl = TextEditingController();
  final estadoCtrl = TextEditingController();

  _EstadoCep _estadoCep = _EstadoCep.vazio;
  String _ultimoCepBuscado = '';

  @override
  void initState() {
    super.initState();
    cepCtrl.addListener(_aoMudarCep);
    telefoneCtrl.addListener(_aoMudarTelefone);
  }

  @override
  void dispose() {
    cepCtrl.removeListener(_aoMudarCep);
    telefoneCtrl.removeListener(_aoMudarTelefone);

    nomeCtrl.dispose();
    emailCtrl.dispose();
    senhaCtrl.dispose();
    cpfCtrl.dispose();
    telefoneCtrl.dispose();
    cepCtrl.dispose();
    cidadeCtrl.dispose();
    ruaCtrl.dispose();
    numeroCtrl.dispose();
    complementoCtrl.dispose();
    estadoCtrl.dispose();

    widget.controller.dispose();

    super.dispose();
  }

  // =========================
  // CEP: máscara + busca automática (ViaCEP)
  // =========================

  void _aoMudarCep() {
    var digitos = cepCtrl.text.replaceAll(RegExp(r'\D'), '');

    if (digitos.length > 8) digitos = digitos.substring(0, 8);

    final formatado = digitos.length > 5
        ? '${digitos.substring(0, 5)}-${digitos.substring(5)}'
        : digitos;

    // Aplica a máscara (o listener roda de novo com o texto já formatado).
    if (cepCtrl.text != formatado) {
      cepCtrl.value = TextEditingValue(
        text: formatado,
        selection: TextSelection.collapsed(offset: formatado.length),
      );
      return;
    }

    if (digitos.length < 8) {
      _ultimoCepBuscado = '';
      if (_estadoCep != _EstadoCep.vazio) {
        setState(() => _estadoCep = _EstadoCep.vazio);
      }
      return;
    }

    if (digitos != _ultimoCepBuscado) {
      _buscarCep(digitos);
    }
  }

  Future<void> _buscarCep(String cep) async {
    _ultimoCepBuscado = cep;
    setState(() => _estadoCep = _EstadoCep.buscando);

    try {
      final resposta = await http
          .get(Uri.parse('https://viacep.com.br/ws/$cep/json/'))
          .timeout(const Duration(seconds: 8));

      // O CEP mudou enquanto esperava: ignora esta resposta.
      if (!mounted || _ultimoCepBuscado != cep) return;

      if (resposta.statusCode != 200) {
        setState(() => _estadoCep = _EstadoCep.falhou);
        return;
      }

      final dados = jsonDecode(resposta.body);

      if (dados is! Map || dados['erro'] == true || dados['erro'] == 'true') {
        setState(() => _estadoCep = _EstadoCep.naoEncontrado);
        return;
      }

      final rua = (dados['logradouro'] ?? '').toString();
      final cidade = (dados['localidade'] ?? '').toString();
      final uf = (dados['uf'] ?? '').toString();

      if (rua.isNotEmpty) ruaCtrl.text = rua;
      if (cidade.isNotEmpty) cidadeCtrl.text = cidade;
      if (uf.isNotEmpty) estadoCtrl.text = uf.toUpperCase();

      setState(() => _estadoCep = _EstadoCep.encontrado);
    } catch (_) {
      if (!mounted || _ultimoCepBuscado != cep) return;
      setState(() => _estadoCep = _EstadoCep.falhou);
    }
  }

  Widget _mensagemCep() {
    String? texto;
    Color cor = AppCores.textoSecundario;

    switch (_estadoCep) {
      case _EstadoCep.vazio:
        texto = 'Digite o CEP para preencher o endereço automaticamente.';
        break;
      case _EstadoCep.buscando:
        texto = 'Buscando endereço...';
        break;
      case _EstadoCep.encontrado:
        texto = 'Endereço encontrado. Informe o número e o complemento.';
        cor = AppCores.concluido;
        break;
      case _EstadoCep.naoEncontrado:
        texto = 'CEP não encontrado. Preencha o endereço manualmente.';
        cor = AppCores.alerta;
        break;
      case _EstadoCep.falhou:
        texto = 'Não foi possível consultar o CEP. Preencha manualmente.';
        cor = AppCores.alerta;
        break;
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8, left: 4),
      child: Row(
        children: [
          if (_estadoCep == _EstadoCep.buscando)
            const Padding(
              padding: EdgeInsets.only(right: 8),
              child: SizedBox(
                height: 12,
                width: 12,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          Expanded(
            child: Text(texto, style: TextStyle(color: cor, fontSize: 12)),
          ),
        ],
      ),
    );
  }

  // =========================
  // Telefone: máscara (11) 99999-9999
  // =========================

  void _aoMudarTelefone() {
    var d = telefoneCtrl.text.replaceAll(RegExp(r'\D'), '');

    if (d.length > 11) d = d.substring(0, 11);

    String f;

    if (d.isEmpty) {
      f = '';
    } else if (d.length <= 2) {
      f = '($d';
    } else if (d.length <= 6) {
      f = '(${d.substring(0, 2)}) ${d.substring(2)}';
    } else if (d.length <= 10) {
      f = '(${d.substring(0, 2)}) ${d.substring(2, 6)}-${d.substring(6)}';
    } else {
      f = '(${d.substring(0, 2)}) ${d.substring(2, 7)}-${d.substring(7)}';
    }

    if (telefoneCtrl.text != f) {
      telefoneCtrl.value = TextEditingValue(
        text: f,
        selection: TextSelection.collapsed(offset: f.length),
      );
    }
  }

  // =========================
  // CADASTRAR
  // =========================

  void _cadastrar() {
    if (_formKey.currentState!.validate()) {
      widget.controller.cadastrarTecnico(
        nome: nomeCtrl.text.trim(),
        email: emailCtrl.text.trim(),
        // A senha não é cortada: espaços fazem parte dela.
        senha: senhaCtrl.text,
        cpfRg: cpfCtrl.text.trim(),
        telefone: telefoneCtrl.text.trim(),
        cidade: cidadeCtrl.text.trim(),
        estado: estadoCtrl.text.trim().toUpperCase(),
        rua: ruaCtrl.text.trim(),
        numero: numeroCtrl.text.trim(),
        complemento: complementoCtrl.text.trim(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.of(context).size.width;

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,

      appBar: AppBar(
        elevation: 0,
        centerTitle: true,
        backgroundColor: AppCores.cardEscuro,
        title: const Text(
          'Cadastro de Técnico',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),

      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppCores.fundoEscuro,
              AppCores.cardEscuro.withOpacity(0.95),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),

        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: largura < 700 ? 18 : 32,
              vertical: 24,
            ),

            child: Container(
              constraints: const BoxConstraints(maxWidth: 780),

              padding: const EdgeInsets.all(28),

              decoration: BoxDecoration(
                color: AppCores.cardEscuro.withOpacity(0.96),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: AppCores.bordaEscura),
              ),

              child: Form(
                key: _formKey,

                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    const HeaderTecnicoWidget(),

                    const SizedBox(height: 32),

                    CardSecaoWidget(
                      titulo: "Dados Pessoais",
                      children: [
                        CampoTecnicoWidget(
                          label: "Nome Completo",
                          icon: Icons.person_outline,
                          controller: nomeCtrl,
                          validator: widget.controller.validateRequired,
                        ),

                        const SizedBox(height: 18),

                        CampoTecnicoWidget(
                          label: "CPF / RG",
                          icon: Icons.badge_outlined,
                          controller: cpfCtrl,
                          validator: widget.controller.validateRequired,
                        ),

                        const SizedBox(height: 18),

                        CampoTecnicoWidget(
                          label: "Telefone",
                          icon: Icons.phone_outlined,
                          controller: telefoneCtrl,
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    CardSecaoWidget(
                      titulo: "Dados de Acesso",
                      children: [
                        CampoTecnicoWidget(
                          label: "Email",
                          icon: Icons.email_outlined,
                          controller: emailCtrl,
                          validator: widget.controller.validateEmail,
                        ),

                        const SizedBox(height: 18),

                        CampoTecnicoWidget(
                          label: "Senha",
                          icon: Icons.lock_outline,
                          controller: senhaCtrl,
                          obscure: true,
                          validator: widget.controller.validatePassword,
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    CardSecaoWidget(
                      titulo: "Endereço",
                      children: [
                        CampoTecnicoWidget(
                          label: "CEP",
                          icon: Icons.pin_drop_outlined,
                          controller: cepCtrl,
                        ),

                        _mensagemCep(),

                        const SizedBox(height: 18),

                        CampoTecnicoWidget(
                          label: "Cidade",
                          icon: Icons.location_city_outlined,
                          controller: cidadeCtrl,
                        ),

                        const SizedBox(height: 18),

                        CampoTecnicoWidget(
                          label: "Estado (UF)",
                          icon: Icons.map,
                          controller: estadoCtrl,
                        ),

                        const SizedBox(height: 18),

                        CampoTecnicoWidget(
                          label: "Rua",
                          icon: Icons.map_outlined,
                          controller: ruaCtrl,
                        ),

                        const SizedBox(height: 18),

                        CampoTecnicoWidget(
                          label: "Número",
                          icon: Icons.home_outlined,
                          controller: numeroCtrl,
                        ),

                        const SizedBox(height: 18),

                        CampoTecnicoWidget(
                          label: "Complemento",
                          icon: Icons.add_home_outlined,
                          controller: complementoCtrl,
                        ),
                      ],
                    ),

                    const SizedBox(height: 32),

                    ValueListenableBuilder<bool>(
                      valueListenable: widget.controller.loading,
                      builder: (context, loading, _) {
                        return BotaoCadastroTecnico(
                          loading: loading,
                          onPressed: _cadastrar,
                        );
                      },
                    ),

                    const SizedBox(height: 18),

                    ValueListenableBuilder<String?>(
                      valueListenable: widget.controller.error,
                      builder: (context, error, _) {
                        if (error == null) {
                          return const SizedBox.shrink();
                        }

                        return MensagemErroWidget(mensagem: error);
                      },
                    ),

                    ValueListenableBuilder<bool>(
                      valueListenable: widget.controller.success,
                      builder: (context, success, _) {
                        if (!success) {
                          return const SizedBox.shrink();
                        }

                        return const MensagemSucessoWidget();
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}