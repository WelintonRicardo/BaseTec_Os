import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'services/location_service.dart';

/// Horário de funcionamento de um dia (minutos desde 00:00).
class HorarioDia {
  const HorarioDia({
    required this.aberto,
    required this.abreMin,
    required this.fechaMin,
  });

  final bool aberto;
  final int abreMin;
  final int fechaMin;
}

/// Configurações de rotas, GPS e expediente da empresa
/// (tabelas empresa_config_rotas e empresa_horarios).
///
/// Sem configuração salva, valem os valores que o app já usava antes
/// (30 km/h, expediente 08h–17h, precisão 50 m), então nada muda para
/// quem ainda não mexeu nas telas de Configurações.
class ConfigRotaEmpresa {
  const ConfigRotaEmpresa({
    this.velocidadeKmh = 40,
    this.margemTransitoPct = 10,
    this.tempoServicoPadraoMin = 60,
    this.intervaloEntreOsMin = 10,
    this.considerarRetorno = true,
    this.criterioOrdenacao = 'menor_distancia',
    this.exigirDeslocamentoAntesExecucao = false,
    this.precisaoMaximaM = 50,
    this.intervaloCheckpointS = 60,
    this.pontoPartida = 'residencia_tecnico',
    this.pontoRetorno = 'mesmo_da_partida',
    this.encerrarAoChegar = true,
    this.raioChegadaM = 100,
    this.valorKm = 0,
    this.aprenderTempoServico = true,
    this.temposAprendidos = const {},
    this.baseLat,
    this.baseLng,
    this.horarios = const {},
  });

  final double velocidadeKmh;
  final int margemTransitoPct;
  final int tempoServicoPadraoMin;
  final int intervaloEntreOsMin;
  final bool considerarRetorno;

  /// 'menor_distancia' ou 'horario'.
  final String criterioOrdenacao;
  final bool exigirDeslocamentoAntesExecucao;
  final int precisaoMaximaM;
  final int intervaloCheckpointS;

  /// 'residencia_tecnico' ou 'base_empresa'.
  final String pontoPartida;

  /// 'mesmo_da_partida', 'residencia_tecnico' ou 'base_empresa'.
  final String pontoRetorno;
  final bool encerrarAoChegar;
  final int raioChegadaM;

  /// Custo da empresa por km rodado (combustível/reembolso).
  final double valorKm;

  /// Usa o tempo real de cada tipo de serviço (últimos 120 dias).
  final bool aprenderTempoServico;

  /// tipo de serviço (minúsculo) -> minutos típicos nesta empresa.
  final Map<String, int> temposAprendidos;
  final double? baseLat;
  final double? baseLng;

  /// Chave = dia da semana (0 = domingo ... 6 = sábado).
  final Map<int, HorarioDia> horarios;

  static const int _expedienteInicioPadraoMin = 8 * 60;
  static const int _expedienteFimPadraoMin = 17 * 60;

  /// Início do expediente no dia de [data].
  DateTime inicioDoDia(DateTime data) {
    final h = _horarioUtil(data);
    final min = h?.abreMin ?? _expedienteInicioPadraoMin;

    return DateTime(data.year, data.month, data.day, min ~/ 60, min % 60);
  }

  /// Último horário em que um atendimento pode começar no dia de [data].
  DateTime fimDoDia(DateTime data) {
    final h = _horarioUtil(data);
    final min = h?.fechaMin ?? _expedienteFimPadraoMin;

    return DateTime(data.year, data.month, data.day, min ~/ 60, min % 60);
  }

  /// Onde o dia do técnico começa, conforme a escolha do gestor.
  /// Se o endereço escolhido não tiver coordenadas, usa o outro.
  ({double lat, double lng})? partidaPara(Map<String, dynamic> tecnico) {
    return _ponto(pontoPartida, tecnico);
  }

  /// Para onde o técnico volta no fim do dia.
  ({double lat, double lng})? retornoPara(Map<String, dynamic> tecnico) {
    if (pontoRetorno == 'mesmo_da_partida') return partidaPara(tecnico);

    return _ponto(pontoRetorno, tecnico);
  }

