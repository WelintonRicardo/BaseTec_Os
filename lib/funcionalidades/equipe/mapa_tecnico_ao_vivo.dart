import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../compartilhado/tema_cores.dart';
import '../cadastro/apresentacao/telas/cadastro_os/widgets/mapa_ponto_os.dart'
    show kUrlTilesMapa, kPacoteApp;

enum SituacaoMapaTecnico { deslocamento, execucao, parado }

/// Mini mapa ao vivo do técnico (página do técnico, visão do gestor).
///
/// - Mostra a posição atual do técnico.
/// - Em deslocamento: desenha o trajeto por ruas até a OS e quanto falta.
/// - Só consome dados enquanto está na tela: ao fechar a página o widget é
///   destruído (nenhum mapa, timer ou consulta continua rodando) e, com o
///   app em segundo plano, ele também não busca trajeto nem recarrega.
class MapaTecnicoAoVivo extends StatefulWidget {
  const MapaTecnicoAoVivo({
    super.key,
    required this.lat,
    required this.lng,
    required this.sinalEm,
    required this.situacao,
    this.destinoLat,
    this.destinoLng,
    this.destinoRotulo,
  });

  final double lat;
  final double lng;
  final DateTime sinalEm;
  final SituacaoMapaTecnico situacao;

  /// Cliente da OS em deslocamento (ou em execução).
  final double? destinoLat;
  final double? destinoLng;
  final String? destinoRotulo;

  @override
  State<MapaTecnicoAoVivo> createState() => _MapaTecnicoAoVivoState();
}

