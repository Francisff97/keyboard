import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tocco/src/data/store.dart';
import 'package:tocco/src/engine/engine.dart';
import 'package:tocco/src/model/actions.dart';
import 'package:tocco/src/model/device.dart';
import 'package:tocco/src/model/keyboard.dart';
import 'package:tocco/src/model/profile.dart';
import 'package:tocco/src/model/seed.dart';
import 'package:tocco/src/state.dart';

class _FakeEngine extends Engine {
  @override
  Future<List<DetectedDevice>> devices() async => const [
    DetectedDevice(name: 'AULA F75Max', vendorId: 0x0C45, productId: 0x800A, keyboard: true),
    DetectedDevice(name: 'MX Keys', vendorId: 0x046D, productId: 0xB35B, keyboard: true),
  ];
}

Store _store() => Store(path: '${Directory.systemTemp.createTempSync('tocco').path}/t.json');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('i codici della manopola sono gli stessi in Dart e in Swift', () {
    final swift = File('macos/Runner/Knob.swift').readAsStringSync();
    for (final (id, name) in [('knob-left', 'left'), ('knob-right', 'right'), ('knob-press', 'press')]) {
      final code = RegExp('static let $name: Int64 = (\\d+)').firstMatch(swift)![1];
      expect('${knobKeys.firstWhere((k) => k.id == id).mac}', code);
    }
  });

  test('chi aggiorna trova i profili pronti senza perdere i suoi', () async {
    final store = _store();
    final old = seedProfiles();
    // Photoshop sta già in un profilo suo, con la manopola premuta già decisa.
    const mine = TextAction('mio');
    old.add(
      Profile(
        id: 'grafica',
        name: 'Grafica',
        apps: [const AppRef(name: 'Photoshop', bundleId: 'com.adobe.Photoshop')],
      )..setBinding(allKeyboardsId, 0, 'knob-press', const KeyBinding(tap: mine)),
    );
    await store.save(StoredConfig(profiles: old, devices: [], presets: 1));
    final s = AppState(store: store, engine: _FakeEngine());
    await s.init();

    // Presets già aggiunti: i comandi personali cancellati non tornano.
    expect(s.globalProfile.binding(allKeyboardsId, 1, 'g'), isNull);
    expect(s.profiles.where((p) => p.id == 'photoshop'), isEmpty);
    final grafica = s.profiles.firstWhere((p) => p.id == 'grafica');
    expect((grafica.binding(allKeyboardsId, 0, 'knob-press')!.tap! as TextAction).text, 'mio');
    expect(grafica.binding(allKeyboardsId, 0, 'knob-right')!.tap!.describe, 'Scorciatoia ⌘+');
    expect(s.profiles.map((p) => p.name), containsAll(['Figma', 'VS Code', 'Browser', 'Gestionale']));

    // La seconda volta non si aggiunge niente.
    final count = s.profiles.length;
    await s.apply();
    final again = AppState(store: store, engine: _FakeEngine());
    await again.init();
    expect(again.profiles.length, count);
  });

  test('un\'app non finisce in due profili', () {
    final profiles = seedProfiles();
    addKnobPresets(profiles);
    final apps = [for (final p in profiles) ...p.apps.map((a) => a.bundleId)];
    expect(apps.toSet().length, apps.length);
  });

  test('al motore arrivano gesti, siti e quali tastiere hanno la manopola', () async {
    final s = AppState(store: _store(), engine: _FakeEngine());
    await s.init();
    final managed = s.managedDevices;
    expect(
      {for (final d in managed) d.name: d.toEngine()['knob']},
      {'Tutte le tastiere': false, 'AULA F75Max': true, 'MX Keys': false},
    );

    Map<String, Object?> engine(String id) => s.profiles.firstWhere((p) => p.id == id).toEngine(managed);
    List<Object?> layers(String id) => (engine(id)['devices']! as Map)[allKeyboardsId]! as List;

    expect(engine('gestionale')['sites'], ['gestionale.francescoferri.me']);
    expect(((layers('gestionale')[0]! as Map)['1000'] as Map)['tap'], {
      'kind': 'shortcut',
      'mods': ['ctrl', 'opt', 'shift'],
      'mac': 125,
    });
    expect(((layers('vscode')[0]! as Map)['1001'] as Map)['tap'], {'kind': 'wheel', 'lines': 3});
    // + e − del tastierino: valgono anche col layout italiano.
    expect(((layers('photoshop')[0]! as Map)['1000'] as Map)['tap'], {
      'kind': 'shortcut',
      'mods': ['cmd'],
      'mac': 69,
    });
    // Ovunque: di base resta volume, con Shift destro anche dentro le altre app.
    expect((layers('globale')[0]! as Map).containsKey('1000'), isFalse);
    expect(((layers('globale')[1]! as Map)['1000'] as Map)['tap'], {'kind': 'media', 'media': 'volumeUp'});
  });

  test('la manopola si cambia dalla AULA ma vale per tutti i collegamenti', () async {
    final s = AppState(store: _store(), engine: _FakeEngine());
    await s.init();
    expect(s.device?.name, 'AULA F75Max');
    s.showKey('knob-left');
    s.setTap(const WheelAction(5));
    expect(s.globalProfile.binding(allKeyboardsId, 0, 'knob-left')?.tap, isA<WheelAction>());
    expect(s.globalProfile.binding(s.device!.id, 0, 'knob-left'), isNull);
    expect(s.currentLayer().keys, contains('knob-left'));
    s.selectProfile('figma');
    s.selectProfile('giochi');
    expect(s.inheritance('knob-left')?.from, 'profilo Globale');
    s.resetKey();
    s.selectProfile('globale');
    s.resetKey();
    expect(s.bindingFor('knob-left'), isNull);
  });

  test('siti: pulizia, un solo profilo, precedenza sul browser', () async {
    expect(Profile.cleanSite(' https://www.Sito.it/pagina?x=1 '), 'sito.it');
    expect(Profile.cleanSite('gestionale.francescoferri.me'), 'gestionale.francescoferri.me');
    expect(Profile.cleanSite('ciao'), isNull);
    expect(Profile.cleanSite('due parole'), isNull);

    final s = AppState(store: _store(), engine: _FakeEngine());
    await s.init();
    s.frontApp = const AppRef(name: 'Safari', bundleId: 'com.apple.Safari');
    expect(s.activeProfile.name, 'Browser');
    s.site = 'gestionale.francescoferri.me';
    expect(s.activeProfile.name, 'Gestionale');
    s.site = 'altrogestionale.francescoferri.me';
    expect(s.activeProfile.name, 'Browser');

    s.selectProfile('giochi');
    expect(s.addSite('gestionale.francescoferri.me'), isTrue);
    expect(s.profiles.firstWhere((p) => p.id == 'gestionale').sites, isEmpty);
    expect(s.addSite('boh'), isFalse);
    final back = Profile.fromJson(s.profile.toJson());
    expect(back.sites, ['gestionale.francescoferri.me']);
  });
}
