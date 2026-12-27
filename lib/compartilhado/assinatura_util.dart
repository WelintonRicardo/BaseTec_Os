import 'dart:typed_data';
import 'dart:ui' as ui;

/// Garante assinatura PRETA sobre fundo BRANCO.
///
/// Assinaturas antigas foram salvas com traço branco e fundo transparente
/// (invisíveis em papel branco). Se a imagem tiver fundo transparente, o
/// traço é pintado de preto e o fundo de branco. Imagens já pretas sobre
/// branco (as novas) passam sem alteração.
Future<Uint8List> assinaturaPreta(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final img = frame.image;

    final dados = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (dados == null) return bytes;

    // Fundo transparente? Confere o canto e alguns pontos.
    final w = img.width, h = img.height;
    bool transparente = false;
    for (final p in [
      0,
      (w - 1) * 4,
      ((h - 1) * w) * 4,
      (((h ~/ 2) * w) + (w ~/ 2)) * 4,
    ]) {
      if (p + 3 < dados.lengthInBytes && dados.getUint8(p + 3) < 250) {
        transparente = true;
        break;
      }
    }
    if (!transparente) return bytes;

    final gravador = ui.PictureRecorder();
    final canvas = ui.Canvas(gravador);
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    canvas.drawImage(
      img,
      ui.Offset.zero,
      ui.Paint()
        ..colorFilter = const ui.ColorFilter.matrix(<double>[
          0, 0, 0, 0, 0, //
          0, 0, 0, 0, 0,
          0, 0, 0, 0, 0,
          0, 0, 0, 1, 0,
        ]),
    );
    final saida = await gravador.endRecording().toImage(w, h);
    final png = await saida.toByteData(format: ui.ImageByteFormat.png);
    return png == null ? bytes : png.buffer.asUint8List();
  } catch (_) {
    return bytes;
  }
}
