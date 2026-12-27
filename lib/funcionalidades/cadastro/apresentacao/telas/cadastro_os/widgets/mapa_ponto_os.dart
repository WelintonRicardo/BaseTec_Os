// lib/funcionalidades/cadastro/apresentacao/telas/cadastro_os/widgets/mapa_ponto_os.dart

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

/// Endereço dos mapas exibidos. Para trocar de fornecedor (por exemplo um
/// plano pago, quando o uso crescer), é só mudar esta linha.
/// Atenção: o servidor gratuito do OpenStreetMap é para uso leve.
const String kUrlTilesMapa = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

const String kPacoteApp = 'com.basetec.os';

/// Mostra o ponto da casa.
///
/// Na tela da OS aparece só uma PRÉVIA fixa (imagem do local com o pino),
/// leve e que não trava ao redimensionar a janela. O mapa interativo abre
/// numa janela própria ("Ajustar no mapa"), onde o gestor toca no lugar certo.
class MapaPontoOs extends StatelessWidget {
  final double? latitude;
  final double? longitude;

  /// true = ponto da casa; false = só a rua ou a região.
  final bool exato;

  final bool buscando;

  /// Mensagem curta sobre o ponto.
  final String? aviso;

  /// O gestor confirmou um ponto no mapa.
  final void Function(double lat, double lng) onPonto;

  final VoidCallback onUsarMinhaLocalizacao;

  final VoidCallback onRemover;

  /// Mantido por compatibilidade (a prévia é sempre centralizada no ponto).
  final bool centralizar;

  final double altura;

  const MapaPontoOs({
    Key? key,
    required this.latitude,
    required this.longitude,
    required this.exato,
    required this.buscando,
    required this.aviso,
    required this.onPonto,
    required this.onUsarMinhaLocalizacao,
    required this.onRemover,
    this.centralizar = true,
    this.altura = 200,
  }) : super(key: key);

  bool get _temPonto => latitude != null && longitude != null;

