// Anteprima degli effetti, dal progetto Aula F75 Max Driver di Vitaly (licenza MIT,
// vedi macos/Runner/Aula/LICENSE-Aula-F75-Max-Driver.txt), riscritta in Dart.
import 'dart:math';
import 'dart:ui' show Color;

import 'aula_model.dart';

/// Il colore di un tasto in un certo istante. È un'imitazione: l'animazione vera
/// la disegna la tastiera e non si può leggere.
/// [x] e [y] sono la posizione del tasto da 0 a 1, [t] i secondi.
Color effectColor(AulaLighting s, double x, double y, double t) {
  final rate = 0.15 + s.speed.clamp(1, 5) * 0.15;
  final phase = t * rate;
  final along = switch (s.direction) {
    1 => y,
    2 => 1 - x,
    3 => 1 - y,
    _ => x,
  };
  final center = _distance(x - 0.5, y - 0.5);

  final (double hue, double level) = switch (s.mode) {
    0 => (0, 0),
    1 => (x * 0.85, 1),
    2 => (x, _press(x, y, t, rate)),
    3 => (x, 1 - _press(x, y, t, rate)),
    4 => (_hash(x, y, (t * rate * 6).floorToDouble()), _sparkle(x, y, t, rate)),
    5 => (x, pow(_fract(y - phase * 1.5 + _hash((x * 16).floorToDouble(), 0, 0)), 4).toDouble()),
    6 => (x, 1),
    7 => ((phase * 0.5).floorToDouble() * 0.17, 0.5 - 0.5 * cos(phase * pi)),
    8 => (phase * 0.25, 1),
    9 => (center - phase, _ring(center * 2 - phase * 2)),
    10 => (along - phase, _ring(along * 1.5 - phase * 1.5)),
    11 => (along - phase, 1),
    12 => (atan2(y - 0.5, x - 0.5) / (2 * pi) + phase * 0.5, 1),
    13 => _burst(center, _fract(phase * 0.5)),
    14 => (x, pow(_fract((1 - y) - phase * 1.5 + _hash((x * 16).floorToDouble(), 1, 0)), 4).toDouble()),
    15 => _ripples(x, y, phase),
    16 => ((along + (s.direction.isEven ? y : x) * 0.5) * 0.7 - phase, 1),
    17 => (phase.floorToDouble() * 0.23, pow(1 - _fract(phase), 2).toDouble()),
    18 => (along * 0.6 + y * sin(phase * pi) * 0.5, 1),
    19 => _shuttle(along, phase),
    _ => (x - t * 0.1, 1),
  };
  final base = s.rainbow ? HueColor.of(hue) : colorOf(s.color);
  return dim(base, level.clamp(0, 1) * s.brightness.clamp(1, 5) / 5);
}

/// Le luci dal vivo, solo per far capire che si muovono.
Color liveColor({required bool music, required double x, required double y, required double t}) {
  if (!music) return Color.lerp(const Color(0xFF00FF00), const Color(0xFFFFC800), 0.5 + 0.5 * sin(t * 0.8))!;
  final bar = 0.35 + 0.3 * sin(t * 5 + x * 9) + 0.3 * sin(t * 3.1 + x * 17);
  return dim(HueColor.of(x * 0.8), ((bar - (1 - y)) * 4).clamp(0.05, 1));
}

Color dim(Color c, double level) => Color.lerp(const Color(0xFF000000), c, level)!;

abstract final class HueColor {
  /// [hue] da 0 a 1, gira da solo oltre.
  static Color of(double hue, {double saturation = 1, double value = 1}) {
    final s = _fract(hue) * 6;
    double f(int n) {
      final k = (n + s) % 6;
      return value * (1 - saturation * max(0, min(min(k, 4 - k), 1)));
    }

    return Color.from(alpha: 1, red: f(5), green: f(3), blue: f(1));
  }
}

(double, double) _burst(double center, double burst) =>
    (burst, max(0, 1 - (center - burst * 0.9).abs() * 8) * (1 - burst * 0.6));

(double, double) _shuttle(double along, double phase) {
  final p = 0.5 - 0.5 * cos(phase * pi);
  return (p, max(0, 1 - (along - p).abs() * 6));
}

(double, double) _ripples(double x, double y, double phase) {
  var level = 0.0;
  var hue = 0.0;
  for (var drop = 0; drop < 3; drop++) {
    final cycle = phase * 0.6 + drop / 3;
    final i = cycle.floorToDouble();
    final d = _distance(x - _hash(i, drop.toDouble(), 11), y - _hash(i, drop.toDouble(), 13));
    final strength = max(0.0, 1 - (d - _fract(cycle) * 0.6).abs() * 14) * (1 - _fract(cycle));
    if (strength > level) {
      level = strength;
      hue = _hash(i, drop.toDouble(), 17);
    }
  }
  return (hue, level);
}

/// La tastiera è larga circa 2,5 volte l'altezza.
double _distance(double dx, double dy) => sqrt(dx * dx + dy * 0.4 * dy * 0.4);

double _ring(double v) => pow(0.5 + 0.5 * cos(_fract(v) * 2 * pi), 3).toDouble();

double _press(double x, double y, double t, double rate) {
  final cycle = t * rate * 1.5 + _hash(x, y, 7) * 8;
  return _hash(x, y, cycle.floorToDouble()) > 0.82 ? pow(1 - _fract(cycle), 2).toDouble() : 0;
}

double _sparkle(double x, double y, double t, double rate) {
  final cycle = t * rate * 3 + _hash(x, y, 3) * 5;
  return _hash(x, y, cycle.floorToDouble()) > 0.55 ? 1 - _fract(cycle) * 0.7 : 0.08;
}

double _fract(double v) => v - v.floorToDouble();

double _hash(double a, double b, double c) => _fract(sin(a * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453);
