import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../assets/asset_library.dart';
import '../editor/canvas_view.dart';
import '../editor/controller.dart';
import '../editor/layers_sheet.dart';
import '../editor/properties_sheet.dart';
import '../editor/scene_painter.dart';
import '../mcp/mcp_service.dart';
import '../services/project_store.dart';
import '../kits/kit_library.dart';
import '../state/kit_scope.dart';
import '../state/library_scope.dart';
import '../state/mcp_scope.dart';
import '../state/settings_scope.dart';
import '../state/store_scope.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import 'assets_screen.dart';
import 'components_screen.dart';
import 'export_screen.dart';

class EditorScreen extends StatefulWidget {
  final String projectId;
  const EditorScreen({super.key, required this.projectId});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> with WidgetsBindingObserver {
  late final ProjectStore _store;
  EditorController? _ctl;
  McpService? _mcp;
  Timer? _saveTimer;
  int _savedRev = 0;
  int _seenRev = 0;
  Future<void> _queue = Future.value();

  EditorController get ctl => _ctl!;

  @override
  void initState() {
    super.initState();
    _store = StoreScope.read(context);
    final p = _store.byId(widget.projectId);
    if (p != null) {
      final prefs = SettingsScope.read(context);
      _ctl = EditorController(
        project: p,
        imageDir: _store.imagesDirPath,
        snap: prefs.snapGrid,
        grid: prefs.showGrid,
        guides: prefs.showGuides,
      )..addListener(_onChanged);
      _mcp = McpScope.read(context);
      _mcp!.activeEditor = _ctl;
      WidgetsBinding.instance.addObserver(this);
      ctl.preloadAll().then((_) => ctl.refresh());
    }
  }

  void _onChanged() {
    if (ctl.docRevision == _seenRev) return;
    _seenRev = ctl.docRevision;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 900), _flush);
  }

  void _flush() {
    _saveTimer?.cancel();
    _saveTimer = null;
    final c = _ctl;
    if (c == null || c.docRevision == _savedRev) return;
    _savedRev = c.docRevision;
    final doc = c.toDocument();
    final nodes = c.snapshotNodes();
    // Saves run one after another so an older save can never overwrite a newer one.
    _queue = _queue.then((_) async {
      Uint8List? png;
      try {
        await c.preloadAll();
        final images = c.imageCache;
        final k = 320 / max(c.canvasW, c.canvasH);
        png = await renderScenePng(
          nodes: nodes,
          width: c.canvasW,
          height: c.canvasH,
          scale: k,
          images: (f) => images[f],
          background: const Color(0xFF0E1626),
        );
      } catch (_) {
        png = null;
      }
      try {
        await _store.saveDocument(c.project.id, doc, png);
      } catch (_) {}
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) _flush();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_ctl != null) {
      if (_mcp?.activeEditor == _ctl) _mcp!.activeEditor = null;
      _flush();
      _ctl!.removeListener(_onChanged);
    }
    _saveTimer?.cancel();
    super.dispose();
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _rename() async {
    final p = _store.byId(widget.projectId);
    if (p == null) return;
    final name = await promptText(context, title: 'Rename project', initial: p.name, action: 'Rename');
    if (name != null && name.isNotEmpty && name != p.name) await _store.rename(p.id, name);
  }

  Future<void> _pickImage() async {
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.image);
      final path = res?.files.single.path;
      if (path == null) return;
      final stored = await _store.importImage(path);
      final err = await ctl.addImageNode(stored);
      if (err != null) _toast(err);
    } catch (e) {
      _toast('Could not add that image: $e');
    }
  }

  void _exportRoblox() {
    _flush();
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ExportScreen(
        projectName: ctl.project.name,
        width: ctl.canvasW,
        height: ctl.canvasH,
        nodes: ctl.snapshotNodes(),
        imageDir: _store.imagesDirPath,
      ),
    ));
  }

  Future<void> _exportPng() async {
    final scale = await showDialog<double>(
      context: context,
      builder: (_) => _ExportDialog(width: ctl.canvasW, height: ctl.canvasH),
    );
    if (scale == null) return;
    try {
      await ctl.preloadAll();
      final images = ctl.imageCache;
      final png = await renderScenePng(
        nodes: ctl.nodes,
        width: ctl.canvasW,
        height: ctl.canvasH,
        scale: scale,
        images: (f) => images[f],
      );
      final tmp = await getTemporaryDirectory();
      final safe = ctl.project.name.replaceAll(RegExp(r'[^A-Za-z0-9_\- ]'), '_').trim();
      final file = File('${tmp.path}/${safe.isEmpty ? 'design' : safe}@${scale}x.png');
      await file.writeAsBytes(png, flush: true);
      await Share.shareXFiles([XFile(file.path)], subject: ctl.project.name);
    } catch (e) {
      _toast('Could not export PNG: $e');
    }
  }

  Future<void> _addAsset(Asset a, void Function(String) say) async {
    final lib = LibraryScope.read(context);
    try {
      final node = await lib.nodeFor(a, ctl.assetRect);
      if (mounted) Navigator.of(context).pop(); // close the assets sheet
      ctl.insertNode(node);
      lib.markUsed(a.key);
    } catch (e) {
      say('Could not add that asset: $e');
    }
  }

  void _openAssets() => showAssetsSheet(context, _addAsset);

  Future<void> _addComponent(UiComponent c, void Function(String) say) async {
    try {
      final node = c.instantiate(ctl.assetRect(c.aspect));
      if (mounted) Navigator.of(context).pop(); // close the components sheet
      ctl.insertNode(node);
    } catch (e) {
      say('Could not add that component: $e');
    }
  }

  void _openComponents() => showComponentsSheet(context, _addComponent);

  Future<void> _makeComponent() async {
    final tops = ctl.topSelected();
    if (tops.isEmpty) {
      _toast('Select one or more layers first.');
      return;
    }
    final kits = KitScope.read(context);
    final name = await promptText(context,
        title: 'Save as component', initial: tops.length == 1 ? tops.first.name : 'My Component', action: 'Save');
    if (name == null || name.isEmpty) return;
    try {
      final comp = await kits.saveComponent(name, tops);
      if (tops.length == 1) ctl.linkSelectedTo(comp.id);
      _toast('Saved "$name" to Components.');
    } catch (e) {
      _toast('Could not save the component: $e');
    }
  }

  void _onTool(Tool t) {
    if (t == Tool.image) {
      _pickImage();
    } else {
      ctl.setTool(t);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ctl == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('This project no longer exists.')));
    }
    final p = StoreScope.of(context).byId(widget.projectId);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: _rename,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Text(p?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: pixelStyle(20)),
          ),
        ),
        actions: [
          ListenableBuilder(
            listenable: ctl,
            builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(tooltip: 'Undo', icon: const Icon(Icons.undo_rounded), onPressed: ctl.canUndo ? ctl.undo : null),
              IconButton(tooltip: 'Redo', icon: const Icon(Icons.redo_rounded), onPressed: ctl.canRedo ? ctl.redo : null),
            ]),
          ),
          PopupMenuButton<String>(
            color: RigmaColors.bg2,
            onSelected: (a) {
              switch (a) {
                case 'fit':
                  ctl.fitView();
                  break;
                case 'z100':
                  ctl.zoomTo(1);
                  break;
                case 'snap':
                  ctl.setFlags(snap: !ctl.snapGrid);
                  break;
                case 'grid':
                  ctl.setFlags(grid: !ctl.showGrid);
                  break;
                case 'guides':
                  ctl.setFlags(guide: !ctl.showGuides);
                  break;
                case 'all':
                  ctl.selectAll();
                  break;
                case 'png':
                  _exportPng();
                  break;
                case 'roblox':
                  _exportRoblox();
                  break;
                case 'rename':
                  _rename();
                  break;
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'fit', child: Text('Fit canvas to screen')),
              const PopupMenuItem(value: 'z100', child: Text('Zoom 100%')),
              const PopupMenuItem(value: 'all', child: Text('Select all')),
              const PopupMenuDivider(),
              CheckedPopupMenuItem(value: 'snap', checked: ctl.snapGrid, child: const Text('Snap to grid')),
              CheckedPopupMenuItem(value: 'grid', checked: ctl.showGrid, child: const Text('Show grid')),
              CheckedPopupMenuItem(value: 'guides', checked: ctl.showGuides, child: const Text('Alignment guides')),
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'roblox', child: Text('Export to Roblox...')),
              const PopupMenuItem(value: 'png', child: Text('Export PNG...')),
              const PopupMenuItem(value: 'rename', child: Text('Rename project')),
            ],
          ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: Stack(children: [
            Positioned.fill(child: CanvasView(ctl: ctl)),
            Positioned(
              left: 10,
              top: 10,
              child: ListenableBuilder(
                listenable: ctl,
                builder: (_, __) => _Chip('${(ctl.scale * 100).round()}%  \u00B7  ${ctl.canvasW} \u00D7 ${ctl.canvasH}'),
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 8,
              child: IgnorePointer(
                child: ListenableBuilder(
                  listenable: ctl,
                  builder: (_, __) => ctl.tool == Tool.select
                      ? const SizedBox.shrink()
                      : Align(alignment: Alignment.bottomCenter, child: _Chip(_hint(ctl.tool))),
                ),
              ),
            ),
          ]),
        ),
        ListenableBuilder(
          listenable: ctl,
          builder: (_, __) => _ActionBar(ctl: ctl, context: context, onMsg: _toast, onAssets: _openAssets, onComponents: _openComponents, onMakeComponent: _makeComponent),
        ),
        ListenableBuilder(
          listenable: ctl,
          builder: (_, __) => _ToolBar(tool: ctl.tool, onTool: _onTool),
        ),
      ]),
    );
  }

  String _hint(Tool t) {
    switch (t) {
      case Tool.draw:
        return 'Draw with one finger. Two fingers pan and zoom.';
      case Tool.text:
        return 'Tap to place text, or drag to set its size.';
      default:
        return 'Tap to place, or drag to set the size.';
    }
  }
}

