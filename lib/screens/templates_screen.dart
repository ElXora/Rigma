import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../editor/scene_painter.dart';
import '../kits/kit_library.dart';
import '../models/project.dart';
import '../state/kit_scope.dart';
import '../state/store_scope.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import 'project_actions.dart';

/// Paints a template fitted into the available box.
class TemplatePreview extends StatelessWidget {
  final UiTemplate template;
  const TemplatePreview({super.key, required this.template});

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _TemplatePainter(template), child: const SizedBox.expand());
}

class _TemplatePainter extends CustomPainter {
  final UiTemplate t;
  _TemplatePainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final s = min(size.width / t.w, size.height / t.h);
    final w = t.w * s, h = t.h * s;
    final origin = Offset((size.width - w) / 2, (size.height - h) / 2);
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFF0E1626));
    canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
    canvas.scale(s);
    paintScene(canvas, t.nodes, (_) => null);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TemplatePainter old) => old.t.id != t.id;
}

/// Creates a project from a template and returns it.
Future<RigmaProject> createProjectFromTemplate(BuildContext context, UiTemplate t, String name) async {
  final store = StoreScope.read(context);
  final p = await store.create(name: name, width: t.w, height: t.h);
  final nodes = t.instantiate();
  final doc = {'elements': nodes.map((n) => n.toJson()).toList(), 'schema': 1};
  Uint8List? thumb;
  try {
    thumb = await renderThumbPng(nodes, t.w, t.h);
  } catch (_) {
    thumb = null;
  }
  await store.saveDocument(p.id, doc, thumb);
  return p;
}

class TemplatesScreen extends StatefulWidget {
  const TemplatesScreen({super.key});

  @override
  State<TemplatesScreen> createState() => _TemplatesScreenState();
}

class _TemplatesScreenState extends State<TemplatesScreen> {
  final TextEditingController _q = TextEditingController();
  String _cat = 'All';

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _detail(UiTemplate t) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            AspectRatio(
              aspectRatio: min(t.w / t.h, 1.6),
              child: ClipRRect(borderRadius: BorderRadius.circular(16), child: TemplatePreview(template: t)),
            ),
            const SizedBox(height: 14),
            Text(t.name, style: pixelStyle(24)),
            const SizedBox(height: 4),
            Text('${t.category}  \u00B7  ${t.w} \u00D7 ${t.h}', style: const TextStyle(color: RigmaColors.accent)),
            const SizedBox(height: 8),
            Text(t.description, style: const TextStyle(color: RigmaColors.text2, height: 1.35)),
            const SizedBox(height: 6),
            const Text('Every element is an editable layer: change colors, text, icons and positions.',
                style: TextStyle(color: RigmaColors.text2, height: 1.35)),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.edit_rounded),
                label: const Text('Use this template'),
                onPressed: () async {
                  final name = await promptText(sheetCtx, title: 'Name your project', initial: t.name, action: 'Create');
                  if (name == null || name.isEmpty || !sheetCtx.mounted) return;
                  try {
                    final p = await createProjectFromTemplate(sheetCtx, t, name);
                    if (!sheetCtx.mounted) return;
                    Navigator.pop(sheetCtx);
                    if (!mounted) return;
                    await openProject(context, p);
                  } catch (e) {
                    if (mounted) showMessage(context, 'Could not create the project: $e');
                  }
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final kits = KitScope.of(context);
    final results = kits.searchTemplates(_q.text, _cat);
    return Scaffold(
      appBar: AppBar(title: const Text('Templates')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: TextField(
            controller: _q,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search shop, RPG, inventory...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _q.text.isEmpty ? null : IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _q.clear())),
              isDense: true,
            ),
          ),
        ),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              for (final c in ['All', ...kits.templateCategories])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(c),
                    selected: _cat == c,
                    selectedColor: RigmaColors.blue.withValues(alpha: 0.4),
                    onSelected: (_) => setState(() => _cat = c),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: !kits.loaded
              ? const Center(child: CircularProgressIndicator())
              : kits.error != null
                  ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(kits.error!, style: const TextStyle(color: RigmaColors.danger))))
                  : results.isEmpty
                      ? const Center(child: Text('No templates match your search.', style: TextStyle(color: RigmaColors.text2)))
                      : GridView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 340,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            childAspectRatio: 1.18,
                          ),
                          itemCount: results.length,
                          itemBuilder: (_, i) => _TemplateTile(t: results[i], onTap: () => _detail(results[i])),
                        ),
        ),
      ]),
    );
  }
}

class _TemplateTile extends StatelessWidget {
  final UiTemplate t;
  final VoidCallback onTap;
  const _TemplateTile({required this.t, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: RigmaColors.panel,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: RigmaColors.border)),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            Expanded(child: RepaintBoundary(child: ClipRRect(borderRadius: BorderRadius.circular(10), child: TemplatePreview(template: t)))),
            const SizedBox(height: 8),
            Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: pixelStyle(16)),
            Text(t.category, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: RigmaColors.text2)),
          ]),
        ),
      ),
    );
  }
}
