import 'package:flutter/material.dart';

import '../models/project.dart';
import '../theme.dart';

class NewProjectRequest {
  final String name;
  final int width;
  final int height;
  const NewProjectRequest(this.name, this.width, this.height);
}

class NewProjectSheet extends StatefulWidget {
  const NewProjectSheet({super.key});

  @override
  State<NewProjectSheet> createState() => _NewProjectSheetState();
}

class _NewProjectSheetState extends State<NewProjectSheet> {
  final _name = TextEditingController(text: 'Untitled UI');
  final _w = TextEditingController(text: '1920');
  final _h = TextEditingController(text: '1080');
  int _preset = 0; // index into kCanvasPresets; the last index is "Custom"
  String? _error;

  bool get _custom => _preset == kCanvasPresets.length;

  @override
  void dispose() {
    _name.dispose();
    _w.dispose();
    _h.dispose();
    super.dispose();
  }

  void _create() {
    final name = _name.text.trim().isEmpty ? 'Untitled UI' : _name.text.trim();
    int w;
    int h;
    if (_custom) {
      w = int.tryParse(_w.text.trim()) ?? 0;
      h = int.tryParse(_h.text.trim()) ?? 0;
      if (w < 16 || h < 16 || w > 8192 || h > 8192) {
        setState(() => _error = 'Width and height must be between 16 and 8192.');
        return;
      }
    } else {
      w = kCanvasPresets[_preset].width;
      h = kCanvasPresets[_preset].height;
    }
    Navigator.pop(context, NewProjectRequest(name, w, h));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('New project', style: pixelStyle(24)),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              maxLength: 60,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Project name', counterText: ''),
            ),
            const SizedBox(height: 16),
            const Text('Canvas size', style: TextStyle(color: RigmaColors.text2)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < kCanvasPresets.length; i++)
                  ChoiceChip(
                    label: Text('${kCanvasPresets[i].label}  ${kCanvasPresets[i].sizeLabel}'),
                    selected: _preset == i,
                    selectedColor: RigmaColors.blue.withValues(alpha: 0.35),
                    onSelected: (_) => setState(() {
                      _preset = i;
                      _error = null;
                    }),
                  ),
                ChoiceChip(
                  label: const Text('Custom'),
                  selected: _custom,
                  selectedColor: RigmaColors.blue.withValues(alpha: 0.35),
                  onSelected: (_) => setState(() => _preset = kCanvasPresets.length),
                ),
              ],
            ),
            if (_custom) ...[
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _w,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Width (px)'),
                  ),
                ),
                const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('\u00D7')),
                Expanded(
                  child: TextField(
                    controller: _h,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Height (px)'),
                  ),
                ),
              ]),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: RigmaColors.danger)),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _create,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create project'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