class _MapaTecnicoAoVivoState extends State<MapaTecnicoAoVivo>
    with WidgetsBindingObserver {
  static const double _metrosParaNovoTrajeto = 250;
  static const Duration _validadeTrajeto = Duration(minutes: 3);

  final MapController _ctrl = MapController();
  bool _pronto = false;
  bool _ampliado = false;
  bool _emPrimeiroPlano = true;

  bool _buscando = false;
  String? _erroTrajeto;

  List<LatLng> _linha = const [];
  double? _km;
  int? _minutos;
  DateTime? _buscadoEm;
  LatLng? _origemBuscada;
  LatLng? _destinoBuscado;

  LatLng get _tecnico => LatLng(widget.lat, widget.lng);

  LatLng? get _destino {
    final la = widget.destinoLat;
    final lo = widget.destinoLng;

    return (la == null || lo == null) ? null : LatLng(la, lo);
  }

  bool get _emRota =>
      widget.situacao == SituacaoMapaTecnico.deslocamento && _destino != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _talvezBuscarTrajeto();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    final ativo = estado == AppLifecycleState.resumed;

    if (ativo == _emPrimeiroPlano) return;

    _emPrimeiroPlano = ativo;

    if (ativo) _talvezBuscarTrajeto();
  }

  @override
  void didUpdateWidget(covariant MapaTecnicoAoVivo antigo) {
    super.didUpdateWidget(antigo);

    if (!_emRota) {
      if (_linha.isNotEmpty || _km != null) {
        setState(() {
          _linha = const [];
          _km = null;
          _minutos = null;
          _buscadoEm = null;
          _origemBuscada = null;
          _destinoBuscado = null;
          _erroTrajeto = null;
        });
      }
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _talvezBuscarTrajeto();
      });
    }

    final mudouPosicao = antigo.lat != widget.lat || antigo.lng != widget.lng;

    if (mudouPosicao && !_ampliado && _linha.isEmpty) {
      _centralizar();
    }
  }

  // ------------------------------------------------------------------
  // TRAJETO
  // ------------------------------------------------------------------

  bool _precisaNovoTrajeto() {
    final destino = _destino;

    if (!_emRota || destino == null) return false;
    if (_destinoBuscado == null || _origemBuscada == null || _buscadoEm == null) {
      return true;
    }

    if (_destinoBuscado != destino) return true;

    final andou = Geolocator.distanceBetween(
      _origemBuscada!.latitude,
      _origemBuscada!.longitude,
      widget.lat,
      widget.lng,
    );

    if (andou >= _metrosParaNovoTrajeto) return true;

    return DateTime.now().difference(_buscadoEm!) > _validadeTrajeto;
  }

  Future<void> _talvezBuscarTrajeto() async {
    if (_buscando || !_emPrimeiroPlano || !_precisaNovoTrajeto()) return;

    final destino = _destino!;
    final origem = _tecnico;

    setState(() {
      _buscando = true;
    });

    try {
      final r = await Supabase.instance.client.functions.invoke(
        'trajeto-tecnico',
        body: {
          'origem': {'lat': origem.latitude, 'lng': origem.longitude},
          'destino': {'lat': destino.latitude, 'lng': destino.longitude},
        },
      );

      final d = r.data;

      if (d is! Map || d['linha'] is! List) {
        throw Exception(d is Map ? (d['erro'] ?? 'sem trajeto') : 'sem trajeto');
      }

      final linha = <LatLng>[
        for (final p in (d['linha'] as List))
          if (p is List && p.length >= 2)
            LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()),
      ];

      if (!mounted) return;

      setState(() {
        _linha = linha;
        _km = (d['km'] as num?)?.toDouble();
        _minutos = (d['minutos'] as num?)?.round();
        _buscadoEm = DateTime.now();
        _origemBuscada = origem;
        _destinoBuscado = destino;
        _erroTrajeto = null;
        _buscando = false;
      });

      _enquadrar();
    } catch (_) {
      if (!mounted) return;

      // Sem trajeto por ruas: mostra a distância em linha reta e tenta de
      // novo só depois da validade (não fica insistindo e gastando dados).
      setState(() {
        _linha = const [];
        _km = null;
        _minutos = null;
        _buscadoEm = DateTime.now();
        _origemBuscada = origem;
        _destinoBuscado = destino;
        _erroTrajeto = 'Trajeto por ruas indisponível agora.';
        _buscando = false;
      });

      _enquadrar();
    }
  }

  // ------------------------------------------------------------------
  // CÂMERA
  // ------------------------------------------------------------------

  void _centralizar() {
    if (!_pronto) return;

    try {
      _ctrl.move(_tecnico, 15.5);
    } catch (_) {}
  }

  void _enquadrar() {
    if (!_pronto) return;

    final destino = _destino;

    try {
      if (_emRota && destino != null) {
        final pontos = <LatLng>[_tecnico, destino, ..._linha];

        _ctrl.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(pontos),
            padding: const EdgeInsets.fromLTRB(36, 72, 36, 36),
            maxZoom: 16.5,
          ),
        );
      } else {
        _centralizar();
      }
    } catch (_) {}
  }

  void _alternarAmpliado() {
    setState(() => _ampliado = !_ampliado);

    WidgetsBinding.instance.addPostFrameCallback((_) => _enquadrar());
  }

  // ------------------------------------------------------------------
  // TEXTOS
  // ------------------------------------------------------------------

  String _fmtKm(double km) => '${km.toStringAsFixed(1).replaceAll('.', ',')} km';

  String _fmtMin(int m) {
    if (m < 60) return '$m min';

    return '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')} min';
  }

  String _hhmm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  String _tempoAtras(DateTime d) {
    final m = DateTime.now().difference(d).inMinutes;

    if (m < 1) return 'agora';
    if (m < 60) return 'há $m min';
    if (m < 1440) return 'há ${m ~/ 60}h';

    return 'há ${m ~/ 1440} d';
  }

  /// (título, linha de detalhe, cor, ícone) do aviso sobre o mapa.
  (String, String?, Color, IconData) _aviso() {
    final destino = _destino;

    switch (widget.situacao) {
      case SituacaoMapaTecnico.deslocamento:
        String? detalhe;

        if (_km != null && _minutos != null && _buscadoEm != null) {
          final passou = DateTime.now().difference(_buscadoEm!).inMinutes;
          final falta = (_minutos! - passou).clamp(1, 100000);
          final chega = DateTime.now().add(Duration(minutes: falta));

          detalhe = '${_fmtKm(_km!)} · ${_fmtMin(falta)} · chega ~${_hhmm(chega)}';
        } else if (_buscando) {
          detalhe = 'Calculando trajeto...';
        } else if (destino != null) {
          final m = Geolocator.distanceBetween(
            widget.lat,
            widget.lng,
            destino.latitude,
            destino.longitude,
          );

          detalhe = '≈ ${_fmtKm(m / 1000)} em linha reta';
        } else {
          detalhe = 'OS sem localização no mapa';
        }

        return (
          'Em deslocamento${widget.destinoRotulo == null ? '' : ' · ${widget.destinoRotulo}'}',
          detalhe,
          AppCores.emAndamento,
          Icons.navigation_rounded,
        );

      case SituacaoMapaTecnico.execucao:
        return (
          'Em execução${widget.destinoRotulo == null ? '' : ' · ${widget.destinoRotulo}'}',
          'Posição ${_tempoAtras(widget.sinalEm)}',
          AppCores.alerta,
          Icons.engineering_rounded,
        );

      case SituacaoMapaTecnico.parado:
        return (
          'Posição atual',
          'Atualizada ${_tempoAtras(widget.sinalEm)}',
          AppCores.concluido,
          Icons.my_location_rounded,
        );
    }
  }

  // ------------------------------------------------------------------
  // TELA
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final (titulo, detalhe, cor, icone) = _aviso();
    final destino = _destino;
    final mostrarDestino = destino != null &&
        widget.situacao != SituacaoMapaTecnico.parado;

    final altura = _ampliado
        ? (MediaQuery.sizeOf(context).height * 0.62).clamp(360.0, 640.0)
        : 260.0;

    final antigo = DateTime.now().difference(widget.sinalEm).inMinutes > 10;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
          child: Row(children: [
            const Icon(Icons.map_rounded, size: 19, color: AppCores.primaria),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('Mapa em tempo real',
                  style: TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 15,
                      fontWeight: FontWeight.w700)),
            ),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: antigo ? AppCores.alerta : AppCores.concluido,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(antigo ? 'Posição antiga' : 'Ao vivo',
                style: const TextStyle(
                    color: AppCores.textoSecundario, fontSize: 12.5)),
            IconButton(
              tooltip: _ampliado ? 'Reduzir mapa' : 'Ampliar mapa',
              onPressed: _alternarAmpliado,
              icon: Icon(
                  _ampliado
                      ? Icons.close_fullscreen_rounded
                      : Icons.open_in_full_rounded,
                  size: 20,
                  color: AppCores.textoSecundario),
            ),
          ]),
        ),
        ClipRRect(
          borderRadius:
              const BorderRadius.vertical(bottom: Radius.circular(16)),
          child: SizedBox(
            height: altura,
            width: double.infinity,
            child: Stack(children: [
              FlutterMap(
                mapController: _ctrl,
                options: MapOptions(
                  initialCenter: _tecnico,
                  initialZoom: 15.5,
                  minZoom: 3,
                  maxZoom: 19,
                  // Com o mapa pequeno, o dedo rola a página; ao ampliar,
                  // o mapa passa a aceitar arrastar e zoom completo.
                  interactionOptions: InteractionOptions(
                    flags: _ampliado
                        ? InteractiveFlag.all & ~InteractiveFlag.rotate
                        : InteractiveFlag.pinchZoom |
                            InteractiveFlag.doubleTapZoom,
                  ),
                  onMapReady: () {
                    _pronto = true;
                    _enquadrar();
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate: kUrlTilesMapa,
                    userAgentPackageName: kPacoteApp,
                    maxNativeZoom: 19,
                  ),
                  if (_linha.length >= 2)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: _linha,
                          strokeWidth: 5.5,
                          color: AppCores.emAndamento,
                          borderStrokeWidth: 1.5,
                          borderColor: Colors.white,
                        ),
                      ],
                    )
                  else if (_emRota && destino != null)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: [_tecnico, destino],
                          strokeWidth: 3,
                          color: AppCores.emAndamento.withValues(alpha: 0.7),
                          pattern: StrokePattern.dashed(segments: const [8, 8]),
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      if (mostrarDestino)
                        Marker(
                          point: destino,
                          width: 44,
                          height: 44,
                          alignment: Alignment.topCenter,
                          child: const Icon(Icons.location_on,
                              color: Colors.deepOrange, size: 44),
                        ),
                      Marker(
                        point: _tecnico,
                        width: 40,
                        height: 40,
                        child: Container(
                          decoration: BoxDecoration(
                            color: cor,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: const [
                              BoxShadow(blurRadius: 6, color: Colors.black38),
                            ],
                          ),
                          child: Icon(
                            widget.situacao == SituacaoMapaTecnico.execucao
                                ? Icons.engineering_rounded
                                : Icons.directions_car_filled_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const RichAttributionWidget(
                    alignment: AttributionAlignment.bottomRight,
                    attributions: [
                      TextSourceAttribution('© OpenStreetMap'),
                    ],
                  ),
                ],
              ),

              // Aviso sobre o mapa: status + quanto falta.
              Positioned(
                left: 10,
                right: 10,
                top: 10,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xEE0F172A),
                        borderRadius: BorderRadius.circular(12),
                        border:
                            Border.all(color: cor.withValues(alpha: 0.7)),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(icone, color: cor, size: 20),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(titulo,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: cor,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800)),
                              if (detalhe != null)
                                Text(detalhe,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600)),
                              if (_erroTrajeto != null && _emRota)
                                Text(_erroTrajeto!,
                                    style: const TextStyle(
                                        color: Colors.white60, fontSize: 11)),
                            ],
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),

              // Recentrar.
              Positioned(
                right: 10,
                bottom: 34,
                child: Material(
                  color: Colors.white,
                  shape: const CircleBorder(),
                  elevation: 3,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _enquadrar,
                    child: const Padding(
                      padding: EdgeInsets.all(9),
                      child: Icon(Icons.my_location_rounded,
                          size: 20, color: Color(0xFF0F172A)),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
