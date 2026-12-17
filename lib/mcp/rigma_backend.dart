import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import 'package:path_provider/path_provider.dart';

import '../assets/asset_library.dart';
import '../editor/node.dart';
import '../editor/scene_painter.dart';
import '../kits/kit_library.dart';
import '../models/project.dart';
import '../roblox/export_service.dart';
import '../roblox/exporter.dart';
import 'design_ops.dart';
import 'mcp_server.dart';
import 'mcp_service.dart';

Map<String, dynamic> _schema(Map<String, dynamic> props, [List<String> required = const []]) =>
    {'type': 'object', 'properties': props, if (required.isNotEmpty) 'required': required};

const Map<String, dynamic> _projectId = {
  'type': 'string',
  'description': 'Project id from list_projects. Defaults to the project open in the editor, or the most recent project.',
};

final Map<String, dynamic> _styleProps = {
  'name': {'type': 'string'},
  'x': {'type': 'number', 'description': 'Left edge in canvas pixels'},
  'y': {'type': 'number', 'description': 'Top edge in canvas pixels'},
  'width': {'type': 'number'},
  'height': {'type': 'number'},
  'rotation': {'type': 'number', 'description': 'Degrees (not for frames/groups)'},
  'opacity': {'type': 'number', 'description': '0 to 1'},
  'hidden': {'type': 'boolean'},
  'locked': {'type': 'boolean'},
  'fill': {'type': 'string', 'description': 'Color "#RRGGBB" or "#RRGGBBAA"'},
  'fill_end': {'type': 'string', 'description': 'Second gradient color (turns the fill into a gradient)'},
  'gradient_angle': {'type': 'number', 'description': 'Degrees, 90 = top to bottom'},
  'stroke': {'type': 'string', 'description': 'Border color'},
  'stroke_width': {'type': 'number'},
  'radius': {'type': 'number', 'description': 'Corner radius'},
  'shadow_blur': {'type': 'number'},
  'shadow_y': {'type': 'number'},
  'text': {'type': 'string'},
  'font_size': {'type': 'number'},
  'font': {'type': 'string', 'enum': ['pixel', 'sans', 'serif', 'mono']},
  'text_align': {'type': 'string', 'enum': ['left', 'center', 'right']},
  'text_color': {'type': 'string'},
  'padding': {'type': 'number'},
};

class RigmaBackend implements McpBackend {
  final McpService svc;
  RigmaBackend(this.svc);

