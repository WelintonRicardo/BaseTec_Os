import 'package:flutter/material.dart';

import '../../controle/cadastro_empresa_controller.dart';
import 'cadastro_empresa_campos.dart';

class CadastroEmpresaDadosEmpresa extends StatelessWidget {
  final CadastroEmpresaController controller;

  const CadastroEmpresaDadosEmpresa({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return CartaoSecaoCadastro(
      titulo: 'Dados da empresa',
      subtitulo:
          'Usamos esses dados nas ordens de serviço, nos documentos e na '
          'cobrança da assinatura.',
      icone: Icons.apartment_rounded,
      child: Column(
        children: [
          LinhaCampos(
            flex: const [3, 2],
            filhos: [
              CampoCadastro(
                controller: controller.razaoSocialController,
                label: 'Razão social ou nome',
                hint: 'Ex: Silva Refrigeração LTDA',
                obrigatorio: true,
                capitalizacao: TextCapitalization.words,
                validador: ValidadoresCadastro.obrigatorio,
              ),
              CampoCadastro(
                controller: controller.nomeFantasiaController,
                label: 'Nome fantasia',
                hint: 'Ex: Silva Refrigeração',
                capitalizacao: TextCapitalization.words,
              ),
            ],
          ),
          LinhaCampos(
            filhos: [
              CampoCadastro(
                controller: controller.cnpjController,
                label: 'CNPJ ou CPF',
                hint: '00.000.000/0000-00',
                obrigatorio: true,
                teclado: TextInputType.number,
                formatadores: const [CadastroMascaraDocumento()],
                validador: ValidadoresCadastro.documento,
              ),
              CampoCadastro(
                controller: controller.telefoneController,
                label: 'Telefone',
                hint: '(11) 99999-9999',
                obrigatorio: true,
                teclado: TextInputType.phone,
                formatadores: const [CadastroMascaraTelefone()],
                validador: (valor) => ValidadoresCadastro.telefone(valor),
              ),
            ],
          ),
          LinhaCampos(
            filhos: [
              CampoCadastro(
                controller: controller.whatsappController,
                label: 'WhatsApp',
                hint: '(11) 99999-9999',
                teclado: TextInputType.phone,
                formatadores: const [CadastroMascaraTelefone()],
                validador: (valor) => ValidadoresCadastro.telefone(
                  valor,
                  obrigatorio: false,
                ),
              ),
              const SizedBox.shrink(),
            ],
          ),
        ],
      ),
    );
  }
}