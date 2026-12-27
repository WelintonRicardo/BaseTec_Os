import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'feriados.dart';

/// ======================================================
/// SERVIÇO DE FERIADOS DA BASE
/// ======================================================
///
/// Descobre a cidade/UF da empresa do usuário logado e junta:
/// nacionais + estaduais (lista base) + os cadastrados pelo gestor.
/// O resultado fica em memória e é compartilhado pelos calendários.

class FeriadosService extends ChangeNotifier {
  FeriadosService._();

  static final FeriadosService instancia = FeriadosService._();

  final SupabaseClient _supabase = Supabase.instance.client;

  Future<void>? _futuro;

  String? empresaId;
  String? cidade;
  String? uf;

  List<Feriado> _locais = [];

  List<Feriado> get locais => List.unmodifiable(_locais);

  String get descricaoBase {
    final partes = <String>[
      if ((cidade ?? '').isNotEmpty) cidade!,
      if ((uf ?? '').isNotEmpty) uf!,
    ];

    return partes.isEmpty ? 'Base sem endereço cadastrado' : partes.join(' / ');
  }

  final Map<int, List<Feriado>> _cacheNacionais = {};

  Future<void> carregar({bool forcar = false}) {
    if (forcar) _futuro = null;

    return _futuro ??= _carregar().catchError((Object e) {
      debugPrint('ERRO AO CARREGAR FERIADOS: $e');
      // Permite nova tentativa na próxima chamada.
      _futuro = null;
    });
  }

  /// Chamar ao trocar de usuário (logout/login).
  void limpar() {
    _futuro = null;
    empresaId = null;
    cidade = null;
    uf = null;
    _locais = [];
    notifyListeners();
  }

  Future<void> _carregar() async {
    final uid = _supabase.auth.currentUser?.id;

    if (uid == null) throw Exception('Usuário não autenticado.');

    String? idEmpresa;

    final perfil = await _supabase
        .from('perfis')
        .select('empresa_id')
        .eq('user_id', uid)
        .maybeSingle();

    idEmpresa = perfil?['empresa_id']?.toString();

    if (idEmpresa == null) {
      final tecnico = await _supabase
          .from('tecnicos')
          .select('empresa_id')
          .eq('user_id', uid)
          .maybeSingle();

      idEmpresa = tecnico?['empresa_id']?.toString();
    }

    if (idEmpresa == null) throw Exception('Empresa não encontrada.');

    final empresa = await _supabase
        .from('empresas')
        .select('cidade, estado')
        .eq('id', idEmpresa)
        .maybeSingle();

    final locais = await _supabase
        .from('feriados_locais')
        .select()
        .eq('empresa_id', idEmpresa)
        .order('data');

    empresaId = idEmpresa;
    cidade = empresa?['cidade']?.toString().trim();
    uf = normalizarUf(empresa?['estado']);

    _locais = [
      for (final item in locais)
        if (DateTime.tryParse(item['data'].toString()) != null)
          Feriado(
            id: item['id'].toString(),
            data: DateTime.parse(item['data'].toString()),
            nome: (item['nome'] ?? '').toString(),
            tipo: item['tipo'] == 'estadual'
                ? TipoFeriado.estadual
                : TipoFeriado.municipal,
            recorrente: item['recorrente'] == true,
          ),
    ];

    notifyListeners();
  }

  /// Todos os feriados que caem no dia (pode haver mais de um).
  List<Feriado> doDia(DateTime dia) {
    final nacionais = _cacheNacionais.putIfAbsent(
      dia.year,
      () => feriadosNacionais(dia.year),
    );

    return [
      for (final f in nacionais)
        if (f.data.month == dia.month && f.data.day == dia.day) f,
      ...feriadosEstaduaisDoDia(uf, dia),
      for (final f in _locais)
        if (f.data.month == dia.month &&
            f.data.day == dia.day &&
            (f.recorrente || f.data.year == dia.year))
          f,
    ];
  }

  // ====================================================
  // CADASTRO (gestor)
  // ====================================================

  Future<void> adicionarLocal({
    required DateTime data,
    required String nome,
    required TipoFeriado tipo,
    required bool recorrente,
  }) async {
    if (empresaId == null) await carregar(forcar: true);

    if (empresaId == null) {
      throw Exception('Empresa não encontrada.');
    }

    final mm = data.month.toString().padLeft(2, '0');
    final dd = data.day.toString().padLeft(2, '0');

    await _supabase.from('feriados_locais').insert({
      'empresa_id': empresaId,
      'data': '${data.year}-$mm-$dd',
      'nome': nome.trim(),
      'tipo': tipo == TipoFeriado.estadual ? 'estadual' : 'municipal',
      'recorrente': recorrente,
    });

    await carregar(forcar: true);
  }

  Future<void> removerLocal(String id) async {
    await _supabase.from('feriados_locais').delete().eq('id', id);

    await carregar(forcar: true);
  }
}
