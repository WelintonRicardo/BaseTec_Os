import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config_rotas.dart';

class RastreamentoDeslocamentoService {
  RastreamentoDeslocamentoService._();

  static final RastreamentoDeslocamentoService instancia =
      RastreamentoDeslocamentoService._();

  static const String _chaveEstado = 'basetec_rastreamento_deslocamento';
  static const String _chaveFila = 'basetec_deslocamentos_pendentes';

  // Posições com precisão pior que este valor (em metros) são ignoradas.
  // Era 35. Em área urbana e dentro de veículo o GPS costuma ficar entre
  // 15 e 50 m, e com 35 muitas leituras eram descartadas (km = 0).
  // Vem de Configurações > Rastreamento por GPS (padrão 50).
  static double _precisaoMaximaMetros = 50;

  // Envia o km parcial ao Supabase enquanto o técnico se desloca.
  // Se algo falhar no fechamento, o servidor ainda terá o km parcial.
  // Para desligar, troque para false.
  static const bool _checkpointRemotoAtivo = true;
  static Duration _intervaloCheckpoint = const Duration(seconds: 60);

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
  bool _sincronizando = false;
  bool _enviandoCheckpoint = false;

  DateTime? _ultimoCheckpoint;

  // Chegada ao cliente (Configurações > Deslocamentos).
  double? _destinoLat;
  double? _destinoLng;
  bool _chegadaDetectada = false;
  int _leiturasNoLocal = 0;
  void Function()? _aoChegar;

  // Contadores de diagnóstico (não são gravados no banco).
  int _posicoesRecebidas = 0;
  int _posicoesAceitas = 0;
  int _descartadasPrecisao = 0;
  int _descartadasDistancia = 0;
  int _descartadasVelocidade = 0;
  int _descartadasOcupado = 0;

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

  /// Aplica a precisão máxima e o intervalo de checkpoint da empresa.
  Future<void> _carregarConfigGps() async {
    final c = await ConfigRotaEmpresa.carregar();

    _precisaoMaximaMetros = c.precisaoMaximaM.toDouble();
    _intervaloCheckpoint = Duration(seconds: c.intervaloCheckpointS);
  }

  /// Informa onde fica o cliente para detectar a chegada.
  /// Dentro do raio configurado, avisa o técnico e, se a empresa ativou
  /// "Encerrar ao chegar", fecha o trecho (o km já fica salvo).
  Future<void> definirDestino({
    required double latitude,
    required double longitude,
    void Function()? aoChegar,
  }) async {
    await ConfigRotaEmpresa.carregar();

    _destinoLat = latitude;
    _destinoLng = longitude;
    _aoChegar = aoChegar;
    _chegadaDetectada = false;
    _leiturasNoLocal = 0;
  }

  /// Exige 2 leituras seguidas dentro do raio e com o veículo quase parado,
  /// para não encerrar só por passar perto do endereço.
  void _verificarChegada(Position posicao) {
    final lat = _destinoLat;
    final lng = _destinoLng;

    if (lat == null || lng == null || _chegadaDetectada || _osId == null) {
      return;
    }

    final cfg = ConfigRotaEmpresa.atual;

    final distancia = Geolocator.distanceBetween(
      posicao.latitude,
      posicao.longitude,
      lat,
      lng,
    );

    final parado =
        !posicao.speed.isFinite || posicao.speed < 0 || posicao.speed <= 2.0;

    if (distancia <= cfg.raioChegadaM && parado) {
      _leiturasNoLocal++;
    } else {
      _leiturasNoLocal = 0;
    }

    if (_leiturasNoLocal < 2) return;

    _chegadaDetectada = true;

    debugPrint('CHEGADA AO CLIENTE DETECTADA (OS $_osId).');

    try {
      _aoChegar?.call();
    } catch (_) {}

    if (cfg.encerrarAoChegar) {
      unawaited(_finalizarPorChegada());
    }
  }

