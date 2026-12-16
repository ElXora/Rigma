import 'package:flutter/material.dart';

import '../kits/kit_library.dart';
import '../state/kit_scope.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import 'controller.dart';
import 'controls.dart';
import 'node.dart';

Future<void> showPropertiesSheet(BuildContext context, EditorController ctl) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    barrierColor: Colors.black26,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.5,
      minChildSize: 0.25,
      maxChildSize: 0.92,
      builder: (ctx, scroll) => ListenableBuilder(
        listenable: ctl,
        builder: (_, __) => _PropertiesBody(ctl: ctl, scroll: scroll),
      ),
    ),
  );
}

class _PropertiesBody extends StatelessWidget {
  final EditorController ctl;
  final ScrollController scroll;
  const _PropertiesBody({required this.ctl, required this.scroll});

  @override
  Widget build(BuildContext context) {
    final sel = ctl.selectedNodes;
    if (sel.isEmpty) {
      return ListView(controller: scroll, padding: const EdgeInsets.all(24), children: [
        Text('Properties', style: pixelStyle(22)),
        const SizedBox(height: 10),
        const Text('Select a layer on the canvas to edit it.', style: TextStyle(color: RigmaColors.text2)),
      ]);
    }
    final n = sel.first;
    final single = sel.length == 1;
    final t = n.type;
    final leaf = !n.isContainer;
    final hasRadius = t == NodeType.frame || t == NodeType.rect || t == NodeType.button || t == NodeType.image || t == NodeType.text;
    final canFill = t != NodeType.group && t != NodeType.image && t != NodeType.path;
    final canStroke = t != NodeType.group;
    final isText = t == NodeType.text || t == NodeType.button;
    final r = n.rect;

    void e(String k, void Function(Node n) f) => ctl.editSelected(k, f);

    List<int> usedColors(Node g) {
      final seen = <int>{};
      final out = <int>[];
      void add(int c) {
        if (seen.add(c) && out.length < 12) out.add(c);
      }

      g.forEach((x) {
        if (x.type == NodeType.group) return;
        if (x.type == NodeType.text || x.type == NodeType.button) add(x.textColor);
        if (x.hasFill && x.type != NodeType.text && x.type != NodeType.image) {
          add(x.fill);
          if (x.gradient) add(x.fill2);
        }
        if (x.strokeWidth > 0 && x.type != NodeType.image) add(x.strokeColor);
      });
      return out;
    }

    List<Widget> _recolorSection(Node g) {
      final colors = usedColors(g);
      return [
        const SectionTitle('Recolor'),
        const Text('Change a color everywhere it is used in this group.', style: TextStyle(color: RigmaColors.text2, fontSize: 12.5)),
        const SizedBox(height: 4),
        for (var i = 0; i < colors.length; i++)
          _RecolorTile(key: ValueKey('${g.id}:$i'), ctl: ctl, color: colors[i], label: 'Color ${i + 1}'),
      ];
    }

    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
      children: [
        Row(children: [
          Expanded(child: Text(single ? n.name : '${sel.length} layers', style: pixelStyle(22), maxLines: 1, overflow: TextOverflow.ellipsis)),
          Text(single ? defaultNameFor(t) : 'multiple', style: const TextStyle(color: RigmaColors.text2)),
        ]),
        if (single && n.componentId != null) _InstanceSection(ctl: ctl, node: n, kits: KitScope.read(context)),
        const SectionTitle('Layout'),
        if (single) ...[
          Row(children: [
            Expanded(child: NumField(label: 'X', value: r.left, onChanged: (v) => ctl.setGeometry(x: v))),
            const SizedBox(width: 10),
            Expanded(child: NumField(label: 'Y', value: r.top, onChanged: (v) => ctl.setGeometry(y: v))),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: NumField(label: 'Width', value: r.width, min: 1, onChanged: (v) => ctl.setGeometry(w: v))),
            const SizedBox(width: 10),
            Expanded(child: NumField(label: 'Height', value: r.height, min: 1, onChanged: (v) => ctl.setGeometry(h: v))),
          ]),
        ] else
          const Text('Select a single layer to edit position and size.', style: TextStyle(color: RigmaColors.text2)),
        if (leaf)
          SliderRow(label: 'Rotation', value: n.rotation, min: -180, max: 180, onChanged: (v) => e('rot', (x) => x.rotation = v)),
        SliderRow(label: 'Opacity', value: n.opacity, min: 0, max: 1, decimals: 2, onChanged: (v) => e('opacity', (x) => x.opacity = v)),
        if (single && t == NodeType.group) ..._recolorSection(n),
        if (hasRadius)
          SliderRow(label: 'Corner radius', value: n.radius, min: 0, max: 200, onChanged: (v) => e('radius', (x) => x.radius = v)),
        if (canFill) ...[
          const SectionTitle('Fill'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Show fill'),
            value: n.hasFill,
            onChanged: (v) => e('hasFill', (x) => x.hasFill = v),
          ),
          if (n.hasFill) ...[
            ColorField(label: n.gradient ? 'Color 1' : 'Color', value: n.fill, onChanged: (c) => e('fill', (x) => x.fill = c)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Gradient'),
              value: n.gradient,
              onChanged: (v) => e('gradient', (x) => x.gradient = v),
            ),
            if (n.gradient) ...[
              ColorField(label: 'Color 2', value: n.fill2, onChanged: (c) => e('fill2', (x) => x.fill2 = c)),
              SliderRow(label: 'Angle', value: n.gradAngle, min: 0, max: 360, onChanged: (v) => e('gradAngle', (x) => x.gradAngle = v)),
            ],
          ],
        ],
        if (canStroke) ...[
          const SectionTitle('Border'),
          SliderRow(label: 'Width', value: n.strokeWidth, min: 0, max: 40, onChanged: (v) => e('strokeW', (x) => x.strokeWidth = v)),
          if (n.strokeWidth > 0)
            ColorField(label: 'Border color', value: n.strokeColor, onChanged: (c) => e('strokeC', (x) => x.strokeColor = c)),
        ],
        if (t != NodeType.group) ...[
          const SectionTitle('Shadow'),
          SliderRow(label: 'Blur', value: n.shadowBlur, min: 0, max: 80, onChanged: (v) => e('shBlur', (x) => x.shadowBlur = v)),
          Row(children: [
            Expanded(child: NumField(label: 'Offset X', value: n.shadowX, onChanged: (v) => e('shX', (x) => x.shadowX = v))),
            const SizedBox(width: 10),
            Expanded(child: NumField(label: 'Offset Y', value: n.shadowY, onChanged: (v) => e('shY', (x) => x.shadowY = v))),
          ]),
          ColorField(label: 'Shadow color', value: n.shadowColor, onChanged: (c) => e('shC', (x) => x.shadowColor = c)),
        ],
        const SectionTitle('Effects'),
        SliderRow(label: 'Layer blur', value: n.blur, min: 0, max: 40, onChanged: (v) => e('blur', (x) => x.blur = v)),
        if (isText) ...[
          const SectionTitle('Text'),
          _TextContent(key: ValueKey(n.id), value: n.text, onChanged: (s) => e('text', (x) => x.text = s)),
          const SizedBox(height: 6),
          SliderRow(label: 'Font size', value: n.fontSize, min: 8, max: 160, onChanged: (v) => e('fs', (x) => x.fontSize = v)),
          const SizedBox(height: 4),
          Wrap(spacing: 8, children: [
            for (final f in const [('pixel', 'Pixel'), ('sans', 'Sans'), ('serif', 'Serif'), ('mono', 'Mono')])
              ChoiceChip(
                label: Text(f.$2),
                selected: n.fontFamily == f.$1,
                selectedColor: RigmaColors.blue.withValues(alpha: 0.35),
                onSelected: (_) => e('ff', (x) => x.fontFamily = f.$1),
              ),
          ]),
          const SizedBox(height: 10),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, icon: Icon(Icons.format_align_left_rounded)),
              ButtonSegment(value: 1, icon: Icon(Icons.format_align_center_rounded)),
              ButtonSegment(value: 2, icon: Icon(Icons.format_align_right_rounded)),
            ],
            selected: {n.textAlign},
            onSelectionChanged: (s) => e('ta', (x) => x.textAlign = s.first),
          ),
          ColorField(label: 'Text color', value: n.textColor, onChanged: (c) => e('tc', (x) => x.textColor = c)),
          SliderRow(label: 'Padding', value: n.padding, min: 0, max: 100, onChanged: (v) => e('pad', (x) => x.padding = v)),
        ],
        if (t == NodeType.image) ...[
          const SectionTitle('Image'),
          Wrap(spacing: 8, children: [
            for (final f in const [('contain', 'Fit'), ('cover', 'Fill & crop'), ('fill', 'Stretch')])
              ChoiceChip(
                label: Text(f.$2),
                selected: n.imageFit == f.$1,
                selectedColor: RigmaColors.blue.withValues(alpha: 0.35),
                onSelected: (_) => e('fit', (x) => x.imageFit = f.$1),
              ),
          ]),
        ],
        if (t == NodeType.shape) ...[
          const SectionTitle('Shape'),
          SliderRow(label: 'Points', value: n.sides.toDouble(), min: 3, max: 12, divisions: 9, onChanged: (v) => e('sides', (x) => x.sides = v.round())),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Star'),
            value: n.star,
            onChanged: (v) => e('star', (x) => x.star = v),
          ),
        ],
      ],
    );
  }
}

