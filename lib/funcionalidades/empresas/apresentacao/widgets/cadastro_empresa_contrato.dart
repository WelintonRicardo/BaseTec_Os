import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../controle/cadastro_empresa_controller.dart';
import 'cadastro_empresa_campos.dart';

/// Contrato que a pessoa lê, aceita e assina (digitando o nome) ao se
/// cadastrar. O texto vem do banco (contrato_vigente), então pode ser
/// atualizado sem mexer no app.
class CadastroEmpresaContrato extends StatefulWidget {
  final CadastroEmpresaController controller;

  const CadastroEmpresaContrato({super.key, required this.controller});

  @override
  State<CadastroEmpresaContrato> createState() =>
      _CadastroEmpresaContratoState();
}

class _CadastroEmpresaContratoState extends State<CadastroEmpresaContrato> {
  final ScrollController _rolagem = ScrollController();

  CadastroEmpresaController get _c => widget.controller;

  @override
  void initState() {
    super.initState();

    _rolagem.addListener(_conferirLeitura);
    _c.addListener(_depoisDeCarregar);
  }

  @override
  void dispose() {
    _c.removeListener(_depoisDeCarregar);
    _rolagem.dispose();
    super.dispose();
  }

  // Contrato curto que cabe na caixa: já conta como lido.
  void _depoisDeCarregar() {
    if (_c.contratoTexto == null || _c.leuContrato) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _conferirLeitura();
    });
  }

  void _conferirLeitura() {
    if (!_rolagem.hasClients || _c.leuContrato) return;

    final p = _rolagem.position;

    if (p.maxScrollExtent <= 0 || p.pixels >= p.maxScrollExtent - 24) {
      _c.marcarLeitura();
    }
  }

  @override
  Widget build(BuildContext context) {
    return CartaoSecaoCadastro(
      titulo: 'Contrato',
      subtitulo: 'Leia o contrato até o fim e assine para criar a conta.',
      icone: Icons.draw_outlined,
      child: _conteudo(context),
    );
  }

  Widget _conteudo(BuildContext context) {
    if (_c.carregandoContrato) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_c.contratoTexto == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _c.erroContrato ?? 'Contrato indisponível.',
            style: const TextStyle(color: Colors.redAccent, height: 1.4),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _c.carregarContrato,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Tentar de novo'),
          ),
        ],
      );
    }

    final altura = MediaQuery.of(context).size.height < 700 ? 220.0 : 300.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_c.contratoTitulo ?? 'Contrato'} · versão ${_c.contratoVersao}',
          style: const TextStyle(
            color: AppCores.textoPrincipal,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          height: altura,
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppCores.superficie,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppCores.bordaEscura),
          ),
          child: Scrollbar(
            controller: _rolagem,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _rolagem,
              padding: const EdgeInsets.all(14),
              child: SelectableText(
                _c.contratoTexto!,
                style: const TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(
              _c.leuContrato
                  ? Icons.check_circle_rounded
                  : Icons.south_rounded,
              size: 16,
              color: _c.leuContrato ? AppCores.concluido : AppCores.alerta,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _c.leuContrato
                    ? 'Você leu o contrato até o fim.'
                    : 'Role o contrato até o fim para poder aceitar.',
                style: TextStyle(
                  color:
                      _c.leuContrato ? AppCores.concluido : AppCores.alerta,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: AppCores.primaria,
          value: _c.aceitouContrato,
          onChanged: _c.leuContrato
              ? (v) => _c.aceitarContrato(v ?? false)
              : null,
          title: const Text(
            'Li e aceito o contrato de prestação de serviços do BaseTec OS.',
            style: TextStyle(color: AppCores.textoPrincipal, fontSize: 13.5),
          ),
        ),
        const SizedBox(height: 10),
        CampoCadastro(
          controller: _c.assinaturaController,
          label: 'Assinatura (nome completo do responsável)',
          hint: 'Digite seu nome completo, igual ao do responsável',
          obrigatorio: true,
          capitalizacao: TextCapitalization.words,
          acao: TextInputAction.done,
          validador: (_) => _c.erroAssinatura,
        ),
        const SizedBox(height: 4),
        const Text(
          'Registramos a versão do contrato, a data, a hora e o seu IP como '
          'comprovante da assinatura.',
          style: TextStyle(color: AppCores.textoCinza, fontSize: 11.5),
        ),
      ],
    );
  }
}
