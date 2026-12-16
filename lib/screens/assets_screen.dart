import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../assets/asset_library.dart';
import '../editor/scene_painter.dart';
import '../models/project.dart';
import '../state/library_scope.dart';
import '../state/store_scope.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import 'project_actions.dart';

/// Draws an asset (vector shapes, or the imported image) fitted into the available space.
class AssetPreview extends StatelessWidget {
  final Asset asset;
  final AssetLibrary library;
  const AssetPreview({super.key, required this.asset, required this.library});

  @override
  Widget build(BuildContext context) {
    if (asset.isRaster) {
      return Image.file(
        File('${library.imageDir}/${asset.image}'),
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: RigmaColors.text2),
      );
    }
    return CustomPaint(painter: _AssetPainter(asset), child: const SizedBox.expand());
  }
}

class _AssetPainter extends CustomPainter {
  final Asset a;
  _AssetPainter(this.a);

  @override
  void paint(Canvas canvas, Size size) {
    final s = min(size.width / a.w, size.height / a.h);
    final r = Rect.fromCenter(center: size.center(Offset.zero), width: a.w * s, height: a.h * s);
    paintNode(canvas, a.toNode(r), (_) => null);
  }

  @override
  bool shouldRepaint(_AssetPainter old) => old.a.key != a.key;
}

/// Top-level Assets tab.
class AssetsScreen extends StatelessWidget {
  const AssetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Assets')),
      body: SafeArea(
        top: false,
        child: AssetBrowser(
          pickLabel: 'Add to a project...',
          onPick: (asset, say) => _addToProject(context, asset, say),
        ),
      ),
    );
  }

  Future<void> _addToProject(BuildContext context, Asset asset, void Function(String) say) async {
    final store = StoreScope.of(context);
    final lib = LibraryScope.read(context);
    if (store.projects.isEmpty) {
      say('Create a project first, then add assets to it.');
      return;
    }
    final project = await chooseProject(context, 'Add "${asset.name}" to which project?');
    if (project == null || !context.mounted) return;
    try {
      final node = await lib.nodeFor(
        asset,
        (aspect) => defaultAssetRect(project.width, project.height, aspect),
      );
      final doc = Map<String, dynamic>.from(project.document);
      final els = List<dynamic>.from((doc['elements'] as List?) ?? const []);
      els.add(node.toJson());
      doc['elements'] = els;
      await store.saveDocument(project.id, doc, null);
      lib.markUsed(asset.key);
      if (!context.mounted) return;
      await openProject(context, project);
    } catch (e) {
      say('Could not add that asset: $e');
    }
  }
}

typedef AssetPick = FutureOr<void> Function(Asset asset, void Function(String) say);

/// Search, filter, favorites, recents, import and pack management. Used by the tab and the editor sheet.
class AssetBrowser extends StatefulWidget {
  final AssetPick onPick;
  final String pickLabel;
  const AssetBrowser({super.key, required this.onPick, required this.pickLabel});

  @override
  State<AssetBrowser> createState() => _AssetBrowserState();
}

class _AssetBrowserState extends State<AssetBrowser> {
  final TextEditingController _q = TextEditingController();
  String _filter = 'All';
  String? _status;
  Timer? _statusTimer;

  @override
  void dispose() {
    _q.dispose();
    _statusTimer?.cancel();
    super.dispose();
  }

