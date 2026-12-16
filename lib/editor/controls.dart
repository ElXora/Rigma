import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

String _fmt(double v, [int decimals = 0]) {
  if (decimals == 0 || v == v.roundToDouble()) return v.toStringAsFixed(0);
  return v.toStringAsFixed(decimals);
}

class NumField extends StatefulWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final double? min;
  final double? max;
  final int decimals;
  const NumField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min,
    this.max,
    this.decimals = 0,
  });

  @override
  State<NumField> createState() => _NumFieldState();
}

class _NumFieldState extends State<NumField> {
  late final TextEditingController _c = TextEditingController(text: _fmt(widget.value, widget.decimals));
  final FocusNode _f = FocusNode();

  @override
  void didUpdateWidget(NumField old) {
    super.didUpdateWidget(old);
    if (!_f.hasFocus) _c.text = _fmt(widget.value, widget.decimals);
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _c,
      focusNode: _f,
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]'))],
      decoration: InputDecoration(labelText: widget.label, isDense: true),
      onChanged: (s) {
        var v = double.tryParse(s);
        if (v == null) return;
        if (widget.min != null && v < widget.min!) v = widget.min!;
        if (widget.max != null && v > widget.max!) v = widget.max!;
        widget.onChanged(v);
      },
    );
  }
}

class SliderRow extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double> onChanged;
  final int decimals;
  const SliderRow({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.divisions,
    this.decimals = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      SizedBox(width: 84, child: Text(label, style: const TextStyle(color: RigmaColors.text2, fontSize: 13))),
      Expanded(
        child: Slider(
          value: value.clamp(min, max).toDouble(),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ),
      SizedBox(width: 46, child: Text(_fmt(value, decimals), textAlign: TextAlign.right, style: const TextStyle(fontSize: 13))),
    ]);
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 6),
        child: Text(text, style: pixelStyle(17, color: RigmaColors.accent)),
      );
}

String argbHex(int c) => '#${c.toRadixString(16).padLeft(8, '0').toUpperCase()}';

class ColorField extends StatelessWidget {
  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  const ColorField({super.key, required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showColorPicker(context, value, onChanged),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Color(value),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: RigmaColors.border, width: 1.5),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(label)),
          Text(argbHex(value), style: const TextStyle(color: RigmaColors.text2, fontSize: 12)),
        ]),
      ),
    );
  }
}

const List<int> kSwatches = [
  0xFFFFFFFF, 0xFF9AAFC8, 0xFF243B59, 0xFF142238, 0xFF080D18, 0xFF000000,
  0xFF2583FF, 0xFF40B4FF, 0xFF7B3FF2, 0xFFE056FD, 0xFFFF4DA6, 0xFFFF5C6C,
  0xFFFF8A3D, 0xFFFFC83D, 0xFF3DDC84, 0xFF1FB86B, 0xFF8B5A2B, 0x00000000,
];

Future<void> showColorPicker(BuildContext context, int initial, ValueChanged<int> onChanged) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ColorPickerSheet(initial: initial, onChanged: onChanged),
  );
}

class _ColorPickerSheet extends StatefulWidget {
  final int initial;
  final ValueChanged<int> onChanged;
  const _ColorPickerSheet({required this.initial, required this.onChanged});

  @override
  State<_ColorPickerSheet> createState() => _ColorPickerSheetState();
}

class _ColorPickerSheetState extends State<_ColorPickerSheet> {
  late HSVColor _hsv = HSVColor.fromColor(Color(widget.initial));
  late final TextEditingController _hex = TextEditingController(text: argbHex(widget.initial).substring(1));

  int get _argb => _hsv.toColor().toARGB32();

  void _emit({bool updateHex = true}) {
    widget.onChanged(_argb);
    if (updateHex) _hex.text = argbHex(_argb).substring(1);
    setState(() {});
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Color', style: pixelStyle(22)),
            const Spacer(),
            Container(
              width: 56,
              height: 36,
              decoration: BoxDecoration(
                color: _hsv.toColor(),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: RigmaColors.border, width: 1.5),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          SliderRow(
            label: 'Hue',
            value: _hsv.hue,
            min: 0,
            max: 360,
            onChanged: (v) {
              _hsv = _hsv.withHue(v);
              _emit();
            },
          ),
          SliderRow(
            label: 'Saturation',
            value: _hsv.saturation,
            min: 0,
            max: 1,
            decimals: 2,
            onChanged: (v) {
              _hsv = _hsv.withSaturation(v);
              _emit();
            },
          ),
          SliderRow(
            label: 'Brightness',
            value: _hsv.value,
            min: 0,
            max: 1,
            decimals: 2,
            onChanged: (v) {
              _hsv = _hsv.withValue(v);
              _emit();
            },
          ),
          SliderRow(
            label: 'Opacity',
            value: _hsv.alpha,
            min: 0,
            max: 1,
            decimals: 2,
            onChanged: (v) {
              _hsv = _hsv.withAlpha(v);
              _emit();
            },
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _hex,
            maxLength: 8,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F]'))],
            decoration: const InputDecoration(labelText: 'Hex (AARRGGBB or RRGGBB)', prefixText: '#', counterText: ''),
            onChanged: (s) {
              if (s.length != 6 && s.length != 8) return;
              final v = int.tryParse(s.length == 6 ? 'FF$s' : s, radix: 16);
              if (v == null) return;
              _hsv = HSVColor.fromColor(Color(v));
              _emit(updateHex: false);
            },
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final c in kSwatches)
              GestureDetector(
                onTap: () {
                  _hsv = HSVColor.fromColor(Color(c));
                  _emit();
                },
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Color(c),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: RigmaColors.border, width: 1.5),
                  ),
                  child: c == 0x00000000 ? const Icon(Icons.block_rounded, size: 18, color: RigmaColors.text2) : null,
                ),
              ),
          ]),
          const SizedBox(height: 14),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))),
        ]),
      ),
    );
  }
}
