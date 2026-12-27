// lib/funcionalidades/cliente_ausente/apresentacao/telas/tela_cliente_ausente.dart
//
// Registro da visita sem atendimento: cliente ausente ou residência não
// localizada. Gera o relatório em PDF da OS.

import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/cliente_ausente_controller.dart';
import '../../dominio/modelos/cliente_ausente_model.dart';
import '../widgets/cabecalho_cliente_ausente.dart';
import '../widgets/cartao_foto.dart';
import '../widgets/rodape_acoes.dart';
import '../widgets/secao_contatos.dart';
import '../widgets/secao_motivo.dart';
import '../widgets/secao_observacoes.dart';
import '../widgets/secao_visita.dart';

class TelaClienteAusente extends StatefulWidget {
  final Map<String, dynamic> ordemServico;

  const TelaClienteAusente({super.key, required this.ordemServico});

  @override
  State<TelaClienteAusente> createState() => _TelaClienteAusenteState();
}

class _TelaClienteAusenteState extends State<TelaClienteAusente> {
  late final ClienteAusenteController controller;

  bool _salvando = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    controller = ClienteAusenteController()..iniciar();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> _registrar() async {
    FocusScope.of(context).unfocus();

    final problema = controller.validar();
    if (problema != null) {
      setState(() => _erro = problema);
      return;
    }

    setState(() {
      _erro = null;
      _salvando = true;
    });

    try {
      await controller.registrarAusencia(
        ordemServicoId: widget.ordemServico['id'].toString(),
        tecnicoId: widget.ordemServico['tecnico_id']?.toString() ?? '',
      );

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('CLIENTE AUSENTE: $e');
      if (!mounted) return;
      setState(() {
        _salvando = false;
        _erro = ClienteAusenteController.mensagemDeErro(e);
      });
    }
  }

  Future<bool> _confirmarSaida() async {
    final mexeu = controller.motivo != null ||
        controller.fotoLocal != null ||
        controller.fotoCasa != null;
    if (!mexeu) return true;

    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text(
          'Sair sem registrar?',
          style: TextStyle(color: AppCores.textoBranco),
        ),
        content: const Text(
          'As fotos e as respostas desta tela serão perdidas.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Continuar aqui'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    return r == true;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (saiu, _) async {
        if (saiu || _salvando) return;
        final sair = await _confirmarSaida();
        if (sair && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: AppCores.fundoEscuro,
        appBar: AppBar(
          backgroundColor: AppCores.cardEscuro,
          elevation: 0,
          centerTitle: true,
          title: const Text(
            'Visita sem atendimento',
            style: TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: _conteudo(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _conteudo() {
    final c = controller;
    final m = c.motivo;
    final naoLocalizada = m == MotivoVisita.naoLocalizada;

    const espaco = SizedBox(height: 14);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CabecalhoClienteAusente(os: widget.ordemServico),
        espaco,
        SecaoMotivo(motivo: m, aoEscolher: c.escolherMotivo),
        if (m != null) ...[
          espaco,
          SecaoVisita(controller: c),
          espaco,
          SecaoContatos(controller: c),
          espaco,
          CartaoFoto(
            numero: 1,
            titulo: naoLocalizada ? 'Foto do local' : 'Você no local',
            dica: naoLocalizada
                ? 'Tire a foto da rua, da placa ou do ponto onde o endereço '
                    'deveria estar.'
                : 'Tire a foto da porta, do portão ou do interfone, para '
                    'provar que você esteve lá.',
            icone: Icons.camera_alt_rounded,
            foto: c.fotoLocal,
            aoMudar: c.definirFotoLocal,
          ),
          espaco,
          CartaoFoto(
            numero: 2,
            titulo: naoLocalizada ? 'Casa mais próxima' : 'Foto da casa',
            dica: naoLocalizada
                ? 'Tire a foto da fachada mais próxima, de preferência com o '
                    'número aparecendo.'
                : 'Tire a foto da fachada da casa, de preferência com o número '
                    'aparecendo.',
            icone: Icons.home_work_rounded,
            foto: c.fotoCasa,
            aoMudar: c.definirFotoCasa,
          ),
          espaco,
          SecaoObservacoes(controller: c.observacaoController),
          if (_erro != null) ...[
            espaco,
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.red.withValues(alpha: .4)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline, color: Colors.redAccent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _erro!,
                      style: const TextStyle(color: AppCores.textoBranco),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          RodapeAcoes(
            carregando: _salvando,
            onCancelar: _salvando ? null : () => Navigator.maybePop(context),
            onRegistrar: _salvando ? null : _registrar,
          ),
        ] else ...[
          const SizedBox(height: 14),
          const Text(
            'Escolha o que aconteceu para continuar.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54),
          ),
          if (_erro != null) ...[
            const SizedBox(height: 10),
            Text(
              _erro!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent),
            ),
          ],
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}