class _TextContent extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _TextContent({super.key, required this.value, required this.onChanged});

  @override
  State<_TextContent> createState() => _TextContentState();
}

class _TextContentState extends State<_TextContent> {
  late final TextEditingController _c = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _c,
      minLines: 1,
      maxLines: 4,
      decoration: const InputDecoration(labelText: 'Text content'),
      onChanged: widget.onChanged,
    );
  }
}

class _RecolorTile extends StatefulWidget {
  final EditorController ctl;
  final int color;
  final String label;
  const _RecolorTile({super.key, required this.ctl, required this.color, required this.label});

  @override
  State<_RecolorTile> createState() => _RecolorTileState();
}

class _RecolorTileState extends State<_RecolorTile> {
  late int _cur = widget.color;

  @override
  void didUpdateWidget(_RecolorTile old) {
    super.didUpdateWidget(old);
    if (widget.color != old.color) _cur = widget.color;
  }

  @override
  Widget build(BuildContext context) {
    return ColorField(
      label: widget.label,
      value: _cur,
      onChanged: (c) {
        widget.ctl.recolor(_cur, c);
        setState(() => _cur = c);
      },
    );
  }
}

/// Actions for a layer that is an instance of a reusable component.
class _InstanceSection extends StatefulWidget {
  final EditorController ctl;
  final Node node;
  final KitLibrary kits;
  const _InstanceSection({required this.ctl, required this.node, required this.kits});

