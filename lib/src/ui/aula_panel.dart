import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../aula/aula_model.dart';
import '../aula/aula_screen.dart';
import '../aula/aula_state.dart';
import '../brand.dart';
import '../model/keyboard.dart';
import '../state.dart';
import '../widgets.dart';
import 'color_picker.dart';

/// Il pannello a destra nelle pagine della AULA.
class AulaPanel extends StatelessWidget {
  const AulaPanel({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final a = state.aula;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            key: PageStorageKey(a.tab),
            padding: const EdgeInsets.fromLTRB(28, 28, 28, 20),
            children: switch (a.tab) {
              AulaTab.lights => _lights(a),
              AulaTab.screen => _screen(a),
              AulaTab.keymap => [_Keymap(state: a)],
              _ => _device(context, a),
            },
          ),
        ),
        _Bar(state: a),
      ],
    );
  }

  List<Widget> _title(String title, String text) => [
    Text(title, style: FD.displayStyle(44)),
    const SizedBox(height: 14),
    Hint(text),
    const SizedBox(height: 26),
  ];

  // --- Luci ------------------------------------------------------------------

  List<Widget> _lights(AulaState a) {
    final l = a.config.lighting;
    return [
      ..._title('LUCI', 'Provale sul disegno, poi mandale alla tastiera.'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final k in LightKind.values)
            FDChip(label: k.label, selected: a.lightKind == k, onTap: () => a.setLightKind(k)),
        ],
      ),
      const SizedBox(height: 28),
      ...switch (a.lightKind) {
        LightKind.effect => [
          const SectionLabel('01', 'Effetto'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < aulaEffects.length; i++)
                FDChip(
                  label: aulaEffects[i],
                  selected: l.mode == i,
                  onTap: () => a.setLighting(l.copyWith(mode: i)),
                ),
            ],
          ),
          if (l.mode != 0) ...[
            const SizedBox(height: 28),
            const SectionLabel('02', 'Colore'),
            Wrap(
              spacing: 8,
              children: [
                FDChip(label: 'Uno solo', selected: !l.rainbow, onTap: () => a.setLighting(l.copyWith(rainbow: false))),
                FDChip(label: 'Arcobaleno', selected: l.rainbow, onTap: () => a.setLighting(l.copyWith(rainbow: true))),
              ],
            ),
            if (!l.rainbow) ...[
              const SizedBox(height: 14),
              FDColorPicker(
                value: l.color,
                onChanged: (c) => a.setLighting(l.copyWith(color: c)),
              ),
            ],
            const SizedBox(height: 28),
            const SectionLabel('03', 'Movimento'),
            _Steps(
              label: 'Luminosità',
              value: l.brightness,
              onChanged: (v) => a.setLighting(l.copyWith(brightness: v)),
            ),
            if (l.mode != 1) ...[
              _Steps(
                label: 'Velocità',
                value: l.speed,
                onChanged: (v) => a.setLighting(l.copyWith(speed: v)),
              ),
              _Steps(
                label: 'Direzione',
                value: l.direction,
                from: 0,
                names: aulaDirections,
                onChanged: (v) => a.setLighting(l.copyWith(direction: v)),
              ),
              const SizedBox(height: 6),
              const Hint('La direzione conta solo per gli effetti che si spostano.'),
            ],
          ],
        ],
        LightKind.perKey => [
          const SectionLabel('01', 'Parti da qui'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in aulaPalettes.keys) FDChip(label: p, selected: false, onTap: () => a.usePalette(p)),
            ],
          ),
          const SizedBox(height: 28),
          const SectionLabel('02', 'Pennello'),
          FDColorPicker(value: a.brush, allowOff: true, onChanged: a.setBrush),
          const SizedBox(height: 28),
          const SectionLabel('03', 'Colora un gruppo'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final g in aulaKeyGroups.entries)
                FDChip(label: g.key, selected: false, onTap: () => a.paint(g.value)),
            ],
          ),
          const SizedBox(height: 28),
          _Steps(label: 'Luminosità', value: a.config.keyBrightness, onChanged: a.setKeyBrightness),
        ],
        LightKind.live => [
          const SectionLabel('01', 'A tempo di musica'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < aulaMusicEffects.length; i++)
                FDChip(
                  label: aulaMusicEffects[i],
                  selected: a.config.musicEffect == i,
                  onTap: () => a.setMusicEffect(i),
                ),
            ],
          ),
          const SizedBox(height: 14),
          _LiveButton(state: a, music: true),
          const SizedBox(height: 10),
          Hint(
            a.live == 'music'
                ? (a.liveSignal ? 'Sento la musica.' : 'In ascolto: fai partire qualcosa sul Mac.')
                : 'Segue l\'audio del Mac. Serve il cavo e macOS 14.2; la prima volta chiede il permesso.',
          ),
          const SizedBox(height: 28),
          const SectionLabel('02', 'Carico del Mac'),
          _LiveButton(state: a, music: false),
          const SizedBox(height: 10),
          const Hint('Verde quando il Mac è tranquillo, rosso quando il processore è sotto sforzo.'),
          const SizedBox(height: 28),
          _Steps(
            label: 'Luminosità',
            value: l.brightness,
            onChanged: a.live != null ? null : (v) => a.setLighting(l.copyWith(brightness: v)),
          ),
        ],
      },
    ];
  }

  // --- Schermo ---------------------------------------------------------------

  List<Widget> _screen(AulaState a) => [
    ..._title('SCHERMO', 'Una foto, una GIF o una scritta. Serve il cavo.'),
    const SectionLabel('01', 'Immagine'),
    Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        FDButton(label: 'Scegli un file', onPressed: a.busy == null ? a.pickImage : null),
        FDButton(label: 'Logo FD', onPressed: a.busy == null ? () => _useLogo(a) : null),
      ],
    ),
    const SizedBox(height: 14),
    _Caption(state: a),
    if (a.source case final s?) ...[
      const SizedBox(height: 28),
      const SectionLabel('02', 'Inquadratura'),
      Wrap(
        spacing: 8,
        children: [
          for (final f in ScreenFit.values)
            FDChip(
              label: f.label,
              selected: a.fit == f,
              onTap: () => a.setCrop(fit: f, dx: 0, dy: 0),
            ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Text('ZOOM', style: FD.monoStyle(size: 9.5)),
          Expanded(
            child: Slider(
              value: a.zoom,
              min: 1,
              max: 4,
              onChanged: (v) => a.setCrop(zoom: v),
            ),
          ),
        ],
      ),
      if (s.animated) ...[
        const SizedBox(height: 18),
        const SectionLabel('03', 'Fotogrammi'),
        Wrap(
          spacing: 8,
          children: [
            for (final n in const [15, 30, 60, screenMaxFrames])
              FDChip(
                label: n == screenMaxFrames ? 'Massimo' : '$n',
                selected: a.frameLimit == n,
                onTap: () => a.setCrop(limit: n),
              ),
          ],
        ),
        const SizedBox(height: 10),
        const Hint(
          'Quanti mandarne in tutto, non al secondo. Meno fotogrammi, meno attesa: la GIF dura uguale, ma è meno fluida.',
        ),
        const SizedBox(height: 28),
        const SectionLabel('04', 'Velocità'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, v) in const [('¼', 0.25), ('½', 0.5), ('Originale', 1.0), ('2×', 2.0)])
              FDChip(
                label: label,
                selected: a.speed == v,
                onTap: () => a.setCrop(speed: v),
              ),
          ],
        ),
        const SizedBox(height: 10),
        const Hint('Se sulla tastiera corre più che nell\'anteprima, rallentala qui e rimandala.'),
      ],
      const SizedBox(height: 24),
      Row(
        children: [
          Text('POSIZIONE', style: FD.monoStyle(size: 9.5)),
          const Spacer(),
          FDTextLink(
            label: '−',
            size: 16,
            onTap: () => a.setCrop(slot: a.slot - 1),
          ),
          SizedBox(
            width: 48,
            child: Text(
              '${a.slot}',
              textAlign: TextAlign.center,
              style: FD.monoStyle(size: 13, color: FD.text),
            ),
          ),
          FDTextLink(
            label: '+',
            size: 16,
            onTap: () => a.setCrop(slot: a.slot + 1),
          ),
        ],
      ),
      const SizedBox(height: 6),
      const Hint('Dove salvarla nella memoria della tastiera. Lascia 1 se non ti serve altro.'),
    ],
  ];

  // --- Tastiera --------------------------------------------------------------

  List<Widget> _device(BuildContext context, AulaState a) {
    final c = a.config;
    final free = a.busy == null;
    final receiver = a.status.receiver && free;
    return [
      ..._title('TASTIERA', 'Orologio, batteria e impostazioni che restano nella tastiera.'),
      const SectionLabel('01', 'Orologio dello schermo'),
      FDButton(label: 'Metti l\'ora del Mac', onPressed: a.status.cable && free ? a.syncClock : null),
      const SizedBox(height: 8),
      FDToggle(label: 'Fallo da solo quando collego il cavo', value: c.autoClock, onChanged: a.setAutoClock),
      const SizedBox(height: 28),
      const SectionLabel('02', 'Batteria'),
      Row(
        children: [
          Text(a.battery == null ? '—' : '${a.battery}%', style: FD.displayStyle(34)),
          const SizedBox(width: 20),
          FDButton(label: 'Leggi', onPressed: receiver ? a.readBattery : null),
        ],
      ),
      const SizedBox(height: 28),
      const SectionLabel('03', 'Risposta e sospensione'),
      _Steps(
        label: 'Risposta',
        value: c.response,
        onChanged: (v) => a.setPerformance(response: v),
      ),
      const Hint('1 è la più veloce, 5 la più stabile in 2.4G.'),
      const SizedBox(height: 10),
      _Steps(
        label: 'Dorme dopo',
        value: c.sleep,
        from: 0,
        names: const ['Mai', '1′', '5′', '30′'],
        onChanged: (v) => a.setPerformance(sleep: v),
      ),
      const SizedBox(height: 10),
      FDButton(label: 'Manda alla tastiera', onPressed: receiver ? a.applyPerformance : null),
      const SizedBox(height: 10),
      const Hint('Sblocca anche il tasto ⌘, se è rimasto bloccato.'),
      const SizedBox(height: 28),
      const SectionLabel('04', 'Modalità gioco'),
      FDToggle(label: 'Blocca Win, Alt+Tab e Alt+F4', value: c.gameMode, onChanged: receiver ? a.setGameMode : null),
      if (!a.status.receiver) ...[
        const SizedBox(height: 8),
        const Hint('Batteria, risposta e modalità gioco passano solo dal ricevitore 2.4G.'),
      ],
      const SizedBox(height: 28),
      const SectionLabel('05', 'Ripristino'),
      FDButton(
        label: 'Torna alle impostazioni di fabbrica',
        onPressed: a.status.cable && free ? () => _confirmReset(context, a) : null,
      ),
    ];
  }

  Future<void> _confirmReset(BuildContext context, AulaState a) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: (context) => Dialog(
        backgroundColor: FD.surface,
        shape: const RoundedRectangleBorder(side: BorderSide(color: FD.line)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('RIPRISTINO LA TASTIERA?', style: FD.displayStyle(32)),
                const SizedBox(height: 20),
                const Text(
                  'Cancella luci, tasti, macro e immagini nella memoria della tastiera. Non si può annullare. '
                  'Quello che hai preparato in Tocco resta e puoi rimandarlo.',
                  style: TextStyle(fontSize: 14, height: 1.5, color: FD.muted),
                ),
                const SizedBox(height: 28),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 12,
                  children: [
                    FDButton(label: 'Annulla', onPressed: () => Navigator.of(context).pop(false)),
                    FDButton(label: 'Ripristina', filled: true, onPressed: () => Navigator.of(context).pop(true)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) await a.factoryReset();
  }
}

/// Il monogramma bianco su blu FD.
Future<void> _useLogo(AulaState a) async {
  final logo = await vg.loadPicture(const SvgAssetLoader('assets/brand/fd.svg'), null);
  const side = 512.0;
  final scale = side * 0.62 / math.max(logo.size.width, logo.size.height);
  final image = await _draw(FD.accent, (canvas) {
    canvas.translate((side - logo.size.width * scale) / 2, (side - logo.size.height * scale) / 2);
    canvas.scale(scale);
    canvas.saveLayer(null, Paint()..colorFilter = const ColorFilter.mode(Colors.white, BlendMode.srcIn));
    canvas.drawPicture(logo.picture);
    canvas.restore();
  });
  logo.picture.dispose();
  a.useSource(ScreenSource('Logo FD', [image], [100]));
}

Future<void> _useText(AulaState a, String text) async {
  const side = 512.0;
  // Il corpo più grande che ci sta, al massimo su quattro righe.
  TextPainter layout(double size) => TextPainter(
    text: TextSpan(
      text: text.toUpperCase(),
      style: FD.displayStyle(size, color: Colors.white),
    ),
    textAlign: TextAlign.center,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: side * 0.88);
  final longest = text.split(RegExp(r'\s+')).reduce((x, y) => x.length >= y.length ? x : y);
  var size = 300.0;
  var painter = layout(size);
  bool fits() {
    final word = TextPainter(
      text: TextSpan(text: longest.toUpperCase(), style: FD.displayStyle(size)),
      textDirection: TextDirection.ltr,
    )..layout();
    final ok = word.width <= side * 0.88 && painter.height <= side * 0.88;
    word.dispose();
    return ok;
  }

  while (size > 40 && !fits()) {
    painter.dispose();
    size *= 0.92;
    painter = layout(size);
  }
  final image = await _draw(FD.accent, (canvas) {
    painter.paint(canvas, Offset((side - painter.width) / 2, (side - painter.height) / 2));
  });
  painter.dispose();
  a.useSource(ScreenSource(text, [image], [100]));
}

Future<ui.Image> _draw(Color background, void Function(Canvas canvas) draw) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawRect(const Rect.fromLTWH(0, 0, 512, 512), Paint()..color = background);
  draw(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage(512, 512);
  picture.dispose();
  return image;
}

class _Caption extends StatefulWidget {
  const _Caption({required this.state});

  final AulaState state;

  @override
  State<_Caption> createState() => _CaptionState();
}

class _CaptionState extends State<_Caption> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _use() {
    final t = _c.text.trim();
    if (t.isNotEmpty && widget.state.busy == null) _useText(widget.state, t);
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: TextField(
          controller: _c,
          maxLength: 24,
          style: const TextStyle(fontSize: 14, color: FD.text),
          decoration: fdInput('Oppure una scritta').copyWith(counterText: ''),
          onSubmitted: (_) => _use(),
        ),
      ),
      const SizedBox(width: 12),
      FDTextLink(label: 'Usa', onTap: _use),
    ],
  );
}