  @override
  late final List<McpTool> tools = [
    McpTool('list_projects', 'List the projects on the device.', 'read', _schema({})),
    McpTool('get_design', 'Read a project: canvas size and the full layer tree (ids, types, names, geometry, colors, text).', 'read',
        _schema({'project_id': _projectId})),
    McpTool('create_project', 'Create an empty project.', 'edit', _schema({
      'name': {'type': 'string'},
      'width': {'type': 'integer', 'description': 'Default 1920'},
      'height': {'type': 'integer', 'description': 'Default 1080'},
    }, ['name'])),
    McpTool('add_element', 'Add a layer. type: frame, rect, ellipse, text, button or shape. Optional parent_id puts it inside a frame or group.', 'edit', _schema({
      'project_id': _projectId,
      'type': {'type': 'string', 'enum': ['frame', 'rect', 'ellipse', 'text', 'button', 'shape', 'polygon']},
      'parent_id': {'type': 'string'},
      'sides': {'type': 'integer', 'description': 'Points of a shape/polygon (3-16)'},
      ..._styleProps,
    }, ['type'])),
    McpTool('update_element', 'Change properties of a layer by id.', 'edit', _schema({
      'project_id': _projectId,
      'id': {'type': 'string'},
      'properties': {'type': 'object', 'properties': _styleProps},
    }, ['id', 'properties'])),
    McpTool('delete_element', 'Delete a layer (and its children).', 'edit', _schema({'project_id': _projectId, 'id': {'type': 'string'}}, ['id'])),
    McpTool('move_layer', 'Change stacking order.', 'edit', _schema({
      'project_id': _projectId,
      'id': {'type': 'string'},
      'action': {'type': 'string', 'enum': ['forward', 'backward', 'front', 'back']},
    }, ['id', 'action'])),
    McpTool('group_elements', 'Group two or more sibling layers.', 'edit', _schema({
      'project_id': _projectId,
      'ids': {'type': 'array', 'items': {'type': 'string'}},
      'name': {'type': 'string'},
    }, ['ids'])),
    McpTool('ungroup_element', 'Ungroup a group.', 'edit', _schema({'project_id': _projectId, 'id': {'type': 'string'}}, ['id'])),
    McpTool('search_assets', 'Search the built-in and installed game assets (coins, gems, swords, buttons, HUD bars...).', 'read', _schema({
      'query': {'type': 'string'},
      'limit': {'type': 'integer'},
    })),
    McpTool('add_asset', 'Insert an asset as editable layers. x,y are the top-left corner (centered if omitted); size is the larger side in pixels.', 'edit', _schema({
      'project_id': _projectId,
      'asset_id': {'type': 'string', 'description': 'From search_assets'},
      'x': {'type': 'number'},
      'y': {'type': 'number'},
      'size': {'type': 'number'},
    }, ['asset_id'])),
    McpTool('list_templates', 'List the ready-made UI templates (shop, inventory, RPG HUD...).', 'read', _schema({})),
    McpTool('create_project_from_template', 'Create a new project from a template.', 'edit', _schema({
      'template_id': {'type': 'string'},
      'name': {'type': 'string'},
    }, ['template_id'])),
    McpTool('list_components', 'List reusable components (buttons, cards, popups...), including the user\'s own.', 'read', _schema({})),
    McpTool('add_component', 'Insert a component instance. x,y are the top-left corner (centered if omitted).', 'edit', _schema({
      'project_id': _projectId,
      'component_id': {'type': 'string'},
      'x': {'type': 'number'},
      'y': {'type': 'number'},
      'width': {'type': 'number'},
    }, ['component_id'])),
    McpTool('export_roblox', 'Export a project for Roblox Studio (.rbxm model or .rbxl place) and a zip with images. Files are saved on the device; the .rbxm is also returned base64-encoded when small.', 'export',
        _schema({
          'project_id': _projectId,
          'format': {'type': 'string', 'enum': ['rbxm', 'rbxl']},
          'layout': {'type': 'string', 'enum': ['scale', 'offset']},
        })),
  ];

  // ------------------------------------------------------------------ helpers

  RigmaProject _project(Map<String, dynamic> a) {
    final id = a['project_id'];
    if (id != null) {
      final p = svc.store.byId('$id');
      if (p == null) throw ArgumentError('No project with id "$id". Use list_projects.');
      return p;
    }
    final live = svc.activeEditor;
    if (live != null) return live.project;
    if (svc.store.projects.isEmpty) throw StateError('There are no projects yet. Use create_project or create_project_from_template.');
    return svc.store.projects.first;
  }