  @override
  State<_InstanceSection> createState() => _InstanceSectionState();
}

class _InstanceSectionState extends State<_InstanceSection> {
  String? _msg;

  @override
  Widget build(BuildContext context) {
    final comp = widget.kits.componentById(widget.node.componentId!);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Component'),
      Text(comp == null ? 'The main component was deleted. This layer is a plain copy now.' : 'Instance of "${comp.name}"${comp.builtin ? ' (built-in)' : ''}',
          style: const TextStyle(color: RigmaColors.text2)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (comp != null)
          OutlinedButton(
            onPressed: () {
              widget.ctl.resetInstance(comp);
              setState(() => _msg = 'Reset to the main component.');
            },
            child: const Text('Reset to main'),
          ),
        if (comp != null && !comp.builtin)
          OutlinedButton(
            onPressed: () async {
              await widget.kits.updateComponent(comp.id, [widget.node]);
              if (mounted) setState(() => _msg = 'Main component updated from this layer.');
            },
            child: const Text('Update main from this'),
          ),
        if (comp != null)
          OutlinedButton(
            onPressed: () async {
              final ok = await confirm(context,
                  title: 'Update all instances?',
                  message: 'Every instance of "${comp.name}" in this design is replaced with the main component. Changes you made to those copies (colors, text) are lost.',
                  action: 'Update all');
              if (!ok) return;
              final n = widget.ctl.updateInstances(comp);
              if (mounted) setState(() => _msg = 'Updated $n instance${n == 1 ? '' : 's'}.');
            },
            child: const Text('Update all in design'),
          ),
        TextButton(
          onPressed: () {
            widget.ctl.detachInstance();
            setState(() => _msg = 'Detached. This is now a normal layer.');
          },
          child: const Text('Detach'),
        ),
      ]),
      if (_msg != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_msg!, style: const TextStyle(color: RigmaColors.accent, fontSize: 13))),
    ]);
  }
}