/// Riga con un'etichetta e una fila di valori.
class _Steps extends StatelessWidget {
  const _Steps({required this.label, required this.value, required this.onChanged, this.from = 1, this.names});

  final String label;
  final int value;
  final int from;
  final List<String>? names;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    final labels = names ?? const ['1', '2', '3', '4', '5'];
    return Opacity(
      opacity: onChanged == null ? 0.4 : 1,
      child: IgnorePointer(
        ignoring: onChanged == null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Expanded(
                child: Text(label, style: const TextStyle(fontSize: 13, color: FD.text)),
              ),
              for (var i = 0; i < labels.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                FDChip(label: labels[i], selected: value == i + from, onTap: () => onChanged?.call(i + from)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveButton extends StatelessWidget {
  const _LiveButton({required this.state, required this.music});

  final AulaState state;
  final bool music;

  @override
  Widget build(BuildContext context) {
    final on = state.live == (music ? 'music' : 'cpu');
    final can = music ? state.status.cable && state.status.music : state.status.ready;
    return FDButton(
      label: on ? 'Ferma' : 'Avvia',
      filled: on,
      onPressed: state.busy != null || !can
          ? null
          : on
          ? state.stopLive
          : () => state.startLive(music: music),
    );
  }
}

// ---------------------------------------------------------------------------
// Tasti nella memoria
// ---------------------------------------------------------------------------

class _Keymap extends StatefulWidget {
  const _Keymap({required this.state});

  final AulaState state;

  @override
  State<_Keymap> createState() => _KeymapState();
}

class _KeymapState extends State<_Keymap> {
  AulaMacro? _editing;

  @override
  Widget build(BuildContext context) {
    final a = widget.state;
    if (_editing case final m?) {
      return _MacroEditor(
        key: ValueKey(m.id),
        macro: m,
        onSave: (m) {
          if (!a.saveMacro(m)) return false;
          if (a.selectedKey != null) a.setAction(AulaAction.macro(m.id));
          setState(() => _editing = null);
          return true;
        },
        onCancel: () => setState(() => _editing = null),
      );
    }

    final k = a.selectedKey == null ? null : Layouts.aulaF75.byId(a.selectedKey!);
    final current = k == null ? null : a.keys[k.id];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(k == null ? 'MEMORIA' : k.displayName.toUpperCase(), style: FD.displayStyle(k == null ? 44 : 34)),
        const SizedBox(height: 14),
        Hint(
          k == null
              ? 'Scegli un tasto sul disegno. Quello che gli dai resta nella tastiera, anche su un altro computer.'
              : a.fnLayer
              ? 'Cosa fa insieme a Fn. Se lo lasci normale, tiene la funzione di fabbrica.'
              : 'Cosa manda la tastiera. Le regole di Tocco nella pagina Tasti si applicano dopo, su quello che arriva.',
        ),
        if (k != null) ...[
          const SizedBox(height: 26),
          const SectionLabel('01', 'Un altro tasto'),
          _Recorder(
            value: current?.kind == AulaActionKind.key ? usageLabel(current!.usage) : null,
            onKey: (usage) => a.setAction(AulaAction.key(usage)),
          ),
          const SizedBox(height: 28),
          const SectionLabel('02', 'Multimedia'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in aulaMedia.entries)
                FDChip(
                  label: m.value,
                  selected: current == AulaAction.media(m.key),
                  onTap: () => a.setAction(AulaAction.media(m.key)),
                ),
            ],
          ),
          const SizedBox(height: 28),
          Align(
            alignment: Alignment.centerLeft,
            child: FDButton(label: 'Torna normale', onPressed: current == null ? null : () => a.setAction(null)),
          ),
        ],
        const SizedBox(height: 28),
        SectionLabel(k == null ? '01' : '03', 'Macro'),
        for (final m in a.config.macros)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FDChip(
                      label: m.name,
                      selected: current == AulaAction.macro(m.id),
                      onTap: k == null ? () => setState(() => _editing = m) : () => a.setAction(AulaAction.macro(m.id)),
                    ),
                  ),
                ),
                FDTextLink(label: 'Modifica', size: 9.5, onTap: () => setState(() => _editing = m)),
                const SizedBox(width: 12),
                FDTextLink(label: '✕', size: 10, onTap: () => a.deleteMacro(m)),
              ],
            ),
          ),
        const SizedBox(height: 6),
        FDTextLink(
          label: '+ Nuova macro',
          onTap: () => setState(() {
            _editing = AulaMacro(id: AulaMacro.newId(), name: 'Macro ${a.config.macros.length + 1}', events: []);
          }),
        ),
        const SizedBox(height: 10),
        const Hint('Una sequenza di tasti registrata, che parte con un tasto solo.'),
      ],
    );
  }
}

