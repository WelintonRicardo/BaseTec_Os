import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../compartilhado/tema_cores.dart';

// ======================================================================
// Recuperação de senha
//   1) TelaRecuperarSenha: o usuário informa o e-mail e recebe o link.
//   2) TelaNovaSenha: aberta pelo link do e-mail; define a nova senha.
// A senha nunca passa pelo nosso código além de ser enviada ao Supabase Auth.
// ======================================================================

/// Endereço para onde o link do e-mail leva (no navegador, o próprio site).
/// Precisa estar na lista "Redirect URLs" do Supabase Auth.
String? _enderecoDeRetorno() {
  if (!kIsWeb) return null;

  final base = Uri.base;

  return '${base.scheme}://${base.authority}/?recuperar=1';
}

/// Verdadeiro quando o site foi aberto pelo link de recuperação.
bool abriuPeloLinkDeRecuperacao() {
  if (!kIsWeb) return false;

  return Uri.base.queryParameters['recuperar'] == '1' ||
      Uri.base.toString().contains('type=recovery');
}

class _CartaoBase extends StatelessWidget {
  const _CartaoBase({required this.titulo, required this.filhos});

  final String titulo;
  final List<Widget> filhos;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppCores.textoPrincipal,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppCores.cardEscuro,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppCores.bordaEscura),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.lock_reset_rounded,
                        size: 44, color: AppCores.primaria),
                    const SizedBox(height: 12),
                    Text(
                      titulo,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ...filhos,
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

// ----------------------------------------------------------------------
// 1) Pedir o link
// ----------------------------------------------------------------------

class TelaRecuperarSenha extends StatefulWidget {
  const TelaRecuperarSenha({super.key, this.emailInicial = ''});

  final String emailInicial;

  @override
  State<TelaRecuperarSenha> createState() => _TelaRecuperarSenhaState();
}

class _TelaRecuperarSenhaState extends State<TelaRecuperarSenha> {
  late final TextEditingController _email =
      TextEditingController(text: widget.emailInicial);

  bool _enviando = false;
  bool _enviado = false;
  String? _erro;
  int _espera = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    super.dispose();
  }

  bool _emailValido(String v) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v);

  void _iniciarEspera() {
    _espera = 60;

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();

      setState(() => _espera--);

      if (_espera <= 0) t.cancel();
    });
  }

  Future<void> _enviar() async {
    final email = _email.text.trim();

    if (!_emailValido(email)) {
      setState(() => _erro = 'Digite um e-mail válido.');
      return;
    }

    setState(() {
      _enviando = true;
      _erro = null;
    });

    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email,
        redirectTo: _enderecoDeRetorno(),
      );

      if (!mounted) return;

      setState(() {
        _enviado = true;
        _enviando = false;
      });

      _iniciarEspera();
    } on AuthException catch (e) {
      if (!mounted) return;

      final limite = e.statusCode == '429' ||
          e.message.toLowerCase().contains('rate limit');

      debugPrint('RECUPERAR SENHA: ${e.statusCode} - ${e.message}');

      setState(() {
        _enviando = false;
        _erro = limite
            ? 'Muitas tentativas. Aguarde alguns minutos e tente de novo.'
            : 'Não foi possível enviar agora. Tente novamente em instantes.'
                '${kDebugMode ? '\n[teste] ${e.statusCode}: ${e.message}' : ''}';
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _enviando = false;
        _erro = 'Sem conexão. Verifique a internet e tente de novo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _CartaoBase(
      titulo: 'Recuperar senha',
      filhos: [
        if (!_enviado) ...[
          const Text(
            'Informe o e-mail da sua conta. Vamos enviar um link para você '
            'criar uma nova senha.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppCores.textoSecundario, height: 1.35),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            style: const TextStyle(color: AppCores.textoPrincipal),
            onSubmitted: (_) => _enviando ? null : _enviar(),
            decoration: const InputDecoration(
              labelText: 'E-mail',
              prefixIcon: Icon(Icons.mail_outline_rounded),
            ),
          ),
        ] else ...[
          const Icon(Icons.mark_email_read_rounded,
              size: 40, color: AppCores.concluido),
          const SizedBox(height: 10),
          const Text(
            'Se este e-mail tiver cadastro, você receberá o link em alguns '
            'minutos. Confira também a caixa de spam.\n\n'
            'O link vale por tempo limitado. Abra no mesmo navegador em que '
            'fez o pedido.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppCores.textoSecundario, height: 1.4),
          ),
        ],
        if (_erro != null) ...[
          const SizedBox(height: 12),
          Text(_erro!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent)),
        ],
        const SizedBox(height: 18),
        ElevatedButton(
          onPressed: (_enviando || _espera > 0) ? null : _enviar,
          child: _enviando
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_enviado
                  ? (_espera > 0
                      ? 'Reenviar em ${_espera}s'
                      : 'Reenviar link')
                  : 'Enviar link'),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Voltar ao login'),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------------
// 2) Definir a nova senha (aberta pelo link do e-mail)
// ----------------------------------------------------------------------

class TelaNovaSenha extends StatefulWidget {
  const TelaNovaSenha({super.key, required this.aoConcluir});

  /// Chamada depois que a senha foi trocada (o app segue para o painel).
  final VoidCallback aoConcluir;

  @override
  State<TelaNovaSenha> createState() => _TelaNovaSenhaState();
}

class _TelaNovaSenhaState extends State<TelaNovaSenha> {
  final _senha = TextEditingController();
  final _confirma = TextEditingController();

  bool _visivel = false;
  bool _salvando = false;
  String? _erro;

  @override
  void dispose() {
    _senha.dispose();
    _confirma.dispose();
    super.dispose();
  }

  String? _validar() {
    final s = _senha.text;

    if (s.length < 8) return 'A senha precisa ter pelo menos 8 caracteres.';
    if (!RegExp(r'[A-Za-z]').hasMatch(s) || !RegExp(r'\d').hasMatch(s)) {
      return 'Use letras e números na senha.';
    }
    if (s != _confirma.text) return 'As senhas não são iguais.';

    return null;
  }

  Future<void> _salvar() async {
    final problema = _validar();

    if (problema != null) {
      setState(() => _erro = problema);
      return;
    }

    setState(() {
      _salvando = true;
      _erro = null;
    });

    try {
      await Supabase.instance.client.auth
          .updateUser(UserAttributes(password: _senha.text));

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Senha alterada com sucesso.')),
      );

      widget.aoConcluir();
    } on AuthException catch (e) {
      if (!mounted) return;

      final msg = e.message.toLowerCase();

      setState(() {
        _salvando = false;
        _erro = msg.contains('different from the old')
            ? 'Escolha uma senha diferente da anterior.'
            : msg.contains('weak') || msg.contains('password')
                ? 'Senha fraca ou recusada. Tente uma mais forte.'
                : 'Não foi possível salvar. O link pode ter expirado: '
                    'peça um novo.';
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _salvando = false;
        _erro = 'Sem conexão. Tente de novo.';
      });
    }
  }

  Future<void> _cancelar() async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {}

    widget.aoConcluir();
  }

  @override
  Widget build(BuildContext context) {
    return _CartaoBase(
      titulo: 'Criar nova senha',
      filhos: [
        const Text(
          'Escolha uma senha com pelo menos 8 caracteres, com letras e '
          'números.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppCores.textoSecundario, height: 1.35),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _senha,
          obscureText: !_visivel,
          autofillHints: const [AutofillHints.newPassword],
          style: const TextStyle(color: AppCores.textoPrincipal),
          decoration: InputDecoration(
            labelText: 'Nova senha',
            prefixIcon: const Icon(Icons.lock_outline_rounded),
            suffixIcon: IconButton(
              tooltip: _visivel ? 'Ocultar' : 'Mostrar',
              onPressed: () => setState(() => _visivel = !_visivel),
              icon: Icon(_visivel
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_rounded),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _confirma,
          obscureText: !_visivel,
          style: const TextStyle(color: AppCores.textoPrincipal),
          onSubmitted: (_) => _salvando ? null : _salvar(),
          decoration: const InputDecoration(
            labelText: 'Repita a nova senha',
            prefixIcon: Icon(Icons.lock_outline_rounded),
          ),
        ),
        if (_erro != null) ...[
          const SizedBox(height: 12),
          Text(_erro!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent)),
        ],
        const SizedBox(height: 18),
        ElevatedButton(
          onPressed: _salvando ? null : _salvar,
          child: _salvando
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Salvar nova senha'),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: _salvando ? null : _cancelar,
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}
