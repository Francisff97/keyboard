import 'actions.dart';
import 'device.dart';
import 'keyboard.dart';
import 'profile.dart';

KeyDef _k(String id) => Layouts.target(id)!;

/// Versione dei comandi personali: aumentala quando aggiungi comandi qui sotto,
/// così Tocco li aggiunge anche a chi ha già le impostazioni salvate.
const presetsVersion = 2;

/// Indirizzo di Home Assistant su Jarvis via Tailscale: funziona da casa e da fuori.
const _jarvis = 'https://jarvis.tail370cac.ts.net:9443';

/// I comandi di Francesco, su tutte le tastiere.
///
/// Tieni premuto **Shift destro** (c'è su tutte, SOLIDEE compresa) e premi:
/// - G → Gestionale
/// - E → mail del Gestionale
/// - C → Claude in Safari
/// - T → 10FastFingers in Safari
/// - A → Gestione inserzioni di Meta
/// - L → luci di casa (Home Assistant su Jarvis)
/// - M → Musica
///
/// Se un tasto è già usato, non lo sovrascrive.
void addPersonalPresets(Profile global) {
  const d = allKeyboardsId;
  void put(int layer, String key, KeyBinding b) {
    if (global.binding(d, layer, key) == null) global.setBinding(d, layer, key, b);
  }

  put(0, 'rshift', const KeyBinding(hold: LayerAction(1)));
  put(1, 'g', const KeyBinding(tap: OpenUrlAction('https://gestionale.francescoferri.me')));
  put(1, 'e', const KeyBinding(tap: OpenUrlAction('https://gestionale.francescoferri.me/mail')));
  put(1, 'c', const KeyBinding(tap: OpenUrlAction('https://claude.ai/new', browser: OpenUrlAction.safari)));
  put(
    1,
    't',
    const KeyBinding(
      tap: OpenUrlAction('https://10fastfingers.com/typing-test/italian', browser: OpenUrlAction.safari),
    ),
  );
  put(1, 'a', const KeyBinding(tap: OpenUrlAction('https://adsmanager.facebook.com/adsmanager/manage/campaigns')));
  put(1, 'l', const KeyBinding(tap: WebhookAction('Luci di casa', '$_jarvis/api/webhook/tocco_luci')));
  put(1, 'm', const KeyBinding(tap: OpenAppAction('Musica', '/System/Applications/Music.app')));
}

/// La manopola della AULA, profilo per profilo:
///
/// | | Gira | Premi |
/// | Ovunque | volume | muto (come di fabbrica) |
/// | Photoshop | zoom | adatta allo schermo |
/// | Figma | zoom | adatta allo schermo |
/// | VS Code | scorre | palette dei comandi |
/// | Browser | scorre | scheda successiva |
/// | Gestionale | voci del menu | apre la voce |
///
/// Con Shift destro tenuto (Livello 1) torna volume dappertutto.
/// Se un gesto è già usato, non lo sovrascrive.
void addKnobPresets(List<Profile> profiles) {
  const d = allKeyboardsId;
  void put(Profile p, KeyAction left, KeyAction right, KeyAction press, {int layer = 0}) {
    for (final (id, a) in [('knob-left', left), ('knob-right', right), ('knob-press', press)]) {
      if (p.binding(d, layer, id) == null) p.setBinding(d, layer, id, KeyBinding(tap: a));
    }
  }

  // Un'app sta in un profilo solo: se ce l'hai già altrove, uso quello.
  Profile forApps(String id, String name, List<AppRef> apps) {
    final owner = profiles.where((p) => !p.global && p.apps.any(apps.contains)).firstOrNull;
    if (owner != null) return owner;
    final p = Profile(id: id, name: name, apps: [...apps]);
    profiles.add(p);
    return p;
  }

  // Con + e − del tastierino lo zoom funziona con qualsiasi layout, anche italiano.
  final zoomOut = ShortcutAction({Mod.cmd}, _k('kpminus'));
  final zoomIn = ShortcutAction({Mod.cmd}, _k('kpplus'));
  const up = WheelAction(3);
  const down = WheelAction(-3);

  put(
    profiles.firstWhere((p) => p.global),
    const MediaAction(MediaKey.volumeDown),
    const MediaAction(MediaKey.volumeUp),
    const MediaAction(MediaKey.mute),
    layer: 1,
  );
  put(
    forApps('photoshop', 'Photoshop', const [
      AppRef(
        name: 'Adobe Photoshop',
        bundleId: 'com.adobe.Photoshop',
        path: '/Applications/Adobe Photoshop 2026/Adobe Photoshop 2026.app',
      ),
    ]),
    zoomOut,
    zoomIn,
    ShortcutAction({Mod.cmd}, _k('0')),
  );
  put(
    forApps('figma', 'Figma', const [
      AppRef(name: 'Figma', bundleId: 'com.figma.Desktop', path: '/Applications/Figma.app'),
    ]),
    zoomOut,
    zoomIn,
    ShortcutAction({Mod.shift}, _k('1')),
  );
  put(
    forApps('vscode', 'VS Code', const [
      AppRef(
        name: 'Visual Studio Code',
        bundleId: 'com.microsoft.VSCode',
        path: '/Applications/Visual Studio Code.app',
      ),
    ]),
    up,
    down,
    ShortcutAction({Mod.cmd, Mod.shift}, _k('p')),
  );
  put(
    forApps('browser', 'Browser', const [
      AppRef(name: 'Safari', bundleId: 'com.apple.Safari', path: '/Applications/Safari.app'),
      AppRef(name: 'Google Chrome', bundleId: 'com.google.Chrome', path: '/Applications/Google Chrome.app'),
      AppRef(name: 'Firefox', bundleId: 'org.mozilla.firefox', path: '/Applications/Firefox.app'),
      AppRef(name: 'Microsoft Edge', bundleId: 'com.microsoft.edgemac', path: '/Applications/Microsoft Edge.app'),
      AppRef(name: 'Brave', bundleId: 'com.brave.Browser', path: '/Applications/Brave Browser.app'),
      AppRef(name: 'Arc', bundleId: 'company.thebrowser.Browser', path: '/Applications/Arc.app'),
    ]),
    up,
    down,
    ShortcutAction({Mod.ctrl}, _k('tab')),
  );

  // Il Gestionale ascolta ⌃⌥⇧ + frecce e Invio (vedi layouts/admin.blade.php nella repo fdg).
  const site = 'gestionale.francescoferri.me';
  var fd = profiles.where((p) => p.sites.contains(site)).firstOrNull;
  if (fd == null) {
    fd = Profile(id: 'gestionale', name: 'Gestionale', sites: [site]);
    profiles.add(fd);
  }
  const mods = {Mod.ctrl, Mod.opt, Mod.shift};
  put(fd, ShortcutAction(mods, _k('up')), ShortcutAction(mods, _k('down')), ShortcutAction(mods, _k('enter')));
}

