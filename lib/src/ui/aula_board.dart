import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../aula/aula_lights.dart';
import '../aula/aula_model.dart';
import '../aula/aula_screen.dart';
import '../aula/aula_state.dart';
import '../brand.dart';
import '../model/keyboard.dart';
import '../state.dart';
import '../widgets.dart';
import 'keyboard_view.dart';

/// La parte centrale nelle pagine della AULA: la tastiera disegnata con le sue
/// luci e, sotto, quello che serve alla pagina aperta.
class AulaCenter extends StatelessWidget {
  const AulaCenter({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final a = state.aula;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 22, 14, 14),
            decoration: BoxDecoration(border: Border.all(color: FD.line)),
            child: Column(
              children: [
                AulaBoard(state: state),
                const SizedBox(height: 14),
                Text(
                  switch (a.tab) {
                    AulaTab.lights when a.lightKind == LightKind.perKey => 'Clicca o trascina sui tasti per colorarli',
                    AulaTab.lights when a.lightKind == LightKind.live && a.live == null =>
                      'Anteprima · premi avvia per vederla sulla tastiera',
                    AulaTab.lights => 'Anteprima · la tastiera può muoversi in modo un po\' diverso',
                    AulaTab.keymap => 'Clicca un tasto per cambiarlo · la manopola si cambia nella pagina Tasti',
                    AulaTab.screen => 'Lo schermo è in alto a destra, accanto alla manopola',
                    _ => 'AULA F75 Max',
                  }.toUpperCase(),
                  style: FD.monoStyle(size: 9),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          switch (a.tab) {
            AulaTab.lights => _Looks(state: a),
            AulaTab.screen => _ScreenStage(state: a),
            AulaTab.keymap => _KeymapList(state: a),
            _ => const _DeviceNotes(),
          },
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tastiera disegnata
// ---------------------------------------------------------------------------

/// Quanto è grande un tasto al massimo, perché sotto resti posto per il resto.
double aulaUnit(BuildContext context) => MediaQuery.sizeOf(context).height * 0.34 / 6.95;

/// Dispositivi con cui si trascina: lo scorrimento a due dita del trackpad no.
const dragDevices = {ui.PointerDeviceKind.mouse, ui.PointerDeviceKind.touch, ui.PointerDeviceKind.stylus};

class AulaBoard extends StatefulWidget {
  const AulaBoard({super.key, required this.state});

  final AppState state;

  @override
  State<AulaBoard> createState() => _AulaBoardState();
}

class _AulaBoardState extends State<AulaBoard> with SingleTickerProviderStateMixin {
  static const _pad = 0.35;
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker((d) => _time.value = d.inMilliseconds / 1000);
  String? _hover;

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  String? _keyAt(Offset p, double u) {
    final at = Offset(p.dx / u - _pad, p.dy / u - _pad);
    return Layouts.aulaF75.keys.where((k) => k.rect.contains(at)).firstOrNull?.id;
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.state.aula;
    final lights = a.tab == AulaTab.lights;
    final painting = lights && a.lightKind == LightKind.perKey;
    final picking = a.tab == AulaTab.keymap;
    // L'anteprima si muove solo quando serve.
    final moving =
        lights && !painting && !(a.lightKind == LightKind.effect && const {0, 1, 6}.contains(a.config.lighting.mode));
    if (moving != _ticker.isActive) moving ? _ticker.start() : _ticker.stop();

    final layout = Layouts.aulaF75;
    return LayoutBuilder(
      builder: (context, c) {
        final u = math.min(c.maxWidth / (layout.width + _pad * 2), aulaUnit(context)).clamp(20.0, 72.0);
        final size = Size(u * (layout.width + _pad * 2), u * (layout.height + _pad * 2));
        final screen = layout.screen!;
        final knob = layout.knob!;
        void touch(Offset p) {
          final id = _keyAt(p, u);
          if (id != null) painting ? a.paint([id]) : a.selectKey(id);
        }

        return Center(
          child: MouseRegion(
            cursor: _hover != null && (painting || picking && _hover != 'fn')
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onHover: (e) {
              final id = _keyAt(e.localPosition, u);
              if (id != _hover) setState(() => _hover = id);
            },
            onExit: (_) => setState(() => _hover = null),
            child: GestureDetector(
              supportedDevices: dragDevices,
              onTapUp: painting || picking ? (e) => touch(e.localPosition) : null,
              onPanStart: painting ? (e) => touch(e.localPosition) : null,
              onPanUpdate: painting ? (e) => touch(e.localPosition) : null,
              child: SizedBox.fromSize(
                size: size,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _BoardPainter(
                            u: u,
                            pad: _pad,
                            time: _time,
                            aula: a,
                            italian: widget.state.italianLegends,
                            hover: painting || picking ? _hover : null,
                            font: DefaultTextStyle.of(context).style,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: u * (_pad + screen.left),
                      top: u * (_pad + screen.top),
                      width: u * screen.width,
                      height: u * screen.height,
                      child: a.source == null
                          ? const AulaIdleScreen()
                          : ScreenPreview(state: a, frame: a.tab == AulaTab.screen ? FD.accent : null),
                    ),
                    Positioned(
                      left: u * (_pad + knob.left),
                      top: u * (_pad + knob.top),
                      width: u * knob.width,
                      height: u * knob.height,
                      child: const AulaKnob(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BoardPainter extends CustomPainter {
  _BoardPainter({
    required this.u,
    required this.pad,
    required this.time,
    required this.aula,
    required this.italian,
    required this.hover,
    required this.font,
  }) : super(repaint: time);

  final double u;
  final double pad;
  final ValueNotifier<double> time;
  final AulaState aula;
  final bool italian;
  final String? hover;
  final TextStyle font;

  Color _light(KeyDef k) {
    final x = (k.x + k.w / 2) / Layouts.aulaF75.width;
    final y = (k.y + k.h / 2) / Layouts.aulaF75.height;
    final c = aula.config;
    if (aula.tab == AulaTab.lights && aula.lightKind == LightKind.live) {
      return dim(liveColor(music: aula.live != 'cpu', x: x, y: y, t: time.value), c.lighting.brightness / 5);
    }
    final perKey = aula.tab == AulaTab.lights ? aula.lightKind == LightKind.perKey : c.perKeyActive;
    if (perKey) return dim(colorOf(c.keyColors[k.id] ?? 0), c.keyBrightness / 5);
    return effectColor(c.lighting, x, y, time.value);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(u * 0.32));
    canvas.drawRRect(
      body,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), const [
          PlainKeys.caseTop,
          PlainKeys.caseBottom,
        ]),
    );
    canvas.drawRRect(
      body.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xFF3B3F45),
    );
    canvas.translate(u * pad, u * pad);

    final keymap = aula.tab == AulaTab.keymap;
    // Prima la luce che esce tra i tasti, poi i tasti sopra.
    final colors = {for (final k in Layouts.aulaF75.keys) k.id: _light(k)};
    final glow = Paint()..maskFilter = MaskFilter.blur(BlurStyle.normal, u * 0.13);
    for (final k in Layouts.aulaF75.keys) {
      glow.color = colors[k.id]!.withValues(alpha: keymap ? 0.35 : 0.95);
      canvas.drawRRect(_rect(k, 0.02, 0.1), glow);
    }
    for (final k in Layouts.aulaF75.keys) {
      _key(canvas, k, colors[k.id]!, keymap);
    }
  }

  RRect _rect(KeyDef k, double inset, double radius) => RRect.fromRectAndRadius(
    Rect.fromLTWH(k.x * u, k.y * u, k.w * u, k.h * u).deflate(inset * u),
    Radius.circular(radius * u),
  );

  void _key(Canvas canvas, KeyDef k, Color light, bool keymap) {
    final mod = k.tone == KeyTone.mod;
    final selected = keymap && aula.selectedKey == k.id;
    final action = keymap ? aula.keys[k.id] : null;
    canvas.drawRRect(_rect(k, 0.07, 0.12), Paint()..color = mod ? PlainKeys.modSkirt : PlainKeys.alphaSkirt);
    var top = mod ? PlainKeys.modTop : PlainKeys.alphaTop;
    top = Color.lerp(top, light, keymap ? 0 : 0.16)!;
    if (hover == k.id && !(keymap && k.id == 'fn')) top = Color.lerp(top, Colors.white, 0.12)!;
    final cap = _rect(k, 0.07, 0.1).outerRect;
    final face = Rect.fromLTRB(cap.left + u * 0.05, cap.top + u * 0.02, cap.right - u * 0.05, cap.bottom - u * 0.1);
    canvas.drawRRect(RRect.fromRectAndRadius(face, Radius.circular(u * 0.09)), Paint()..color = top);
    if (selected) {
      canvas.drawRRect(
        _rect(k, 0.05, 0.12),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = FD.text,
      );
    }

    // Le scritte prendono la luce, ma restano leggibili anche con i LED spenti.
    final ink = keymap
        ? PlainKeys.legend
        : Color.lerp(const Color(0xFF9A9DA3), light, light.computeLuminance() > 0.02 ? 0.75 : 0)!;
    final main = k.legend(italian: italian);
    final word = main.length > 1;
    final alpha = keymap && k.id == 'fn' ? 0.4 : 1.0;
    _text(
      canvas,
      main,
      u * (word ? 0.2 : 0.27),
      ink.withValues(alpha: alpha),
      Offset(face.left + u * 0.09, face.top + u * 0.07),
      face.width - u * 0.12,
    );
    if (action != null) {
      final badge = Rect.fromLTRB(face.left, face.bottom - u * 0.24, face.right, face.bottom);
      canvas.drawRRect(RRect.fromRectAndRadius(badge, Radius.circular(u * 0.05)), Paint()..color = FD.accent);
      _text(
        canvas,
        actionLabel(aula, action),
        u * 0.15,
        Colors.white,
        Offset(badge.left + u * 0.05, badge.top + u * 0.035),
        badge.width - u * 0.08,
      );
    }
  }

  void _text(Canvas canvas, String text, double size, Color color, Offset at, double width) {
    if (text.isEmpty) return;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: font.copyWith(fontSize: size, height: 1, letterSpacing: 0, color: color, fontWeight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: math.max(1, width));
    painter.paint(canvas, at);
    painter.dispose();
  }

  // La AULA cambia sotto lo stesso oggetto: ridisegno a ogni aggiornamento.
  @override
  bool shouldRepaint(_BoardPainter old) => true;
}

String actionLabel(AulaState a, AulaAction x) => switch (x.kind) {
  AulaActionKind.key => usageLabel(x.usage),
  AulaActionKind.media => aulaMedia[x.usage] ?? 'Media',
  AulaActionKind.macro => a.macro(x.macro)?.name ?? 'Macro',
};

/// Lo schermo quando non c'è un'immagine da mostrare.
class AulaIdleScreen extends StatelessWidget {
  const AulaIdleScreen({super.key});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.black,
      borderRadius: BorderRadius.circular(4),
      border: Border.all(color: const Color(0xFF3B3F45)),
    ),
    child: const Padding(
      padding: EdgeInsets.all(9),
      child: FittedBox(child: FDLogo()),
    ),
  );
}

class AulaKnob extends StatelessWidget {
  const AulaKnob({super.key, this.ring});

  /// Bordo acceso: scelta o cambiata in questo profilo.
  final Color? ring;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: const RadialGradient(colors: [Color(0xFF4A4E55), Color(0xFF1C1E21)]),
      border: Border.all(color: ring ?? const Color(0xFF5A5F67), width: ring == null ? 1 : 2.5),
    ),
  );
}

// ---------------------------------------------------------------------------
// Schermo
// ---------------------------------------------------------------------------

/// Quello che si vedrà sullo schermo, con la stessa inquadratura e gli stessi fotogrammi.
class ScreenPreview extends StatefulWidget {
  const ScreenPreview({super.key, required this.state, this.frame});

  final AulaState state;
  final Color? frame;

  @override
  State<ScreenPreview> createState() => _ScreenPreviewState();
}

class _ScreenPreviewState extends State<ScreenPreview> with SingleTickerProviderStateMixin {
  final _ms = ValueNotifier<int>(0);
  late final Ticker _ticker = createTicker((d) => _ms.value = d.inMilliseconds);

  @override
  void dispose() {
    _ticker.dispose();
    _ms.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final moving = widget.state.source?.animated ?? false;
    if (moving != _ticker.isActive) moving ? _ticker.start() : _ticker.stop();
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(border: Border.all(color: widget.frame ?? const Color(0xFF3B3F45))),
      child: ClipRect(child: CustomPaint(painter: _ScreenPainter(widget.state, _ms))),
    );
  }
}

class _ScreenPainter extends CustomPainter {
  _ScreenPainter(this.state, this.ms)
    : picked = state.source == null ? const [] : pickFrames(state.source!.delays, state.frameLimit, speed: state.speed),
      super(repaint: ms);

  final AulaState state;
  final ValueNotifier<int> ms;
  final List<({int index, int ms})> picked;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.black);
    final s = state.source;
    if (s == null || picked.isEmpty) return;
    // I tempi sono quelli che la tastiera sa tenere (al massimo 510 ms).
    final times = [for (final p in picked) delayByte(p.ms) * 2];
    var t = ms.value % times.fold(0, (a, b) => a + b);
    var i = 0;
    while (t >= times[i]) {
      t -= times[i++];
    }
    final image = s.frames[picked[i].index];
    canvas.scale(size.width / screenSize, size.height / screenSize);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      screenRect(s.width, s.height, state.fit, zoom: state.zoom, dx: state.dx, dy: state.dy),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_ScreenPainter old) => true;
}

/// Anteprima grande, da trascinare per scegliere l'inquadratura.
class _ScreenStage extends StatelessWidget {
  const _ScreenStage({required this.state});

  final AulaState state;

  @override
  Widget build(BuildContext context) {
    final s = state.source;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 192,
          height: 192,
          child: s == null
              ? Container(
                  decoration: BoxDecoration(
                    color: Colors.black,
                    border: Border.all(color: FD.line),
                  ),
                  alignment: Alignment.center,
                  child: Text('128 × 128', style: FD.monoStyle(size: 11)),
                )
              : MouseRegion(
                  cursor: SystemMouseCursors.move,
                  child: GestureDetector(
                    supportedDevices: dragDevices,
                    onPanUpdate: (e) {
                      final r = screenRect(s.width, s.height, state.fit, zoom: state.zoom);
                      double move(double delta, double size) {
                        final spare = (size - 128) / 2;
                        return spare < 0.5 ? 0 : delta * 128 / 192 / spare;
                      }

                      state.setCrop(
                        dx: state.dx + move(e.delta.dx, r.width),
                        dy: state.dy + move(e.delta.dy, r.height),
                      );
                    },
                    child: ScreenPreview(state: state),
                  ),
                ),
        ),
        const SizedBox(width: 28),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                (s?.name ?? 'Nessuna immagine').toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: FD.displayStyle(28),
              ),
              const SizedBox(height: 12),
              Hint(
                s == null
                    ? 'Scegli una foto, una GIF, il logo FD o una scritta dalla colonna a destra.'
                    : 'Quella a sinistra è l\'immagine come si vedrà davvero. Trascinala per spostarla.',
              ),
              if (s != null) ...[
                const SizedBox(height: 14),
                Text(
                  s.animated
                      ? '${state.framesToSend} FOTOGRAMMI DA MANDARE · ${s.frames.length} NELLA GIF'
                      : 'IMMAGINE FERMA',
                  style: FD.monoStyle(size: 9.5, color: FD.accent),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Stili salvati, tasti cambiati, note
// ---------------------------------------------------------------------------

class _Looks extends StatefulWidget {
  const _Looks({required this.state});

  final AulaState state;

  @override
  State<_Looks> createState() => _LooksState();
}

class _LooksState extends State<_Looks> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final n = _name.text.trim();
    if (n.isEmpty) return;
    widget.state.saveLook(n);
    _name.clear();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.state;
    final live = a.lightKind == LightKind.live;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('I TUOI STILI', style: FD.monoStyle(size: 10, color: FD.text)),
        const SizedBox(height: 14),
        if (a.config.looks.isEmpty)
          const Hint('Qui trovi le luci che salvi. Un click e tornano sulla tastiera.')
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final l in a.config.looks) _LookTile(look: l, state: a)],
          ),
        if (!live) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  controller: _name,
                  style: const TextStyle(fontSize: 14, color: FD.text),
                  decoration: fdInput('Nome dello stile'),
                  onSubmitted: (_) => _save(),
                ),
              ),
              const SizedBox(width: 16),
              FDButton(label: 'Salva questo stile', onPressed: _save),
            ],
          ),
        ],
      ],
    );
  }
}

