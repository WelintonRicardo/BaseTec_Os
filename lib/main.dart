
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'arquitetura/app_bootstrap.dart';

import 'funcionalidades/autenticacao/dados/repositorios/auth_repository.dart';
import 'funcionalidades/autenticacao/controle/login_cubit.dart';

import 'funcionalidades/ordens_servico/controle/controle_os_cubit.dart';

import 'funcionalidades/autenticacao/apresentacao/telas/tela_login.dart';
import 'funcionalidades/autenticacao/apresentacao/telas/tela_recuperar_senha.dart';

import 'funcionalidades/adm/apresentacao/telas/tela_admin.dart';
import 'funcionalidades/tecnico/apresentacao/telas/tela_tecnico.dart';

import 'funcionalidades/autenticacao/sessao_unica/sessao_unica.dart';
import 'funcionalidades/autenticacao/sessao_unica/tela_perfil_em_uso.dart';

import 'servicos/auth_service.dart';

import 'funcionalidades/equipe/aviso_jornada.dart';
import 'funcionalidades/equipe/sessao_trabalho_service.dart';

import 'funcionalidades/configuracoes/assinatura/dados/gestao_assinatura_repositorio.dart';
import 'funcionalidades/configuracoes/apresentacao/telas/tela_bloqueio_acesso.dart';
import 'funcionalidades/configuracoes/apresentacao/telas/tela_minha_assinatura.dart';
import 'web/os_visualizador_page.dart';
import 'funcionalidades/orcamentos/apresentacao/telas/orcamento_publico_page.dart';

import 'compartilhado/tema/app_theme.dart';
import 'compartilhado/tema/theme_controller.dart';
import 'compartilhado/tema/filtro_modo_claro.dart';
import 'compartilhado/upgrade/upgrade_global.dart';
import 'compartilhado/alerta/aviso_plataforma.dart';
import 'compartilhado/regras/status_os_empresa.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppBootstrap.initialize();

  // Ajustes do aviso sonoro guardados no aparelho (versão app).
  await AvisoPlataforma.iniciar();

  // Nome e cor dos status da OS escolhidos pela empresa.
  StatusOsEmpresa.atual.iniciar();

  runApp(const BaseTecApp());
}

class BaseTecApp extends StatelessWidget {
  const BaseTecApp({super.key});