/// I profili di partenza: esempi da cambiare, non regole.
/// Le tastiere usano "Tutte le tastiere"; [mouse] è l'id del mouse a cui legare gli esempi.
List<Profile> seedProfiles({String? mouse}) {
  const k = allKeyboardsId;
  final global = Profile(id: 'globale', name: 'Globale', global: true);
  final figma =
      Profile(
          id: 'figma',
          name: 'Figma',
          apps: [const AppRef(name: 'Figma', bundleId: 'com.figma.Desktop', path: '/Applications/Figma.app')],
        )
        ..setBinding(k, 0, 'pgup', KeyBinding(tap: ShortcutAction({Mod.cmd}, _k('z'))))
        ..setBinding(k, 0, 'pgdn', KeyBinding(tap: ShortcutAction({Mod.cmd, Mod.shift}, _k('z'))));
  final code =
      Profile(
          id: 'vscode',
          name: 'VS Code',
          apps: [
            const AppRef(
              name: 'Visual Studio Code',
              bundleId: 'com.microsoft.VSCode',
              path: '/Applications/Visual Studio Code.app',
            ),
          ],
        )
        ..setBinding(k, 0, 'pgup', KeyBinding(tap: ShortcutAction({Mod.cmd}, _k('p'))))
        ..setBinding(k, 0, 'pgdn', KeyBinding(tap: ShortcutAction({Mod.cmd, Mod.shift}, _k('f'))));
  final games = Profile(id: 'giochi', name: 'Giochi')
    ..setBinding(k, 0, 'caps', const KeyBinding(tap: DisabledAction()));

  if (mouse != null) {
    final m = mouse;
    global
      // Indietro e Avanti funzionano ovunque (Finder, Safari, Impostazioni…).
      ..setBinding(m, 0, 'm-back', KeyBinding(tap: ShortcutAction({Mod.cmd}, _k('lbracket'))))
      ..setBinding(m, 0, 'm-forward', KeyBinding(tap: ShortcutAction({Mod.cmd}, _k('rbracket'))))
      // Tasto sniper: Mission Control.
      ..setBinding(m, 0, 'm-sniper', KeyBinding(tap: ShortcutAction({Mod.ctrl}, _k('up'))));
    figma
      ..setBinding(m, 0, 'm-back', KeyBinding(tap: ShortcutAction({Mod.cmd}, _k('z'))))
      ..setBinding(m, 0, 'm-forward', KeyBinding(tap: ShortcutAction({Mod.cmd, Mod.shift}, _k('z'))));
  }

  return [global, figma, code, games];
}
