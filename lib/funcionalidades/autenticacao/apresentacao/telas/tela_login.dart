import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

// Controle e Telas
import '../../controle/login_cubit.dart';
import 'tela_recuperar_senha.dart';
import '../../../empresas/apresentacao/telas/tela_cadastro_empresas.dart';

// Compartilhado
import '../../../../compartilhado/tema_cores.dart';

// Cores usadas só nesta tela
const Color _azulRota = Color(0xFF4DA3FF);
const Color _painelMapa = Color(0xFF0A1226);

// Para usar o seu logotipo em arquivo, troque para true. Antes, confirme que
// a imagem aparece bem sobre fundo escuro (a versão anterior não mostrava).
const bool _usarImagemDaMarca = false;
const String _caminhoImagemDaMarca = 'assets/images/logo_basetec_simples.png';

class TelaLogin extends StatefulWidget {
  const TelaLogin({super.key});

  @override
  State<TelaLogin> createState() => _TelaLoginState();
}

class _TelaLoginState extends State<TelaLogin>
    with SingleTickerProviderStateMixin {
  final _emailController = TextEditingController();
  final _senhaController = TextEditingController();
  final _senhaFocus = FocusNode();

  bool _senhaVisivel = false;

  // Único momento animado da tela: a rota do dia se desenha uma vez.
  late final AnimationController _rota;
  late final Animation<double> _progressoRota;
  bool _rotaIniciada = false;

  @override
  void initState() {
    super.initState();

    _rota = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );

    _progressoRota = CurvedAnimation(
      parent: _rota,
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_rotaIniciada) return;

    _rotaIniciada = true;

    // Respeita a configuração "reduzir movimento" do aparelho.
    if (MediaQuery.of(context).disableAnimations) {
      _rota.value = 1;
      return;
    }

    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) _rota.forward();
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _senhaController.dispose();
    _senhaFocus.dispose();
    _rota.dispose();

    super.dispose();
  }

  // ===================================================
  // AÇÕES
  // ===================================================

  void _fazerLogin() {
    FocusScope.of(context).unfocus();

    final email = _emailController.text.trim();
    final senha = _senhaController.text.trim();

    if (email.isEmpty || senha.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Preencha e-mail e senha.')),
        );

      return;
    }

    final cubit = context.read<LoginCubit>();

    if (cubit.state is LoginLoading) return;

    cubit.logar(email, senha);
  }

  void _esqueceuSenha() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TelaRecuperarSenha(
          emailInicial: _emailController.text.trim(),
        ),
      ),
    );
  }

  void _criarConta() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const TelaCadastroEmpresa()),
    );
  }

  // ===================================================
  // TELA
  // ===================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      body: BlocListener<LoginCubit, LoginState>(
        listener: (context, state) {
          if (state is LoginLoading) {
            debugPrint('DEBUG LOGIN: LoginLoading');
          } else if (state is LoginSuccess) {
            // O AuthGate redireciona sozinho; não navegamos manualmente.
            debugPrint('DEBUG LOGIN: LoginSuccess (AuthGate redireciona)');
          } else if (state is LoginError) {
            debugPrint('DEBUG LOGIN: LoginError -> ${state.mensagem}');

            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(state.mensagem),
                  backgroundColor: AppCores.cancelado,
                ),
              );
          }
        },
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final desktop = constraints.maxWidth >= 1000;

              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: desktop
                        ? _buildDesktop(constraints.maxWidth)
                        : _buildMobile(constraints.maxWidth),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // ===================================================
  // DESKTOP
  // ===================================================

  Widget _buildDesktop(double largura) {
    final tituloTamanho = largura >= 1200 ? 46.0 : 40.0;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1260),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 36),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _MarcaBaseTec(),
                  const SizedBox(height: 56),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Text(
                      'Cada atendimento, do chamado à conclusão.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: tituloTamanho,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                        letterSpacing: -1.2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: const Text(
                      'Ordens de serviço, técnicos em campo e financeiro '
                      'em um só sistema.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 16,
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 36),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: _RotaDoDia(
                      progresso: _progressoRota,
                      altura: 340,
                    ),
                  ),
                  const SizedBox(height: 30),
                  const _Recursos(),
                ],
              ),
            ),
            const SizedBox(width: 72),
            SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildCartaoLogin(desktop: true),
                  const SizedBox(height: 20),
                  const _Rodape(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===================================================
  // CELULAR / TABLET
  // ===================================================

  Widget _buildMobile(double largura) {
    final estreito = largura < 400;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 500),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: estreito ? 18 : 24,
          vertical: 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _MarcaBaseTec(),
            const SizedBox(height: 28),
            Text(
              'Cada atendimento, do chamado à conclusão.',
              style: TextStyle(
                color: Colors.white,
                fontSize: estreito ? 26 : 30,
                fontWeight: FontWeight.w700,
                height: 1.12,
                letterSpacing: -0.8,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Ordens de serviço, técnicos em campo e financeiro '
              'em um só sistema.',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 14,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            _buildCartaoLogin(desktop: false),
            const SizedBox(height: 28),
            _RotaDoDia(progresso: _progressoRota, altura: 250),
            const SizedBox(height: 22),
            const _Recursos(),
            const SizedBox(height: 26),
            const Center(child: _Rodape()),
          ],
        ),
      ),
    );
  }

  // ===================================================
  // CARTÃO DE LOGIN
  // ===================================================

  Widget _buildCartaoLogin({required bool desktop}) {
    return Container(
      padding: EdgeInsets.all(desktop ? 36 : 24),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: AutofillGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Bem-vindo de volta',
              style: TextStyle(
                color: Colors.white,
                fontSize: desktop ? 28 : 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Entre com seu e-mail e senha para acessar o BaseTec OS.',
              style: TextStyle(color: Colors.white60, fontSize: 13.5, height: 1.4),
            ),
            const SizedBox(height: 28),
            _CampoLogin(
              rotulo: 'E-mail',
              icone: Icons.mail_outline_rounded,
              controller: _emailController,
              teclado: TextInputType.emailAddress,
              dicasAutofill: const [AutofillHints.username],
              onEnviar: (_) => _senhaFocus.requestFocus(),
            ),
            const SizedBox(height: 16),
            _CampoLogin(
              rotulo: 'Senha',
              icone: Icons.lock_outline_rounded,
              controller: _senhaController,
              focusNode: _senhaFocus,
              senha: true,
              senhaVisivel: _senhaVisivel,
              onAlternarSenha: () {
                setState(() => _senhaVisivel = !_senhaVisivel);
              },
              acao: TextInputAction.done,
              dicasAutofill: const [AutofillHints.password],
              onEnviar: (_) => _fazerLogin(),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _esqueceuSenha,
                child: const Text(
                  'Esqueceu a senha?',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _buildBotaoEntrar(),
            const SizedBox(height: 26),
            const Divider(color: AppCores.bordaEscura, height: 1),
            const SizedBox(height: 22),
            const Text(
              'Ainda não tem conta?',
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Crie a conta da sua empresa e teste o plano Premium por '
              '30 dias.',
              style: TextStyle(color: Colors.white60, fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                onPressed: _criarConta,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppCores.primaria,
                  side: const BorderSide(color: AppCores.primaria),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Criar conta grátis',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBotaoEntrar() {
    return BlocBuilder<LoginCubit, LoginState>(
      builder: (context, state) {
        final carregando = state is LoginLoading;

        return SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton(
            onPressed: carregando ? null : _fazerLogin,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppCores.primaria,
              foregroundColor: Colors.white,
              disabledBackgroundColor: AppCores.primaria.withValues(alpha: 0.5),
              disabledForegroundColor: Colors.white70,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: carregando
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Text(
                    'Entrar',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
          ),
        );
      },
    );
  }
}

// =========================================================
// CAMPO DE TEXTO
// =========================================================

class _CampoLogin extends StatelessWidget {
  final String rotulo;
  final IconData icone;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool senha;
  final bool senhaVisivel;
  final VoidCallback? onAlternarSenha;
  final TextInputAction acao;
  final TextInputType? teclado;
  final Iterable<String>? dicasAutofill;
  final ValueChanged<String>? onEnviar;

  const _CampoLogin({
    required this.rotulo,
    required this.icone,
    required this.controller,
    this.focusNode,
    this.senha = false,
    this.senhaVisivel = false,
    this.onAlternarSenha,
    this.acao = TextInputAction.next,
    this.teclado,
    this.dicasAutofill,
    this.onEnviar,
  });

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder borda(Color cor, [double largura = 1]) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: cor, width: largura),
      );
    }

    return TextField(
      controller: controller,
      focusNode: focusNode,
      obscureText: senha && !senhaVisivel,
      keyboardType: teclado,
      textInputAction: acao,
      onSubmitted: onEnviar,
      autocorrect: false,
      enableSuggestions: !senha,
      autofillHints: dicasAutofill,
      cursorColor: AppCores.primaria,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      decoration: InputDecoration(
        labelText: rotulo,
        labelStyle: const TextStyle(color: Colors.white54, fontSize: 14),
        floatingLabelStyle: const TextStyle(
          color: AppCores.primaria,
          fontSize: 13,
        ),
        prefixIcon: Icon(icone, size: 20),
        prefixIconColor: WidgetStateColor.resolveWith((estados) {
          return estados.contains(WidgetState.focused)
              ? AppCores.primaria
              : Colors.white54;
        }),
        suffixIcon: senha
            ? IconButton(
                tooltip: senhaVisivel ? 'Ocultar senha' : 'Mostrar senha',
                onPressed: onAlternarSenha,
                icon: Icon(
                  senhaVisivel
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                  color: Colors.white54,
                ),
              )
            : null,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.04),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        border: borda(AppCores.bordaEscura),
        enabledBorder: borda(AppCores.bordaEscura),
        focusedBorder: borda(AppCores.primaria, 1.6),
      ),
    );
  }
}

