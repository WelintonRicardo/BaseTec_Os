
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RastreamentoDeslocamentoService {
  RastreamentoDeslocamentoService._();

  static final RastreamentoDeslocamentoService instancia =
      RastreamentoDeslocamentoService._();

  static const String _chaveEstado = 'basetec_rastreamento_deslocamento';
  static const String _chaveFila = 'basetec_deslocamentos_pendentes';

  final SupabaseClient _supabase = Supabase.instance.client;

  StreamSubscription<Position>? _assinatura;
  RealtimeChannel? _canalStatusOS;

  String? _deslocamentoId;
  int? _osId;

  double _kmPercorrido = 0;

  double? _ultimaLatitude;
  double? _ultimaLongitude;
  double? _ultimaPrecisao;

  bool _ativo = false;
  bool _finalizando = false;
  bool _interrompendoPorStatusOS = false;
  bool _processandoPosicao = false;

  double get kmPercorrido => _kmPercorrido;

  bool get estaAtivo => _ativo;

  double? get ultimaLatitude => _ultimaLatitude;

  double? get ultimaLongitude => _ultimaLongitude;

  // =====================================================
  // NORMALIZAR STATUS
  // =====================================================

  String _normalizarStatus(String? status) {
    return (status ?? '').trim().toLowerCase().replaceAll(' ', '_');
  }

  // =====================================================
  // PERMISSÕES GPS
  // =====================================================

  Future<void> prepararPermissoes() async {
    if (!kIsWeb) {
      final plataforma = defaultTargetPlatform;

      if (plataforma != TargetPlatform.android &&
          plataforma != TargetPlatform.iOS) {
        throw Exception('Plataforma não compatível com rastreamento GPS.');
      }
    }

    final gpsAtivo = await Geolocator.isLocationServiceEnabled();

    if (!gpsAtivo) {
      throw Exception('Ative a localização do dispositivo ou navegador.');
    }

    LocationPermission permissao = await Geolocator.checkPermission();

    if (permissao == LocationPermission.denied) {
      permissao = await Geolocator.requestPermission();
    }

    if (permissao == LocationPermission.denied ||
        permissao == LocationPermission.deniedForever) {
      throw Exception(
        kIsWeb
            ? 'Permita o acesso à localização nas configurações '
                'do navegador para este site.'
            : 'Permissão de localização não concedida.',
      );
    }

    if (kIsWeb) return;

    if (permissao != LocationPermission.always) {
      var permissaoSempre = await Permission.locationAlways.status;

      if (!permissaoSempre.isGranted) {
        permissaoSempre = await Permission.locationAlways.request();
      }

      if (!permissaoSempre.isGranted) {
        throw Exception(
          'Para registrar o trajeto com o aplicativo em segundo plano, '
          'permita o acesso à localização o tempo todo nas configurações.',
        );
      }
    }

    final permissaoFinal = await Geolocator.checkPermission();

    if (permissaoFinal != LocationPermission.always) {
      throw Exception(
        'A localização em segundo plano ainda não está autorizada.',
      );
    }
  }

  // =====================================================
  // ESCUTAR ALTERAÇÕES DE STATUS DA OS
  // =====================================================

  Future<void> _iniciarEscutaStatusOS({required int osId}) async {
    await _pararEscutaStatusOS();

    try {
      final canal = _supabase
          .channel('rastreamento-status-os-$osId')
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'ordens_servico',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'id',
              value: osId,
            ),
            callback: (payload) {
              final statusNovo = payload.newRecord['status']?.toString();

              final statusNormalizado = _normalizarStatus(statusNovo);

              debugPrint(
                'REALTIME OS $osId: STATUS ALTERADO PARA '
                '$statusNormalizado',
              );

              if (statusNormalizado != 'em_deslocamento') {
                unawaited(_interromperPorAlteracaoStatus(osId: osId));
              }
            },
          );

      _canalStatusOS = canal;

      canal.subscribe();

      debugPrint('ESCUTA REALTIME INICIADA PARA A OS $osId.');

      final registro = await _supabase
          .from('ordens_servico')
          .select('status')
          .eq('id', osId)
          .maybeSingle();

      if (registro == null) {
        debugPrint('OS $osId NÃO ENCONTRADA AO CONFERIR O STATUS.');
        return;
      }

      final statusAtual = _normalizarStatus(registro['status']?.toString());

      if (statusAtual != 'em_deslocamento') {
        await _interromperPorAlteracaoStatus(osId: osId);
      }
    } catch (e) {
      debugPrint('ERRO AO INICIAR ESCUTA REALTIME DA OS $osId: $e');
    }
  }

  Future<void> _pararEscutaStatusOS() async {
    final canal = _canalStatusOS;

    _canalStatusOS = null;

    if (canal == null) return;

    try {
      await _supabase.removeChannel(canal);
      debugPrint('ESCUTA REALTIME DA OS ENCERRADA.');
    } catch (e) {
      debugPrint('ERRO AO ENCERRAR ESCUTA REALTIME: $e');
    }
  }

  // =====================================================
  // PROCESSAR POSIÇÃO GPS
  // =====================================================

  Future<void> _processarPosicao(Position posicao) async {
    if (!_ativo || _finalizando || _processandoPosicao) return;

    _processandoPosicao = true;

    try {
      await _registrarPosicao(posicao);
    } catch (e) {
      debugPrint('ERRO AO PROCESSAR POSIÇÃO GPS: $e');
    } finally {
      _processandoPosicao = false;
    }
  }

  Future<void> _registrarPosicao(
    Position posicao, {
    bool permitirFinalizacao = false,
  }) async {
    if ((!_ativo && !permitirFinalizacao) ||
        (_finalizando && !permitirFinalizacao)) {
      return;
    }

    if (posicao.latitude == 0 && posicao.longitude == 0) return;

    if (!posicao.latitude.isFinite ||
        !posicao.longitude.isFinite ||
        !posicao.accuracy.isFinite ||
        posicao.accuracy > 35) {
      return;
    }

    if (_ultimaLatitude == null || _ultimaLongitude == null) {
      _ultimaLatitude = posicao.latitude;
      _ultimaLongitude = posicao.longitude;
      _ultimaPrecisao = posicao.accuracy;

      await _salvarEstado();
      return;
    }

    final distanciaMetros = Geolocator.distanceBetween(
      _ultimaLatitude!,
      _ultimaLongitude!,
      posicao.latitude,
      posicao.longitude,
    );

    if (!distanciaMetros.isFinite) return;

    final precisaoAnterior = _ultimaPrecisao ?? 15;

    final distanciaMinima = [
      8.0,
      (precisaoAnterior + posicao.accuracy) * 0.35,
    ].reduce((a, b) => a > b ? a : b);

    // Na posição final, atualizamos as coordenadas mesmo
    // quando o deslocamento for pequeno demais para somar km.
    if (distanciaMetros < distanciaMinima) {
      if (permitirFinalizacao) {
        _ultimaLatitude = posicao.latitude;
        _ultimaLongitude = posicao.longitude;
        _ultimaPrecisao = posicao.accuracy;

        await _salvarEstado();
      }

      return;
    }

    if (posicao.speed.isFinite && posicao.speed > 45) {
      debugPrint(
        'POSIÇÃO DESCARTADA: velocidade GPS incompatível '
        '(${posicao.speed.toStringAsFixed(1)} m/s).',
      );
      return;
    }

    _kmPercorrido += distanciaMetros / 1000;

    _ultimaLatitude = posicao.latitude;
    _ultimaLongitude = posicao.longitude;
    _ultimaPrecisao = posicao.accuracy;

    await _salvarEstado();

    debugPrint(
      'KM GPS: ${_kmPercorrido.toStringAsFixed(3)} | '
      'Trecho: ${distanciaMetros.toStringAsFixed(1)} m',
    );
  }

  // =====================================================
  // SALVAR ESTADO LOCAL ATIVO
  // =====================================================

  Future<void> _salvarEstado() async {
    if (_deslocamentoId == null ||
        _osId == null ||
        _ultimaLatitude == null ||
        _ultimaLongitude == null) {
      return;
    }

    final preferencias = await SharedPreferences.getInstance();

    final dados = {
      'deslocamento_id': _deslocamentoId,
      'os_id': _osId,
      'km_percorrido': _kmPercorrido,
      'ultima_latitude': _ultimaLatitude,
      'ultima_longitude': _ultimaLongitude,
      'ultima_precisao': _ultimaPrecisao,
      'ativo': _ativo,
    };

    await preferencias.setString(_chaveEstado, jsonEncode(dados));
  }

  // =====================================================
  // RECUPERAR ESTADO LOCAL
  // =====================================================

  Future<bool> _recuperarEstado() async {
    final preferencias = await SharedPreferences.getInstance();

    final conteudo = preferencias.getString(_chaveEstado);

    if (conteudo == null) return false;

    try {
      final dados = Map<String, dynamic>.from(jsonDecode(conteudo));

      final id = dados['deslocamento_id']?.toString();

      final os = (dados['os_id'] as num?)?.toInt();

      final km = (dados['km_percorrido'] as num?)?.toDouble() ?? 0;

      final latitude = (dados['ultima_latitude'] as num?)?.toDouble();

      final longitude = (dados['ultima_longitude'] as num?)?.toDouble();

      final precisao = (dados['ultima_precisao'] as num?)?.toDouble();

      if (id == null ||
          id.isEmpty ||
          os == null ||
          latitude == null ||
          longitude == null ||
          !latitude.isFinite ||
          !longitude.isFinite ||
          !km.isFinite ||
          km < 0) {
        return false;
      }

      _deslocamentoId = id;
      _osId = os;
      _kmPercorrido = km;

      _ultimaLatitude = latitude;
      _ultimaLongitude = longitude;
      _ultimaPrecisao = precisao;

      debugPrint(
        'ESTADO GPS RECUPERADO: OS $os | '
        '${km.toStringAsFixed(3)} km',
      );

      return true;
    } catch (e) {
      debugPrint('ERRO AO RECUPERAR RASTREAMENTO: $e');
      return false;
    }
  }

  // =====================================================
  // FILA LOCAL DE TRECHOS FINALIZADOS
  // =====================================================

  Future<List<Map<String, dynamic>>> _lerFila() async {
    final preferencias = await SharedPreferences.getInstance();

    final conteudo = preferencias.getString(_chaveFila);

    if (conteudo == null || conteudo.isEmpty) return [];

    try {
      final lista = jsonDecode(conteudo);

      if (lista is! List) return [];

      return lista
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } catch (e) {
      debugPrint('ERRO AO LER FILA DE DESLOCAMENTOS: $e');
      return [];
    }
  }

  Future<void> _salvarFila(List<Map<String, dynamic>> fila) async {
    final preferencias = await SharedPreferences.getInstance();

    await preferencias.setString(_chaveFila, jsonEncode(fila));
  }

  Future<void> _enfileirarTrechoAtual() async {
    final id = _deslocamentoId;
    final osId = _osId;
    final latitude = _ultimaLatitude;
    final longitude = _ultimaLongitude;

    if (id == null ||
        osId == null ||
        latitude == null ||
        longitude == null) {
      throw Exception(
        'Não foi possível preservar o deslocamento: '
        'faltam dados locais obrigatórios.',
      );
    }

    if (!_kmPercorrido.isFinite || _kmPercorrido < 0) {
      throw Exception('Quilometragem local inválida.');
    }

    final fila = await _lerFila();

    final jaExiste = fila.any(
      (item) => item['deslocamento_id']?.toString() == id,
    );

    if (jaExiste) return;

    fila.add({
      'deslocamento_id': id,
      'os_id': osId,
      'km_percorrido': _kmPercorrido,
      'latitude_fim': latitude,
      'longitude_fim': longitude,
      'finalizado_em': DateTime.now().toIso8601String(),
      'status_sincronizacao': 'pendente',
    });

    // A fila é gravada antes de apagar o estado ativo.
    await _salvarFila(fila);

    debugPrint(
      'TRECHO PRESERVADO NA FILA LOCAL: '
      'OS $osId | ${_kmPercorrido.toStringAsFixed(3)} km | ID $id',
    );
  }

  // =====================================================
  // SINCRONIZAR FILA COM SUPABASE
  // =====================================================

  Future<void> sincronizarPendentes() async {
    final fila = await _lerFila();

    if (fila.isEmpty) return;

    debugPrint('SINCRONIZANDO ${fila.length} TRECHO(S) PENDENTE(S).');

    for (final trecho in List<Map<String, dynamic>>.from(fila)) {
      final id = trecho['deslocamento_id']?.toString();

      final latitude = (trecho['latitude_fim'] as num?)?.toDouble();

      final longitude = (trecho['longitude_fim'] as num?)?.toDouble();

      final km = (trecho['km_percorrido'] as num?)?.toDouble();

      if (id == null ||
          id.isEmpty ||
          latitude == null ||
          longitude == null ||
          km == null ||
          !latitude.isFinite ||
          !longitude.isFinite ||
          !km.isFinite ||
          km < 0) {
        debugPrint('TRECHO PENDENTE INVÁLIDO. ID: $id');
        continue;
      }

      try {
        final resposta = await _supabase.rpc(
          'registrar_fim_deslocamento_os',
          params: {
            'p_deslocamento_id': id,
            'p_latitude_fim': latitude,
            'p_longitude_fim': longitude,
            'p_km_percorrido': km,
          },
        );

        if (resposta != true) {
          debugPrint('SUPABASE NÃO CONFIRMOU O TRECHO $id.');
          continue;
        }

        // Só remove depois da confirmação positiva.
        final filaAtualizada = await _lerFila();

        filaAtualizada.removeWhere(
          (item) => item['deslocamento_id']?.toString() == id,
        );

        await _salvarFila(filaAtualizada);

        debugPrint('TRECHO SINCRONIZADO E REMOVIDO DA FILA: $id');
      } catch (e) {
        // Mantém o trecho na fila para nova tentativa.
        debugPrint('TRECHO $id CONTINUA PENDENTE: $e');
      }
    }
  }

  // =====================================================
  // FINALIZAR LOCALMENTE E PRESERVAR TRECHO
  // =====================================================

  Future<void> _finalizarLocalmente({
    bool tentarSincronizar = true,
  }) async {
    if (_finalizando) return;

    _finalizando = true;

    try {
      if (_deslocamentoId == null) {
        await _recuperarEstado();
      }

      if (_deslocamentoId == null ||
          _osId == null ||
          _ultimaLatitude == null ||
          _ultimaLongitude == null) {
        throw Exception('O estado do deslocamento GPS está incompleto.');
      }

      // Para primeiro o recebimento de novas posições.
      await _assinatura?.cancel();

      _assinatura = null;
      _ativo = false;

      // Tenta capturar a posição final.
      try {
        final posicaoFinal = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );

        await _registrarPosicao(
          posicaoFinal,
          permitirFinalizacao: true,
        );
      } catch (e) {
        debugPrint(
          'GPS FINAL INDISPONÍVEL. '
          'SERÁ UTILIZADA A ÚLTIMA POSIÇÃO VÁLIDA: $e',
        );
      }

      // Salva o estado final antes de criar a fila.
      await _salvarEstado();

      // Preserva o trecho completo localmente.
      await _enfileirarTrechoAtual();

      final preferencias = await SharedPreferences.getInstance();

      await preferencias.remove(_chaveEstado);

      await _pararEscutaStatusOS();

      debugPrint(
        'TRECHO FINALIZADO LOCALMENTE: '
        '${_kmPercorrido.toStringAsFixed(3)} km',
      );

      _limparMemoria();

      // A sincronização é uma tentativa.
      // Falhas de internet não apagam a fila.
      if (tentarSincronizar) {
        await sincronizarPendentes();
      }
    } catch (e) {
      debugPrint('ERRO AO FINALIZAR LOCALMENTE: $e');

      // Se não foi possível preservar a fila, mantém o estado
      // local para não perder os quilômetros.
      rethrow;
    } finally {
      _finalizando = false;
    }
  }

  // =====================================================
  // INTERROMPER GPS QUANDO O STATUS DA OS MUDAR
  // =====================================================

  Future<void> _interromperPorAlteracaoStatus({
    required int osId,
  }) async {
    if (_interrompendoPorStatusOS || _finalizando) return;

    if (_osId != osId) return;

    _interrompendoPorStatusOS = true;

    try {
      debugPrint(
        'OS $osId SAIU DE EM_DESLOCAMENTO. '
        'PRESERVANDO TRECHO E QUILOMETRAGEM.',
      );

      await _finalizarLocalmente(tentarSincronizar: true);

      debugPrint(
        'RASTREAMENTO DA OS $osId ENCERRADO. '
        'TRECHO PRESERVADO.',
      );
    } catch (e) {
      debugPrint(
        'ERRO AO PRESERVAR DESLOCAMENTO INTERROMPIDO DA OS $osId: $e',
      );
    } finally {
      _interrompendoPorStatusOS = false;
    }
  }

  // =====================================================
  // INICIAR RASTREAMENTO
  // =====================================================

  Future<void> iniciar({
    required String deslocamentoId,
    required int osId,
    required Position posicaoInicial,
  }) async {
    await prepararPermissoes();

    if (_finalizando) {
      throw Exception(
        'Existe um deslocamento sendo finalizado. Aguarde alguns instantes.',
      );
    }

    if (_ativo && _deslocamentoId == deslocamentoId) {
      await _iniciarEscutaStatusOS(osId: osId);
      debugPrint('RASTREAMENTO JÁ ATIVO PARA A OS $osId.');
      return;
    }

    if (_ativo && _deslocamentoId != deslocamentoId) {
      throw Exception(
        'Existe outro deslocamento GPS ativo. '
        'Finalize o deslocamento anterior antes de iniciar outro.',
      );
    }

    // Tenta enviar trechos antigos antes de iniciar outro.
    await sincronizarPendentes();

    final estadoRecuperado = await _recuperarEstado();

    final mesmoDeslocamento =
        estadoRecuperado &&
        _deslocamentoId == deslocamentoId &&
        _osId == osId;

    // Se existe um trecho local diferente, preserva antes
    // de preparar o novo. Nunca sobrescreve silenciosamente.
    if (estadoRecuperado && !mesmoDeslocamento) {
      debugPrint(
        'FOI ENCONTRADO OUTRO TRECHO LOCAL. '
        'PRESERVANDO ANTES DE INICIAR O NOVO.',
      );

      await _finalizarLocalmente(tentarSincronizar: true);
    }

    if (!mesmoDeslocamento) {
      _deslocamentoId = deslocamentoId;
      _osId = osId;
      _kmPercorrido = 0;
    }

    await _assinatura?.cancel();
    _assinatura = null;

    if (!mesmoDeslocamento) {
      _ultimaLatitude = posicaoInicial.latitude;
      _ultimaLongitude = posicaoInicial.longitude;
      _ultimaPrecisao = posicaoInicial.accuracy;
    }

    _ativo = true;
    _finalizando = false;

    await _salvarEstado();

    final LocationSettings configuracao;

    if (kIsWeb) {
      configuracao = const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 15,
      );
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      configuracao = AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 15,
        intervalDuration: const Duration(seconds: 10),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'BaseTec OS - Deslocamento ativo',
          notificationText: 'Registrando a quilometragem do atendimento.',
          enableWakeLock: false,
          setOngoing: true,
        ),
      );
    } else {
      configuracao = AppleSettings(
        accuracy: LocationAccuracy.high,
        activityType: ActivityType.automotiveNavigation,
        distanceFilter: 15,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      );
    }

    try {
      _assinatura = Geolocator.getPositionStream(
        locationSettings: configuracao,
      ).listen(
        (posicao) {
          unawaited(_processarPosicao(posicao));
        },
        onError: (erro) {
          debugPrint('ERRO NO RASTREAMENTO GPS: $erro');
        },
      );

      await _iniciarEscutaStatusOS(osId: osId);
    } catch (e) {
      _ativo = false;
      await _salvarEstado();
      rethrow;
    }

    debugPrint('RASTREAMENTO INICIADO');
    debugPrint('PLATAFORMA WEB: $kIsWeb');
    debugPrint('OS: $osId');
    debugPrint('Deslocamento: $deslocamentoId');
    debugPrint('KM ACUMULADO: ${_kmPercorrido.toStringAsFixed(3)}');
    debugPrint('ESTADO RECUPERADO: $mesmoDeslocamento');
  }

  // =====================================================
  // CONSULTAR ESTADO LOCAL DO RASTREAMENTO
  // =====================================================

  Future<Map<String, dynamic>?> obterEstadoAtual() async {
    final recuperado = await _recuperarEstado();

    if (!recuperado) return null;

    if (_osId != null) {
      await _iniciarEscutaStatusOS(osId: _osId!);
    }

    if (_deslocamentoId == null || _osId == null) {
      return null;
    }

    return {
      'ativo': _ativo,
      'deslocamento_id': _deslocamentoId,
      'os_id': _osId,
      'latitude': _ultimaLatitude,
      'longitude': _ultimaLongitude,
      'km_percorrido': _kmPercorrido,
    };
  }

  // =====================================================
  // ENCERRAR DESLOCAMENTO DE UMA OS
  // =====================================================

  Future<void> finalizarParaOS({
    required int osId,
    required String tecnicoId,
  }) async {
    // Prioriza o estado local. Assim, se a internet cair,
    // o trecho ainda poderá ser encerrado e preservado.
    final recuperado = await _recuperarEstado();

    if (recuperado && _osId == osId) {
      await _finalizarLocalmente(tentarSincronizar: true);
      return;
    }

    // Sem estado local correspondente, consulta o banco
    // apenas para identificar se existe um registro aberto.
    final registro = await _supabase
        .from('deslocamentos_os')
        .select('id, os_id, km_percorrido, status')
        .eq('os_id', osId)
        .eq('tecnico_id', tecnicoId)
        .eq('status', 'em_andamento')
        .maybeSingle();

    if (registro == null) {
      debugPrint('NENHUM DESLOCAMENTO GPS ABERTO PARA A OS $osId.');
      return;
    }

    throw Exception(
      'O deslocamento da OS $osId está aberto no Supabase, '
      'mas o histórico local de GPS não foi encontrado. '
      'Não é seguro finalizar usando quilômetros estimados.',
    );
  }

  // =====================================================
  // FINALIZAR
  // =====================================================

  Future<void> finalizar() async {
    if (_finalizando) return;

    await _finalizarLocalmente(tentarSincronizar: true);
  }

  // =====================================================
  // CONSULTAR FILA PENDENTE
  // =====================================================

  Future<int> quantidadePendentes() async {
    final fila = await _lerFila();
    return fila.length;
  }

  // =====================================================
  // LIMPAR MEMÓRIA
  // =====================================================

  void _limparMemoria() {
    _deslocamentoId = null;
    _osId = null;

    _kmPercorrido = 0;

    _ultimaLatitude = null;
    _ultimaLongitude = null;
    _ultimaPrecisao = null;

    _ativo = false;
    _processandoPosicao = false;
  }

  // =====================================================
  // PAUSAR RASTREAMENTO
  // =====================================================

  Future<void> pausar() async {
    await _assinatura?.cancel();

    _assinatura = null;
    _ativo = false;

    await _salvarEstado();

    debugPrint(
      'RASTREAMENTO PAUSADO. '
      'ESTADO LOCAL PRESERVADO: '
      '${_kmPercorrido.toStringAsFixed(3)} km',
    );
  }
}