class _Chip extends StatelessWidget {
  final String text;
  const _Chip(this.text);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: RigmaColors.bg2.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: RigmaColors.border),
        ),
        child: Text(text, style: const TextStyle(color: RigmaColors.text2, fontSize: 12.5)),
      );
}

class _BarButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;
  const _BarButton(this.icon, this.label, {this.selected = false, this.enabled = true, this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = !enabled ? RigmaColors.border : (selected ? Colors.white : RigmaColors.text2);
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 62,
        height: 54,
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? RigmaColors.blue : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 22, color: color),
          const SizedBox(height: 3),
          Text(label, style: TextStyle(fontSize: 10.5, color: color)),
        ]),
      ),
    );
  }
}

class _ToolBar extends StatelessWidget {
  final Tool tool;
  final void Function(Tool) onTool;
  const _ToolBar({required this.tool, required this.onTool});

  @override
  Widget build(BuildContext context) {
    Widget b(Tool t, IconData i, String l) => _BarButton(i, l, selected: tool == t, onTap: () => onTool(t));
    return Container(
      color: RigmaColors.bg2,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 6), children: [
            b(Tool.select, Icons.near_me_rounded, 'Select'),
            b(Tool.frame, Icons.crop_free_rounded, 'Frame'),
            b(Tool.rect, Icons.rectangle_outlined, 'Rectangle'),
            b(Tool.ellipse, Icons.circle_outlined, 'Circle'),
            b(Tool.text, Icons.title_rounded, 'Text'),
            b(Tool.button, Icons.smart_button_rounded, 'Button'),
            b(Tool.image, Icons.image_outlined, 'Image'),
            b(Tool.shape, Icons.star_outline_rounded, 'Shape'),
            b(Tool.draw, Icons.brush_rounded, 'Draw'),
          ]),
        ),
      ),
    );
  }
}

