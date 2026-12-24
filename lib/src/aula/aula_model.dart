/// Quello che la AULA F75 Max tiene nella sua memoria: luci, colori, tasti, macro.
library;

import 'dart:math';
import 'dart:ui' show Color;

import '../model/keyboard.dart';

/// Colore ↔ numero 0xRRGGBB, come lo vuole la tastiera.
int rgbOf(Color c) => c.toARGB32() & 0xFFFFFF;
Color colorOf(int rgb) => Color(0xFF000000 | rgb);

/// Dal nome del tasto in Tocco a quello usato dal driver (macos/Runner/Aula/Keymap.swift).
const _names = {
  'esc': 'Esc',
  'grave': '`',
  'minus': '-',
  'equal': '=',
  'backspace': 'Backspace',
  'delete': 'Del',
  'tab': 'Tab',
  'lbracket': '[',
  'rbracket': ']',
  'backslash': r'\',
  'pgup': 'PgUp',
  'caps': 'Caps',
  'semicolon': ';',
  'quote': "'",
  'enter': 'Enter',
  'pgdn': 'PgDn',
  'lshift': 'LShift',
  'comma': ',',
  'period': '.',
  'slash': '/',
  'rshift': 'RShift',
  'up': 'Up',
  'end': 'End',
  'lctrl': 'Ctrl',
  'lgui': 'Win',
  'lalt': 'LAlt',
  'space': 'Space',
  'ralt': 'RAlt',
  'fn': 'Fn',
  'left': 'Left',
  'down': 'Down',
  'right': 'Right',
};

/// Lettere, numeri e F1–F12 hanno lo stesso nome, in maiuscolo.
String aulaKeyName(String id) => _names[id] ?? id.toUpperCase();

// ---------------------------------------------------------------------------
// Luci
// ---------------------------------------------------------------------------

/// Gli effetti del firmware: la posizione nella lista è il numero che riceve la tastiera.
const aulaEffects = [
  'Spente',
  'Fissa',
  'Si accende al tocco',
  'Si spegne al tocco',
  'Scintille',
  'Pioggia',
  'Multicolore',
  'Respiro',
  'Spettro',
  'Dal centro',
  'Scorrimento',
  'Onda',
  'Rotazione',
  'Esplosione',
  'Lancio',
  'Increspature',
  'Flusso',
  'Pulsazione',
  'Inclinazione',
  'Navetta',
];

const aulaDirections = ['→', '↓', '←', '↑'];

const aulaMusicEffects = ['Battito', 'Spettro', 'Bassi', 'Zone', 'Cascata', 'Plasma'];

class AulaLighting {
  const AulaLighting({
    this.mode = 1,
    this.brightness = 5,
    this.speed = 3,
    this.direction = 0,
    this.rainbow = false,
    this.color = 0x4664FF,
  });

  final int mode;

  /// 1–5
  final int brightness;
  final int speed;

  /// 0 destra, 1 giù, 2 sinistra, 3 su
  final int direction;
  final bool rainbow;
  final int color;

  AulaLighting copyWith({int? mode, int? brightness, int? speed, int? direction, bool? rainbow, int? color}) =>
      AulaLighting(
        mode: mode ?? this.mode,
        brightness: brightness ?? this.brightness,
        speed: speed ?? this.speed,
        direction: direction ?? this.direction,
        rainbow: rainbow ?? this.rainbow,
        color: color ?? this.color,
      );

  Map<String, Object?> toMap() => {
    'mode': mode,
    'brightness': brightness,
    'speed': speed,
    'direction': direction,
    'colorful': rainbow,
    'color': color,
  };

