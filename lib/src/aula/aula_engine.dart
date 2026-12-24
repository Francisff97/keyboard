import 'package:flutter/services.dart';

import 'aula_model.dart';

/// Come è collegata la AULA adesso.
class AulaStatus {
  const AulaStatus({this.cable = false, this.screen = false, this.receiver = false, this.music = false});

  /// Cavo USB-C (layout US).
  final bool cable;

  /// Canale dello schermo, solo con il cavo.
  final bool screen;

  /// Ricevitore 2.4G.
  final bool receiver;

  /// Questo macOS sa ascoltare l'audio di sistema (14.2 o più recente).
  final bool music;

  /// Luci e tasti passano dal cavo o dal ricevitore. In Bluetooth no.
  bool get ready => cable || receiver;

  static AulaStatus fromMap(Map<Object?, Object?> m) => AulaStatus(
    cable: m['cable'] == true,
    screen: m['screen'] == true,
    receiver: m['receiver'] == true,
    music: m['music'] == true,
  );
}

/// Errore già spiegato in italiano dal lato Swift.
class AulaException implements Exception {
  const AulaException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Ponte verso macos/Runner/Aula/AulaBridge.swift.
class AulaEngine {
  static const _methods = MethodChannel('tocco/aula');
  static const _events = EventChannel('tocco/aula/events');

  Stream<Map<Object?, Object?>> get events =>
      _events.receiveBroadcastStream().map((e) => e as Map<Object?, Object?>).handleError((Object _) {});

  Future<T?> call<T>(String method, [Object? args]) async {
    try {
      return await _methods.invokeMethod<T>(method, args);
    } on MissingPluginException {
      throw const AulaException('Anteprima: il motore non risponde.');
    } on PlatformException catch (e) {
      throw AulaException(e.message ?? 'Qualcosa non ha funzionato.');
    }
  }

  Future<AulaStatus> status() async {
    try {
      final m = await call<Map<Object?, Object?>>('status');
      return m == null ? const AulaStatus() : AulaStatus.fromMap(m);
    } on AulaException {
      return const AulaStatus();
    }
  }

  Future<void> lighting(AulaLighting l) => call<void>('lighting', l.toMap());

  Future<void> perKey(KeyColors colors, int brightness) => call<void>('perKey', {
    'colors': {for (final e in colors.entries) aulaKeyName(e.key): e.value},
    'brightness': brightness,
  });

  Future<void> clock() => call<void>('clock');

  Future<String?> pickImage() => call<String>('pickImage');

  Future<void> screen(Uint8List data, int slot) => call<void>('screen', {'data': data, 'slot': slot});

  Future<void> keymap({required bool fn, required Map<String, AulaAction> keys, required List<AulaMacro> macros}) =>
      call<void>('keymap', {
        'layer': fn ? 'fn' : 'base',
        'keys': {for (final e in keys.entries) aulaKeyName(e.key): e.value.toMap()},
        'macros': [for (final m in macros) m.toMap()],
      });

  Future<void> performance({required int level, required int sleep}) =>
      call<void>('performance', {'level': level, 'sleep': sleep});

  Future<void> gameMode(bool on, {required int level, required int sleep}) =>
      call<void>('gameMode', {'enabled': on, 'level': level, 'sleep': sleep});

  Future<int?> battery() => call<int>('battery');

  Future<void> factoryReset() => call<void>('factoryReset');

  Future<void> liveStart({
    required bool music,
    required int effect,
    required int brightness,
    required AulaLighting restore,
    required bool restorePerKey,
  }) => call<void>('liveStart', {
    'mode': music ? 'music' : 'cpu',
    'effect': effect,
    'brightness': brightness,
    'restore': restore.toMap(),
    'restorePerKey': restorePerKey,
  });

  Future<void> liveStop() => call<void>('liveStop');
}
