
import 'package:flutter_bloc/flutter_bloc.dart';

import '../dados/repositorios/auth_repository.dart';

abstract class LoginState {}

class LoginInitial extends LoginState {}

class LoginLoading extends LoginState {}

class LoginSuccess extends LoginState {}

class LoginError extends LoginState {
  final String mensagem;

  LoginError(this.mensagem);
}

class LoginCubit extends Cubit<LoginState> {
  final AuthRepository _repository;

  LoginCubit(this._repository) : super(LoginInitial());

  Future<void> logar(String email, String password) async {
    if (state is LoginLoading) return;

    emit(LoginLoading());

    try {
      await _repository.login(email, password);

      if (isClosed) return;

      emit(LoginSuccess());
    } catch (e) {
      if (isClosed) return;

      emit(
        LoginError(
          'Erro ao acessar: verifique suas credenciais e tente novamente.',
        ),
      );
    }
  }

  Future<void> sair() async {
    try {
      await _repository.logout();
    } catch (e) {
      if (!isClosed) {
        emit(LoginError('Não foi possível encerrar a sessão.'));
      }
    }
  }
}
