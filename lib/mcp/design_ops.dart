import 'dart:math';
import 'dart:ui' show Rect;

import '../editor/node.dart';

/// Parses "#RGB", "#RGBA", "#RRGGBB", "#RRGGBBAA" (CSS order), a few color names, or an ARGB integer.
int parseColor(Object? v) {
  if (v is int) return v;
  if (v is String) {
    final s = v.trim().toLowerCase();
    const named = {
      'white': 0xFFFFFFFF, 'black': 0xFF000000, 'red': 0xFFFF3B30, 'green': 0xFF34C759, 'blue': 0xFF2583FF,
      'yellow': 0xFFFFD60A, 'orange': 0xFFFF9F0A, 'purple': 0xFFAF52DE, 'pink': 0xFFFF2D55, 'gray': 0xFF8E8E93,
      'grey': 0xFF8E8E93, 'transparent': 0x00000000, 'cyan': 0xFF40B4FF,
    };
    if (named.containsKey(s)) return named[s]!;
    if (s.startsWith('#')) {
      var h = s.substring(1);
      if (h.length == 3 || h.length == 4) h = h.split('').map((c) => '$c$c').join();
      if (h.length == 6) h = '${h}ff';
      if (h.length == 8) {
        final r = int.tryParse(h.substring(0, 2), radix: 16);
        final g = int.tryParse(h.substring(2, 4), radix: 16);
        final b = int.tryParse(h.substring(4, 6), radix: 16);
        final a = int.tryParse(h.substring(6, 8), radix: 16);
        if (r != null && g != null && b != null && a != null) return (a << 24) | (r << 16) | (g << 8) | b;
      }
    }
  }
  throw ArgumentError('Invalid color "$v". Use "#RRGGBB" or "#RRGGBBAA".');
}