  ({double lat, double lng})? _ponto(
    String escolha,
    Map<String, dynamic> tecnico,
  ) {
    final casa = _coord(tecnico['latitude_residencia'], tecnico['longitude_residencia']);
    final base = _coord(baseLat, baseLng);

    return escolha == 'base_empresa' ? (base ?? casa) : (casa ?? base);
  }

  static ({double lat, double lng})? _coord(dynamic lat, dynamic lng) {
    final a = lat is num ? lat.toDouble() : double.tryParse('${lat ?? ''}');
    final b = lng is num ? lng.toDouble() : double.tryParse('${lng ?? ''}');

    if (a == null || b == null || (a == 0 && b == 0)) return null;

    return (lat: a, lng: b);
  }

  // Dia fechado ou horário inválido: usa o padrão em vez de travar a agenda.
  HorarioDia? _horarioUtil(DateTime data) {
    final h = horarios[data.weekday % 7]; // DateTime: 7 = domingo -> 0

    if (h == null || !h.aberto || h.fechaMin <= h.abreMin) return null;

    return h;
  }

  // -------------------------------------------------------------------
  // Leitura (com cache de 5 minutos)
  // -------------------------------------------------------------------

  static ConfigRotaEmpresa _atual = const ConfigRotaEmpresa();
  static DateTime? _carregadoEm;
  static Future<ConfigRotaEmpresa>? _emAndamento;

  /// Último valor carregado (ou o padrão antigo, se ainda não carregou).
  static ConfigRotaEmpresa get atual => _atual;

  /// Esquece o cache (use depois de salvar as configurações).
  static void invalidar() {
    _carregadoEm = null;
  }

  static Future<ConfigRotaEmpresa> carregar({bool forcar = false}) {
    final quando = _carregadoEm;

    if (!forcar &&
        quando != null &&
        DateTime.now().difference(quando) < const Duration(minutes: 5)) {
      return Future.value(_atual);
    }

    return _emAndamento ??= _buscar().whenComplete(() => _emAndamento = null);
  }

  static int _minutos(dynamic texto, int padrao) {
    final partes = texto?.toString().split(':');

    if (partes == null || partes.length < 2) return padrao;

    final h = int.tryParse(partes[0]);
    final m = int.tryParse(partes[1]);

    if (h == null || m == null) return padrao;

    return h * 60 + m;
  }

  static Future<ConfigRotaEmpresa> _buscar() async {
    try {
      final db = Supabase.instance.client;

      final r = await db.from('empresa_config_rotas').select().limit(1).maybeSingle();

      final linhas = await db.from('empresa_horarios').select();
      final horarios = <int, HorarioDia>{};

      for (final l in linhas) {
        final dia = (l['dia_semana'] as num?)?.toInt();

        if (dia == null) continue;

        horarios[dia] = HorarioDia(
          aberto: l['aberto'] != false,
          abreMin: _minutos(l['abre'], _expedienteInicioPadraoMin),
          fechaMin: _minutos(l['fecha'], _expedienteFimPadraoMin),
        );
      }

      num n(dynamic v, num padrao) => v is num ? v : padrao;

      final partida = (r?['ponto_partida'] ?? 'residencia_tecnico').toString();
      final retorno = (r?['ponto_retorno'] ?? 'mesmo_da_partida').toString();

      // Só busca a base se alguma escolha precisar dela.
      ({double lat, double lng})? base;

      if (partida == 'base_empresa' || retorno == 'base_empresa') {
        base = await _carregarBase(db);
      }

      final aprender = r?['aprender_tempo_servico'] != false;
      final tempos = aprender ? await _carregarTempos(db) : <String, int>{};

      _atual = r == null
          ? ConfigRotaEmpresa(horarios: horarios, temposAprendidos: tempos)
          : ConfigRotaEmpresa(
              velocidadeKmh: n(r['velocidade_media_kmh'], 40).toDouble(),
              margemTransitoPct: n(r['margem_transito_pct'], 10).toInt(),
              tempoServicoPadraoMin: n(r['tempo_servico_padrao_min'], 60).toInt(),
              intervaloEntreOsMin: n(r['intervalo_entre_os_min'], 10).toInt(),
              considerarRetorno: r['considerar_retorno'] != false,
              criterioOrdenacao:
                  (r['criterio_ordenacao'] ?? 'menor_distancia').toString(),
              exigirDeslocamentoAntesExecucao:
                  r['exigir_deslocamento_antes_execucao'] == true,
              precisaoMaximaM: n(r['precisao_maxima_m'], 50).toInt(),
              intervaloCheckpointS: n(r['intervalo_checkpoint_s'], 60).toInt(),
              pontoPartida: partida,
              pontoRetorno: retorno,
              encerrarAoChegar: r['encerrar_ao_chegar'] != false,
              raioChegadaM: n(r['raio_chegada_m'], 100).toInt(),
              valorKm: n(r['valor_km'], 0).toDouble(),
              aprenderTempoServico: aprender,
              temposAprendidos: tempos,
              baseLat: base?.lat,
              baseLng: base?.lng,
              horarios: horarios,
            );

      _carregadoEm = DateTime.now();
    } catch (_) {
      // Sem rede ou sem permissão: mantém o último valor conhecido.
    }

    return _atual;
  }

