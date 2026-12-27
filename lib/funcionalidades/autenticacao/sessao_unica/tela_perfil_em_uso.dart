// lib/funcionalidades/autenticacao/sessao_unica/tela_perfil_em_uso.dart

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../compartilhado/tema_cores.dart';
import 'sessao_unica.dart';

/// Mostrada depois do login quando o perfil já está aberto em outro aparelho.
class TelaPerfilEmUso extends StatefulWidget {
  const TelaPerfilEmUso({
    super.key,
    required this.resposta,
    required this.aoEntrar,
  });

  final RespostaSessao resposta;

  /// Chamado depois que o outro aparelho foi desconectado.
  final VoidCallback aoEntrar;

  @override
  State<TelaPerfilEmUso> createState() => _TelaPerfilEmUsoState();
}

class _TelaPerfilEmUsoState extends State<TelaPerfilEmUso> {
  bool _aguarde = false;

  String get _quando {
    final s = widget.resposta.segundos;
    if (s == null) return '';
    if (s < 90) return 'em uso agora';
    if (s < 3600) return 'visto há ${s ~/ 60} min';
    return 'visto há ${s ~/ 3600} h';
  }

  Future<void> _entrar() async {
    setState(() => _aguarde = true);

    await SessaoUnica.instancia.entrar(forcar: true);

    if (!mounted) return;
    setState(() => _aguarde = false);
    widget.aoEntrar();
  }

  Future<void> _cancelar() async {
    setState(() => _aguarde = true);

    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint('PERFIL EM USO (sair): $e');
    }

    if (mounted) setState(() => _aguarde = false);
  }

  @override
  Widget build(BuildContext context) {
    final detalhe = [widget.resposta.aparelho ?? '', _quando]
        .where((t) => t.isNotEmpty)
        .join(' · ');

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.devices_rounded,
                      size: 60, color: AppCores.alerta),
                  const SizedBox(height: 16),
                  const Text(
                    'Este perfil já está em uso',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (detalhe.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppCores.cardEscuro,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppCores.bordaEscura),
                      ),
                      child: Text(
                        detalhe,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppCores.textoBranco,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text(
                    'Cada perfil funciona em um aparelho por vez. Se você '
                    'entrar aqui, o outro será desconectado.\n\n'
                    'Se houver um atendimento sendo preenchido no outro '
                    'aparelho, termine por lá antes: o que ainda não foi '
                    'finalizado fica guardado só nele.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: AppCores.textoSecundario, height: 1.5),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppCores.primaria,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: _aguarde ? null : _entrar,
                    child: _aguarde
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Entrar aqui e desconectar o outro',
                            textAlign: TextAlign.center,
                          ),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: _aguarde ? null : _cancelar,
                    child: const Text('Cancelar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
