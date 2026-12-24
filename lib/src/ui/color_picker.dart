import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../aula/aula_model.dart';
import '../brand.dart';
import '../widgets.dart';
import 'aula_board.dart' show dragDevices;

/// Sceglie un colore: quadrato (saturazione e luce), tinta, esadecimale e colori pronti.
class FDColorPicker extends StatefulWidget {
  const FDColorPicker({super.key, required this.value, required this.onChanged, this.allowOff = false});

  /// 0xRRGGBB
  final int value;
  final ValueChanged<int> onChanged;

  /// Mostra anche "spento".
  final bool allowOff;

  static const swatches = [
    0x4664FF, 0xFFFFFF, 0xFF1020, 0xFF7A00, 0xFFD000, 0x00D040, 0x00E0D0, 0x9A3DFF, 0xFF3D8B, //
  ];

  @override
  State<FDColorPicker> createState() => _FDColorPickerState();
}

class _FDColorPickerState extends State<FDColorPicker> {
  late HSVColor _hsv = HSVColor.fromColor(colorOf(widget.value));
  late final _hex = TextEditingController(text: _text(widget.value));
  final _hexFocus = FocusNode();

  static String _text(int v) => v.toRadixString(16).padLeft(6, '0').toUpperCase();

  @override
  void didUpdateWidget(FDColorPicker old) {
    super.didUpdateWidget(old);
    // Cambiato da fuori (stile salvato, colore pronto): aggiorno i cursori.
    if (rgbOf(_hsv.toColor()) != widget.value) _hsv = HSVColor.fromColor(colorOf(widget.value));
    if (!_hexFocus.hasFocus) _hex.text = _text(widget.value);
  }

  @override
  void dispose() {
    _hex.dispose();
    _hexFocus.dispose();
    super.dispose();
  }

  void _set(HSVColor c) {
    setState(() => _hsv = c);
    widget.onChanged(rgbOf(c.toColor()));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Drag(
          height: 120,
          at: Offset(_hsv.saturation, 1 - _hsv.value),
          onChanged: (p) => _set(_hsv.withSaturation(p.dx).withValue(1 - p.dy)),
          layers: [
            LinearGradient(colors: [Colors.white, HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor()]),
            const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x00000000), Colors.black],
            ),
          ],
        ),
        const SizedBox(height: 10),
        _Drag(
          height: 16,
          at: Offset(_hsv.hue / 360, 0.5),
          onChanged: (p) => _set(_hsv.withHue(p.dx * 359.9)),
          layers: [
            LinearGradient(colors: [for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h % 360, 1, 1).toColor()]),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Container(width: 30, height: 30, color: colorOf(widget.value)),
            const SizedBox(width: 12),
            Text('#', style: FD.monoStyle(size: 13)),
            Expanded(
              child: TextField(
                controller: _hex,
                focusNode: _hexFocus,
                maxLength: 6,
                style: FD.monoStyle(size: 13, color: FD.text),
                decoration: fdInput('4664FF', mono: true).copyWith(counterText: ''),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]'))],
                onChanged: (t) {
                  if (t.length == 6) widget.onChanged(int.parse(t, radix: 16));
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final c in FDColorPicker.swatches)
              _Swatch(color: colorOf(c), selected: c == widget.value, onTap: () => widget.onChanged(c)),
            if (widget.allowOff) _Swatch(color: null, selected: widget.value == 0, onTap: () => widget.onChanged(0)),
          ],
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.selected, required this.onTap});

  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: color == null ? 'Spento' : '',
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 23,
          height: 23,
          decoration: BoxDecoration(
            color: color ?? Colors.black,
            border: Border.all(color: selected ? FD.text : FD.line, width: selected ? 2 : 1),
          ),
          child: color == null ? const Icon(Icons.close, size: 13, color: FD.muted) : null,
        ),
      ),
    ),
  );
}

class _Drag extends StatelessWidget {
  const _Drag({required this.height, required this.at, required this.onChanged, required this.layers});

  final double height;

  /// Da 0 a 1 nelle due direzioni.
  final Offset at;
  final ValueChanged<Offset> onChanged;
  final List<Gradient> layers;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      void move(Offset p) => onChanged(Offset((p.dx / c.maxWidth).clamp(0, 1), (p.dy / height).clamp(0, 1)));
      return MouseRegion(
        cursor: SystemMouseCursors.precise,
        child: GestureDetector(
          supportedDevices: dragDevices,
          onPanDown: (e) => move(e.localPosition),
          onPanUpdate: (e) => move(e.localPosition),
          child: SizedBox(
            height: height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final g in layers)
                  Positioned.fill(
                    child: DecoratedBox(decoration: BoxDecoration(gradient: g)),
                  ),
                Positioned(
                  left: at.dx * c.maxWidth - 6,
                  top: at.dy * height - 6,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 3)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
