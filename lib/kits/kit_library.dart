import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../editor/node.dart';

/// A ready-made screen design (a tree of editable layers) on a fixed canvas size.
class UiTemplate {
  final String id;
  final String name;
  final String category;
  final String description;
  final int w;
  final int h;
  final List<Node> nodes;
  UiTemplate(this.id, this.name, this.category, this.description, this.w, this.h, this.nodes);

  factory UiTemplate.fromJson(Map<String, dynamic> j) => UiTemplate(
        j['id'] as String,
        j['name'] as String,
        j['category'] as String,
        j['description'] as String? ?? '',
        (j['w'] as num).toInt(),
        (j['h'] as num).toInt(),
        ((j['nodes'] as List?) ?? const []).map((e) => Node.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      );

  /// Fresh copies of the layers (new ids) ready to be saved into a project.
  List<Node> instantiate() => nodes.map((n) => n.cloneWithNewIds()).toList();
}

/// A reusable piece of UI (button, card, popup...). Instances remember which component they came from.
class UiComponent {
  final String id;
  String name;
  String category;
  double w;
  double h;
  Node root;
  final bool builtin;
  UiComponent(this.id, this.name, this.category, this.w, this.h, this.root, this.builtin);

  factory UiComponent.fromJson(Map<String, dynamic> j, {required bool builtin}) {
    final root = Node.fromJson(Map<String, dynamic>.from(j['root'] as Map));
    final r = root.rect;
    return UiComponent(
      j['id'] as String,
      j['name'] as String,
      j['category'] as String? ?? 'My Components',
      (j['w'] as num?)?.toDouble() ?? r.width,
      (j['h'] as num?)?.toDouble() ?? r.height,
      root,
      builtin,
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'category': category, 'w': w, 'h': h, 'root': root.toJson()};

  double get aspect => h == 0 ? 1 : w / h;

  /// A new instance fitted into [target]. The root carries this component's id.
  Node instantiate(Rect target) {
    final src = root.clone();
    src.forEach((n) => n.id = newNodeId());
    final from = src.rect;
    final k = from.width == 0 ? 1.0 : target.width / from.width;
    src.scaleFrom(from, target);
    src.scaleStyle(k);
    src.componentId = id;
    return src;
  }
}

const String kMyComponents = 'My Components';

class KitLibrary extends ChangeNotifier {
  final List<UiTemplate> templates = [];
  final List<UiComponent> components = [];
  bool loaded = false;
  String? error;
  File? _userFile;

  List<String> get templateCategories {
    final seen = <String>[];
    for (final t in templates) {
      if (!seen.contains(t.category)) seen.add(t.category);
    }
    return seen;
  }

  List<String> get componentCategories {
    final seen = <String>[];
    for (final c in components) {
      if (!c.builtin) continue;
      if (!seen.contains(c.category)) seen.add(c.category);
    }
    return [...seen, if (components.any((c) => !c.builtin)) kMyComponents];
  }

  UiComponent? componentById(String id) {
    for (final c in components) {
      if (c.id == id) return c;
    }
    return null;
  }

  Future<void> load() async {
    try {
      final t = jsonDecode(await rootBundle.loadString('assets/templates/rigma-templates.json')) as Map<String, dynamic>;
      templates
        ..clear()
        ..addAll(((t['templates'] as List?) ?? const []).map((e) => UiTemplate.fromJson(Map<String, dynamic>.from(e as Map))));
      final c = jsonDecode(await rootBundle.loadString('assets/templates/rigma-components.json')) as Map<String, dynamic>;
      components
        ..clear()
        ..addAll(((c['components'] as List?) ?? const []).map((e) => UiComponent.fromJson(Map<String, dynamic>.from(e as Map), builtin: true)));
      final docs = await getApplicationDocumentsDirectory();
      _userFile = File('${docs.path}/components.json');
      if (await _userFile!.exists()) {
        try {
          final u = jsonDecode(await _userFile!.readAsString()) as Map<String, dynamic>;
          for (final e in (u['components'] as List?) ?? const []) {
            components.add(UiComponent.fromJson(Map<String, dynamic>.from(e as Map), builtin: false));
          }
        } catch (_) {
          // Ignore an unreadable user file rather than lose the built-ins.
        }
      }
      error = null;
    } catch (e) {
      error = 'Could not load templates: $e';
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> _saveUser() async {
    final f = _userFile;
    if (f == null) return;
    final user = components.where((c) => !c.builtin).map((c) => c.toJson()).toList();
    await f.writeAsString(jsonEncode({'format': 'rigma-kit', 'version': 1, 'components': user}), flush: true);
  }

  Node _rootFrom(String name, List<Node> nodes) {
    final copies = nodes.map((n) => n.clone()).toList();
    final Node root;
    if (copies.length == 1) {
      root = copies.first;
    } else {
      root = Node(type: NodeType.group, name: name, children: copies);
    }
    root.forEach((n) => n.componentId = null);
    return root;
  }

  /// Saves the given layers as a new reusable component.
  Future<UiComponent> saveComponent(String name, List<Node> nodes) async {
    final root = _rootFrom(name, nodes);
    final r = root.rect;
    final c = UiComponent('u${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${Random().nextInt(999)}', name, kMyComponents,
        r.width, r.height, root, false);
    components.add(c);
    notifyListeners();
    await _saveUser();
    return c;
  }

  /// Replaces the stored definition with the current state of an instance (your own components only).
  Future<void> updateComponent(String id, List<Node> nodes) async {
    final c = componentById(id);
    if (c == null || c.builtin) return;
    c.root = _rootFrom(c.name, nodes);
    final r = c.root.rect;
    c.w = r.width;
    c.h = r.height;
    notifyListeners();
    await _saveUser();
  }

  Future<void> deleteComponent(String id) async {
    components.removeWhere((c) => c.id == id && !c.builtin);
    notifyListeners();
    await _saveUser();
  }

  List<UiTemplate> searchTemplates(String q, String category) {
    final terms = q.toLowerCase().split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    return templates.where((t) {
      if (category != 'All' && t.category != category) return false;
      final hay = '${t.name} ${t.category} ${t.description}'.toLowerCase();
      return terms.every(hay.contains);
    }).toList();
  }

  List<UiComponent> searchComponents(String q, String category) {
    final terms = q.toLowerCase().split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    return components.where((c) {
      if (category == kMyComponents) {
        if (c.builtin) return false;
      } else if (category != 'All' && c.category != category) {
        return false;
      }
      final hay = '${c.name} ${c.category}'.toLowerCase();
      return terms.every(hay.contains);
    }).toList();
  }
}