  static Future<Map<String, int>> _carregarTempos(SupabaseClient db) async {
    try {
      final linhas = await db.rpc('tempo_medio_por_servico');
      final mapa = <String, int>{};

      for (final l in (linhas as List)) {
        final tipo = (l['tipo'] ?? '').toString();
        final min = (l['minutos'] as num?)?.toInt();

        if (tipo.isEmpty || min == null) continue;

        mapa[tipo] = min.clamp(10, 480).toInt();
      }

      return mapa;
    } catch (_) {
      // Função ainda não criada ou sem permissão: usa os tempos padrão.
      return const {};
    }
  }

  /// Coordenadas da base (endereço da empresa). Geocodifica uma vez e
  /// guarda no cadastro; refaz se o endereço mudar.
  static Future<({double lat, double lng})?> _carregarBase(
    SupabaseClient db,
  ) async {
    try {
      final user = db.auth.currentUser;

      if (user == null) return null;

      final perfil = await db
          .from('perfis')
          .select('empresa_id')
          .eq('id', user.id)
          .maybeSingle();

      final empresaId = perfil?['empresa_id']?.toString();

      if (empresaId == null) return null;

      final e = await db
          .from('empresas')
          .select(
            'cep, rua, numero, bairro, cidade, estado, '
            'latitude_base, longitude_base, endereco_base_geocodificado',
          )
          .eq('id', empresaId)
          .maybeSingle();

      if (e == null) return null;

      String t(String k) => (e[k] ?? '').toString().trim();

      final chave = '${t('cep')}|${t('rua')}|${t('numero')}|${t('cidade')}|${t('estado')}';
      final salva = _coord(e['latitude_base'], e['longitude_base']);

      if (salva != null && e['endereco_base_geocodificado'] == chave) {
        return salva;
      }

      final achou = await LocationService().obterCoordenadas(
        rua: t('rua'),
        numero: t('numero'),
        cidade: t('cidade'),
        estado: t('estado'),
        cep: t('cep'),
        bairro: t('bairro'),
      );

      if (achou == null) return salva; // sem resposta: mantém a anterior

      try {
        await db.from('empresas').update({
          'latitude_base': achou.latitude,
          'longitude_base': achou.longitude,
          'endereco_base_geocodificado': chave,
        }).eq('id', empresaId);
      } catch (_) {
        // Sem permissão para gravar: usa só nesta sessão.
      }

      return (lat: achou.latitude, lng: achou.longitude);
    } catch (e) {
      debugPrint('ROTAS: não foi possível obter a base da empresa: $e');
      return null;
    }
  }
}