/// Riquadro che ascolta la tastiera dopo un click.
class _Listen extends StatefulWidget {
  const _Listen({required this.onEvent, required this.builder, this.onStart});

  /// true = ho finito, smetti di ascoltare.
  final bool Function(KeyEvent e, int usage) onEvent;
  final Widget Function(bool listening) builder;
  final VoidCallback? onStart;

  @override
  State<_Listen> createState() => _ListenState();
}

class _ListenState extends State<_Listen> {
  final _focus = FocusNode();
  bool _on = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (!_on) return KeyEventResult.ignored;
    // Passo dal layout: così i tasti speciali trasformati dal motore tornano quelli veri.
    final usage = Layouts.byFlutterUsage(e.physicalKey.usbHidUsage)?.hid;
    if (usage != null && AulaAction.supports(usage) && widget.onEvent(e, usage)) _stop();
    return KeyEventResult.handled;
  }

  void _stop() {
    setState(() => _on = false);
    _focus.unfocus();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focus,
    onKeyEvent: _key,
    onFocusChange: (f) {
      if (!f && _on) setState(() => _on = false);
    },
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () {
          if (_on) return _stop();
          setState(() => _on = true);
          widget.onStart?.call();
          _focus.requestFocus();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _on ? FD.accent.withValues(alpha: 0.08) : Colors.transparent,
            border: Border.all(color: _on ? FD.accent : FD.line),
          ),
          child: widget.builder(_on),
        ),
      ),
    ),
  );
}

