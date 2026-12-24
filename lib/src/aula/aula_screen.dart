/// Immagini e GIF per lo schermo da 128×128 della AULA F75 Max.
library;

import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

const screenSize = 128;
const screenMaxFrames = 255;
const _header = 256;
const _chunk = 4096;
const _maxFrameMs = 510;
const _frameBytes = screenSize * screenSize * 2;

enum ScreenFit {
  cover('Riempi'),
  contain('Intera'),
  stretch('Stira');

  const ScreenFit(this.label);
  final String label;
}

/// Un'immagine già aperta, con tutti i fotogrammi e i loro tempi.
class ScreenSource {
  ScreenSource(this.name, this.frames, this.delays);

  final String name;
  final List<ui.Image> frames;

  /// Millisecondi di ogni fotogramma.
  final List<int> delays;

  bool get animated => frames.length > 1;
  int get width => frames.first.width;
  int get height => frames.first.height;

  /// Apre PNG, JPG, WebP, BMP o GIF. Le GIF molto lunghe si fermano a 600 fotogrammi.
  static Future<ScreenSource> decode(String name, Uint8List bytes) async {
    // Le foto grandi si rimpiccioliscono già in apertura: sullo schermo sono 128 pixel.
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(bytes),
      getTargetSize: (w, h) {
        final scale = 512 / min(w, h);
        return scale >= 1
            ? ui.TargetImageSize(width: w, height: h)
            : ui.TargetImageSize(width: max(1, (w * scale).round()), height: max(1, (h * scale).round()));
      },
    );
    final frames = <ui.Image>[];
    final delays = <int>[];
    try {
      final count = min(codec.frameCount, 600);
      for (var i = 0; i < count; i++) {
        final f = await codec.getNextFrame();
        frames.add(f.image);
        // I browser trattano 0 e 10 ms come 100 ms: faccio lo stesso.
        final ms = f.duration.inMilliseconds;
        delays.add(ms <= 10 ? 100 : ms);
      }
    } finally {
      codec.dispose();
    }
    return ScreenSource(name, frames, delays);
  }

  void dispose() {
    for (final f in frames) {
      f.dispose();
    }
  }
}

/// Dove cade l'immagine sullo schermo. [dx] e [dy] vanno da -1 a 1 e la spostano
/// quando è più grande dello schermo.
ui.Rect screenRect(int width, int height, ScreenFit fit, {double zoom = 1, double dx = 0, double dy = 0}) {
  const side = 128.0;
  var w = side;
  var h = side;
  if (fit != ScreenFit.stretch) {
    final sx = side / width;
    final sy = side / height;
    final scale = fit == ScreenFit.cover ? max(sx, sy) : min(sx, sy);
    w = width * scale;
    h = height * scale;
  }
  w *= zoom;
  h *= zoom;
  final spareX = max(0.0, w - side) / 2;
  final spareY = max(0.0, h - side) / 2;
  return ui.Rect.fromLTWH((side - w) / 2 + dx * spareX, (side - h) / 2 + dy * spareY, w, h);
}

/// Quali fotogrammi tenere per restare entro [limit]: li prende a distanza regolare
/// e somma i tempi di quelli saltati, così la GIF dura uguale. [speed] 0.5 = metà velocità.
///
/// La tastiera non tiene un fotogramma per più di 510 ms: quelli più lunghi li ripeto,
/// altrimenti la GIF andrebbe più veloce dell'originale.
List<({int index, int ms})> pickFrames(List<int> delays, int limit, {double speed = 1}) {
  final n = min(delays.length, min(limit, screenMaxFrames));
  final picked = [
    for (var i = 0; i < n; i++)
      () {
        final from = i * delays.length ~/ n;
        final to = (i + 1) * delays.length ~/ n;
        final ms = delays.sublist(from, to).fold(0, (a, b) => a + b);
        return (index: from, ms: max(1, (ms / speed).round()));
      }(),
  ];
  // Un'immagine ferma non ha bisogno di ripetizioni.
  if (n < 2) return picked;
  final repeated = [
    for (final f in picked)
      for (var k = 0, parts = (f.ms / _maxFrameMs).ceil(); k < parts; k++) (index: f.index, ms: (f.ms / parts).round()),
  ];
  return repeated.length <= screenMaxFrames ? repeated : picked;
}

/// La tastiera conta i tempi a passi di 2 ms, in un byte: al massimo 510 ms.
int delayByte(int ms) => (ms / 2).round().clamp(1, 255);

/// Disegna i fotogrammi a 128×128 e li impacchetta come li vuole la tastiera:
/// 256 byte di intestazione (quanti sono, poi i tempi), pixel RGB565 little endian,
/// il tutto in blocchi da 4096 byte.
Future<Uint8List> encodeScreen(
  ScreenSource source, {
  ScreenFit fit = ScreenFit.cover,
  double zoom = 1,
  double dx = 0,
  double dy = 0,
  int limit = screenMaxFrames,
  double speed = 1,
}) async {
  final picked = pickFrames(source.delays, limit, speed: speed);
  final rect = screenRect(source.width, source.height, fit, zoom: zoom, dx: dx, dy: dy);
  final length = _header + picked.length * _frameBytes;
  final out = Uint8List((length + _chunk - 1) ~/ _chunk * _chunk);
  out[0] = picked.length;
  for (var i = 0; i < picked.length; i++) {
    out[1 + i] = delayByte(picked[i].ms);
    final rgba = await _render(source.frames[picked[i].index], rect);
    writeRgb565(rgba, out, _header + i * _frameBytes);
  }
  return out;
}

Future<Uint8List> _render(ui.Image image, ui.Rect rect) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(const ui.Rect.fromLTWH(0, 0, 128, 128), ui.Paint()..color = const ui.Color(0xFF000000));
  canvas.drawImageRect(
    image,
    ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    rect,
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final picture = recorder.endRecording();
  final small = await picture.toImage(screenSize, screenSize);
  picture.dispose();
  final data = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
  small.dispose();
  return data!.buffer.asUint8List();
}

void writeRgb565(Uint8List rgba, Uint8List out, int offset) {
  for (var i = 0, o = offset; i + 3 < rgba.length; i += 4, o += 2) {
    final pixel = (rgba[i] >> 3) << 11 | (rgba[i + 1] >> 2) << 5 | rgba[i + 2] >> 3;
    out[o] = pixel & 0xFF;
    out[o + 1] = pixel >> 8;
  }
}
