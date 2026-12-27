import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../controle/cadastro_empresa_controller.dart';
import 'cadastro_empresa_campos.dart';

/// Resumo com os dados que a pessoa realmente digitou (antes mostrava
/// dados de exemplo). Atualiza sozinho a cada alteração nos campos.
class CadastroEmpresaResumo extends StatelessWidget {
  final CadastroEmpresaController controller;

  const CadastroEmpresaResumo({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        ...CadastroEmpresaValidacao.controllers(controller),
        controller,
      ]),
      builder: (context, _) => _conteudo(),
    );
  }

  String _valor(TextEditingController campo) {
    final texto = campo.text.trim();

    return texto.isEmpty ? '—' : texto;
  }

  String _local() {
    final cidade = controller.cidadeController.text.trim();
    final uf = controller.estadoController.text.trim().toUpperCase();

    if (cidade.isEmpty && uf.isEmpty) return '—';
    if (uf.isEmpty) return cidade;
    if (cidade.isEmpty) return uf;

    return '$cidade - $uf';
  }

  Widget _conteudo() {
    final pendentes = CadastroEmpresaValidacao.camposPendentes(controller);
    final tudoCerto = pendentes.isEmpty;

    final fantasia = controller.nomeFantasiaController.text.trim();

    return CartaoSecaoCadastro(
      titulo: 'Resumo da sua empresa',
      subtitulo: 'Confira os dados antes de criar a conta.',
      icone: Icons.fact_check_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppCores.superficie,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppCores.bordaEscura),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _linha('Empresa', _valor(controller.razaoSocialController)),
                if (fantasia.isNotEmpty) _linha('Nome fantasia', fantasia),
                _linha('CNPJ ou CPF', _valor(controller.cnpjController)),
                _linha('Telefone', _valor(controller.telefoneController)),
                const Divider(color: Colors.white10),
                _linha('Cidade', _local()),
                const Divider(color: Colors.white10),
                _linha(
                  'Responsável',
                  _valor(controller.nomeResponsavelController),
                ),
                _linha('E-mail de acesso', _valor(controller.emailController)),
                const Divider(color: Colors.white10),
                _linha('Plano', 'Premium (teste grátis de 30 dias)'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (tudoCerto)
            _aviso(
              icone: Icons.check_circle_outline_rounded,
              cor: AppCores.concluido,
              texto: 'Tudo certo! Você já pode criar a conta e começar o '
                  'teste grátis de 30 dias.',
            )
          else
            _aviso(
              icone: Icons.info_outline_rounded,
              cor: Colors.orange,
              texto: pendentes.length == 1
                  ? 'Falta 1 campo obrigatório: ${pendentes.first}.'
                  : 'Faltam ${pendentes.length} campos obrigatórios: '
                      '${pendentes.join(', ')}.',
            ),
        ],
      ),
    );
  }

  Widget _aviso({
    required IconData icone,
    required Color cor,
    required String texto,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, color: cor, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 12.5,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _linha(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppCores.textoCinza, fontSize: 12),
          ),
          const SizedBox(width: 16),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: AppCores.textoPrincipal,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}