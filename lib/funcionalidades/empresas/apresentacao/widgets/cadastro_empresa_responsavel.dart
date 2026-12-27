import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../controle/cadastro_empresa_controller.dart';
import 'cadastro_empresa_campos.dart';

class CadastroEmpresaResponsavel extends StatelessWidget {
  final CadastroEmpresaController controller;

  const CadastroEmpresaResponsavel({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return CartaoSecaoCadastro(
      titulo: 'Responsável da conta',
      subtitulo:
          'Essa será a conta administrativa principal da empresa. Use o '
          'e-mail e a senha abaixo para entrar no sistema.',
      icone: Icons.person_outline_rounded,
      child: Column(
        children: [
          LinhaCampos(
            flex: const [3, 2],
            filhos: [
              CampoCadastro(
                controller: controller.nomeResponsavelController,
                label: 'Nome completo',
                hint: 'Ex: João Silva',
                obrigatorio: true,
                capitalizacao: TextCapitalization.words,
                dicasAutofill: const [AutofillHints.name],
                validador: ValidadoresCadastro.obrigatorio,
              ),
              CampoCadastro(
                controller: controller.telefoneResponsavelController,
                label: 'Telefone',
                hint: '(11) 99999-9999',
                teclado: TextInputType.phone,
                formatadores: const [CadastroMascaraTelefone()],
                dicasAutofill: const [AutofillHints.telephoneNumber],
                validador: (valor) => ValidadoresCadastro.telefone(
                  valor,
                  obrigatorio: false,
                ),
              ),
            ],
          ),
          LinhaCampos(
            flex: const [3, 2],
            filhos: [
              CampoCadastro(
                controller: controller.emailController,
                label: 'E-mail de acesso',
                hint: 'admin@empresa.com',
                obrigatorio: true,
                teclado: TextInputType.emailAddress,
                dicasAutofill: const [AutofillHints.email],
                validador: ValidadoresCadastro.email,
              ),
              const SizedBox.shrink(),
            ],
          ),
          LinhaCampos(
            filhos: [
              CampoSenhaCadastro(
                controller: controller.senhaController,
                label: 'Senha',
                hint: 'Mínimo de 8 caracteres',
                dicasAutofill: const [AutofillHints.newPassword],
                validador: ValidadoresCadastro.senha,
              ),
              CampoSenhaCadastro(
                controller: controller.confirmarSenhaController,
                label: 'Confirmar senha',
                hint: 'Repita a senha',
                acao: TextInputAction.done,
                dicasAutofill: const [AutofillHints.newPassword],
                validador: (valor) => ValidadoresCadastro.confirmarSenha(
                  valor,
                  controller.senhaController.text,
                ),
              ),
            ],
          ),
          _ForcaSenha(controller: controller.senhaController),
        ],
      ),
    );
  }
}

/// Indicador simples de força da senha (3 níveis).
class _ForcaSenha extends StatelessWidget {
  final TextEditingController controller;

  const _ForcaSenha({required this.controller});

  static int _pontos(String senha) {
    var pontos = 0;

    if (senha.length >= 8) pontos++;

    if (RegExp(r'[A-Za-z]').hasMatch(senha) &&
        RegExp(r'[0-9]').hasMatch(senha)) {
      pontos++;
    }

    if (senha.length >= 12 || RegExp(r'[^A-Za-z0-9]').hasMatch(senha)) {
      pontos++;
    }

    return pontos;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, valor, _) {
        if (valor.text.isEmpty) {
          return const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Use pelo menos 8 caracteres, com letras e números.',
              style: TextStyle(color: AppCores.textoCinza, fontSize: 11.5),
            ),
          );
        }

        final pontos = _pontos(valor.text);

        final cor = pontos <= 1
            ? Colors.redAccent
            : pontos == 2
                ? Colors.amber
                : AppCores.concluido;

        final texto = pontos <= 1
            ? 'Senha fraca'
            : pontos == 2
                ? 'Senha boa'
                : 'Senha forte';

        return Row(
          children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: Container(
                  height: 5,
                  margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                  decoration: BoxDecoration(
                    color: i < pontos ? cor : AppCores.bordaEscura,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            const SizedBox(width: 12),
            Text(
              texto,
              style: TextStyle(
                color: cor,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        );
      },
    );
  }
}