String colorToHex(int argb) {
  final a = (argb >> 24) & 255;
  final rgb = (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
  return a == 255 ? '#$rgb' : '#$rgb${a.toRadixString(16).padLeft(2, '0').toUpperCase()}';
}

double _num(Object? v, String key) {
  if (v is num) return v.toDouble();
  if (v is String && double.tryParse(v) != null) return double.parse(v);
  throw ArgumentError('"$key" must be a number.');
}

bool _bool(Object? v, String key) {
  if (v is bool) return v;
  throw ArgumentError('"$key" must be true or false.');
}

const Set<String> kElementTypes = {'frame', 'rect', 'rectangle', 'ellipse', 'circle', 'text', 'button', 'shape', 'star', 'polygon', 'group'};

const List<String> kStyleProperties = [
  'name', 'x', 'y', 'width', 'height', 'rotation', 'opacity', 'hidden', 'locked', 'fill', 'fill_visible', 'fill_end',
  'gradient_angle', 'stroke', 'stroke_width', 'radius', 'shadow_blur', 'shadow_x', 'shadow_y', 'shadow_color', 'blur',
  'text', 'font_size', 'font', 'text_align', 'text_color', 'padding', 'sides', 'star',
];

/// Edits a design (a list of root layers) by id. Pure logic, used by MCP tools.
class DesignOps {
  final List<Node> nodes;
  final int canvasW;
  final int canvasH;
  DesignOps(this.nodes, this.canvasW, this.canvasH);

  Node? find(String id, [List<Node>? list]) {
    for (final n in list ?? nodes) {
      if (n.id == id) return n;
      final c = find(id, n.children);
      if (c != null) return c;
    }
    return null;
  }

  List<Node>? parentList(String id, [List<Node>? list]) {
    final l = list ?? nodes;
    for (final n in l) {
      if (n.id == id) return l;
      final c = parentList(id, n.children);
      if (c != null) return c;
    }
    return null;
  }

  Node require(String id) {
    final n = find(id);
    if (n == null) throw ArgumentError('No layer with id "$id".');
    return n;
  }

  NodeType _type(String t) {
    switch (t.toLowerCase()) {
      case 'frame':
        return NodeType.frame;
      case 'rect':
      case 'rectangle':
        return NodeType.rect;
      case 'ellipse':
      case 'circle':
        return NodeType.ellipse;
      case 'text':
        return NodeType.text;
      case 'button':
        return NodeType.button;
      case 'shape':
      case 'star':
      case 'polygon':
        return NodeType.shape;
    }
    throw ArgumentError('Unknown element type "$t". Use frame, rect, ellipse, text, button or shape.');
  }

  String _autoName(NodeType t) {
    var count = 0;
    for (final n in nodes) {
      n.forEach((x) {
        if (x.type == t) count++;
      });
    }
    return '${defaultNameFor(t)} ${count + 1}';
  }

  /// Creates and inserts a layer. [args] holds "type", geometry, optional "parent_id" and style properties.
  Node add(Map<String, dynamic> args) {
    final typeName = args['type'];
    if (typeName is! String) throw ArgumentError('"type" is required.');
    final type = _type(typeName);
    final defaults = {
      NodeType.frame: const [360.0, 240.0],
      NodeType.rect: const [160.0, 120.0],
      NodeType.ellipse: const [140.0, 140.0],
      NodeType.text: const [220.0, 56.0],
      NodeType.button: const [220.0, 64.0],
      NodeType.shape: const [140.0, 140.0],
    }[type]!;
    final w = args.containsKey('width') ? _num(args['width'], 'width') : defaults[0];
    final h = args.containsKey('height') ? _num(args['height'], 'height') : defaults[1];
    if (w <= 0 || h <= 0) throw ArgumentError('width and height must be greater than 0.');
    final x = args.containsKey('x') ? _num(args['x'], 'x') : (canvasW - w) / 2;
    final y = args.containsKey('y') ? _num(args['y'], 'y') : (canvasH - h) / 2;
    final n = Node.create(type, Rect.fromLTWH(x, y, w, h), name: _autoName(type));
    if (typeName.toLowerCase() == 'polygon') n.star = false;
    final props = Map<String, dynamic>.of(args)
      ..remove('type')
      ..remove('parent_id')
      ..remove('x')
      ..remove('y')
      ..remove('width')
      ..remove('height');
    applyProperties(n, props);
    final parentId = args['parent_id'];
    if (parentId != null) {
      final parent = require(parentId as String);
      if (!parent.isContainer) throw ArgumentError('"parent_id" must be a frame or group.');
      parent.children.add(n);
    } else {
      nodes.add(n);
    }
    return n;
  }

  /// Applies style/geometry properties. Throws [ArgumentError] for unknown or invalid values.
  void applyProperties(Node n, Map<String, dynamic> p) {
    for (final key in p.keys) {
      if (!kStyleProperties.contains(key)) {
        throw ArgumentError('Unknown property "$key". Allowed: ${kStyleProperties.join(', ')}.');
      }
    }
    if (p.containsKey('x') || p.containsKey('y') || p.containsKey('width') || p.containsKey('height')) {
      final r = n.rect;
      final nr = Rect.fromLTWH(
        p.containsKey('x') ? _num(p['x'], 'x') : r.left,
        p.containsKey('y') ? _num(p['y'], 'y') : r.top,
        max(1.0, p.containsKey('width') ? _num(p['width'], 'width') : r.width),
        max(1.0, p.containsKey('height') ? _num(p['height'], 'height') : r.height),
      );
      if (n.isContainer) {
        n.scaleFrom(r, nr);
      } else {
        n.x = nr.left;
        n.y = nr.top;
        n.w = nr.width;
        n.h = nr.height;
      }
    }
    p.forEach((k, v) {
      switch (k) {
        case 'name':
          if (v is! String || v.trim().isEmpty) throw ArgumentError('"name" must be a non-empty string.');
          n.name = v.trim();
          break;
        case 'rotation':
          if (!n.isContainer) n.rotation = _num(v, k);
          break;
        case 'opacity':
          n.opacity = _num(v, k).clamp(0.0, 1.0).toDouble();
          break;
        case 'hidden':
          n.hidden = _bool(v, k);
          break;
        case 'locked':
          n.locked = _bool(v, k);
          break;
        case 'fill':
          n.fill = parseColor(v);
          n.hasFill = (n.fill >>> 24) > 0;
          break;
        case 'fill_visible':
          n.hasFill = _bool(v, k);
          break;
        case 'fill_end':
          n.fill2 = parseColor(v);
          n.gradient = true;
          break;
        case 'gradient_angle':
          n.gradAngle = _num(v, k);
          break;
        case 'stroke':
          n.strokeColor = parseColor(v);
          if (n.strokeWidth <= 0) n.strokeWidth = 2;
          break;
        case 'stroke_width':
          n.strokeWidth = max(0.0, _num(v, k));
          break;
        case 'radius':
          n.radius = max(0.0, _num(v, k));
          break;
        case 'shadow_blur':
          n.shadowBlur = max(0.0, _num(v, k));
          break;
        case 'shadow_x':
          n.shadowX = _num(v, k);
          break;
        case 'shadow_y':
          n.shadowY = _num(v, k);
          break;
        case 'shadow_color':
          n.shadowColor = parseColor(v);
          break;
        case 'blur':
          n.blur = max(0.0, _num(v, k));
          break;
        case 'text':
          n.text = '$v';
          break;
        case 'font_size':
          n.fontSize = _num(v, k).clamp(4.0, 600.0).toDouble();
          break;
        case 'font':
          if (v is! String || !const ['pixel', 'sans', 'serif', 'mono'].contains(v)) {
            throw ArgumentError('"font" must be pixel, sans, serif or mono.');
          }
          n.fontFamily = v;
          break;
        case 'text_align':
          const aligns = {'left': 0, 'center': 1, 'right': 2};
          if (!aligns.containsKey(v)) throw ArgumentError('"text_align" must be left, center or right.');
          n.textAlign = aligns[v]!;
          break;
        case 'text_color':
          n.textColor = parseColor(v);
          break;
        case 'padding':
          n.padding = max(0.0, _num(v, k));
          break;
        case 'sides':
          n.sides = _num(v, k).round().clamp(3, 16);
          break;
        case 'star':
          n.star = _bool(v, k);
          break;
      }
    });
  }

  Node update(String id, Map<String, dynamic> props) {
    final n = require(id);
    applyProperties(n, props);
    return n;
  }

  void delete(String id) {
    require(id);
    parentList(id)!.removeWhere((x) => x.id == id);
  }

  void moveLayer(String id, String action) {
    final n = require(id);
    final list = parentList(id)!;
    final i = list.indexOf(n);
    list.removeAt(i);
    switch (action) {
      case 'forward':
        list.insert(min(list.length, i + 1), n);
        break;
      case 'backward':
        list.insert(max(0, i - 1), n);
        break;
      case 'front':
        list.add(n);
        break;
      case 'back':
        list.insert(0, n);
        break;
      default:
        list.insert(i, n);
        throw ArgumentError('"action" must be forward, backward, front or back.');
    }
  }

  Node group(List<String> ids, String? name) {
    if (ids.length < 2) throw ArgumentError('Provide at least two layer ids to group.');
    final found = ids.map(require).toList();
    final list = parentList(found.first.id)!;
    if (!found.every(list.contains)) throw ArgumentError('All layers must share the same parent.');
    final indices = found.map((n) => list.indexOf(n)).toList()..sort();
    final ordered = indices.map((i) => list[i]).toList();
    for (final n in ordered) {
      list.remove(n);
    }
    final g = Node(type: NodeType.group, name: name ?? _autoName(NodeType.group), children: ordered);
    list.insert(min(indices.first, list.length), g);
    return g;
  }

  void ungroup(String id) {
    final g = require(id);
    if (g.type != NodeType.group) throw ArgumentError('"$id" is not a group.');
    final list = parentList(id)!;
    final i = list.indexOf(g);
    list.removeAt(i);
    list.insertAll(i, g.children);
  }

  Map<String, dynamic> describe(Node n, {bool deep = true}) {
    final r = n.rect;
    final m = <String, dynamic>{
      'id': n.id,
      'type': n.type.name,
      'name': n.name,
      'x': _r(r.left),
      'y': _r(r.top),
      'width': _r(r.width),
      'height': _r(r.height),
    };
    if (n.rotation != 0) m['rotation'] = n.rotation;
    if (n.opacity < 1) m['opacity'] = n.opacity;
    if (n.hidden) m['hidden'] = true;
    if (n.locked) m['locked'] = true;
    if (n.hasFill && n.type != NodeType.group && n.type != NodeType.image) m['fill'] = colorToHex(n.fill);
    if (n.strokeWidth > 0) m['stroke'] = colorToHex(n.strokeColor);
    if (n.type == NodeType.text || n.type == NodeType.button) m['text'] = n.text;
    if (n.componentId != null) m['component'] = n.componentId;
    if (deep && n.children.isNotEmpty) m['children'] = n.children.map((c) => describe(c)).toList();
    return m;
  }

  double _r(double v) => (v * 100).round() / 100;

  List<Map<String, dynamic>> tree() => nodes.map((n) => describe(n)).toList();
}