  List<Node> _nodesOf(RigmaProject p) {
    final live = svc.activeEditor;
    if (live != null && live.project.id == p.id) return live.nodes;
    final els = p.document['elements'];
    if (els is! List) return [];
    return els.map((e) => Node.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  Map<String, dynamic> _projectInfo(RigmaProject p) =>
      {'id': p.id, 'name': p.name, 'width': p.width, 'height': p.height, 'updated': p.updatedAt.toIso8601String()};

  /// Runs an edit on the live editor (so the user sees it) or on the saved project.
  Future<R> _edit<R>(Map<String, dynamic> args, R Function(DesignOps ops, RigmaProject p) fn) async {
    final p = _project(args);
    final live = svc.activeEditor;
    if (live != null && live.project.id == p.id) {
      late R out;
      live.commit(() => out = fn(DesignOps(live.nodes, p.width, p.height), p));
      live.pruneSelection();
      return out;
    }
    final nodes = _nodesOf(p);
    final out = fn(DesignOps(nodes, p.width, p.height), p);
    Uint8List? thumb;
    try {
      thumb = await renderThumbPng(nodes, p.width, p.height);
    } catch (_) {
      thumb = null;
    }
    await svc.store.saveDocument(p.id, {'elements': nodes.map((n) => n.toJson()).toList(), 'schema': 1}, thumb);
    return out;
  }

  Map<String, dynamic> _withoutProject(Map<String, dynamic> a) => Map<String, dynamic>.of(a)..remove('project_id');

  // ------------------------------------------------------------------ tools

  @override
  Future<Object?> call(String tool, Map<String, dynamic> a) async {
    switch (tool) {
      case 'list_projects':
        return {'projects': svc.store.projects.map(_projectInfo).toList(), 'open_in_editor': svc.activeEditor?.project.id};
      case 'get_design':
        final p = _project(a);
        final ops = DesignOps(_nodesOf(p), p.width, p.height);
        return {'project': _projectInfo(p), 'layers': ops.tree()};
      case 'create_project':
        final name = a['name'];
        if (name is! String || name.trim().isEmpty) throw ArgumentError('"name" is required.');
        final w = (a['width'] as num?)?.toInt() ?? 1920, h = (a['height'] as num?)?.toInt() ?? 1080;
        if (w < 16 || h < 16 || w > 8192 || h > 8192) throw ArgumentError('width and height must be between 16 and 8192.');
        final p = await svc.store.create(name: name.trim(), width: w, height: h);
        return _projectInfo(p);
      case 'add_element':
        final args = _withoutProject(a);
        return _edit(a, (ops, p) => ops.describe(ops.add(args)));
      case 'update_element':
        final id = a['id'], props = a['properties'];
        if (id is! String || props is! Map) throw ArgumentError('"id" and "properties" are required.');
        return _edit(a, (ops, p) => ops.describe(ops.update(id, Map<String, dynamic>.from(props))));
      case 'delete_element':
        final id = a['id'];
        if (id is! String) throw ArgumentError('"id" is required.');
        return _edit(a, (ops, p) {
          ops.delete(id);
          return {'deleted': id};
        });
      case 'move_layer':
        final id = a['id'], action = a['action'];
        if (id is! String || action is! String) throw ArgumentError('"id" and "action" are required.');
        return _edit(a, (ops, p) {
          ops.moveLayer(id, action);
          return {'moved': id, 'action': action};
        });
      case 'group_elements':
        final ids = a['ids'];
        if (ids is! List) throw ArgumentError('"ids" must be a list of layer ids.');
        return _edit(a, (ops, p) => ops.describe(ops.group(ids.map((e) => '$e').toList(), a['name'] as String?)));
      case 'ungroup_element':
        final id = a['id'];
        if (id is! String) throw ArgumentError('"id" is required.');
        return _edit(a, (ops, p) {
          ops.ungroup(id);
          return {'ungrouped': id};
        });
      case 'search_assets':
        final limit = ((a['limit'] as num?)?.toInt() ?? 20).clamp(1, 100);
        final found = svc.library.search('${a['query'] ?? ''}', 'All').take(limit);
        return {
          'assets': found.map((x) => {'asset_id': x.key, 'name': x.name, 'category': x.category, 'tags': x.tags}).toList(),
        };
      case 'add_asset':
        return _addAsset(a);
      case 'list_templates':
        return {
          'templates': svc.kits.templates
              .map((t) => {'template_id': t.id, 'name': t.name, 'category': t.category, 'width': t.w, 'height': t.h, 'description': t.description})
              .toList(),
        };
      case 'create_project_from_template':
        return _fromTemplate(a);
      case 'list_components':
        return {
          'components': svc.kits.components
              .map((c) => {'component_id': c.id, 'name': c.name, 'category': c.category, 'width': c.w.round(), 'height': c.h.round(), 'builtin': c.builtin})
              .toList(),
        };
      case 'add_component':
        return _addComponent(a);
      case 'export_roblox':
        return _export(a);
    }
    throw ArgumentError('Unknown tool "$tool".');
  }

  Rect _placement(RigmaProject p, Map<String, dynamic> a, double aspect, double? sizeOrWidth, {required bool sizeIsWidth}) {
    final base = sizeOrWidth ?? min(p.width, p.height) * 0.25;
    final double w;
    if (sizeIsWidth) {
      w = base;
    } else {
      w = aspect >= 1 ? base : base * aspect;
    }
    final h = w / aspect;
    final x = (a['x'] as num?)?.toDouble(), y = (a['y'] as num?)?.toDouble();
    if (x != null && y != null) return Rect.fromLTWH(x, y, w, h);
    return Rect.fromCenter(center: Offset(p.width / 2, p.height / 2), width: w, height: h);
  }

  Future<Object?> _addAsset(Map<String, dynamic> a) async {
    final p = _project(a);
    final key = a['asset_id'];
    if (key is! String) throw ArgumentError('"asset_id" is required (see search_assets).');
    Asset? asset = svc.library.byKey(key);
    if (asset == null) {
      for (final x in svc.library.allAssets) {
        if (x.id == key) asset = x;
      }
    }
    if (asset == null) throw ArgumentError('Unknown asset "$key". Use search_assets.');
    final node = await svc.library.nodeFor(asset, (aspect) => _placement(p, a, aspect, (a['size'] as num?)?.toDouble(), sizeIsWidth: false));
    svc.library.markUsed(asset.key);
    return _edit(a, (ops, project) {
      ops.nodes.add(node);
      return ops.describe(node);
    });
  }

  Future<Object?> _addComponent(Map<String, dynamic> a) async {
    final p = _project(a);
    final id = a['component_id'];
    final comp = id is String ? svc.kits.componentById(id) : null;
    if (comp == null) throw ArgumentError('Unknown component "$id". Use list_components.');
    final node = comp.instantiate(_placement(p, a, comp.aspect, (a['width'] as num?)?.toDouble() ?? comp.w, sizeIsWidth: true));
    return _edit(a, (ops, project) {
      ops.nodes.add(node);
      return ops.describe(node);
    });
  }

  Future<Object?> _fromTemplate(Map<String, dynamic> a) async {
    final id = a['template_id'];
    UiTemplate? t;
    for (final x in svc.kits.templates) {
      if (x.id == id) t = x;
    }
    if (t == null) throw ArgumentError('Unknown template "$id". Use list_templates.');
    final name = (a['name'] as String?)?.trim();
    final p = await svc.store.create(name: (name == null || name.isEmpty) ? t.name : name, width: t.w, height: t.h);
    final nodes = t.instantiate();
    Uint8List? thumb;
    try {
      thumb = await renderThumbPng(nodes, t.w, t.h);
    } catch (_) {
      thumb = null;
    }
    await svc.store.saveDocument(p.id, {'elements': nodes.map((n) => n.toJson()).toList(), 'schema': 1}, thumb);
    return _projectInfo(p);
  }

  Future<Object?> _export(Map<String, dynamic> a) async {
    final p = _project(a);
    final nodes = _nodesOf(p).map((n) => n.clone()).toList();
    final layout = a['layout'] == 'offset'
        ? ExportLayout.offset
        : (a['layout'] == 'scale' ? ExportLayout.scale : svc.settings.exportLayout);
    final place = a['format'] == 'rbxl';
    final pkg = await buildExportPackage(
      projectName: p.name,
      width: p.width,
      height: p.height,
      nodes: nodes,
      layout: layout,
      place: place,
      imageDir: svc.store.imagesDirPath,
    );
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/exports');
    await dir.create(recursive: true);
    final modelFile = File('${dir.path}/${pkg.modelFileName}');
    await modelFile.writeAsBytes(pkg.modelBytes, flush: true);
    final zipFile = File('${dir.path}/${pkg.zipFileName}');
    await zipFile.writeAsBytes(pkg.zipBytes, flush: true);
    return {
      'model_file': modelFile.path,
      'package_zip': zipFile.path,
      'instances': pkg.report.instanceCount,
      'images_to_upload': pkg.report.images.length,
      'warnings': pkg.report.warnings,
      'report': pkg.reportText,
      if (pkg.modelBytes.length <= 400 * 1024) 'model_base64': base64Encode(pkg.modelBytes),
    };
  }
}
