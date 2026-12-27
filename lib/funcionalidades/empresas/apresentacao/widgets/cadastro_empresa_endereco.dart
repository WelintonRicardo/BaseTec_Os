import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controle/cadastro_empresa_controller.dart';
import 'cadastro_empresa_campos.dart';

class CadastroEmpresaEndereco extends StatelessWidget {
  final CadastroEmpresaController controller;

  const CadastroEmpresaEndereco({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return CartaoSecaoCadastro(
      titulo: 'Endereço da empresa',
      subtitulo:
          'Usado nos documentos e como referência para rotas e atendimentos.',
      icone: Icons.location_on_outlined,
      child: Column(
        children: [
          LinhaCampos(
            flex: const [2, 4, 1],
            filhos: [
              CampoCadastro(
                controller: controller.cepController,
                label: 'CEP',
                hint: '00000-000',
                obrigatorio: true,
                teclado: TextInputType.number,
                formatadores: const [CadastroMascaraCep()],
                dicasAutofill: const [AutofillHints.postalCode],
                validador: ValidadoresCadastro.cep,
              ),
              CampoCadastro(
                controller: controller.cidadeController,
                label: 'Cidade',
                hint: 'São Paulo',
                obrigatorio: true,
                capitalizacao: TextCapitalization.words,
                dicasAutofill: const [AutofillHints.addressCity],
                validador: ValidadoresCadastro.obrigatorio,
              ),
              CampoCadastro(
                controller: controller.estadoController,
                label: 'UF',
                hint: 'SP',
                obrigatorio: true,
                capitalizacao: TextCapitalization.characters,
                formatadores: [
                  FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z]')),
                  LengthLimitingTextInputFormatter(2),
                  const CadastroMaiusculas(),
                ],
                validador: ValidadoresCadastro.uf,
              ),
            ],
          ),
          LinhaCampos(
            flex: const [4, 1],
            filhos: [
              CampoCadastro(
                controller: controller.ruaController,
                label: 'Rua ou avenida',
                hint: 'Av. Paulista',
                obrigatorio: true,
                capitalizacao: TextCapitalization.words,
                dicasAutofill: const [AutofillHints.streetAddressLine1],
                validador: ValidadoresCadastro.obrigatorio,
              ),
              CampoCadastro(
                controller: controller.numeroController,
                label: 'Número',
                hint: '123',
                obrigatorio: true,
                validador: ValidadoresCadastro.obrigatorio,
              ),
            ],
          ),
          LinhaCampos(
            filhos: [
              CampoCadastro(
                controller: controller.bairroController,
                label: 'Bairro',
                hint: 'Centro',
                obrigatorio: true,
                capitalizacao: TextCapitalization.words,
                validador: ValidadoresCadastro.obrigatorio,
              ),
              CampoCadastro(
                controller: controller.complementoController,
                label: 'Complemento',
                hint: 'Sala 12',
                capitalizacao: TextCapitalization.sentences,
              ),
            ],
          ),
        ],
      ),
    );
  }
}