  Future<void> _abrirNoMapa() async {
    if (!_temPonto) {
      return;
    }

    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude',
    );

    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _ajustar(BuildContext context) async {
    final tela = MediaQuery.of(context).size;

    final resultado = await showDialog<LatLng>(
      context: context,
      builder: (_) => _DialogoAjusteMapa(
        inicial: _temPonto ? LatLng(latitude!, longitude!) : null,
        exato: exato,
        largura: math.min(760, tela.width - 32),
        altura: math.min(560, tela.height - 180),
      ),
    );

    if (resultado != null) {
      onPonto(resultado.latitude, resultado.longitude);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;

    Color corStatus;
    String textoStatus;

    if (buscando) {
      corStatus = cores.primary;
      textoStatus = 'Localizando...';
    } else if (!_temPonto) {
      corStatus = cores.outline;
      textoStatus = 'Sem ponto';
    } else if (exato) {
      corStatus = Colors.green;
      textoStatus = 'Confirmado';
    } else {
      corStatus = Colors.orange;
      textoStatus = 'Aproximado';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.place_outlined, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Localização no mapa',
                style: tema.textTheme.titleSmall,
              ),
            ),
            if (buscando)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: corStatus.withOpacity(0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                textoStatus,
                style: TextStyle(
                  color: corStatus,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: altura,
            child: _temPonto
                ? _PreviaMapa(
                    latitude: latitude!,
                    longitude: longitude!,
                    exato: exato,
                  )
                : Container(
                    color: cores.onSurface.withOpacity(0.06),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.map_outlined,
                          size: 40,
                          color: cores.outline,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Preencha CEP, rua e número e o ponto da casa '
                          'aparece aqui.',
                          textAlign: TextAlign.center,
                          style: tema.textTheme.bodyMedium?.copyWith(
                            color: cores.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
        if (aviso != null) ...[
          const SizedBox(height: 6),
          Text(
            aviso!,
            style: tema.textTheme.bodySmall?.copyWith(
              color: cores.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilledButton.icon(
              onPressed: buscando ? null : () => _ajustar(context),
              icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
              label: Text(_temPonto ? 'Ajustar no mapa' : 'Marcar no mapa'),
            ),
            OutlinedButton.icon(
              onPressed: buscando ? null : onUsarMinhaLocalizacao,
              icon: const Icon(Icons.my_location, size: 18),
              label: const Text('Usar minha localização'),
            ),
            if (_temPonto)
              OutlinedButton.icon(
                onPressed: _abrirNoMapa,
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Ver no Google Maps'),
              ),
            if (_temPonto)
              TextButton(
                onPressed: onRemover,
                child: const Text('Remover ponto'),
              ),
          ],
        ),
      ],
    );
  }
}

// ===========================================================
// PRÉVIA FIXA: 15 pedaços de imagem lado a lado, sem mapa interativo.
// Não mexe em câmera, não recalcula nada ao redimensionar.
// ===========================================================

class _PreviaMapa extends StatelessWidget {
  final double latitude;
  final double longitude;
  final bool exato;

  const _PreviaMapa({
    required this.latitude,
    required this.longitude,
    required this.exato,
  });

  static const double _tile = 256;
  static const int _colunas = 5;
  static const int _linhas = 3;

  @override
  Widget build(BuildContext context) {
    final zoom = exato ? 17 : 15;
    final n = math.pow(2, zoom).toDouble();

    final latRad = latitude * math.pi / 180;

    final x = (longitude + 180) / 360 * n;
    final y =
        (1 - math.log(math.tan(latRad) + 1 / math.cos(latRad)) / math.pi) /
        2 *
        n;

    final tx = x.floor();
    final ty = y.floor();

    // Posição do ponto dentro do mosaico (5 x 3 tiles).
    final px = (_colunas ~/ 2) * _tile + (x - tx) * _tile;
    final py = (_linhas ~/ 2) * _tile + (y - ty) * _tile;

    final tiles = <Widget>[];

    for (var l = 0; l < _linhas; l++) {
      for (var c = 0; c < _colunas; c++) {
        final xi = ((tx + c - _colunas ~/ 2) % n.toInt()).toInt();
        final yi = ty + l - _linhas ~/ 2;

        if (yi < 0 || yi >= n.toInt()) {
          continue;
        }

        final url = kUrlTilesMapa
            .replaceAll('{z}', '$zoom')
            .replaceAll('{x}', '$xi')
            .replaceAll('{y}', '$yi');

        tiles.add(
          Positioned(
            left: c * _tile,
            top: l * _tile,
            width: _tile,
            height: _tile,
            child: Image.network(
              url,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) =>
                  Container(color: Colors.black12),
            ),
          ),
        );
      }
    }

    return LayoutBuilder(
      builder: (context, caixa) {
        final w = caixa.maxWidth.isFinite ? caixa.maxWidth : 600.0;
        final h = caixa.maxHeight.isFinite ? caixa.maxHeight : 200.0;

        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: w / 2 - px,
              top: h / 2 - py,
              width: _colunas * _tile,
              height: _linhas * _tile,
              child: Stack(children: tiles),
            ),
            Positioned(
              left: w / 2 - 23,
              top: h / 2 - 46,
              child: const Icon(
                Icons.location_on,
                color: Colors.red,
                size: 46,
              ),
            ),
            const Positioned(
              right: 6,
              bottom: 4,
              child: Text(
                '© OpenStreetMap',
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.black54,
                  backgroundColor: Colors.white70,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ===========================================================
// JANELA DO MAPA INTERATIVO (tamanho fixo, escolhido ao abrir)
// ===========================================================

class _DialogoAjusteMapa extends StatefulWidget {
  final LatLng? inicial;
  final bool exato;
  final double largura;
  final double altura;

  const _DialogoAjusteMapa({
    required this.inicial,
    required this.exato,
    required this.largura,
    required this.altura,
  });

  @override
  State<_DialogoAjusteMapa> createState() => _DialogoAjusteMapaState();
}

class _DialogoAjusteMapaState extends State<_DialogoAjusteMapa> {
  LatLng? _ponto;

  @override
  void initState() {
    super.initState();
    _ponto = widget.inicial;
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    final centro = widget.inicial ?? const LatLng(-14.2350, -51.9253);
    final zoom = widget.inicial == null ? 4.0 : (widget.exato ? 17.0 : 15.0);

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Toque no mapa onde fica a casa do cliente',
              style: tema.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Aproxime o zoom para marcar com precisão.',
              style: tema.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: widget.largura,
                height: widget.altura - 120 < 240 ? 240 : widget.altura - 120,
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: centro,
                    initialZoom: zoom,
                    minZoom: 3,
                    maxZoom: 19,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                    ),
                    onTap: (_, p) => setState(() => _ponto = p),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: kUrlTilesMapa,
                      userAgentPackageName: kPacoteApp,
                      maxNativeZoom: 19,
                    ),
                    if (_ponto != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _ponto!,
                            width: 46,
                            height: 46,
                            alignment: Alignment.topCenter,
                            child: const Icon(
                              Icons.location_on,
                              color: Colors.red,
                              size: 46,
                            ),
                          ),
                        ],
                      ),
                    const RichAttributionWidget(
                      attributions: [TextSourceAttribution('© OpenStreetMap')],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancelar'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _ponto == null
                      ? null
                      : () => Navigator.of(context).pop(_ponto),
                  child: const Text('Confirmar ponto'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