class _LookTile extends StatelessWidget {
  const _LookTile({required this.look, required this.state});

  final AulaLook look;
  final AulaState state;

  @override
  Widget build(BuildContext context) {
    // Cinque campioni presi da un tasto per riga.
    final swatches = [
      for (final id in ['esc', 't', 'g', 'k', 'right'])
        look.keys != null
            ? colorOf(look.keys![id] ?? 0)
            : effectColor(
                look.lighting.copyWith(mode: look.lighting.mode == 0 ? 0 : 6, brightness: 5),
                Layouts.aulaF75.byId(id)!.x / 16,
                0.5,
                0,
              ),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
      decoration: BoxDecoration(border: Border.all(color: FD.line)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => state.useLook(look),
              child: Row(
                children: [
                  for (final c in swatches) Container(width: 9, height: 16, color: c),
                  const SizedBox(width: 12),
                  Text(look.name, style: const TextStyle(fontSize: 13, color: FD.text)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          FDTextLink(label: '✕', size: 10, onTap: () => state.deleteLook(look)),
        ],
      ),
    );
  }
}

class _KeymapList extends StatelessWidget {
  const _KeymapList({required this.state});

  final AulaState state;

  @override
  Widget build(BuildContext context) {
    final entries = [
      for (final k in Layouts.aulaF75.keys)
        if (state.keys[k.id] case final a?) (k, a),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            FDChip(
              label: 'Base  ${state.config.base.length}',
              selected: !state.fnLayer,
              onTap: () => state.setFnLayer(false),
            ),
            const SizedBox(width: 8),
            FDChip(
              label: 'Con Fn  ${state.config.fn.length}',
              selected: state.fnLayer,
              onTap: () => state.setFnLayer(true),
            ),
            const SizedBox(width: 20),
            const Expanded(child: Hint('Restano nella tastiera: valgono su qualsiasi computer, anche senza Tocco.')),
          ],
        ),
        const SizedBox(height: 14),
        if (entries.isEmpty)
          Hint(state.fnLayer ? 'Nessun tasto cambiato insieme a Fn.' : 'Nessun tasto cambiato nella tastiera.')
        else
          for (final (k, a) in entries)
            InkWell(
              onTap: () => state.selectKey(k.id),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: FD.lineSoft)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 170,
                      child: Text(k.displayName, style: const TextStyle(fontSize: 13, color: FD.muted)),
                    ),
                    Text('→', style: FD.monoStyle(color: FD.accent)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(actionLabel(state, a), style: const TextStyle(fontSize: 13))),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _DeviceNotes extends StatelessWidget {
  const _DeviceNotes();

  static const _rows = [
    ('Luci, colori, tasti e macro', 'Cavo o 2.4G'),
    ('Schermo, orologio, luci a tempo di musica', 'Solo cavo'),
    ('Batteria, risposta, sospensione, modalità gioco', 'Solo 2.4G'),
    ('Bluetooth', 'Si scrive, ma non si configura'),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('COSA SERVE PER COSA', style: FD.monoStyle(size: 10, color: FD.text)),
      const SizedBox(height: 10),
      for (final (what, how) in _rows)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: FD.lineSoft)),
          ),
          child: Row(
            children: [
              Expanded(child: Text(what, style: const TextStyle(fontSize: 13))),
              Text(how, style: const TextStyle(fontSize: 13, color: FD.muted)),
            ],
          ),
        ),
    ],
  );
}