class _Recorder extends StatelessWidget {
  const _Recorder({required this.value, required this.onKey});

  final String? value;
  final ValueChanged<int> onKey;

  @override
  Widget build(BuildContext context) => _Listen(
    onEvent: (e, usage) {
      if (e is! KeyDownEvent) return false;
      onKey(usage);
      return true;
    },
    builder: (on) => Row(
      children: [
        Expanded(
          child: Text(
            on ? 'Premi un tasto…' : value ?? 'Nessuno',
            style: TextStyle(fontSize: 14, color: on ? FD.accent : FD.text),
          ),
        ),
        Text(on ? 'CLICCA PER USCIRE' : 'REGISTRA', style: FD.monoStyle(size: 9, color: FD.accent)),
      ],
    ),
  );
}

class _MacroEditor extends StatefulWidget {
  const _MacroEditor({super.key, required this.macro, required this.onSave, required this.onCancel});

  final AulaMacro macro;
  final bool Function(AulaMacro m) onSave;
  final VoidCallback onCancel;

  @override
  State<_MacroEditor> createState() => _MacroEditorState();
}

class _MacroEditorState extends State<_MacroEditor> {
  late final _name = TextEditingController(text: widget.macro.name);
  late List<AulaMacroEvent> _events = [...widget.macro.events];
  final _held = <int>{};
  DateTime? _last;
  bool _realTimes = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _start() => setState(() {
    _events = [];
    _held.clear();
    _last = null;
    _error = null;
  });