  @override
  Widget build(BuildContext context) {
    final authRepository = AuthRepository();

    return ChangeNotifierProvider(
      create: (_) => ThemeController()..carregar(),
      child: Consumer<ThemeController>(
        builder: (context, themeController, _) {
          return MultiRepositoryProvider(
            providers: [
              RepositoryProvider<AuthRepository>.value(
                value: authRepository,
              ),
            ],
            child: MultiBlocProvider(
              providers: [
                BlocProvider<LoginCubit>(
                  create: (_) => LoginCubit(authRepository),
                ),
                BlocProvider<ControleOSCubit>(
                  create: (_) => ControleOSCubit(),
                ),
              ],
              child: MaterialApp(
                navigatorKey: UpgradeGlobal.navigatorKey,
                debugShowCheckedModeBanner: false,
                title: 'BaseTec ERP',
                theme: AppTheme.dark,
                darkTheme: AppTheme.dark,
                // O visual do app é desenhado em tons escuros; o modo claro é
                // aplicado por FiltroModoClaro (ver compartilhado/tema).
                themeMode: ThemeMode.dark,
                builder: (context, child) => ModoVisual(
                  escuro: themeController.isDark,
                  child: FiltroModoClaro.aplicar(
                    escuro: themeController.isDark,
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
                localizationsDelegates: const [
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: const [
                  Locale('pt', 'BR'),
                ],
                home: const AuthGate(),
              ),
            ),
          );
        },
      ),
    );
  }
}

// =========================================================
// AUTENTICAÇÃO E REDIRECIONAMENTO
// =========================================================

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  StreamSubscription<AuthState>? _authSubscription;

  late Future<Widget> _telaFuture;

  bool _avisoJornadaPendente = false;

  // Verdadeiro quando o usuário chegou pelo link "esqueci a senha".
  bool _recuperandoSenha = abriuPeloLinkDeRecuperacao();

  @override
  void initState() {
    super.initState();

    _telaFuture = _verificarTela();

    if (_recuperandoSenha) {
      unawaited(_garantirSessaoDoLink());
    }

    _authSubscription = Supabase.instance.client.auth.onAuthStateChange
        .listen((estado) {
      if (estado.event == AuthChangeEvent.passwordRecovery) {
        _recuperandoSenha = true;
      }

      // Sem login: encerra os sinais da jornada (a saída já foi registrada
      // antes do signOut quando o funcionário tocou em Sair).
      if (estado.session == null) {
        SessaoTrabalhoService.instancia.parar();
        SessaoUnica.instancia.parar();
      }

      if (!mounted) return;

      setState(() {
        _telaFuture = _verificarTela();
      });
    });
  }

  // =======================================================
  // LINK "ESQUECI A SENHA"
  // =======================================================
  // O Supabase normalmente troca o código do link por uma sessão sozinho.
  // Se isso não acontecer, tentamos uma vez e avisamos o motivo.

  Future<void> _garantirSessaoDoLink() async {
    final auth = Supabase.instance.client.auth;
    final codigo = Uri.base.queryParameters['code'];

    await Future.delayed(const Duration(seconds: 3));

    if (!mounted || auth.currentSession != null) return;

    String? erro;

    if (codigo == null) {
      erro = 'o link veio sem o código de segurança';
    } else {
      try {
        await auth.exchangeCodeForSession(codigo);
      } catch (e) {
        erro = e.toString();
        debugPrint('RECUPERAR SENHA (link): $e');
      }
    }

    if (!mounted) return;

    if (auth.currentSession != null) {
      setState(() => _telaFuture = _verificarTela());
      return;
    }

    _recuperandoSenha = false;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 12),
          content: Text(
            'Link inválido ou expirado. Peça um novo em "Esqueceu a senha?" '
            'e abra no mesmo navegador.'
            '${kDebugMode ? '\n[teste] $erro' : ''}',
          ),
        ),
      );
  }

  // =======================================================
  // IDENTIFICAR TELA DO USUÁRIO
  // =======================================================

  Future<Widget> _verificarTela() async {
    // Link de compartilhamento de OS é uma página pública temporária. O token
    // é validado pela Edge Function antes de qualquer dado ou mídia ser lido.
    final tokenCompartilhamento = Uri.base.queryParameters['os_compartilhada'];
    if (tokenCompartilhamento != null && tokenCompartilhamento.isNotEmpty) {
      return OsVisualizadorPage(token: tokenCompartilhamento);
    }

    // Link do orçamento: o cliente vê e responde sem login.
    final tokenOrcamento = Uri.base.queryParameters['orcamento'];
    if (tokenOrcamento != null && tokenOrcamento.isNotEmpty) {
      return OrcamentoPublicoPage(token: tokenOrcamento);
    }

    final user = Supabase.instance.client.auth.currentUser;

    if (user == null) {
      UpgradeGlobal.definirUsuario(ehGestor: false);
      return const TelaLogin();
    }

    // Veio pelo link do e-mail: primeiro define a nova senha.
    if (_recuperandoSenha) {
      UpgradeGlobal.definirUsuario(ehGestor: false);
      return TelaNovaSenha(
        aoConcluir: () {
          if (!mounted) return;

          setState(() {
            _recuperandoSenha = false;
            _telaFuture = _verificarTela();
          });
        },
      );
    }

    // Um aparelho por perfil (vale para login novo e para login salvo).
    final sessao = await SessaoUnica.instancia.entrar();

    if (sessao.situacao == SituacaoSessao.emUso) {
      UpgradeGlobal.definirUsuario(ehGestor: false);
      return TelaPerfilEmUso(resposta: sessao, aoEntrar: _tentarNovamente);
    }

    if (sessao.situacao == SituacaoSessao.encerrada) {
      UpgradeGlobal.definirUsuario(ehGestor: false);
      unawaited(SessaoUnica.instancia.desconectar(sessao.aparelho));
      return const TelaLogin();
    }

    final acesso = await AuthService.getUserRole();

    final Widget tela;

    // O botão de upgrade é exclusivo do gestor (dono da empresa).
    UpgradeGlobal.definirUsuario(
      ehGestor: acesso == 'gestor' || acesso == 'admin',
    );

    switch (acesso) {
      case 'tecnico':
        tela = const TelaTecnico();
        break;

      case 'admin':
      case 'gestor':
      case 'administrador':
        tela = const TelaAdmin();
        break;

      default:
        throw Exception(
          'Não foi possível identificar o nível de acesso '
          'deste usuário. Verifique o cadastro em técnicos e perfis.',
        );
    }

    // Jornada: registra a entrada de técnicos e administradores
    // (o gestor não é monitorado). Falhas aqui nunca impedem o acesso.
    if (acesso == 'tecnico' || acesso == 'administrador') {
      _avisoJornadaPendente = true;
      unawaited(SessaoTrabalhoService.instancia.iniciar());
    }

    // Teste grátis acabado, assinatura cancelada ou pagamento em atraso:
    // a regra vem do banco (meu_acesso). Se não puder consultar, não bloqueia.
    final situacao = await GestaoAssinaturaRepositorio().meuAcesso();

    if (!situacao.liberado) {
      return TelaBloqueioAcesso(
        mensagem: situacao.mensagem ??
            'Regularize a assinatura para continuar usando o BaseTec OS.',
        podePagar: situacao.podePagar,
        aoVerificar: _tentarNovamente,
      );
    }

    if (situacao.emCarencia && situacao.podePagar) {
      return _ComAvisoCobranca(
        mensagem: situacao.mensagem ?? 'Pagamento em atraso.',
        child: tela,
      );
    }

    return tela;
  }

  // =======================================================
  // TENTAR NOVAMENTE
  // =======================================================

  void _tentarNovamente() {
    setState(() {
      _telaFuture = _verificarTela();
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Widget>(
      future: _telaFuture,
      builder: (context, snapshot) {
        // =================================================
        // CARREGANDO
        // =================================================

        if (snapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            body: const Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        // =================================================
        // ERRO DE IDENTIFICAÇÃO
        // =================================================

        if (snapshot.hasError) {
          return Scaffold(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 56,
                        color: Colors.orange,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Não foi possível identificar seu acesso',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        snapshot.error.toString(),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton.icon(
                        onPressed: _tentarNovamente,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Tentar novamente'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        // =================================================
        // TELA IDENTIFICADA
        // =================================================

        if (snapshot.hasData) {
          if (_avisoJornadaPendente) {
            _avisoJornadaPendente = false;

            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) AvisoJornada.mostrarSeNecessario(context);
            });
          }

          return snapshot.data!;
        }

        return const TelaLogin();
      },
    );
  }
}


// =========================================================
// FAIXA DE AVISO DE COBRANÇA (pagamento em atraso, dentro da tolerância)
// =========================================================

class _ComAvisoCobranca extends StatelessWidget {
  const _ComAvisoCobranca({required this.mensagem, required this.child});

  final String mensagem;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: Colors.orange.shade800,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      mensagem,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const TelaMinhaAssinatura(),
                      ),
                    ),
                    child: const Text('Regularizar',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: child,
          ),
        ),
      ],
    );
  }
}
