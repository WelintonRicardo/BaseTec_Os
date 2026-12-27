import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../controle/cadastro_empresa_controller.dart';
import 'cadastro_empresa_campos.dart';

/// Progresso real do cadastro: conta os campos obrigatórios que já estão
/// preenchidos e válidos. Atualiza sozinho enquanto a pessoa digita.
class CadastroEmpresaProgresso extends StatelessWidget {
  final CadastroEmpresaController controller;

  const CadastroEmpresaProgresso({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
        CadastroEmpresaValidacao.controllers(controller),
      ),
      builder: (context, _) => _conteudo(),
    );
  }

  Widget _conteudo() {
    final todas = CadastroEmpresaValidacao.verificacoes(controller);
    final obrigatorias = todas.where((v) => v.obrigatorio).toList();

    final validas = obrigatorias.where((v) => v.erro == null).length;

    final fracao = obrigatorias.isEmpty ? 0.0 : validas / obrigatorias.length;
    final porcentagem = (fracao * 100).round();

    bool secaoCompleta(String secao) {
      return todas.where((v) => v.secao == secao).every((v) => v.erro == null);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Progresso do cadastro',
              style: TextStyle(color: AppCores.textoCinza, fontSize: 12),
            ),
            Text(
              '$porcentagem%',
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 8,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: AppCores.superficie,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Align(
                alignment: Alignment.centerLeft,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                  width: constraints.maxWidth * fracao,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: AppCores.gradienteCard,
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Etapa(rotulo: 'Empresa', completa: secaoCompleta('empresa')),
            _Etapa(rotulo: 'Endereço', completa: secaoCompleta('endereco')),
            _Etapa(
              rotulo: 'Responsável',
              completa: secaoCompleta('responsavel'),
            ),
          ],
        ),
      ],
    );
  }
}

class _Etapa extends StatelessWidget {
  final String rotulo;
  final bool completa;

  const _Etapa({required this.rotulo, required this.completa});

  @override
  Widget build(BuildContext context) {
    final cor = completa ? AppCores.concluido : AppCores.textoCinza;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            completa
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 14,
            color: cor,
          ),
          const SizedBox(width: 6),
          Text(
            rotulo,
            style: TextStyle(
              color: cor,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}