  bool _record(KeyEvent e, int usage) {
    if (e is KeyRepeatEvent) return false;
    final down = e is KeyDownEvent;
    // Un rilascio senza pressione è di un tasto già giù prima di registrare.
    if (down ? !_held.add(usage) : !_held.remove(usage)) return false;
    final now = DateTime.now();
    setState(() {
      // La pausa va dopo l'evento precedente.
      if (_last != null && _events.isNotEmpty) {
        final p = _events.removeLast();
        final ms = _realTimes ? now.difference(_last!).inMilliseconds.clamp(10, 60000) : 20;
        _events.add(AulaMacroEvent(p.usage, down: p.down, ms: ms));
      }
      _events.add(AulaMacroEvent(usage, down: down, ms: 20));
      _last = now;
    });
    return false;
  }

  void _save() {
    // Se un tasto è rimasto giù (macOS non sempre manda il rilascio con ⌘), lo rilascio alla fine.
    final held = <int>[];
    for (final e in _events) {
      e.down ? held.add(e.usage) : held.remove(e.usage);
    }
    final m = AulaMacro(
      id: widget.macro.id,
      name: _name.text.trim().isEmpty ? widget.macro.name : _name.text.trim(),
      events: [..._events, for (final u in held.reversed) AulaMacroEvent(u, down: false, ms: 20)],
    );
    if (!widget.onSave(m)) {
      setState(() => _error = m.valid ? 'Troppo lunga: la memoria delle macro è piena.' : 'Registra almeno un tasto.');
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('MACRO', style: FD.displayStyle(44)),
      const SizedBox(height: 18),
      TextField(
        controller: _name,
        maxLength: 20,
        style: const TextStyle(fontSize: 14, color: FD.text),
        decoration: fdInput('Nome della macro').copyWith(counterText: ''),
      ),
      const SizedBox(height: 22),
      _Listen(
        onStart: _start,
        onEvent: _record,
        builder: (on) => Text(
          on
              ? 'Sto registrando. Clicca qui quando hai finito.'
              : _events.isEmpty
              ? 'Clicca qui e scrivi la sequenza'
              : 'Clicca per registrarla da capo',
          style: TextStyle(fontSize: 14, color: on ? FD.accent : FD.text),
        ),
      ),
      const SizedBox(height: 10),
      FDToggle(
        label: 'Tieni le pause vere tra i tasti',
        value: _realTimes,
        onChanged: (v) => setState(() => _realTimes = v),
      ),
      if (_events.isNotEmpty) ...[
        const SizedBox(height: 14),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in _events)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(border: Border.all(color: e.down ? FD.accent : FD.line)),
                child: Text(
                  '${e.down ? '↓' : '↑'} ${usageLabel(e.usage)}${e.ms > 20 ? ' ${e.ms}ms' : ''}',
                  style: const TextStyle(fontSize: 11, color: FD.text),
                ),
              ),
          ],
        ),
      ],
      if (_error != null) ...[
        const SizedBox(height: 14),
        Text(_error!, style: const TextStyle(fontSize: 12.5, color: FD.danger)),
      ],
      const SizedBox(height: 26),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          FDButton(label: 'Annulla', onPressed: widget.onCancel),
          FDButton(label: 'Salva macro', filled: true, onPressed: _save),
        ],
      ),
    ],
  );
}

