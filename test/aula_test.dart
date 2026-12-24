import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tocco/src/aula/aula_engine.dart';
import 'package:tocco/src/aula/aula_lights.dart';
import 'package:tocco/src/aula/aula_model.dart';
import 'package:tocco/src/aula/aula_screen.dart';
import 'package:tocco/src/aula/aula_state.dart';
import 'package:tocco/src/data/store.dart';
import 'package:tocco/src/model/device.dart';
import 'package:tocco/src/model/keyboard.dart';
import 'package:tocco/src/model/seed.dart';
import 'package:tocco/src/state.dart';
import 'package:tocco/src/engine/engine.dart';

class _FakeEngine extends Engine {
  @override
  Future<List<DetectedDevice>> devices() async => const [
    DetectedDevice(name: 'AULA F75Max', vendorId: 0x0C45, productId: 0x800A, keyboard: true, mouse: true),
  ];
}

AulaMacro _macro(List<(int, bool)> events) => AulaMacro(
  id: AulaMacro.newId(),
  name: 'm',
  events: [for (final (u, d) in events) AulaMacroEvent(u, down: d, ms: 20)],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('tocco/aula');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c);
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('la F75 Max ha 80 tasti, righe da 16 unità e niente sovrapposizioni', () {
    final l = Layouts.aulaF75;
    expect(l.keys.length, 80);
    for (final y in [1.25, 2.25, 3.25, 4.25]) {
      expect(l.keys.where((k) => k.y == y).fold<double>(0, (s, k) => s + k.w), 16, reason: 'riga $y');
    }
    for (final a in l.keys) {
      for (final b in l.keys) {
        if (!identical(a, b)) expect(a.rect.deflate(0.01).overlaps(b.rect), isFalse, reason: '${a.id} / ${b.id}');
      }
      expect(a.rect.overlaps(l.screen!) || a.rect.overlaps(l.knob!), isFalse, reason: a.id);
    }
  });

  test('ogni tasto ha un nome che il driver Swift conosce', () {
    final swift = File('macos/Runner/Aula/Keymap.swift').readAsStringSync();
    final known = RegExp(
      r'^\s+"(\\\\|[^"]+)": \((\d+), 0x',
      multiLine: true,
    ).allMatches(swift).map((m) => m[1] == r'\\' ? r'\' : m[1]!).toSet();
    expect(known.length, 79);
    expect({for (final k in Layouts.aulaF75.keys) aulaKeyName(k.id)}, {...known, 'Fn'});
  });

  test('si riconosce dal nome, anche se era già salvata come standard', () async {
    expect(Layouts.guess('AULA F75Max').id, 'aulaf75max');
    expect(Layouts.guess('AULA F108Pro').id, 'ansi');

    final path = '${Directory.systemTemp.createTempSync('tocco').path}/t.json';
    final store = Store(path: path);
    await store.save(
      StoredConfig(
        profiles: seedProfiles(),
        devices: [
          DeviceConfig(
            vendorId: 0x0C45,
            productId: 0x800A,
            name: 'AULA F75Max',
            kind: DeviceKind.keyboard,
            layoutId: 'ansi',
          ),
        ],
      ),
    );
    final s = AppState(store: store, engine: _FakeEngine());
    await s.init();
    expect(s.layout.id, 'aulaf75max');
    expect(s.showsAula, isTrue);
    // Se poi scegli tu la standard, resta quella.
    s.setLayout(s.device!, 'ansi');
    await s.apply();
    final again = AppState(store: store, engine: _FakeEngine());
    await again.init();
    expect(again.layout.id, 'ansi');
  });

  test('le impostazioni della AULA tornano uguali dal JSON', () {
    final m = _macro([(4, true), (4, false)]);
    final c = AulaConfig(
      lighting: const AulaLighting(mode: 11, rainbow: true, direction: 2),
      looks: [
        AulaLook(name: 'Natale', lighting: const AulaLighting(), keys: aulaPalettes['Natale']!()),
        const AulaLook(name: 'Onda', lighting: AulaLighting(mode: 11)),
      ],
      base: {'caps': const AulaAction.key(0xE0), 'f1': const AulaAction.media(0xCD)},
      fn: {'q': AulaAction.macro(m.id)},
      macros: [m],
      sleep: 0,
    );
    expect(AulaConfig.fromJson(c.toJson()).toJson(), c.toJson());
    // Un file vecchio o rovinato non blocca l'avvio.
    expect(AulaConfig.fromJson(null).lighting, const AulaLighting());
    expect(AulaConfig.fromJson({'lighting': 3, 'base': 'x'}).base, isEmpty);
  });

  test('una macro è valida solo se ogni tasto viene rilasciato', () {
    expect(_macro([(4, true), (4, false)]).valid, isTrue);
    expect(_macro([(4, true)]).valid, isFalse);
    expect(_macro([(4, false), (4, true)]).valid, isFalse);
    expect(_macro([]).valid, isFalse);
    expect(AulaMacro.newId(), matches(RegExp(r'^[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}$')));
    final long = _macro([
      for (var i = 0; i < 170; i++) ...[(4, true), (4, false)],
    ]);
    expect(macrosFit([long]), isFalse);
  });

  test('schermo: intestazione, tempi e colori come li vuole la tastiera', () async {
    final image = await _solid(const ui.Color(0xFFFF0000), 40, 20);
    final data = await encodeScreen(ScreenSource('x', [image, image], [100, 510]));
    // 256 + 2 × 32768 byte, arrotondati a blocchi da 4096.
    expect(data.length, 17 * 4096);
    expect(data.sublist(0, 4), [2, 50, 255, 0]);
    // Rosso pieno in RGB565 little endian = 0xF800.
    expect(data.sublist(256, 260), [0x00, 0xF8, 0x00, 0xF8]);
    expect(data.sublist(256 + 32768 * 2 - 2, 256 + 32768 * 2), [0x00, 0xF8]);
  });

  test('schermo: "intera" lascia le bande nere, "riempi" no', () async {
    final image = await _solid(const ui.Color(0xFFFFFFFF), 200, 100);
    final whole = await encodeScreen(ScreenSource('x', [image], [100]), fit: ScreenFit.contain);
    final full = await encodeScreen(ScreenSource('x', [image], [100]));
    expect(whole.sublist(256, 258), [0, 0]);
    expect(full.sublist(256, 258), [0xFF, 0xFF]);
    // Anche spostata del tutto, un'immagine che riempie non lascia vuoti.
    final r = screenRect(200, 100, ScreenFit.cover, zoom: 2, dx: 1, dy: -1);
    expect(r.left <= 0.001 && r.top <= 0.001 && r.right >= 127.999 && r.bottom >= 127.999, isTrue);
  });

  test('schermo: una GIF lunga si accorcia senza cambiare durata', () {
    final picked = pickFrames(List.filled(100, 40), 30);
    expect(picked.length, 30);
    expect(picked.fold<int>(0, (s, p) => s + p.ms), 4000);
    expect(pickFrames(List.filled(700, 10), screenMaxFrames).length, 255);
  });

  test('schermo: i fotogrammi lunghi si ripetono, così la GIF non accelera', () {
    // 40 secondi in 30 fotogrammi: 1333 ms l'uno, più di quanto la tastiera sa tenere.
    final long = pickFrames(List.filled(400, 100), 30);
    expect(long.length, 90);
    expect(long.every((f) => f.ms <= 510), isTrue);
    expect(long.fold<int>(0, (s, f) => s + delayByte(f.ms) * 2), closeTo(40000, 200));

    final slow = pickFrames(List.filled(10, 100), 30, speed: 0.5);
    expect(slow.map((f) => f.ms), everyElement(200));
    expect(pickFrames([100], 30, speed: 0.1).length, 1);
    // Se ripetendo non ci sta, meglio veloce che niente.
    expect(pickFrames(List.filled(200, 2000), 255).length, 200);
  });

  test('schermo: apre una GIF vera con i suoi tempi', () async {
    // 2 fotogrammi 1×1, 200 ms l'uno.
    final gif = Uint8List.fromList([
      ...'GIF89a'.codeUnits, 1, 0, 1, 0, 0x80, 0, 0, 255, 0, 0, 0, 0, 255, //
      0x21, 0xF9, 4, 0, 20, 0, 0, 0, 0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0, 2, 2, 0x44, 1, 0, //
      0x21, 0xF9, 4, 0, 20, 0, 0, 0, 0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0, 2, 2, 0x4C, 1, 0, 0x3B,
    ]);
    final s = await ScreenSource.decode('x.gif', gif);
    expect(s.frames.length, 2);
    expect(s.delays, [200, 200]);
  });

  test('gli effetti restano nei limiti e quelli spenti sono neri', () {
    for (var mode = 0; mode < aulaEffects.length; mode++) {
      for (var t = 0.0; t < 12; t += 0.37) {
        for (final x in [0.0, 0.31, 1.0]) {
          final c = effectColor(AulaLighting(mode: mode, rainbow: true), x, 0.7, t);
          for (final v in [c.r, c.g, c.b]) {
            expect(v, inInclusiveRange(0, 1), reason: aulaEffects[mode]);
          }
          if (mode == 0) expect(rgbOf(c), 0);
        }
      }
    }
    expect(rgbOf(effectColor(const AulaLighting(), 0.5, 0.5, 3)), 0x4664FF);
  });

  test('alla tastiera arrivano i nomi del driver', () async {
    final a = AulaState();
    a.brush = 0x112233;
    a.config.keyColors = {};
    a.paint(['esc', 'space', 'fn']);
    expect(await a.applyPerKey(), isTrue);
    expect(calls.single.arguments, {
      'colors': {'Esc': 0x112233, 'Space': 0x112233, 'Fn': 0x112233},
      'brightness': 5,
    });
    expect(a.config.perKeyActive, isTrue);

    a
      ..selectKey('grave')
      ..setAction(const AulaAction.key(0x29));
    expect(a.unsent, {false});
    expect(await a.applyKeymap(), isTrue);
    expect((calls.last.arguments as Map)['keys'], {
      '`': {'kind': 'key', 'usage': 0x29},
    });
    expect(a.unsent, isEmpty);
    // Fn non si può scegliere.
    a.selectKey('fn');
    expect(a.selectedKey, isNull);
  });

  test('cancellare una macro la toglie dai tasti e segna i livelli da rimandare', () {
    final a = AulaState();
    final m = _macro([(4, true), (4, false)]);
    expect(a.saveMacro(m), isTrue);
    a
      ..setFnLayer(true)
      ..selectKey('q')
      ..setAction(AulaAction.macro(m.id));
    a.unsent.clear();
    a.deleteMacro(m);
    expect(a.config.fn, isEmpty);
    expect(a.unsent, {true});
  });

  test('un errore della tastiera si vede e non cambia lo stato', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (c) async => throw PlatformException(code: 'aula', message: 'Staccata'),
    );
    final a = AulaState();
    a.selectKey('q');
    a.setAction(const AulaAction.key(4));
    expect(await a.applyKeymap(), isFalse);
    expect(a.message, (text: 'Staccata', error: true));
    expect(a.unsent, {false});
    expect(a.busy, isNull);
  });

  test('senza motore lo stato è "non collegata"', () async {
    messenger.setMockMethodCallHandler(channel, null);
    expect((await AulaEngine().status()).ready, isFalse);
  });
}

Future<ui.Image> _solid(ui.Color color, int w, int h) {
  final r = ui.PictureRecorder();
  ui.Canvas(r).drawRect(ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), ui.Paint()..color = color);
  return r.endRecording().toImage(w, h);
}
