import 'package:flutter/foundation.dart';

import '../dados/lancamento.dart';
import '../dados/plano_assinatura.dart';
import '../dados/planos_repositorio.dart';

/// Estado da tela de planos: lista vinda do Supabase e simulador de equipe.
class PlanosController extends ChangeNotifier {
  PlanosController({PlanosRepositorio? repositorio})
      : _repositorio = repositorio ?? PlanosRepositorio();

  final PlanosRepositorio _repositorio;

  static const int tecnicosMinimo = 1;
  static const int tecnicosMaximo = 50;

  static const int osMinimoSimulador = 10;
  static const int osMaximoSimulador = 600;
  static const int osPasso = 10;

  List<PlanoAssinatura> _planos = const [];
  Lancamento _lancamento = Lancamento.inativo;
  bool _carregando = true;
  String? _erro;

  bool _anual = false;
  int _tecnicos = 1;
  int _osPorCiclo = 50;
  bool _simuladorAlterado = false;

  bool _descartado = false;

  // ===================================================
  // LEITURA
  // ===================================================

  List<PlanoAssinatura> get planos => _planos;

  Lancamento get lancamento => _lancamento;

  bool get carregando => _carregando;

  String? get erro => _erro;

  int get tecnicos => _tecnicos;

  /// true = plano anual (paga 10 meses, usa 12).
  bool get anual => _anual;

  int get osPorCiclo => _osPorCiclo;

  /// Indica se o usuário já mexeu no simulador.
  bool get simuladorAlterado => _simuladorAlterado;

  /// Menor valor mensal entre os planos que comportam a equipe
  /// e o volume de OS informados no simulador.
  PlanoAssinatura? get planoIdeal {
    PlanoAssinatura? melhor;

    for (final plano in _planos) {
      if (!plano.comportaTecnicos(_tecnicos) ||
          !plano.comportaOs(_osPorCiclo)) {
        continue;
      }

      if (melhor == null ||
          plano.totalMensal(_tecnicos) < melhor.totalMensal(_tecnicos)) {
        melhor = plano;
      }
    }

    return melhor;
  }

  /// Valor do técnico adicional, quando é o mesmo em todos os planos
  /// que permitem técnicos adicionais. Caso contrário, retorna null.
  double? get precoTecnicoAdicionalUnico {
    final precos = _planos
        .where((plano) => plano.permiteTecnicoAdicional)
        .map((plano) => plano.precoTecnicoAdicional)
        .toSet();

    return precos.length == 1 ? precos.first : null;
  }

  // ===================================================
  // AÇÕES
  // ===================================================

  Future<void> carregar() async {
    _carregando = true;
    _erro = null;
    _notificar();

    try {
      final lista = await _repositorio.listarAtivos();
      _lancamento = await _repositorio.lancamento();

      _planos = lista;

      if (lista.isEmpty) {
        _erro = 'Nenhum plano disponível no momento.';
      }
    } catch (e, stack) {
      debugPrint('ERRO AO CARREGAR PLANOS: $e');
      debugPrint('$stack');

      _erro = 'Não foi possível carregar os planos. '
          'Verifique sua conexão e tente novamente.';
    } finally {
      _carregando = false;
      _notificar();
    }
  }

  void definirAnual(bool valor) {
    if (valor == _anual) return;

    _anual = valor;
    _notificar();
  }

  void definirTecnicos(int valor) {
    final ajustado = valor.clamp(tecnicosMinimo, tecnicosMaximo).toInt();

    if (ajustado == _tecnicos) return;

    _tecnicos = ajustado;
    _simuladorAlterado = true;
    _notificar();
  }

  void definirOsPorCiclo(int valor) {
    final arredondado = ((valor / osPasso).round()) * osPasso;

    final ajustado =
        arredondado.clamp(osMinimoSimulador, osMaximoSimulador).toInt();

    if (ajustado == _osPorCiclo) return;

    _osPorCiclo = ajustado;
    _simuladorAlterado = true;
    _notificar();
  }

  // ===================================================
  // INTERNO
  // ===================================================

  void _notificar() {
    if (!_descartado) notifyListeners();
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}