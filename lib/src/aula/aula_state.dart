import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'aula_engine.dart';
import 'aula_model.dart';
import 'aula_screen.dart';

/// Le pagine della AULA. "tocco" è quella di sempre: tasti cambiati dal Mac.
enum AulaTab {
  tocco('Tasti'),
  lights('Luci'),
  screen('Schermo'),
  keymap('Memoria'),
  device('Tastiera');

  const AulaTab(this.label);
  final String label;
}

enum LightKind {
  effect('Effetti'),
  perKey('Tasto per tasto'),
  live('Dal vivo');

  const LightKind(this.label);
  final String label;
}

/// Tutto quello che riguarda la AULA F75 Max.
class AulaState extends ChangeNotifier {
  AulaState({AulaEngine? engine}) : engine = engine ?? AulaEngine();

  final AulaEngine engine;

  /// Chiamata quando c'è qualcosa da salvare in tocco.json.
  VoidCallback? onSave;

  AulaConfig config = AulaConfig();
  AulaStatus status = const AulaStatus();

  StreamSubscription<Map<Object?, Object?>>? _sub;
  Timer? _rescan;

  AulaTab tab = AulaTab.tocco;
  LightKind lightKind = LightKind.effect;

  /// Cosa sta facendo la tastiera (null = niente).
  String? busy;
  ({String text, bool error})? message;

  /// Avanzamento dell'invio allo schermo, da 0 a 1.
  double? progress;

  Future<void> start({required bool native}) async {
    if (!native) return;
    _sub = engine.events.listen(_onEvent);
    await refresh();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _rescan?.cancel();
    source?.dispose();
    super.dispose();
  }

  void _changed({bool save = false}) {
    notifyListeners();
    if (save) onSave?.call();
  }

  void setTab(AulaTab t) {
    tab = t;
    message = null;
    _changed();
  }

  void setLightKind(LightKind k) {
    lightKind = k;
    message = null;
    _changed();
  }

  /// Hai attaccato o staccato qualcosa. I canali della tastiera compaiono un attimo dopo.
  void devicesChanged() {
    _rescan?.cancel();
    _rescan = Timer(const Duration(milliseconds: 900), refresh);
  }

  Future<void> refresh() async {
    final before = status;
    status = await engine.status();
    if (!status.receiver) battery = null;
    _changed();
    if (status.cable && !before.cable && config.autoClock && busy == null) await syncClock();
    if (status.receiver && !before.receiver) await readBattery(quiet: true);
  }

  void _onEvent(Map<Object?, Object?> e) {
    switch (e['type']) {
      case 'progress':
        final total = (e['total'] as num?)?.toDouble() ?? 0;
        if (progress != null && total > 0) progress = ((e['sent'] as num?)?.toDouble() ?? 0) / total;
      case 'step':
        if (busy != null) busy = '${e['text']}…';
      case 'live':
        liveSignal = e['signal'] == true;
        if (e['running'] != true) {
          live = null;
          final error = e['error'] as String? ?? '';
          if (error.isNotEmpty) message = (text: error, error: true);
        }
    }
    _changed();
  }

  /// Esegue un comando alla volta e racconta com'è andata.
  Future<bool> _run(String doing, String done, Future<void> Function() work) async {
    if (busy != null) return false;
    busy = doing;
    message = null;
    _changed();
    var ok = false;
    try {
      await work();
      message = (text: done, error: false);
      ok = true;
    } on AulaException catch (e) {
      message = (text: e.message, error: true);
    } finally {
      busy = null;
      progress = null;
      _changed(save: ok);
    }
    return ok;
  }

  // ---------------------------------------------------------------------------
  // Luci
  // ---------------------------------------------------------------------------

  /// Il colore del pennello, tasto per tasto. 0 = spento.
  int brush = 0x4664FF;

  void setLighting(AulaLighting l) {
    config.lighting = l;
    _changed(save: true);
  }

  void setBrush(int rgb) {
    brush = rgb;
    _changed();
  }

  void setKeyBrightness(int v) {
    config.keyBrightness = v;
    _changed(save: true);
  }

  void paint(Iterable<String> ids) {
    var any = false;
    for (final id in ids) {
      if ((config.keyColors[id] ?? 0) == brush) continue;
      any = true;
      if (brush == 0) {
        config.keyColors.remove(id);
      } else {
        config.keyColors[id] = brush;
      }
    }
    if (any) _changed(save: true);
  }

  void usePalette(String name) {
    config.keyColors = aulaPalettes[name]!();
    _changed(save: true);
  }