  void _say(String m) {
    if (!mounted) return;
    setState(() => _status = m);
    _statusTimer?.cancel();
    _statusTimer = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _status = null);
    });
  }

  Future<void> _import(String what) async {
    final lib = LibraryScope.read(context);
    final store = StoreScope.read(context);
    try {
      if (what == 'image') {
        final res = await FilePicker.platform.pickFiles(type: FileType.image);
        final path = res?.files.single.path;
        if (path == null) return;
        final stored = await store.importImage(path);
        _say(await lib.addRaster(stored, path));
      } else {
        final res = await FilePicker.platform.pickFiles(type: FileType.any);
        final path = res?.files.single.path;
        if (path == null) return;
        final lower = path.toLowerCase();
        if (what == 'svg') {
          if (!lower.endsWith('.svg')) {
            _say('Please choose a .svg file.');
            return;
          }
          _say(await lib.importSvg(path));
        } else {
          if (!lower.endsWith('.json')) {
            _say('Please choose a Rigma asset pack (.json) file.');
            return;
          }
          _say(await lib.installPack(path));
        }
      }
    } on FormatException catch (e) {
      _say(e.message);
    } catch (e) {
      _say('Import failed: $e');
    }
  }

  void _showDetail(Asset a) {
    final lib = LibraryScope.read(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) => ListenableBuilder(
        listenable: lib,
        builder: (_, __) {
          final fav = lib.favorites.contains(a.key);
          final packName = lib.packs.where((p) => p.id == a.packId).map((p) => p.name).firstOrNull ?? a.packId;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Center(
                  child: Container(
                    width: 190,
                    height: 190,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: RigmaColors.bg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: RigmaColors.border),
                    ),
                    child: AssetPreview(asset: a, library: lib),
                  ),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: Text(a.name, style: pixelStyle(22), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  IconButton(
                    tooltip: fav ? 'Remove from favorites' : 'Add to favorites',
                    icon: Icon(fav ? Icons.star_rounded : Icons.star_outline_rounded, color: fav ? const Color(0xFFFFC83D) : RigmaColors.text2),
                    onPressed: () => lib.toggleFavorite(a.key),
                  ),
                  if (a.userOwned)
                    IconButton(
                      tooltip: 'Delete from My Assets',
                      icon: const Icon(Icons.delete_outline_rounded, color: RigmaColors.danger),
                      onPressed: () async {
                        final ok = await confirm(sheetCtx,
                            title: 'Delete asset?', message: '"${a.name}" will be removed from My Assets.', action: 'Delete');
                        if (!ok) return;
                        await lib.deleteUserAsset(a);
                        if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                      },
                    ),
                ]),
                Text('$packName  \u00B7  ${a.category}', style: const TextStyle(color: RigmaColors.text2)),
                if (a.tags.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final t in a.tags.take(8))
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: RigmaColors.panel, borderRadius: BorderRadius.circular(20)),
                        child: Text(t, style: const TextStyle(fontSize: 12, color: RigmaColors.text2)),
                      ),
                  ]),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.add_rounded),
                    label: Text(widget.pickLabel),
                    onPressed: () async {
                      Navigator.pop(sheetCtx);
                      await widget.onPick(a, _say);
                    },
                  ),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }

  void _managePacks() {
    final lib = LibraryScope.read(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) => ListenableBuilder(
        listenable: lib,
        builder: (_, __) => SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
            Text('Asset packs', style: pixelStyle(22)),
            const SizedBox(height: 8),
            for (final p in lib.packs)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.name),
                subtitle: Text('${p.assets.length} assets${p.author.isEmpty ? '' : '  \u00B7  ${p.author}'}',
                    style: const TextStyle(color: RigmaColors.text2)),
                trailing: p.builtin
                    ? const Icon(Icons.lock_outline_rounded, color: RigmaColors.text2)
                    : IconButton(
                        tooltip: 'Remove pack',
                        icon: const Icon(Icons.delete_outline_rounded, color: RigmaColors.danger),
                        onPressed: () async {
                          final ok = await confirm(sheetCtx,
                              title: 'Remove pack?', message: '"${p.name}" and its assets will be removed from this device.', action: 'Remove');
                          if (ok) await lib.removePack(p.id);
                        },
                      ),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.extension_rounded),
              label: const Text('Install pack file (.json)'),
              onPressed: () {
                Navigator.pop(sheetCtx);
                _import('pack');
              },
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.of(context);
    final chips = ['All', 'Favorites', 'Recent', ...lib.categories];
    final results = lib.search(_q.text, _filter);

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _q,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search coins, sword, button...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _q.text.isEmpty
                    ? null
                    : IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _q.clear())),
                isDense: true,
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Import',
            color: RigmaColors.bg2,
            icon: const Icon(Icons.add_circle_outline_rounded),
            onSelected: (v) => v == 'packs' ? _managePacks() : _import(v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'svg', child: Text('Import SVG')),
              PopupMenuItem(value: 'image', child: Text('Import image (PNG / JPG)')),
              PopupMenuItem(value: 'pack', child: Text('Install asset pack')),
              PopupMenuItem(value: 'packs', child: Text('Manage packs')),
            ],
          ),
        ]),
      ),
      SizedBox(
        height: 52,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          children: [
            for (final c in chips)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(c),
                  selected: _filter == c,
                  selectedColor: RigmaColors.blue.withValues(alpha: 0.4),
                  onSelected: (_) => setState(() => _filter = c),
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
        child: !lib.loaded
            ? const Center(child: CircularProgressIndicator())
            : lib.error != null
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(lib.error!, style: const TextStyle(color: RigmaColors.danger))))
                : results.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(
                            _filter == 'Favorites'
                                ? 'No favorites yet. Open an asset and tap the star.'
                                : _filter == 'Recent'
                                    ? 'Assets you add to a design show up here.'
                                    : 'No assets match your search.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: RigmaColors.text2),
                          ),
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 130,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.82,
                        ),
                        itemCount: results.length,
                        itemBuilder: (_, i) => _Tile(asset: results[i], library: lib, onTap: () => _showDetail(results[i])),
                      ),
      ),
    ]);
  }
}

class _Tile extends StatelessWidget {
  final Asset asset;
  final AssetLibrary library;
  final VoidCallback onTap;
  const _Tile({required this.asset, required this.library, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final fav = library.favorites.contains(asset.key);
    return Material(
      color: RigmaColors.panel,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: RigmaColors.border)),
      child: InkWell(
        onTap: onTap,
        child: Stack(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
            child: Column(children: [
              Expanded(child: RepaintBoundary(child: AssetPreview(asset: asset, library: library))),
              const SizedBox(height: 8),
              Text(asset.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: RigmaColors.text2)),
            ]),
          ),
          if (fav) const Positioned(top: 6, right: 6, child: Icon(Icons.star_rounded, size: 16, color: Color(0xFFFFC83D))),
        ]),
      ),
    );
  }
}

/// Bottom sheet used by the editor: tapping Add inserts the asset into the open design.
Future<void> showAssetsSheet(BuildContext context, AssetPick onPick) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => SizedBox(
      height: MediaQuery.of(context).size.height * 0.88,
      child: AssetBrowser(pickLabel: 'Add to canvas', onPick: onPick),
    ),
  );
}