  Future<void> _finalizarPorChegada() async {
    try {
      await _finalizarLocalmente(tentarSincronizar: true);
    } catch (e) {
      debugPrint('NÃO FOI POSSÍVEL ENCERRAR AO CHEGAR: $e');
    }
  }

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

    // Android 13+: a notificação do serviço em primeiro plano precisa
    // de permissão. Não bloqueia o rastreamento se for negada.
    try {
      final notificacao = await Permission.notification.status;

      if (!notificacao.isGranted) {
        await Permission.notification.request();
      }
    } catch (e) {
      debugPrint('NÃO FOI POSSÍVEL SOLICITAR NOTIFICAÇÕES: $e');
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

              // Atualizações sem informação de status não interrompem.
              if (statusNovo == null) return;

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

      debugPrint('STATUS ATUAL DA OS $osId AO INICIAR A ESCUTA: $statusAtual');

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
    if (!_ativo || _finalizando) return;

    _posicoesRecebidas++;

    if (_processandoPosicao) {
      _descartadasOcupado++;
      return;
    }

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
        !posicao.accuracy.isFinite) {
      return;
    }

    if (posicao.accuracy > _precisaoMaximaMetros) {
      if (!permitirFinalizacao) _descartadasPrecisao++;

      debugPrint(
        'POSIÇÃO DESCARTADA: precisão ruim '
        '(${posicao.accuracy.toStringAsFixed(0)} m).',
      );
      return;
    }

    if (!permitirFinalizacao) _verificarChegada(posicao);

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

    final distanciaMinima = math.max(
      8.0,
      (precisaoAnterior + posicao.accuracy) * 0.35,
    );

    // Na posição final, atualizamos as coordenadas mesmo
    // quando o deslocamento for pequeno demais para somar km.
    if (distanciaMetros < distanciaMinima) {
      if (!permitirFinalizacao) _descartadasDistancia++;

      if (permitirFinalizacao) {
        _ultimaLatitude = posicao.latitude;
        _ultimaLongitude = posicao.longitude;
        _ultimaPrecisao = posicao.accuracy;

        await _salvarEstado();
      }

      return;
    }

    if (posicao.speed.isFinite && posicao.speed > 45) {
      if (!permitirFinalizacao) _descartadasVelocidade++;

      debugPrint(
        'POSIÇÃO DESCARTADA: velocidade GPS incompatível '
        '(${posicao.speed.toStringAsFixed(1)} m/s).',
      );
      return;
    }

    _kmPercorrido += distanciaMetros / 1000;

    if (!permitirFinalizacao) _posicoesAceitas++;

    _ultimaLatitude = posicao.latitude;
    _ultimaLongitude = posicao.longitude;
    _ultimaPrecisao = posicao.accuracy;

    await _salvarEstado();

    debugPrint(
      'KM GPS: ${_kmPercorrido.toStringAsFixed(3)} | '
      'Trecho: ${distanciaMetros.toStringAsFixed(1)} m',
    );