  Future<bool> applyLighting() => _run('Mando le luci…', 'Luci cambiate.', () async {
    await engine.lighting(config.lighting);
    live = null;
    config.perKeyActive = false;
  });

  Future<bool> applyPerKey() => _run('Coloro i tasti…', 'Colori mandati alla tastiera.', () async {
    await engine.perKey(config.keyColors, config.keyBrightness);
    live = null;
    config.perKeyActive = true;
  });

  /// null = ferme, altrimenti "music" o "cpu".
  String? live;
  bool liveSignal = false;

  void setMusicEffect(int i) {
    config.musicEffect = i;
    _changed(save: true);
    if (live == 'music') startLive(music: true);
  }

  Future<void> startLive({required bool music}) => _run('Avvio…', '', () async {
    await engine.liveStart(
      music: music,
      effect: config.musicEffect,
      brightness: config.lighting.brightness,
      restore: config.perKeyActive ? config.lighting.copyWith(brightness: config.keyBrightness) : config.lighting,
      restorePerKey: config.perKeyActive,
    );
    live = music ? 'music' : 'cpu';
    liveSignal = false;
  });

  Future<void> stopLive() => _run('Rimetto le luci di prima…', 'Luci dal vivo spente.', () async {
    await engine.liveStop();
    live = null;
  });

  void saveLook(String name) {
    final perKey = lightKind == LightKind.perKey;
    config.looks.removeWhere((l) => l.name == name);
    config.looks.add(
      AulaLook(
        name: name,
        lighting: perKey ? config.lighting.copyWith(brightness: config.keyBrightness) : config.lighting,
        keys: perKey ? {...config.keyColors} : null,
      ),
    );
    _changed(save: true);
  }

  void deleteLook(AulaLook look) {
    config.looks.remove(look);
    _changed(save: true);
  }

  /// Carica uno stile salvato e, se la tastiera è collegata, lo manda subito.
  Future<void> useLook(AulaLook look) async {
    if (look.keys case final keys?) {
      config.keyColors = {...keys};
      config.keyBrightness = look.lighting.brightness;
      lightKind = LightKind.perKey;
      _changed(save: true);
      if (status.ready) await applyPerKey();
    } else {
      config.lighting = look.lighting;
      lightKind = LightKind.effect;
      _changed(save: true);
      if (status.ready) await applyLighting();
    }
  }

  // ---------------------------------------------------------------------------
  // Schermo
  // ---------------------------------------------------------------------------

  ScreenSource? source;
  ScreenFit fit = ScreenFit.cover;
  double zoom = 1;
  double dx = 0;
  double dy = 0;
  int frameLimit = 30;

  /// Velocità della GIF: 1 = come l'originale.
  double speed = 1;
  int slot = 1;

  Future<void> pickImage() async {
    try {
      final path = await engine.pickImage();
      if (path != null) await openImage(p.basename(path), await File(path).readAsBytes());
    } on AulaException catch (e) {
      message = (text: e.message, error: true);
      _changed();
    } on FileSystemException {
      message = (text: 'Non riesco ad aprire il file.', error: true);
      _changed();
    }
  }

  Future<void> openImage(String name, Uint8List bytes) async {
    try {
      useSource(await ScreenSource.decode(name, bytes));
    } catch (_) {
      message = (text: 'Questo file non è un\'immagine che riesco a leggere.', error: true);
      _changed();
    }
  }

  void useSource(ScreenSource s) {
    final old = source;
    source = s;
    zoom = 1;
    dx = dy = 0;
    speed = 1;
    message = null;
    _changed();
    old?.dispose();
  }

  void setCrop({ScreenFit? fit, double? zoom, double? dx, double? dy, int? limit, int? slot, double? speed}) {
    this.speed = speed ?? this.speed;
    this.fit = fit ?? this.fit;
    this.zoom = (zoom ?? this.zoom).clamp(1, 4);
    this.dx = (dx ?? this.dx).clamp(-1, 1);
    this.dy = (dy ?? this.dy).clamp(-1, 1);
    frameLimit = limit ?? frameLimit;
    this.slot = (slot ?? this.slot).clamp(1, 255);
    _changed();
  }

  int get framesToSend => source == null ? 0 : pickFrames(source!.delays, frameLimit, speed: speed).length;

  Future<bool> uploadScreen() async {
    final s = source;
    if (s == null || busy != null) return false;
    progress = 0;
    return _run('Mando l\'immagine: non staccare il cavo…', 'Immagine sullo schermo.', () async {
      final data = await encodeScreen(s, fit: fit, zoom: zoom, dx: dx, dy: dy, limit: frameLimit, speed: speed);
      await engine.screen(data, slot);
      live = null;
    });
  }

