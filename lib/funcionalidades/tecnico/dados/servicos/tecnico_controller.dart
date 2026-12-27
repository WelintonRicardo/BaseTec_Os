import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Cadastro e login de técnicos.
///
/// O cadastro é feito pelo servidor (função "cadastrar-tecnico"): ele
/// descobre a empresa do gestor logado, confere o limite do plano e cria
/// o login do técnico sem trocar a sessão do gestor.
class TecnicoController {
  final SupabaseClient _supabase = Supabase.instance.client;

  final ValueNotifier<bool> loading = ValueNotifier(false);
  final ValueNotifier<String?> error = ValueNotifier(null);
  final ValueNotifier<bool> success = ValueNotifier(false);

  // =========================
  // VALIDAÇÕES
  // =========================

  String? validateRequired(String? v) {
    if (v == null || v.trim().isEmpty) {
      return 'Campo obrigatório';
    }
    return null;
  }

  String? validateEmail(String? v) {
    if (v == null || v.trim().isEmpty) {
      return 'Email obrigatório';
    }

    final regex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

    if (!regex.hasMatch(v.trim())) {
      return 'Email inválido';
    }

    return null;
  }

  String? validatePassword(String? v) {
    if (v == null || v.isEmpty) {
      return 'Senha obrigatória';
    }

    if (v.length < 8) {
      return 'Senha deve ter ao menos 8 caracteres';
    }

    return null;
  }

  // =========================
  // CADASTRO TÉCNICO
  // =========================

  Future<void> cadastrarTecnico({
    required String nome,
    required String email,
    required String senha,
    required String cpfRg,
    String? telefone,
    String? cidade,
    String? estado,
    String? rua,
    String? numero,
    String? complemento,
  }) async {
    if (loading.value) return;

    final emailErr = validateEmail(email);

    if (emailErr != null) {
      error.value = emailErr;
      return;
    }

    final passErr = validatePassword(senha);

    if (passErr != null) {
      error.value = passErr;
      return;
    }

    if (validateRequired(nome) != null) {
      error.value = 'Nome obrigatório';
      return;
    }

    if (validateRequired(cpfRg) != null) {
      error.value = 'CPF/RG obrigatório';
      return;
    }

    if (_supabase.auth.currentUser == null) {
      error.value = 'Usuário não autenticado.';
      return;
    }

    loading.value = true;
    error.value = null;
    success.value = false;

    try {
      // Localização da residência: o cadastro do técnico não tem CEP,
      // então ela é preenchida depois, junto com o endereço completo.
      const double? latitudeResidencia = null;
      const double? longitudeResidencia = null;

      final resposta = await _supabase.functions.invoke(
        'cadastrar-tecnico',
        body: {
          'nome': nome.trim(),
          'email': email.trim().toLowerCase(),
          'senha': senha,
          'cpf_rg': cpfRg.trim(),
          'telefone': telefone?.trim(),
          'cidade': cidade?.trim(),
          'rua': rua?.trim(),
          'numero': numero?.trim(),
          'complemento': complemento?.trim(),
          'latitude_residencia': latitudeResidencia,
          'longitude_residencia': longitudeResidencia,
        },
      );

      final dados = resposta.data;

      if (dados is! Map || dados['ok'] != true) {
        throw Exception(
          dados is Map && dados['erro'] != null
              ? dados['erro'].toString()
              : 'Resposta inesperada do servidor.',
        );
      }

      success.value = true;
    } catch (e) {
      error.value = _mensagemDeErro(e);
    } finally {
      loading.value = false;
    }
  }

  /// Lê a mensagem enviada pelo servidor (sem depender do tipo do pacote).
  String _mensagemDeErro(Object e) {
    debugPrint('ERRO cadastrar-tecnico: $e');

    dynamic detalhes;
    int? status;

    try {
      detalhes = (e as dynamic).details;
    } catch (_) {}

    try {
      status = (e as dynamic).status as int?;
    } catch (_) {}

    // Mensagem clara enviada pela função.
    if (detalhes is Map && detalhes['erro'] != null) {
      return detalhes['erro'].toString();
    }

    if (status == 404) {
      return 'A função de cadastro ainda não foi publicada no servidor '
          '(cadastrar-tecnico).';
    }

    if (status == 401) {
      return 'Sua sessão expirou. Saia e entre novamente.';
    }

    final texto = e.toString().toLowerCase();

    if (texto.contains('failed to fetch') ||
        texto.contains('clientexception') ||
        texto.contains('socket') ||
        texto.contains('failed host lookup')) {
      return 'Não foi possível falar com o servidor. Verifique a internet '
          'e se a função "cadastrar-tecnico" foi publicada.';
    }

    return 'Não foi possível cadastrar o técnico '
        '(${status ?? 'erro'}): ${detalhes ?? e}';
  }

  // =========================
  // LOGIN
  // =========================

  Future<void> loginTecnico({
    required String email,
    required String senha,
  }) async {
    loading.value = true;
    error.value = null;

    try {
      await _supabase.auth.signInWithPassword(email: email, password: senha);

      success.value = true;
    } catch (e) {
      error.value = 'Erro ao fazer login: $e';
    } finally {
      loading.value = false;
    }
  }

  // =========================
  // LOGOUT
  // =========================

  Future<void> logout() async {
    await _supabase.auth.signOut();
  }

  void dispose() {
    loading.dispose();
    error.dispose();
    success.dispose();
  }
}