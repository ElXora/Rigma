import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../assets/asset_library.dart' show defaultAssetRect;
import '../editor/scene_painter.dart';
import '../kits/kit_library.dart';
import '../state/kit_scope.dart';
import '../state/store_scope.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import 'project_actions.dart';

class ComponentPreview extends StatelessWidget {
  final UiComponent component;
  const ComponentPreview({super.key, required this.component});

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _CompPainter(component), child: const SizedBox.expand());
}

class _CompPainter extends CustomPainter {
  final UiComponent c;
  _CompPainter(this.c);

  @override
  void paint(Canvas canvas, Size size) {
    final r = c.root.rect;
    if (r.isEmpty) return;
    final s = min(size.width / r.width, size.height / r.height) * 0.94;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(s);
    canvas.translate(-r.center.dx, -r.center.dy);
    paintNode(canvas, c.root, (_) => null);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CompPainter old) => old.c.id != c.id || old.c.root != c.root;
}

typedef ComponentPick = FutureOr<void> Function(UiComponent c, void Function(String) say);

/// Top-level screen (More > Components): browse, and add to a project.
class ComponentsScreen extends StatelessWidget {
  const ComponentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Components')),
      body: SafeArea(
        top: false,
        child: ComponentBrowser(pickLabel: 'Add to a project...', onPick: (c, say) => _addToProject(context, c, say)),
      ),
    );
  }

  Future<void> _addToProject(BuildContext context, UiComponent c, void Function(String) say) async {
    final store = StoreScope.of(context);
    if (store.projects.isEmpty) {
      say('Create a project first, then add components to it.');
      return;
    }
    final project = await chooseProject(context, 'Add "${c.name}" to which project?');
    if (project == null || !context.mounted) return;
    try {
      final node = c.instantiate(defaultAssetRect(project.width, project.height, c.aspect));
      final doc = Map<String, dynamic>.from(project.document);
      final els = List<dynamic>.from((doc['elements'] as List?) ?? const []);
      els.add(node.toJson());
      doc['elements'] = els;
      await store.saveDocument(project.id, doc, null);
      if (!context.mounted) return;
      await openProject(context, project);
    } catch (e) {
      say('Could not add that component: $e');
    }
  }
}

class ComponentBrowser extends StatefulWidget {
  final ComponentPick onPick;
  final String pickLabel;
  const ComponentBrowser({super.key, required this.onPick, required this.pickLabel});

  @override
  State<ComponentBrowser> createState() => _ComponentBrowserState();
}

class _ComponentBrowserState extends State<ComponentBrowser> {
  final TextEditingController _q = TextEditingController();
  String _cat = 'All';
  String? _status;
  Timer? _timer;

  @override
  void dispose() {
    _q.dispose();
    _timer?.cancel();
    super.dispose();
  }

  void _say(String m) {
    if (!mounted) return;
    setState(() => _status = m);
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _status = null);
    });
  }

  void _detail(UiComponent c) {
    final kits = KitScope.read(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              height: 190,
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: RigmaColors.bg, borderRadius: BorderRadius.circular(18), border: Border.all(color: RigmaColors.border)),
              child: ComponentPreview(component: c),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: Text(c.name, style: pixelStyle(22), maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (!c.builtin)
                IconButton(
                  tooltip: 'Delete component',
                  icon: const Icon(Icons.delete_outline_rounded, color: RigmaColors.danger),
                  onPressed: () async {
                    final ok = await confirm(sheetCtx,
                        title: 'Delete component?',
                        message: '"${c.name}" will be removed. Instances already in your designs keep working as normal layers.',
                        action: 'Delete');
                    if (!ok) return;
                    await kits.deleteComponent(c.id);
                    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                  },
                ),
            ]),
            Text('${c.category}  \u00B7  ${c.w.round()} \u00D7 ${c.h.round()}  \u00B7  ${c.builtin ? 'Built-in' : 'Yours'}',
                style: const TextStyle(color: RigmaColors.text2)),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.add_rounded),
                label: Text(widget.pickLabel),
                onPressed: () async {
                  Navigator.pop(sheetCtx);
                  await widget.onPick(c, _say);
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
    final cats = ['All', ...kits.componentCategories];
    if (!cats.contains(_cat)) _cat = 'All';
    final results = kits.searchComponents(_q.text, _cat);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: TextField(
          controller: _q,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Search buttons, cards, popups...',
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
            for (final c in cats)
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
      if (_status != null)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: RigmaColors.panel,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: RigmaColors.accent.withValues(alpha: 0.6)),
          ),
          child: Text(_status!, style: const TextStyle(fontSize: 13)),
        ),
      Expanded(
        child: !kits.loaded
            ? const Center(child: CircularProgressIndicator())
            : results.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        _cat == kMyComponents
                            ? 'Select layers in the editor and tap "Make component" to save your own.'
                            : 'No components match your search.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: RigmaColors.text2),
                      ),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 220,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.05,
                    ),
                    itemCount: results.length,
                    itemBuilder: (_, i) {
                      final c = results[i];
                      return Material(
                        color: RigmaColors.panel,
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: RigmaColors.border)),
                        child: InkWell(
                          onTap: () => _detail(c),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
                            child: Column(children: [
                              Expanded(child: RepaintBoundary(child: ComponentPreview(component: c))),
                              const SizedBox(height: 8),
                              Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: RigmaColors.text2)),
                            ]),
                          ),
                        ),
                      );
                    },
                  ),
      ),
    ]);
  }
}

/// Bottom sheet used by the editor: tapping Add inserts an instance into the open design.
Future<void> showComponentsSheet(BuildContext context, ComponentPick onPick) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => SizedBox(
      height: MediaQuery.of(context).size.height * 0.88,
      child: ComponentBrowser(pickLabel: 'Add to canvas', onPick: onPick),
    ),
  );
}