// ---------------------------------------------------------------------------

/// In fondo: com'è andato l'ultimo comando e il pulsante per mandare la pagina alla tastiera.
class _Bar extends StatelessWidget {
  const _Bar({required this.state});

  final AulaState state;

  @override
  Widget build(BuildContext context) {
    final a = state;
    final (String label, bool can, Future<bool> Function() send)? main = switch (a.tab) {
      AulaTab.lights => switch (a.lightKind) {
        LightKind.effect => ('Manda le luci', a.status.ready, a.applyLighting),
        LightKind.perKey => ('Manda i colori', a.status.ready, a.applyPerKey),
        LightKind.live => null,
      },
      AulaTab.screen => ('Manda allo schermo', a.status.screen && a.source != null, a.uploadScreen),
      AulaTab.keymap => ('Scrivi nella tastiera', a.status.ready && a.unsent.isNotEmpty, a.applyKeymap),
      _ => null,
    };
    final message = a.message;
    final (String text, Color color) = switch (()) {
      _ when a.busy != null => ('${a.busy}${a.progress == null ? '' : ' ${(a.progress! * 100).round()}%'}', FD.accent),
      _ when message != null && message.text.isNotEmpty => (message.text, message.error ? FD.danger : FD.text),
      _ when !a.status.ready => (
        'Collega la AULA con il cavo USB-C o il ricevitore. In Bluetooth non si può configurare.',
        FD.muted,
      ),
      _ when a.tab == AulaTab.screen && !a.status.screen => ('Per lo schermo serve il cavo USB-C.', FD.muted),
      _ when a.tab == AulaTab.keymap && a.unsent.isNotEmpty => (
        'Da mandare. Sostituisce i tasti cambiati prima con altri programmi.',
        FD.accent,
      ),
      _ => ('Pronta.', FD.muted),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: FD.lineSoft)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(text, style: TextStyle(fontSize: 12.5, height: 1.4, color: color)),
          if (a.progress != null) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(value: a.progress, minHeight: 3, color: FD.accent, backgroundColor: FD.line),
          ],
          if (main != null) ...[
            const SizedBox(height: 12),
            FDButton(
              label: main.$1,
              icon: Icons.arrow_forward,
              filled: true,
              big: true,
              onPressed: main.$2 && a.busy == null ? () => main.$3() : null,
            ),
          ],
        ],
      ),
    );
  }
}