    if (!permitirFinalizacao) {
      unawaited(_enviarCheckpointRemoto());
    }
  }

  // =====================================================
  // CHECKPOINT DO KM NO SUPABASE (MELHOR ESFORÇO)
  // =====================================================

  Future<void> _enviarCheckpointRemoto() async {
    if (!_checkpointRemotoAtivo) return;

    final id = _deslocamentoId;

    if (id == null || _enviandoCheckpoint || _finalizando || !_ativo) return;

    final agora = DateTime.now();
    final ultimo = _ultimoCheckpoint;

    if (ultimo != null && agora.difference(ultimo) < _intervaloCheckpoint) {
      return;
    }

    _enviandoCheckpoint = true;
    _ultimoCheckpoint = agora;

    try {
      final km = double.parse(_kmPercorrido.toStringAsFixed(3));

      final linhas = await _supabase
          .from('deslocamentos_os')
          .update({
            'km_percorrido': km,
            'atualizado_em': agora.toUtc().toIso8601String(),
          })
          .eq('id', id)
          .eq('status', 'em_andamento')
          .select('id');

      if (linhas.isEmpty) {
        debugPrint(
          'CHECKPOINT SEM EFEITO: nenhuma linha atualizada. '
          'Verifique a política (RLS) de UPDATE em deslocamentos_os '
          'ou se o registro já deixou de estar em_andamento.',
        );
      } else {
        debugPrint('CHECKPOINT ENVIADO: $km km');
      }
    } catch (e) {
      debugPrint('CHECKPOINT NÃO ENVIADO: $e');
    } finally {
      _enviandoCheckpoint = false;
    }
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

    // Garante que o que foi gravado por outro isolate/instância
    // (por exemplo, serviço em segundo plano) seja lido.
    await preferencias.reload();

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

    await preferencias.reload();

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

  Future<void> _registrarFalhaNaFila(String id, String motivo) async {
    try {
      final fila = await _lerFila();

      final indice = fila.indexWhere(
        (item) => item['deslocamento_id']?.toString() == id,
      );

      if (indice < 0) return;

      final tentativas =
          ((fila[indice]['tentativas'] as num?)?.toInt() ?? 0) + 1;

      fila[indice]['tentativas'] = tentativas;
      fila[indice]['ultimo_erro'] = motivo;
      fila[indice]['ultima_tentativa_em'] =
          DateTime.now().toIso8601String();

      await _salvarFila(fila);
    } catch (e) {
      debugPrint('ERRO AO REGISTRAR FALHA NA FILA: $e');
    }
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
      'tentativas': 0,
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

  // Aceita os formatos mais comuns de retorno de uma função SQL:
  // true, {"sucesso": true}, {"success": true} ou {"ok": true}.
  bool _confirmouTrecho(dynamic resposta) {
    if (resposta == true) return true;

    if (resposta is Map) {
      final valor =
          resposta['sucesso'] ?? resposta['success'] ?? resposta['ok'];

      return valor == true;
    }

    return false;
  }

  Future<void> sincronizarPendentes() async {
    if (_sincronizando) return;

    _sincronizando = true;

    try {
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

          debugPrint(
            'RESPOSTA DE registrar_fim_deslocamento_os ($id): $resposta',
          );

          if (!_confirmouTrecho(resposta)) {
            debugPrint(
              'SUPABASE NÃO CONFIRMOU O TRECHO $id. Resposta: $resposta',
            );

            await _registrarFalhaNaFila(
              id,
              'Sem confirmação. Resposta: $resposta',
            );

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

          await _registrarFalhaNaFila(id, e.toString());
        }
      }
    } finally {
      _sincronizando = false;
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

      debugPrint(
        'RESUMO DO TRECHO | recebidas: $_posicoesRecebidas | '
        'aceitas: $_posicoesAceitas | '
        'descartadas por precisão (> ${_precisaoMaximaMetros.toStringAsFixed(0)} m): '
        '$_descartadasPrecisao | '
        'por distância mínima: $_descartadasDistancia | '
        'por velocidade: $_descartadasVelocidade | '
        'por processamento ocupado: $_descartadasOcupado',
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
  // CONFIGURAÇÃO DO STREAM DE GPS
  // =====================================================

  LocationSettings _montarConfiguracaoGPS() {
    if (kIsWeb) {
      return const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 15,
      );
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 15,
        intervalDuration: const Duration(seconds: 10),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'BaseTec OS - Deslocamento ativo',
          notificationText: 'Registrando a quilometragem do atendimento.',
          // Mantém a CPU ativa com a tela apagada (Maps/Waze em uso).
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }

    return AppleSettings(
      accuracy: LocationAccuracy.high,
      activityType: ActivityType.automotiveNavigation,
      distanceFilter: 15,
      pauseLocationUpdatesAutomatically: false,
      showBackgroundLocationIndicator: true,
      allowBackgroundLocationUpdates: true,
    );
  }

  Future<void> _iniciarStream({required int osId}) async {
    await _assinatura?.cancel();
    _assinatura = null;

    try {
      _assinatura = Geolocator.getPositionStream(
        locationSettings: _montarConfiguracaoGPS(),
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
  }

  void _zerarContadores() {
    _posicoesRecebidas = 0;
    _posicoesAceitas = 0;
    _descartadasPrecisao = 0;
    _descartadasDistancia = 0;
    _descartadasVelocidade = 0;
    _descartadasOcupado = 0;
    _ultimoCheckpoint = null;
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
    await _carregarConfigGps();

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
      _zerarContadores();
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

    await _iniciarStream(osId: osId);

    debugPrint('RASTREAMENTO INICIADO');
    debugPrint('PLATAFORMA WEB: $kIsWeb');
    debugPrint('OS: $osId');
    debugPrint('Deslocamento: $deslocamentoId');
    debugPrint('KM ACUMULADO: ${_kmPercorrido.toStringAsFixed(3)}');
    debugPrint('ESTADO RECUPERADO: $mesmoDeslocamento');
  }

  // =====================================================
  // RETOMAR RASTREAMENTO SE O APP FOI FECHADO NO TRAJETO
  // =====================================================

  /// Deve ser chamado quando o app abre (por exemplo, na tela do técnico).
  /// Se existe um deslocamento salvo localmente que não está sendo
  /// rastreado (o app foi fechado ou o sistema encerrou o processo),
  /// retoma a coleta do GPS a partir do km já acumulado.
  /// Se a OS já saiu de EM_DESLOCAMENTO, o trecho é encerrado e enviado.
  Future<bool> retomarSeNecessario() async {
    if (_ativo) return true;

    if (_finalizando) return false;

    if (_supabase.auth.currentUser == null) return false;

    await _carregarConfigGps();

    final recuperado = await _recuperarEstado();

    if (!recuperado || _osId == null || _deslocamentoId == null) {
      return false;
    }

    try {
      await prepararPermissoes();
    } catch (e) {
      debugPrint('NÃO FOI POSSÍVEL RETOMAR O RASTREAMENTO: $e');
      return false;
    }

    _ativo = true;

    await _salvarEstado();

    await _iniciarStream(osId: _osId!);

    debugPrint(
      'RASTREAMENTO RETOMADO: OS $_osId | '
      '${_kmPercorrido.toStringAsFixed(3)} km acumulados',
    );

    return true;
  }

  // =====================================================
  // CONSULTAR ESTADO LOCAL DO RASTREAMENTO
  // =====================================================

  Future<Map<String, dynamic>?> obterEstadoAtual() async {
    // Com o rastreamento ativo, a memória é a fonte mais atual.
    // Reler o armazenamento aqui poderia sobrescrever o km acumulado.
    final ativoEmMemoria =
        _ativo && _deslocamentoId != null && _osId != null;

    if (!ativoEmMemoria) {
      final recuperado = await _recuperarEstado();

      if (!recuperado) return null;

      if (_osId != null) {
        await _iniciarEscutaStatusOS(osId: _osId!);
      }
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
    final emMemoria = _deslocamentoId != null && _osId == osId;

    final recuperado = emMemoria ? true : await _recuperarEstado();

    if (recuperado && _osId == osId) {
      await _finalizarLocalmente(tentarSincronizar: true);
      return;
    }

    // Trecho já encerrado (por exemplo, ao chegar) e aguardando envio:
    // o km está salvo na fila local, então não há o que finalizar.
    final fila = await _lerFila();

    if (fila.any((item) => item['os_id']?.toString() == osId.toString())) {
      await sincronizarPendentes();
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

    _destinoLat = null;
    _destinoLng = null;
    _aoChegar = null;
    _chegadaDetectada = false;
    _leiturasNoLocal = 0;

    _zerarContadores();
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