// =========================================================
// MARCA, RECURSOS E RODAPÉ
// =========================================================

class _MarcaBaseTec extends StatelessWidget {
  const _MarcaBaseTec();

  @override
  Widget build(BuildContext context) {
    final vetor = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppCores.primaria,
            borderRadius: BorderRadius.circular(13),
          ),
          child: const Icon(
            Icons.handyman_rounded,
            color: Colors.white,
            size: 24,
          ),
        ),
        const SizedBox(width: 12),
        const Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'BaseTec',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
              ),
              TextSpan(
                text: ' OS',
                style: TextStyle(
                  color: _azulRota,
                  fontSize: 25,
                  fontWeight: FontWeight.w300,
                  letterSpacing: -0.6,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (!_usarImagemDaMarca) return vetor;

    return Image.asset(
      _caminhoImagemDaMarca,
      height: 48,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => vetor,
    );
  }
}

class _Recursos extends StatelessWidget {
  const _Recursos();

  static const List<({IconData icone, String texto})> _itens = [
    (icone: Icons.assignment_outlined, texto: 'Ordens de serviço'),
    (icone: Icons.gps_fixed_rounded, texto: 'Técnicos com GPS'),
    (icone: Icons.fact_check_outlined, texto: 'Checklists online'),
    (icone: Icons.account_balance_wallet_outlined, texto: 'Financeiro'),
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 22,
      runSpacing: 12,
      children: [
        for (final item in _itens)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(item.icone, color: _azulRota, size: 18),
              const SizedBox(width: 8),
              Text(
                item.texto,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
      ],
    );
  }
}