  Future<bool> syncClock() => _run('Sistemo l\'orologio…', 'Orologio a posto.', () async {
    await engine.clock();
    live = null;
  });

  // ---------------------------------------------------------------------------
  // Tasti nella memoria della tastiera
  // ---------------------------------------------------------------------------

  bool fnLayer = false;
  String? selectedKey;

  /// Livelli con modifiche non ancora mandate.
  final unsent = <bool>{};

  Map<String, AulaAction> get keys => fnLayer ? config.fn : config.base;

  void setFnLayer(bool v) {
    fnLayer = v;
    _changed();
  }

  void selectKey(String? id) {
    selectedKey = id == 'fn' || selectedKey == id ? null : id;
    _changed();
  }

  void setAction(AulaAction? a) {
    final id = selectedKey;
    if (id == null) return;
    a == null ? keys.remove(id) : keys[id] = a;
    unsent.add(fnLayer);
    _changed(save: true);
  }

  AulaMacro? macro(String id) => config.macros.where((m) => m.id == id).firstOrNull;

  /// false = non ci sta nella memoria della tastiera.
  bool saveMacro(AulaMacro m) {
    final i = config.macros.indexWhere((o) => o.id == m.id);
    final next = [...config.macros];
    i < 0 ? next.add(m) : next[i] = m;
    if (!m.valid || !macrosFit(next)) return false;
    config.macros
      ..clear()
      ..addAll(next);
    _markMacroLayers();
    _changed(save: true);
    return true;
  }

  void deleteMacro(AulaMacro m) {
    _markMacroLayers();
    for (final layer in [config.base, config.fn]) {
      layer.removeWhere((_, a) => a.kind == AulaActionKind.macro && a.macro == m.id);
    }
    config.macros.remove(m);
    _changed(save: true);
  }

  /// Le macro stanno in un elenco unico: se cambia, i livelli che le usano vanno rimandati.
  void _markMacroLayers() {
    bool uses(Map<String, AulaAction> l) => l.values.any((a) => a.kind == AulaActionKind.macro);
    if (uses(config.base)) unsent.add(false);
    if (uses(config.fn)) unsent.add(true);
  }

  Future<bool> applyKeymap() =>
      _run('Scrivo i tasti nella tastiera…', 'Tasti scritti nella tastiera. Provali.', () async {
        // Con le macro condivise mando anche l'altro livello, se è rimasto indietro.
        for (final fn in {fnLayer, ...unsent}) {
          await engine.keymap(fn: fn, keys: fn ? config.fn : config.base, macros: config.macros);
          unsent.remove(fn);
        }
        live = null;
      });

  // ---------------------------------------------------------------------------
  // Impostazioni
  // ---------------------------------------------------------------------------

  int? battery;

  Future<void> readBattery({bool quiet = false}) async {
    if (quiet) {
      if (busy != null || live != null) return;
      try {
        battery = await engine.battery();
      } on AulaException {
        battery = null;
      }
      _changed();
      return;
    }
    await _run('Leggo la batteria…', '', () async {
      battery = await engine.battery();
      if (battery == null) {
        throw const AulaException('La tastiera non ha risposto. Premi un tasto per svegliarla e riprova.');
      }
    });
  }

  void setAutoClock(bool v) {
    config.autoClock = v;
    _changed(save: true);
  }

  void setPerformance({int? response, int? sleep}) {
    config.response = response ?? config.response;
    config.sleep = sleep ?? config.sleep;
    _changed(save: true);
  }

  Future<bool> applyPerformance() =>
      _run('Mando le impostazioni…', 'Impostazioni mandate, tasto ⌘ sbloccato.', () async {
        await engine.performance(level: config.response, sleep: config.sleep);
        config.gameMode = false;
      });

  Future<bool> setGameMode(bool on) =>
      _run('Un attimo…', on ? 'Modalità gioco accesa.' : 'Modalità gioco spenta.', () async {
        await engine.gameMode(on, level: config.response, sleep: config.sleep);
        config.gameMode = on;
      });

  Future<bool> factoryReset() => _run('Ripristino…', 'Tastiera come appena uscita dalla scatola.', () async {
    await engine.factoryReset();
    live = null;
    config
      ..perKeyActive = false
      ..gameMode = false;
    unsent
      ..clear()
      ..addAll([if (config.base.isNotEmpty) false, if (config.fn.isNotEmpty) true]);
  });
}
