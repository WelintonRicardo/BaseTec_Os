
import 'dart:async';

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

import 'funcionalidades/adm/apresentacao/telas/tela_admin.dart';
import 'funcionalidades/tecnico/apresentacao/telas/tela_tecnico.dart';

import 'servicos/auth_service.dart';

import 'compartilhado/tema/app_theme.dart';
import 'compartilhado/tema/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppBootstrap.initialize();

  runApp(const BaseTecApp());
}

class BaseTecApp extends StatelessWidget {
  const BaseTecApp({super.key});

  @override
  Widget build(BuildContext context) {
    final authRepository = AuthRepository();

    return ChangeNotifierProvider(
      create: (_) => ThemeController(),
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
                debugShowCheckedModeBanner: false,
                title: 'BaseTec ERP',
                theme: AppTheme.light,
                darkTheme: AppTheme.dark,
                themeMode: themeController.isDark
                    ? ThemeMode.dark
                    : ThemeMode.light,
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

  @override
  void initState() {
    super.initState();

    _telaFuture = _verificarTela();

    _authSubscription = Supabase.instance.client.auth.onAuthStateChange
        .listen((_) {
      if (!mounted) return;

      setState(() {
        _telaFuture = _verificarTela();
      });
    });
  }

  // =======================================================
  // IDENTIFICAR TELA DO USUÁRIO
  // =======================================================

  Future<Widget> _verificarTela() async {
    final user = Supabase.instance.client.auth.currentUser;

    if (user == null) {
      return const TelaLogin();
    }

    final acesso = await AuthService.getUserRole();

    switch (acesso) {
      case 'tecnico':
        return const TelaTecnico();

      case 'admin':
      case 'gestor':
        return const TelaAdmin();

      default:
        throw Exception(
          'Não foi possível identificar o nível de acesso '
          'deste usuário. Verifique o cadastro em técnicos e perfis.',
        );
    }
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
          return snapshot.data!;
        }

        return const TelaLogin();
      },
    );
  }
}