  static AulaLighting fromMap(Object? raw) {
    if (raw is! Map) return const AulaLighting();
    int n(String key, int fallback, int max) => ((raw[key] as num?)?.toInt() ?? fallback).clamp(0, max);
    return AulaLighting(
      mode: n('mode', 1, aulaEffects.length - 1),
      brightness: n('brightness', 5, 5),
      speed: n('speed', 3, 5),
      direction: n('direction', 0, 3),
      rainbow: raw['colorful'] == true,
      color: n('color', 0x4664FF, 0xFFFFFF),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AulaLighting &&
      other.mode == mode &&
      other.brightness == brightness &&
      other.speed == speed &&
      other.direction == direction &&
      other.rainbow == rainbow &&
      other.color == color;

  @override
  int get hashCode => Object.hash(mode, brightness, speed, direction, rainbow, color);
}

/// Colori per tasto: id del tasto in Tocco → 0xRRGGBB. Un tasto assente è spento.
typedef KeyColors = Map<String, int>;

KeyColors keyColorsFrom(Object? raw) => {
  if (raw is Map)
    for (final e in raw.entries)
      if (e.value is num && Layouts.aulaF75.byId('${e.key}') != null)
        '${e.key}': (e.value as num).toInt().clamp(0, 0xFFFFFF),
};

/// Gruppi di tasti da colorare con un click.
final Map<String, List<String>> aulaKeyGroups = {
  'Tutti': [for (final k in Layouts.aulaF75.keys) k.id],
  'Lettere': 'qwertyuiopasdfghjklzxcvbnm'.split(''),
  'Numeri': '1234567890'.split(''),
  'F1–F12': [for (var i = 1; i <= 12; i++) 'f$i'],
  'Modificatori': [
    for (final k in Layouts.aulaF75.keys)
      if (k.tone == KeyTone.mod && !k.id.startsWith('f') || k.id == 'fn') k.id,
  ],
  'Frecce': ['up', 'left', 'down', 'right'],
  'WASD': ['w', 'a', 's', 'd'],
};

/// Combinazioni pronte per i colori tasto per tasto.
final Map<String, KeyColors Function()> aulaPalettes = {
  'FD': () => _paint((k) => k.id == 'esc' || k.id == 'enter' ? 0xFFFFFF : 0x4664FF),
  'Ghiaccio': () => _paint((k) => k.tone == KeyTone.mod ? 0x1E6BFF : 0x8BE9FF),
  'Tramonto': () => _paint((k) => _mix(0xFF2D55, 0xFFB000, k.y / 5.25)),
  'Arcobaleno': () => _paint((k) => _hue((k.x + k.w / 2) / 16 * 320)),
  'Natale': () => _paint((k) {
    if (k.id == 'esc') return 0xFFC400; // la stella
    return ((k.x + k.y).floor() % 2 == 0) ? 0xFF1020 : 0x00C030;
  }),
};

KeyColors _paint(int Function(KeyDef k) color) => {for (final k in Layouts.aulaF75.keys) k.id: color(k)};

int _mix(int a, int b, double t) => rgbOf(Color.lerp(colorOf(a), colorOf(b), t.clamp(0, 1))!);

int _hue(double h) {
  double f(int n) {
    final k = (n + h / 60) % 6;
    return 1 - max(0, min(min(k, 4 - k), 1)).toDouble();
  }

  return (f(5) * 255).round() << 16 | (f(3) * 255).round() << 8 | (f(1) * 255).round();
}

/// Uno stile di luci salvato con un nome: un effetto oppure i colori per tasto.
class AulaLook {
  const AulaLook({required this.name, required this.lighting, this.keys});

  final String name;
  final AulaLighting lighting;

  /// Se c'è, lo stile è "tasto per tasto" e dell'effetto conta solo la luminosità.
  final KeyColors? keys;

  Map<String, Object?> toJson() => {'name': name, 'lighting': lighting.toMap(), if (keys != null) 'keys': keys};

  static AulaLook fromJson(Map<Object?, Object?> j) => AulaLook(
    name: j['name'] as String? ?? 'Stile',
    lighting: AulaLighting.fromMap(j['lighting']),
    keys: j['keys'] == null ? null : keyColorsFrom(j['keys']),
  );
}

// ---------------------------------------------------------------------------
// Tasti nella tastiera
// ---------------------------------------------------------------------------

enum AulaActionKind { key, media, macro }

/// Funzione scritta nella memoria della tastiera: vale su qualsiasi computer, senza Tocco.
class AulaAction {
  const AulaAction.key(this.usage) : kind = AulaActionKind.key, macro = '';
  const AulaAction.media(this.usage) : kind = AulaActionKind.media, macro = '';
  const AulaAction.macro(this.macro) : kind = AulaActionKind.macro, usage = 0;

  final AulaActionKind kind;
  final int usage;
  final String macro;

  /// Tasti che il firmware sa scrivere.
  static bool supports(int usage) => (usage >= 0x04 && usage <= 0x73) || (usage >= 0xE0 && usage <= 0xE7);

  Map<String, Object?> toMap() => {
    'kind': kind.name,
    if (kind == AulaActionKind.macro) 'macro': macro else 'usage': usage,
  };

  static AulaAction? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final usage = (raw['usage'] as num?)?.toInt() ?? 0;
    return switch (raw['kind']) {
      'key' when supports(usage) => AulaAction.key(usage),
      'media' when usage > 0 => AulaAction.media(usage),
      'macro' when raw['macro'] is String => AulaAction.macro(raw['macro'] as String),
      _ => null,
    };
  }

  @override
  bool operator ==(Object other) =>
      other is AulaAction && other.kind == kind && other.usage == usage && other.macro == macro;

  @override
  int get hashCode => Object.hash(kind, usage, macro);
}

/// Codici HID "consumer" (tasti multimediali).
const aulaMedia = {
  0xCD: 'Play / Pausa',
  0xB6: 'Precedente',
  0xB5: 'Successivo',
  0xE2: 'Muto',
  0xEA: 'Volume −',
  0xE9: 'Volume +',
  0x70: 'Luminosità −',
  0x6F: 'Luminosità +',
  0x192: 'Calcolatrice',
};

/// Come si chiama il tasto con questo codice HID.
String usageLabel(int usage) {
  final k = Layouts.byFlutterUsage(0x00070000 | usage);
  if (k == null) return '0x${usage.toRadixString(16).toUpperCase()}';
  return k.label.isEmpty ? 'Spazio' : k.label;
}

class AulaMacroEvent {
  const AulaMacroEvent(this.usage, {required this.down, required this.ms});

  final int usage;
  final bool down;

  /// Pausa dopo l'evento.
  final int ms;

