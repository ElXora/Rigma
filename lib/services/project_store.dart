import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

import '../models/project.dart';

/// Saves every project as one JSON file on the device (fully offline).
class ProjectStore extends ChangeNotifier {
  Directory? _dir;
  Directory? _imagesDir;
  final List<RigmaProject> _projects = [];
  bool loaded = false;
  String? loadError;

  List<RigmaProject> get projects => List.unmodifiable(_projects);

  RigmaProject? byId(String id) {
    for (final p in _projects) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<void> load() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}/projects');
      if (!await dir.exists()) await dir.create(recursive: true);
      _dir = dir;
      final img = Directory('${docs.path}/images');
      if (!await img.exists()) await img.create(recursive: true);
      _imagesDir = img;
      _projects.clear();
      await for (final e in dir.list()) {
        if (e is File && e.path.endsWith('.rigma.json')) {
          try {
            final j = jsonDecode(await e.readAsString()) as Map<String, dynamic>;
            _projects.add(RigmaProject.fromJson(j));
          } catch (_) {
            // Skip unreadable files instead of crashing the app.
          }
        }
      }
      _sort();
      loadError = null;
    } catch (e) {
      loadError = 'Could not open project storage: $e';
    }
    loaded = true;
    notifyListeners();
  }

  void _sort() => _projects.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  String _newId() =>
      DateTime.now().microsecondsSinceEpoch.toRadixString(36) + Random().nextInt(0xFFFF).toRadixString(36);

  File _file(String id) {
    final dir = _dir;
    if (dir == null) throw StateError(loadError ?? 'Project storage is not ready yet.');
    return File('${dir.path}/$id.rigma.json');
  }

  Future<void> _save(RigmaProject p) async {
    final f = _file(p.id);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(p.toJson()), flush: true);
    await tmp.rename(f.path);
  }

  String get imagesDirPath {
    final d = _imagesDir;
    if (d == null) throw StateError('Project storage is not ready yet.');
    return d.path;
  }

  File? thumbFile(String id) {
    final d = _dir;
    if (d == null) return null;
    final f = File('${d.path}/$id.thumb.png');
    return f.existsSync() ? f : null;
  }

  /// Saves the editor document (and an optional preview image) for a project.
  Future<void> saveDocument(String id, Map<String, dynamic> document, Uint8List? thumbPng) async {
    final p = byId(id);
    if (p == null) return;
    p.document = document;
    p.updatedAt = DateTime.now();
    await _save(p);
    if (thumbPng != null) {
      final f = File('${_dir!.path}/$id.thumb.png');
      await f.writeAsBytes(thumbPng, flush: true);
      await FileImage(f).evict();
    }
    _sort();
    notifyListeners();
  }

  /// Copies a picked image into app storage and returns its stored file name.
  Future<String> importImage(String srcPath) async {
    final dot = srcPath.lastIndexOf('.');
    var ext = dot >= 0 ? srcPath.substring(dot + 1).toLowerCase() : 'png';
    if (ext.length > 5 || ext.contains('/')) ext = 'png';
    final name = '${_newId()}.$ext';
    await File(srcPath).copy('$imagesDirPath/$name');
    return name;
  }

  Future<RigmaProject> create({required String name, required int width, required int height}) async {
    final now = DateTime.now();
    final p = RigmaProject(id: _newId(), name: name, width: width, height: height, createdAt: now, updatedAt: now);
    await _save(p);
    _projects.add(p);
    _sort();
    notifyListeners();
    return p;
  }

  Future<void> rename(String id, String name) async {
    final p = byId(id);
    if (p == null) return;
    p.name = name;
    p.updatedAt = DateTime.now();
    await _save(p);
    _sort();
    notifyListeners();
  }

  /// Marks a project as just opened so it moves to the top of "recent".
  Future<void> touch(String id) async {
    final p = byId(id);
    if (p == null) return;
    p.updatedAt = DateTime.now();
    await _save(p);
    _sort();
    notifyListeners();
  }

  Future<RigmaProject> duplicate(String id) async {
    final src = byId(id)!;
    final now = DateTime.now();
    final copy = RigmaProject(
      id: _newId(),
      name: '${src.name} copy',
      width: src.width,
      height: src.height,
      createdAt: now,
      updatedAt: now,
      document: jsonDecode(jsonEncode(src.document)) as Map<String, dynamic>,
    );
    await _save(copy);
    final t = thumbFile(src.id);
    if (t != null) await t.copy('${_dir!.path}/${copy.id}.thumb.png');
    _projects.add(copy);
    _sort();
    notifyListeners();
    return copy;
  }

  Future<void> delete(String id) async {
    final f = _file(id);
    if (await f.exists()) await f.delete();
    final t = thumbFile(id);
    if (t != null) await t.delete();
    _projects.removeWhere((p) => p.id == id);
    notifyListeners();
  }

  /// Writes a shareable copy of the project and returns its path.
  Future<String> exportToTempFile(RigmaProject p) async {
    final tmp = await getTemporaryDirectory();
    final safe = p.name.replaceAll(RegExp(r'[^A-Za-z0-9_\- ]'), '_').trim();
    final f = File('${tmp.path}/${safe.isEmpty ? 'project' : safe}.rigma.json');
    await f.writeAsString(const JsonEncoder.withIndent('  ').convert(p.toJson()), flush: true);
    return f.path;
  }

  /// Imports a .rigma.json file as a new project (never overwrites an existing one).
  Future<RigmaProject> importFromPath(String path) async {
    final raw = jsonDecode(await File(path).readAsString());
    if (raw is! Map<String, dynamic>) throw const FormatException('This file is not a Rigma project.');
    final src = RigmaProject.fromJson(raw);
    final now = DateTime.now();
    final p = RigmaProject(
      id: _newId(),
      name: src.name,
      width: src.width,
      height: src.height,
      createdAt: src.createdAt,
      updatedAt: now,
      document: src.document,
    );
    await _save(p);
    _projects.add(p);
    _sort();
    notifyListeners();
    return p;
  }
}