class _Rodape extends StatelessWidget {
  const _Rodape();

  @override
  Widget build(BuildContext context) {
    return Text(
      '© ${DateTime.now().year} BaseTec OS',
      style: const TextStyle(color: Colors.white38, fontSize: 12),
    );
  }
}

// =========================================================
// ROTA DO DIA (elemento visual principal da tela)
// =========================================================

class _RotaDoDia extends StatelessWidget {
  final Animation<double> progresso;
  final double altura;

  const _RotaDoDia({required this.progresso, required this.altura});

  static const List<({String hora, String servico})> _atendimentos = [
    (hora: '08:30', servico: 'Chuveiro elétrico'),
    (hora: '10:40', servico: 'Vazamento na cozinha'),
    (hora: '13:15', servico: 'Quadro de energia'),
  ];

  // acima/abaixo da parada e alinhada à esquerda/direita do ponto
  static const List<({bool acima, bool direita})> _posicoes = [
    (acima: true, direita: false),
    (acima: false, direita: false),
    (acima: true, direita: true),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: altura,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _painelMapa,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tamanho = Size(constraints.maxWidth, constraints.maxHeight);
          final fracoes = _RotaPainter.fracoes(tamanho);

          return AnimatedBuilder(
            animation: progresso,
            builder: (context, _) {
              final p = progresso.value;
              final base = _RotaPainter.paradas.first;

              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _RotaPainter(p)),
                  ),
                  const Positioned(
                    left: 18,
                    top: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Rota do dia',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          '3 atendimentos',
                          style: TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: base.dx * tamanho.width - 6,
                    top: base.dy * tamanho.height + 14,
                    child: const Text(
                      'Base',
                      style: TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ),
                  for (var i = 0; i < _atendimentos.length; i++)
                    _etiqueta(i, tamanho, p, fracoes[i + 1]),
                  const Positioned(
                    right: 16,
                    bottom: 10,
                    child: Text(
                      'Exemplo ilustrativo',
                      style: TextStyle(color: Colors.white24, fontSize: 10),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _etiqueta(int i, Size tamanho, double p, double fracao) {
    final parada = _RotaPainter.paradas[i + 1];
    final posicao = _posicoes[i];

    final x = parada.dx * tamanho.width;
    final y = parada.dy * tamanho.height;

    final opacidade = ((p - fracao) / 0.08).clamp(0.0, 1.0).toDouble();

    return Positioned(
      left: posicao.direita ? null : x - 12,
      right: posicao.direita ? tamanho.width - x - 12 : null,
      top: posicao.acima ? y - 64 : y + 16,
      child: Opacity(
        opacity: opacidade,
        child: _CartaoParada(
          numero: i + 1,
          hora: _atendimentos[i].hora,
          servico: _atendimentos[i].servico,
        ),
      ),
    );
  }
}

class _CartaoParada extends StatelessWidget {
  final int numero;
  final String hora;
  final String servico;

  const _CartaoParada({
    required this.numero,
    required this.hora,
    required this.servico,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF111C38),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppCores.primaria,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$numero',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hora,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                servico,
                style: const TextStyle(color: Colors.white60, fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RotaPainter extends CustomPainter {
  final double progresso;

  const _RotaPainter(this.progresso);

  /// Pontos da rota em coordenadas relativas (0 a 1). O primeiro é a base.
  static const List<Offset> paradas = [
    Offset(0.10, 0.84),
    Offset(0.30, 0.58),
    Offset(0.58, 0.72),
    Offset(0.84, 0.34),
  ];

  static List<Path> _segmentos(Size size) {
    final pontos = [
      for (final p in paradas) Offset(p.dx * size.width, p.dy * size.height),
    ];

    final segmentos = <Path>[];

    for (var i = 0; i < pontos.length - 1; i++) {
      final a = pontos[i];
      final b = pontos[i + 1];
      final meio = (a.dx + b.dx) / 2;

      segmentos.add(
        Path()
          ..moveTo(a.dx, a.dy)
          ..cubicTo(meio, a.dy, meio, b.dy, b.dx, b.dy),
      );
    }

    return segmentos;
  }

  static List<double> _comprimentos(List<Path> segmentos) {
    return [
      for (final segmento in segmentos)
        segmento.computeMetrics().first.length,
    ];
  }

  /// Fração do trajeto total em que cada ponto é alcançado.
  /// O primeiro valor é 0 (base) e o último é 1.
  static List<double> fracoes(Size size) {
    final comprimentos = _comprimentos(_segmentos(size));
    final total = comprimentos.fold<double>(0, (soma, c) => soma + c);

    final resultado = <double>[0];
    var acumulado = 0.0;

    for (final comprimento in comprimentos) {
      acumulado += comprimento;
      resultado.add(total == 0 ? 1 : acumulado / total);
    }

    return resultado;
  }

  void _desenharMapa(Canvas canvas, Size size) {
    final linhaFina = Paint()
      ..color = Colors.white.withValues(alpha: 0.04)
      ..strokeWidth = 1;

    const passo = 44.0;

    for (var x = passo; x < size.width; x += passo) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linhaFina);
    }

    for (var y = passo; y < size.height; y += passo) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linhaFina);
    }

    final avenida = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(0, size.height * 0.42),
      Offset(size.width, size.height * 0.20),
      avenida,
    );

    canvas.drawLine(
      Offset(size.width * 0.46, 0),
      Offset(size.width * 0.38, size.height),
      avenida,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    _desenharMapa(canvas, size);

    final segmentos = _segmentos(size);
    final comprimentos = _comprimentos(segmentos);
    final total = comprimentos.fold<double>(0, (soma, c) => soma + c);

    final pincelBase = Paint()
      ..color = Colors.white.withValues(alpha: 0.10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    final pincelRota = Paint()
      ..color = _azulRota
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    for (final segmento in segmentos) {
      canvas.drawPath(segmento, pincelBase);
    }

    // Parte já percorrida
    final distanciaAtual = total * progresso;
    var restante = distanciaAtual;
    Offset? posicaoAtual;

    for (var i = 0; i < segmentos.length && restante > 0; i++) {
      final metrica = segmentos[i].computeMetrics().first;
      final trecho = math.min(restante, metrica.length);

      canvas.drawPath(metrica.extractPath(0, trecho), pincelRota);

      posicaoAtual = metrica.getTangentForOffset(trecho)?.position;
      restante -= trecho;
    }

    // Paradas (a base sempre aparece; as demais surgem ao serem alcançadas)
    var acumulado = 0.0;

    for (var i = 0; i < paradas.length; i++) {
      if (i > 0) acumulado += comprimentos[i - 1];

      final centro = Offset(
        paradas[i].dx * size.width,
        paradas[i].dy * size.height,
      );

      final t = i == 0
          ? 1.0
          : ((distanciaAtual - acumulado) / 60).clamp(0.0, 1.0).toDouble();

      if (t <= 0) continue;

      final suave = Curves.easeOutBack.transform(t);

      canvas.drawCircle(
        centro,
        13 * suave,
        Paint()..color = _azulRota.withValues(alpha: 0.22),
      );

      canvas.drawCircle(
        centro,
        6 * suave,
        Paint()..color = i == 0 ? Colors.white : _azulRota,
      );
    }

    // Marcador do técnico durante o deslocamento
    if (posicaoAtual != null && progresso < 1) {
      canvas.drawCircle(
        posicaoAtual,
        15,
        Paint()..color = _azulRota.withValues(alpha: 0.25),
      );

      canvas.drawCircle(posicaoAtual, 5.5, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _RotaPainter antigo) {
    return antigo.progresso != progresso;
  }
}