  Map<String, Object?> toMap() => {'usage': usage, 'down': down, 'ms': ms};
}

class AulaMacro {
  AulaMacro({required this.id, required this.name, required this.events});

  final String id;
  String name;
  List<AulaMacroEvent> events;

  static String newId() {
    final r = Random.secure();
    final h = [for (var i = 0; i < 16; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join().toUpperCase();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  /// Ogni tasto premuto deve anche essere rilasciato, altrimenti resta giù.
  bool get valid {
    final held = <int>{};
    for (final e in events) {
      if (!AulaAction.supports(e.usage)) return false;
      if (e.down ? !held.add(e.usage) : !held.remove(e.usage)) return false;
    }
    return events.isNotEmpty && held.isEmpty;
  }

  String get summary => [
    for (final e in events)
      if (e.down) usageLabel(e.usage),
  ].join(' ');

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'events': [for (final e in events) e.toMap()],
  };

  static AulaMacro fromMap(Map<Object?, Object?> j) => AulaMacro(
    id: j['id'] as String? ?? newId(),
    name: j['name'] as String? ?? 'Macro',
    events: [
      for (final e in (j['events'] as List?) ?? const [])
        if (e is Map)
          AulaMacroEvent(
            (e['usage'] as num?)?.toInt() ?? 0,
            down: e['down'] == true,
            ms: ((e['ms'] as num?)?.toInt() ?? 10).clamp(10, 60000),
          ),
    ],
  );
}

/// La memoria tiene 100 macro e circa 2700 byte in tutto (8 per ogni pressione o rilascio).
const aulaMacroSlots = 100;
const aulaMacroRecords = 337;

bool macrosFit(List<AulaMacro> macros) =>
    macros.length <= aulaMacroSlots && macros.fold<int>(0, (n, m) => n + m.events.length + 1) <= aulaMacroRecords;

// ---------------------------------------------------------------------------

/// Tutto quello che Tocco ricorda della AULA (la tastiera non si può rileggere).
class AulaConfig {
  AulaConfig({
    this.lighting = const AulaLighting(),
    KeyColors? keyColors,
    this.keyBrightness = 5,
    this.perKeyActive = false,
    this.musicEffect = 0,
    List<AulaLook>? looks,
    Map<String, AulaAction>? base,
    Map<String, AulaAction>? fn,
    List<AulaMacro>? macros,
    this.response = 1,
    this.sleep = 2,
    this.gameMode = false,
    this.autoClock = false,
  }) : keyColors = keyColors ?? aulaPalettes['FD']!(),
       looks = looks ?? [],
       base = base ?? {},
       fn = fn ?? {},
       macros = macros ?? [];

  AulaLighting lighting;
  KeyColors keyColors;
  int keyBrightness;

  /// L'ultima cosa mandata alla tastiera sono i colori per tasto (e non un effetto).
  bool perKeyActive;
  int musicEffect;
  final List<AulaLook> looks;
  final Map<String, AulaAction> base;
  final Map<String, AulaAction> fn;
  final List<AulaMacro> macros;
  int response;
  int sleep;
  bool gameMode;
  bool autoClock;

  Map<String, Object?> toJson() => {
    'lighting': lighting.toMap(),
    'keyColors': keyColors,
    'keyBrightness': keyBrightness,
    'perKeyActive': perKeyActive,
    'musicEffect': musicEffect,
    'looks': [for (final l in looks) l.toJson()],
    'base': {for (final e in base.entries) e.key: e.value.toMap()},
    'fn': {for (final e in fn.entries) e.key: e.value.toMap()},
    'macros': [for (final m in macros) m.toMap()],
    'response': response,
    'sleep': sleep,
    'gameMode': gameMode,
    'autoClock': autoClock,
  };

  static AulaConfig fromJson(Object? raw) {
    if (raw is! Map) return AulaConfig();
    int n(String key, int fallback, int min, int max) => ((raw[key] as num?)?.toInt() ?? fallback).clamp(min, max);
    Map<String, AulaAction> actions(Object? m) => {
      if (m is Map)
        for (final e in m.entries) '${e.key}': ?AulaAction.fromMap(e.value),
    };
    return AulaConfig(
      lighting: AulaLighting.fromMap(raw['lighting']),
      keyColors: raw['keyColors'] == null ? null : keyColorsFrom(raw['keyColors']),
      keyBrightness: n('keyBrightness', 5, 1, 5),
      perKeyActive: raw['perKeyActive'] == true,
      musicEffect: n('musicEffect', 0, 0, aulaMusicEffects.length - 1),
      looks: [
        for (final l in (raw['looks'] as List?) ?? const [])
          if (l is Map) AulaLook.fromJson(l),
      ],
      base: actions(raw['base']),
      fn: actions(raw['fn']),
      macros: [
        for (final m in (raw['macros'] as List?) ?? const [])
          if (m is Map) AulaMacro.fromMap(m),
      ],
      response: n('response', 1, 1, 5),
      sleep: n('sleep', 2, 0, 3),
      gameMode: raw['gameMode'] == true,
      autoClock: raw['autoClock'] == true,
    );
  }
}
