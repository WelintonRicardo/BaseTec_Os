import 'dart:async';

import 'package:flutter/material.dart';

import '../tema_cores.dart';
import 'aviso_sonoro.dart';

/// Faixa no topo do painel: aparece só no navegador e só quando a pessoa
/// ainda não respondeu (permissão "default") ou respondeu NÃO (bloqueada).
/// Quem já permitiu não vê a faixa de novo, nem depois de sair e entrar:
/// o som é liberado sozinho no primeiro toque na tela.
class BannerAvisoSonoro extends StatefulWidget {
  const BannerAvisoSonoro({super.key});

  @override
  State<BannerAvisoSonoro> createState() => _BannerAvisoSonoroState();
}

class _BannerAvisoSonoroState extends State<BannerAvisoSonoro> {
  Timer? _relogio;
  bool _oculto = false;
  bool _precisa = false;

  @override
  void initState() {
    super.initState();
    _precisa = _calcular();
    _relogio = Timer.periodic(const Duration(seconds: 1), (_) {
      final novo = _calcular();
      if (novo != _precisa && mounted) setState(() => _precisa = novo);
    });
  }

  bool _calcular() {
    if (!AvisoSonoro.suportado || !AvisoSonoro.ligado) return false;

    final permissao = AvisoSonoro.permissao;
    return permissao == 'default' || permissao == 'denied';
  }

  bool get _bloqueado => AvisoSonoro.permissao == 'denied';

  @override
  void dispose() {
    _relogio?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_oculto || !_precisa) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppCores.alerta.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.alerta.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.notifications_active_rounded,
              color: AppCores.alerta, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _bloqueado
                  ? 'Avisos bloqueados neste navegador. Toque no cadeado ao '
                      'lado do endereço e permita "Notificações".'
                  : 'Ative o aviso sonoro para ouvir quando uma OS mudar, '
                      'mesmo com outra aba aberta.',
              style: TextStyle(
                color: AppCores.textoBranco,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (!_bloqueado)
            TextButton(
              onPressed: () {
                AvisoSonoro.ativar();
                Future.delayed(const Duration(milliseconds: 400), () {
                  if (mounted) setState(() => _precisa = _calcular());
                });
              },
              child: const Text('Ativar'),
            ),
          IconButton(
            tooltip: 'Agora não',
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _oculto = true),
            icon: const Icon(Icons.close_rounded,
                color: AppCores.textoCinza, size: 18),
          ),
        ],
      ),
    );
  }
}
