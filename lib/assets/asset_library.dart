import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../editor/node.dart';
import 'svg_import.dart';

double _f(dynamic v, [double d = 0]) => (v is num) ? v.toDouble() : d;

/// One insertable asset: a set of vector shapes (and text) in a w x h box, or an imported raster image.
class Asset {
  final String packId;
  final String id;
  final String name;
  final String category;
  final List<String> tags;
  final double w, h, vx, vy;
  final List<Map<String, dynamic>> shapes;
  final String? image;
  final bool userOwned;
  final Map<String, dynamic> raw;

  Asset({
    required this.packId,
    required this.id,
    required this.name,
    required this.category,
    required this.tags,
    required this.w,
    required this.h,
    required this.vx,
    required this.vy,
    required this.shapes,
    required this.image,
    required this.userOwned,
    required this.raw,
  });

  String get key => '$packId/$id';
  bool get isRaster => image != null;
  double get aspect => h == 0 ? 1 : w / h;

  factory Asset.fromJson(String packId, Map<String, dynamic> j, {bool userOwned = false}) {
    final shapes = ((j['shapes'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final image = j['image'] as String?;
    if (shapes.isEmpty && image == null) throw const FormatException('An asset has no shapes.');
    return Asset(
      packId: packId,
      id: j['id'] as String,
      name: j['name'] as String? ?? j['id'] as String,
      category: j['category'] as String? ?? 'Imported',
      tags: ((j['tags'] as List?) ?? const []).map((e) => e.toString().toLowerCase()).toList(),
      w: max(1.0, _f(j['w'], 100)),
      h: max(1.0, _f(j['h'], 100)),
      vx: _f(j['vx']),
      vy: _f(j['vy']),
      shapes: shapes,
      image: image,
      userOwned: userOwned,
      raw: j,
    );
  }

  /// Builds editable layers for a vector asset, scaled to fit [t] (which should have the asset's aspect ratio).
  Node toNode(Rect t) {
    final s = t.width / w;
    final nodes = <Node>[];
    var i = 0;
    for (final sh in shapes) {
      i++;
      if (sh['t'] == 'text') {
        final r = Rect.fromLTWH(t.left + _f(sh['x']) * s, t.top + _f(sh['y']) * s, _f(sh['w']) * s, _f(sh['h']) * s);
        final n = Node.create(NodeType.text, r, name: 'Label');
        n.text = sh['text'] as String? ?? '';
        n.fontSize = _f(sh['size'], 24) * s;
        n.fontFamily = sh['font'] as String? ?? 'pixel';
        n.textAlign = (sh['align'] as num?)?.toInt() ?? 1;
        n.textColor = (sh['color'] as num?)?.toInt() ?? 0xFFFFFFFF;
        n.hasFill = false;
        nodes.add(n);
        continue;
      }
      final n = Node.create(NodeType.vector, t, name: 'Shape $i');
      n.pathData = sh['d'] as String? ?? '';
      n.viewW = w;
      n.viewH = h;
      n.viewX = vx;
      n.viewY = vy;
      final fill = (sh['fill'] as num?)?.toInt();
      n.hasFill = fill != null;
      if (fill != null) n.fill = fill;
      final fill2 = (sh['fill2'] as num?)?.toInt();
      n.gradient = fill2 != null;
      if (fill2 != null) {
        n.fill2 = fill2;
        n.gradAngle = _f(sh['angle'], 90);
      }
      final stroke = (sh['stroke'] as num?)?.toInt();
      if (stroke != null) {
        n.strokeColor = stroke;
        n.strokeWidth = _f(sh['sw']) * s;
      }
      n.opacity = _f(sh['op'], 1).clamp(0.0, 1.0).toDouble();
      nodes.add(n);
    }
    if (nodes.length == 1) {
      nodes.first.name = name;
      return nodes.first;
    }
    return Node(type: NodeType.group, name: name, children: nodes);
  }
}

class AssetPack {
  final String id;
  final String name;
  final String author;
  final String description;
  final bool builtin;
  final List<Asset> assets;
  AssetPack(this.id, this.name, this.author, this.description, this.builtin, this.assets);

  factory AssetPack.fromJson(Map<String, dynamic> j, {bool builtin = false, bool userOwned = false}) {
    if (j['format'] != 'rigma-pack') throw const FormatException('This file is not a Rigma asset pack.');
    final id = j['id'] as String?;
    if (id == null || !RegExp(r'^[a-z0-9][a-z0-9\-_]{1,40}$').hasMatch(id)) {
      throw const FormatException('The pack id must be 2-41 characters: lowercase letters, digits, - or _.');
    }
    final list = (j['assets'] as List?) ?? const [];
    if (list.isEmpty) throw const FormatException('The pack contains no assets.');
    final assets = list.map((e) => Asset.fromJson(id, Map<String, dynamic>.from(e as Map), userOwned: userOwned)).toList();
    return AssetPack(id, j['name'] as String? ?? id, j['author'] as String? ?? '', j['description'] as String? ?? '', builtin, assets);
  }
}

const String kMineId = 'my-assets';
const List<String> kCategoryOrder = ['Currencies', 'Shop', 'Rewards', 'Game Items', 'HUD', 'Actions', 'Social', 'UI', 'Imported'];

/// Default placement/size for a new asset on a canvas of [cw] x [ch].
Rect defaultAssetRect(int cw, int ch, double aspect, {Offset? center}) {
  final c = center ?? Offset(cw / 2, ch / 2);
  final base = min(cw, ch) * 0.25;
  final w = aspect >= 1 ? base * (aspect > 1.5 ? 1.6 : 1.0) : base * aspect;
  return Rect.fromCenter(center: c, width: w, height: w / aspect);
}

class AssetLibrary extends ChangeNotifier {
  final List<AssetPack> packs = [];
  final Set<String> favorites = {};
  final List<String> recents = [];
  bool loaded = false;
  String? error;

  Directory? _packsDir;
  File? _stateFile;
  String imageDir = '';
  List<Map<String, dynamic>> _mine = [];

  List<Asset> get allAssets => [for (final p in packs) ...p.assets];

  Asset? byKey(String key) {
    for (final p in packs) {
      for (final a in p.assets) {
        if (a.key == key) return a;
      }
    }
    return null;
  }

  List<Asset> get recentAssets => [for (final k in recents) if (byKey(k) != null) byKey(k)!];

  List<String> get categories {
    final present = allAssets.map((a) => a.category).toSet();
    return [
      ...kCategoryOrder.where(present.contains),
      ...(present.where((c) => !kCategoryOrder.contains(c)).toList()..sort()),
    ];
  }

  Future<void> load() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      _packsDir = Directory('${docs.path}/packs');
      await _packsDir!.create(recursive: true);
      imageDir = '${docs.path}/images';
      await Directory(imageDir).create(recursive: true);
      _stateFile = File('${docs.path}/assets_state.json');
      await _loadPacks();
      if (await _stateFile!.exists()) {
        try {
          final s = jsonDecode(await _stateFile!.readAsString()) as Map<String, dynamic>;
          favorites
            ..clear()
            ..addAll(((s['favorites'] as List?) ?? const []).map((e) => e.toString()));
          recents
            ..clear()
            ..addAll(((s['recents'] as List?) ?? const []).map((e) => e.toString()));
        } catch (_) {}
      }
      error = null;
    } catch (e) {
      error = 'Could not load the asset library: $e';
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> _loadPacks() async {
    packs.clear();
    final core = jsonDecode(await rootBundle.loadString('assets/packs/rigma-core.json')) as Map<String, dynamic>;
    packs.add(AssetPack.fromJson(core, builtin: true));
    final extra = <AssetPack>[];
    _mine = [];
    for (final f in _packsDir!.listSync()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      try {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        final isMine = j['id'] == kMineId;
        if (isMine) _mine = ((j['assets'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        if (isMine && _mine.isEmpty) continue;
        extra.add(AssetPack.fromJson(j, userOwned: isMine));
      } catch (_) {
        // Ignore unreadable packs.
      }
    }
    extra.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    packs.addAll(extra);
  }

  Future<void> _saveState() async {
    try {
      await _stateFile?.writeAsString(jsonEncode({'favorites': favorites.toList(), 'recents': recents}), flush: true);
    } catch (_) {}
  }

  void toggleFavorite(String key) {
    if (!favorites.remove(key)) favorites.add(key);
    notifyListeners();
    _saveState();
  }

  void markUsed(String key) {
    recents
      ..remove(key)
      ..insert(0, key);
    if (recents.length > 24) recents.removeRange(24, recents.length);
    notifyListeners();
    _saveState();
  }

  List<Asset> search(String query, String filter) {
    var list = allAssets;
    if (filter == 'Favorites') {
      list = list.where((a) => favorites.contains(a.key)).toList();
    } else if (filter == 'Recent') {
      list = recentAssets;
    } else if (filter != 'All') {
      list = list.where((a) => a.category == filter).toList();
    }
    final terms = query.toLowerCase().split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    if (terms.isEmpty) return list;
    return list.where((a) {
      final hay = '${a.name} ${a.category} ${a.tags.join(' ')}'.toLowerCase();
      return terms.every(hay.contains);
    }).toList();
  }

  // ---------------------------------------------------------------- packs

  /// Installs a pack from a .json file. Throws [FormatException] with a readable message.
  Future<String> installPack(String path) async {
    final Map<String, dynamic> j;
    try {
      j = jsonDecode(await File(path).readAsString()) as Map<String, dynamic>;
    } catch (_) {
      throw const FormatException('That file could not be read as a Rigma asset pack.');
    }
    final pack = AssetPack.fromJson(j);
    if (pack.id == 'rigma-core' || pack.id == kMineId) {
      throw const FormatException('That pack id is reserved. Choose a different id in the pack file.');
    }
    await File('${_packsDir!.path}/${pack.id}.json').writeAsString(jsonEncode(j), flush: true);
    await _loadPacks();
    notifyListeners();
    return 'Installed "${pack.name}" with ${pack.assets.length} assets.';
  }

  Future<void> removePack(String id) async {
    if (id == 'rigma-core') return;
    final f = File('${_packsDir!.path}/$id.json');
    if (await f.exists()) await f.delete();
    favorites.removeWhere((k) => k.startsWith('$id/'));
    recents.removeWhere((k) => k.startsWith('$id/'));
    await _loadPacks();
    notifyListeners();
    _saveState();
  }

  Future<void> _saveMine() async {
    final f = File('${_packsDir!.path}/$kMineId.json');
    if (_mine.isEmpty) {
      if (await f.exists()) await f.delete();
    } else {
      await f.writeAsString(
        jsonEncode({'format': 'rigma-pack', 'version': 1, 'id': kMineId, 'name': 'My Assets', 'author': 'You', 'assets': _mine}),
        flush: true,
      );
    }
    await _loadPacks();
    notifyListeners();
  }

  String _uniqueId(String base) {
    final slug = base.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    final stem = slug.isEmpty ? 'asset' : slug;
    final used = _mine.map((m) => m['id']).toSet();
    var id = stem, n = 2;
    while (used.contains(id)) {
      id = '$stem-$n';
      n++;
    }
    return id;
  }

  String _prettyName(String path) {
    final file = path.split('/').last;
    final dot = file.lastIndexOf('.');
    final stem = dot > 0 ? file.substring(0, dot) : file;
    final cleaned = stem.replaceAll(RegExp(r'[_\-]+'), ' ').trim();
    return cleaned.isEmpty ? 'Imported' : cleaned;
  }

  Future<String> importSvg(String path) async {
    final name = _prettyName(path);
    final res = svgToAsset(await File(path).readAsString(), _uniqueId(name), name);
    _mine.add(res.asset);
    await _saveMine();
    final extra = res.warnings.isEmpty ? '' : ' Note: ${res.warnings.join(' ')}';
    return 'Imported "$name" (${(res.asset['shapes'] as List).length} shapes).$extra';
  }

  /// Registers an already-stored raster image (PNG/JPG) as an asset.
  Future<String> addRaster(String storedFile, String sourcePath) async {
    final name = _prettyName(sourcePath);
    _mine.add({
      'id': _uniqueId(name),
      'name': name,
      'category': 'Imported',
      'tags': ['image', 'imported'],
      'w': 100,
      'h': 100,
      'image': storedFile,
    });
    await _saveMine();
    return 'Imported "$name".';
  }

  Future<void> deleteUserAsset(Asset a) async {
    if (!a.userOwned) return;
    _mine.removeWhere((m) => m['id'] == a.id);
    favorites.remove(a.key);
    recents.remove(a.key);
    await _saveMine();
    _saveState();
  }

  // ---------------------------------------------------------------- insertion

  /// Builds the node to insert. [rectFor] picks the placement for a given aspect ratio.
  Future<Node> nodeFor(Asset a, Rect Function(double aspect) rectFor) async {
    if (!a.isRaster) return a.toNode(rectFor(a.aspect));
    final bytes = await File('$imageDir/${a.image}').readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final img = (await codec.getNextFrame()).image;
    final aspect = img.height == 0 ? 1.0 : img.width / img.height;
    img.dispose();
    final n = Node.create(NodeType.image, rectFor(aspect), name: a.name);
    n.imageFile = a.image;
    return n;
  }
}