class _ActionBar extends StatelessWidget {
  final EditorController ctl;
  final BuildContext context;
  final void Function(String) onMsg;
  final VoidCallback onAssets;
  final VoidCallback onComponents;
  final VoidCallback onMakeComponent;
  const _ActionBar(
      {required this.ctl,
      required this.context,
      required this.onMsg,
      required this.onAssets,
      required this.onComponents,
      required this.onMakeComponent});

  @override
  Widget build(BuildContext ctx) {
    final has = ctl.selection.isNotEmpty;
    final anyLocked = ctl.selectedNodes.any((n) => n.locked);
    void msg(String? m) {
      if (m != null) onMsg(m);
    }

    return Container(
      decoration: const BoxDecoration(
        color: RigmaColors.panel,
        border: Border(top: BorderSide(color: RigmaColors.border)),
      ),
      child: SizedBox(
        height: 62,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 6), children: [
          _BarButton(Icons.diamond_rounded, 'Assets', onTap: onAssets),
          _BarButton(Icons.widgets_rounded, 'Components', onTap: onComponents),
          _BarButton(Icons.add_box_outlined, 'Make comp.', enabled: has, onTap: onMakeComponent),
          _BarButton(Icons.layers_rounded, 'Layers', onTap: () => showLayersSheet(context, ctl)),
          _BarButton(Icons.tune_rounded, 'Properties', onTap: () => showPropertiesSheet(context, ctl)),
          _BarButton(Icons.checklist_rounded, 'Multi', selected: ctl.multi, onTap: ctl.toggleMulti),
          _BarButton(Icons.copy_rounded, 'Duplicate', enabled: has, onTap: ctl.duplicateSelected),
          _BarButton(Icons.content_copy_rounded, 'Copy', enabled: has, onTap: ctl.copy),
          _BarButton(Icons.content_paste_rounded, 'Paste', enabled: ctl.canPaste, onTap: ctl.paste),
          _BarButton(Icons.delete_outline_rounded, 'Delete', enabled: has, onTap: ctl.deleteSelected),
          _BarButton(Icons.folder_copy_outlined, 'Group', enabled: has, onTap: () => msg(ctl.groupSelected())),
          _BarButton(Icons.folder_off_outlined, 'Ungroup', enabled: has, onTap: () => msg(ctl.ungroupSelected())),
          _BarButton(Icons.flip_to_front_rounded, 'Forward', enabled: has, onTap: () => ctl.reorderStep(1)),
          _BarButton(Icons.flip_to_back_rounded, 'Backward', enabled: has, onTap: () => ctl.reorderStep(-1)),
          _BarButton(anyLocked ? Icons.lock_open_rounded : Icons.lock_rounded, anyLocked ? 'Unlock' : 'Lock',
              enabled: has, onTap: () => ctl.setLockSelected(!anyLocked)),
          _BarButton(Icons.visibility_off_rounded, 'Hide', enabled: has, onTap: () => ctl.setHideSelected(true)),
        ]),
      ),
    );
  }
}

class _ExportDialog extends StatefulWidget {
  final int width;
  final int height;
  const _ExportDialog({required this.width, required this.height});

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  double _scale = 1;

  @override
  Widget build(BuildContext context) {
    final big = max(widget.width, widget.height);
    return AlertDialog(
      backgroundColor: RigmaColors.bg2,
      title: Text('Export PNG', style: pixelStyle(20)),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, children: [
          for (final s in const [0.5, 1.0, 2.0, 3.0])
            ChoiceChip(
              label: Text('${s}x'),
              selected: _scale == s,
              selectedColor: RigmaColors.blue.withValues(alpha: 0.35),
              onSelected: big * s > 8192 ? null : (_) => setState(() => _scale = s),
            ),
        ]),
        const SizedBox(height: 14),
        Text('${(widget.width * _scale).round()} \u00D7 ${(widget.height * _scale).round()} px, transparent background',
            style: const TextStyle(color: RigmaColors.text2)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, _scale), child: const Text('Export')),
      ],
    );
  }
}
