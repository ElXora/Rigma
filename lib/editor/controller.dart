import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../kits/kit_library.dart';
import '../models/project.dart';
import 'node.dart';

enum Tool { select, frame, rect, ellipse, text, button, image, shape, draw }

enum _Mode { none, move, resize, rotate, marquee, create, draw, pinch }

enum HandleKind { corner, rotate }

class Handle {
  final HandleKind kind;
  final double sx, sy; // corner signs (-1 / 1)
  const Handle(this.kind, [this.sx = 0, this.sy = 0]);
}

class SelBox {
  final Rect rect;
  final double rot; // degrees
  final bool single;
  final bool canTransform;
  final bool canRotate;
  const SelBox(this.rect, this.rot, this.single, this.canTransform, this.canRotate);
}

class Guide {
  final bool vertical;
  final double pos;
  const Guide(this.vertical, this.pos);
}

Offset _rot(Offset v, double deg) {
  final a = deg * pi / 180;
  return Offset(v.dx * cos(a) - v.dy * sin(a), v.dx * sin(a) + v.dy * cos(a));
}

class EditorController extends ChangeNotifier {
  final RigmaProject project;
  final String imageDir;
  EditorController({
    required this.project,
    required this.imageDir,
    bool snap = true,
    bool grid = true,
    bool guides = true,
  }) {
    snapGrid = snap;
    showGrid = grid;
    showGuides = guides;
    final els = project.document['elements'];
    if (els is List) {
      nodes = els.map((e) => Node.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    }
  }

  List<Node> nodes = [];
  Set<String> selection = {};
  Tool tool = Tool.select;
  bool multi = false;
  bool snapGrid = true;
  bool showGrid = true;
  bool showGuides = true;
  double gridSize = 10;

  // Viewport: screen = world * scale + offset
  double scale = 1;
  Offset offset = Offset.zero;
  Size viewport = Size.zero;

  int docRevision = 0;
  final List<String> _undo = [];
  final List<String> _redo = [];
  String? _lastKey;
  DateTime _lastEditAt = DateTime.fromMillisecondsSinceEpoch(0);

  List<String> _clipboard = [];
  int _pasteCount = 0;

  // Overlay state
  Rect? marquee;
  Rect? createRect;
  List<Offset> drawPoints = [];
  List<Guide> guides = [];

  // Images
  final Map<String, ui.Image> _images = {};
  final Set<String> _loading = {};

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  int get canvasW => project.width;
  int get canvasH => project.height;

  // ---------------------------------------------------------------- viewport

  Offset toWorld(Offset s) => (s - offset) / scale;
  Offset toScreen(Offset w) => w * scale + offset;

  void setViewport(Size s) {
    final first = viewport.isEmpty;
    viewport = s;
    if (first && !s.isEmpty) fitView(notify: false);
    notifyListeners();
  }

  /// Drops selected ids whose layers no longer exist (after edits made from outside the canvas).
  void pruneSelection() {
    final ids = <String>{};
    for (final n in nodes) {
      n.forEach((x) => ids.add(x.id));
    }
    selection = selection.where(ids.contains).toSet();
    notifyListeners();
  }

  /// Public repaint trigger (for example after images finish loading).
  void refresh() => notifyListeners();

  void fitView({bool notify = true}) {
    if (viewport.isEmpty) return;
    const m = 36.0;
    final s = min((viewport.width - m * 2) / canvasW, (viewport.height - m * 2) / canvasH).clamp(0.02, 4.0).toDouble();
    scale = s;
    offset = Offset((viewport.width - canvasW * s) / 2, (viewport.height - canvasH * s) / 2);
    if (notify) notifyListeners();
  }

  void zoomTo(double newScale) {
    final mid = Offset(viewport.width / 2, viewport.height / 2);
    final w = toWorld(mid);
    scale = newScale.clamp(0.02, 24.0).toDouble();
    offset = mid - w * scale;
    notifyListeners();
  }

  // ---------------------------------------------------------------- images

  ui.Image? imageFor(String file) {
    final img = _images[file];
    if (img == null && !_loading.contains(file)) {
      _loading.add(file);
      _load(file);
    }
    return img;
  }

  Future<void> _load(String file) async {
    try {
      final bytes = await File('$imageDir/$file').readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      _images[file] = frame.image;
      notifyListeners();
    } catch (_) {
      // Missing or unreadable image: keep the placeholder.
    }
  }

  Future<void> preloadAll() async {
    final files = <String>{};
    for (final n in nodes) {
      n.forEach((x) {
        if (x.imageFile != null) files.add(x.imageFile!);
      });
    }
    for (final f in files) {
      if (_images.containsKey(f)) continue;
      try {
        final bytes = await File('$imageDir/$f').readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes);
        _images[f] = (await codec.getNextFrame()).image;
      } catch (_) {}
    }
  }

  Future<String?> addImageNode(String storedFile) async {
    try {
      final bytes = await File('$imageDir/$storedFile').readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final img = (await codec.getNextFrame()).image;
      _images[storedFile] = img;
      final maxSide = min(canvasW, canvasH) * 0.5;
      final k = min(1.0, maxSide / max(img.width, img.height));
      final w = max(16.0, img.width * k), h = max(16.0, img.height * k);
      final center = toWorld(Offset(viewport.width / 2, viewport.height / 2));
      final cx = center.dx.clamp(0, canvasW.toDouble()).toDouble();
      final cy = center.dy.clamp(0, canvasH.toDouble()).toDouble();
      final n = Node.create(NodeType.image, Rect.fromCenter(center: Offset(cx, cy), width: w, height: h));
      n.imageFile = storedFile;
      n.name = _nameFor(NodeType.image);
      commit(() {
        _insertAt(null, n);
        selection = {n.id};
      });
      tool = Tool.select;
      notifyListeners();
      return null;
    } catch (e) {
      return 'Could not read that image: $e';
    }
  }

  // ---------------------------------------------------------------- history

  String _snap() => jsonEncode(nodes.map((n) => n.toJson()).toList());

  void _restore(String s) {
    nodes = (jsonDecode(s) as List).map((e) => Node.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    final ids = <String>{};
    for (final n in nodes) {
      n.forEach((x) => ids.add(x.id));
    }
    selection = selection.where(ids.contains).toSet();
  }

  void _pushUndo(String snap) {
    _undo.add(snap);
    if (_undo.length > 100) _undo.removeAt(0);
    _redo.clear();
  }

  void _changed() {
    docRevision++;
    notifyListeners();
  }

  void commit(void Function() fn) {
    final s = _snap();
    fn();
    _pushUndo(s);
    _lastKey = null;
    _changed();
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(_snap());
    _restore(_undo.removeLast());
    _lastKey = null;
    _changed();
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(_snap());
    _restore(_redo.removeLast());
    _lastKey = null;
    _changed();
  }

  // ---------------------------------------------------------------- tree helpers

  Node? find(String id, [List<Node>? list]) {
    for (final n in list ?? nodes) {
      if (n.id == id) return n;
      final c = find(id, n.children);
      if (c != null) return c;
    }
    return null;
  }

  /// The list that contains [id], or null.
  List<Node>? parentList(String id, [List<Node>? list]) {
    final l = list ?? nodes;
    for (final n in l) {
      if (n.id == id) return l;
      final c = parentList(id, n.children);
      if (c != null) return c;
    }
    return null;
  }

  List<Node> get selectedNodes {
    final res = <Node>[];
    void walk(List<Node> l) {
      for (final n in l) {
        if (selection.contains(n.id)) res.add(n);
        walk(n.children);
      }
    }

    walk(nodes);
    return res;
  }

  Node? get primary {
    final s = selectedNodes;
    return s.isEmpty ? null : s.first;
  }

  /// Selected nodes without those whose ancestor is also selected (z-order, bottom first).
  List<Node> topSelected() {
    final res = <Node>[];
    void walk(List<Node> l, bool under) {
      for (final n in l) {
        final sel = selection.contains(n.id);
        if (sel && !under) res.add(n);
        walk(n.children, under || sel);
      }
    }

    walk(nodes, false);
    return res;
  }

  String _nameFor(NodeType t) {
    var count = 0;
    for (final n in nodes) {
      n.forEach((x) {
        if (x.type == t) count++;
      });
    }
    return '${defaultNameFor(t)} ${count + 1}';
  }

  void _insertAt(Node? container, Node n, {int? index}) {
    final list = container == null ? nodes : container.children;
    if (index == null || index > list.length) {
      list.add(n);
    } else {
      list.insert(index, n);
    }
  }

  Node? _frameAt(Offset p, [List<Node>? list]) {
    final l = list ?? nodes;
    for (var i = l.length - 1; i >= 0; i--) {
      final n = l[i];
      if (n.hidden || n.locked) continue;
      if (n.type == NodeType.frame || n.type == NodeType.group) {
        final deeper = _frameAt(p, n.children);
        if (deeper != null) return deeper;
        if (n.type == NodeType.frame && n.rect.contains(p)) return n;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------- selection

  void selectOnly(String id) {
    selection = {id};
    _lastKey = null;
    notifyListeners();
  }

  void toggleSelect(String id) {
    selection = Set.of(selection);
    if (!selection.remove(id)) selection.add(id);
    _lastKey = null;
    notifyListeners();
  }

  void clearSelection() {
    if (selection.isEmpty) return;
    selection = {};
    _lastKey = null;
    notifyListeners();
  }

  void selectAll() {
    selection = nodes.where((n) => !n.locked && !n.hidden).map((n) => n.id).toSet();
    notifyListeners();
  }

  void setTool(Tool t) {
    tool = t;
    notifyListeners();
  }

  void toggleMulti() {
    multi = !multi;
    notifyListeners();
  }

  void setFlags({bool? snap, bool? grid, bool? guide}) {
    if (snap != null) snapGrid = snap;
    if (grid != null) showGrid = grid;
    if (guide != null) showGuides = guide;
    notifyListeners();
  }

  // ---------------------------------------------------------------- hit testing

  bool _inside(Node n, Offset p, double tol) {
    final r = n.rect;
    final c = r.center;
    final l = _rot(p - c, -n.rotation);
    return l.dx.abs() <= n.w / 2 + tol && l.dy.abs() <= n.h / 2 + tol;
  }

  Node? _hit(List<Node> list, Offset p, double tol) {
    for (var i = list.length - 1; i >= 0; i--) {
      final n = list[i];
      if (n.hidden || n.locked) continue;
      if (n.isContainer) {
        final c = _hit(n.children, p, tol);
        if (c != null) return n.type == NodeType.group ? n : c;
      }
      if (n.type == NodeType.group) continue;
      if (_inside(n, p, tol)) return n;
    }
    return null;
  }

  SelBox? get selBox {
    final tops = topSelected();
    if (tops.isEmpty) return null;
    if (tops.length == 1) {
      final n = tops.first;
      final isLeaf = !n.isContainer;
      return SelBox(n.rect, isLeaf ? n.rotation : 0, true, !n.locked, isLeaf && !n.locked);
    }
    var u = tops.first.rect;
    for (final n in tops.skip(1)) {
      u = u.expandToInclude(n.rect);
    }
    return SelBox(u, 0, false, tops.every((n) => !n.locked), false);
  }

  Offset _cornerWorld(SelBox b, double sx, double sy) =>
      b.rect.center + _rot(Offset(sx * b.rect.width / 2, sy * b.rect.height / 2), b.rot);

  Offset rotateHandleWorld(SelBox b) =>
      b.rect.center + _rot(Offset(0, -b.rect.height / 2 - 38 / scale), b.rot);

  Handle? _hitHandle(Offset screen) {
    final b = selBox;
    if (b == null || !b.canTransform) return null;
    const r = 28.0;
    if (b.canRotate && (toScreen(rotateHandleWorld(b)) - screen).distance <= r) {
      return const Handle(HandleKind.rotate);
    }
    Handle? best;
    var bestD = r;
    for (final sx in const [-1.0, 1.0]) {
      for (final sy in const [-1.0, 1.0]) {
        final d = (toScreen(_cornerWorld(b, sx, sy)) - screen).distance;
        if (d <= bestD) {
          bestD = d;
          best = Handle(HandleKind.corner, sx, sy);
        }
      }
    }
    return best;
  }

  // ---------------------------------------------------------------- gestures

  final Map<int, Offset> _ptrs = {};
  _Mode _mode = _Mode.none;
  bool _ignoreRest = false;
  String? _preGesture;
  bool _gestureChanged = false;
  bool _moved = false;
  Offset _startScreen = Offset.zero;
  Offset _startWorld = Offset.zero;

  // move
  Rect _moveBounds = Rect.zero;
  Offset _applied = Offset.zero;
  // resize / rotate
  Handle? _handle;
  Map<String, Node> _clones = {};
  Rect _startRect = Rect.zero;
  double _startRot = 0;
  double _startAngle = 0;
  // pinch
  double _pinchDist0 = 1;
  double _pinchScale0 = 1;
  Offset _pinchWorld = Offset.zero;

  void pointerDown(int id, Offset screen) {
    _ptrs[id] = screen;
    if (_ptrs.length == 2) {
      _abortGesture();
      _startPinch();
      return;
    }
    if (_ptrs.length > 2 || _ignoreRest) return;
    _beginSingle(screen);
  }

  void pointerMove(int id, Offset screen) {
    if (!_ptrs.containsKey(id)) return;
    _ptrs[id] = screen;
    if (_mode == _Mode.pinch) {
      if (_ptrs.length >= 2) _updatePinch();
      return;
    }
    if (_ptrs.length != 1 || _ignoreRest) return;
    if (!_moved && (screen - _startScreen).distance < 6) return;
    _moved = true;
    _updateSingle(screen);
  }

  void pointerUp(int id) {
    if (!_ptrs.containsKey(id)) return;
    final wasPinch = _mode == _Mode.pinch;
    _ptrs.remove(id);
    if (wasPinch) {
      if (_ptrs.length < 2) _mode = _Mode.none;
      _ignoreRest = _ptrs.isNotEmpty;
      return;
    }
    if (_ignoreRest) {
      if (_ptrs.isEmpty) _ignoreRest = false;
      return;
    }
    _finishSingle();
    if (_ptrs.isEmpty) _ignoreRest = false;
  }

  void pointerCancel(int id) {
    if (!_ptrs.containsKey(id)) return;
    _abortGesture();
    _ptrs.remove(id);
    if (_ptrs.isEmpty) _ignoreRest = false;
  }

  void _abortGesture() {
    if (_preGesture != null && _gestureChanged) {
      _restore(_preGesture!);
      docRevision++;
    }
    _preGesture = null;
    _gestureChanged = false;
    _mode = _Mode.none;
    marquee = null;
    createRect = null;
    drawPoints = [];
    guides = [];
    notifyListeners();
  }

  void _startPinch() {
    final pts = _ptrs.values.toList();
    _mode = _Mode.pinch;
    _pinchDist0 = max(1.0, (pts[0] - pts[1]).distance);
    _pinchScale0 = scale;
    _pinchWorld = toWorld((pts[0] + pts[1]) / 2);
  }

  void _updatePinch() {
    final pts = _ptrs.values.toList();
    final dist = max(1.0, (pts[0] - pts[1]).distance);
    scale = (_pinchScale0 * dist / _pinchDist0).clamp(0.02, 24.0).toDouble();
    final mid = (pts[0] + pts[1]) / 2;
    offset = mid - _pinchWorld * scale;
    notifyListeners();
  }

  void _beginSingle(Offset screen) {
    _startScreen = screen;
    _startWorld = toWorld(screen);
    _moved = false;
    _gestureChanged = false;
    _preGesture = _snap();
    _applied = Offset.zero;

    if (tool == Tool.select) {
      final h = _hitHandle(screen);
      final b = selBox;
      if (h != null && b != null) {
        _handle = h;
        _startRect = b.rect;
        _startRot = b.rot;
        _clones = {for (final n in topSelected()) n.id: n.clone()};
        if (h.kind == HandleKind.rotate) {
          _mode = _Mode.rotate;
          _startAngle = (_startWorld - b.rect.center).direction;
        } else {
          _mode = _Mode.resize;
        }
        return;
      }
      final hit = _hit(nodes, _startWorld, 6 / scale);
      if (hit != null) {
        if (multi) {
          toggleSelect(hit.id);
        } else if (!selection.contains(hit.id)) {
          selectOnly(hit.id);
        }
        if (selection.contains(hit.id)) {
          _mode = _Mode.move;
          final tops = topSelected().where((n) => !n.locked).toList();
          if (tops.isEmpty) {
            _mode = _Mode.none;
            return;
          }
          var u = tops.first.rect;
          for (final n in tops.skip(1)) {
            u = u.expandToInclude(n.rect);
          }
          _moveBounds = u;
        } else {
          _mode = _Mode.none;
        }
        return;
      }
      _mode = _Mode.marquee;
      return;
    }
    if (tool == Tool.draw) {
      _mode = _Mode.draw;
      drawPoints = [_startWorld];
      return;
    }
    if (tool == Tool.image) return;
    _mode = _Mode.create;
    createRect = Rect.fromPoints(_startWorld, _startWorld);
  }

  double _snapV(double v) => (v / gridSize).round() * gridSize;

  void _updateSingle(Offset screen) {
    final w = toWorld(screen);
    switch (_mode) {
      case _Mode.move:
        _doMove(w - _startWorld);
        break;
      case _Mode.resize:
        _doResize(w);
        break;
      case _Mode.rotate:
        _doRotate(w);
        break;
      case _Mode.marquee:
        marquee = Rect.fromPoints(_startWorld, w);
        notifyListeners();
        break;
      case _Mode.create:
        var end = w;
        var start = _startWorld;
        if (snapGrid) {
          end = Offset(_snapV(end.dx), _snapV(end.dy));
          start = Offset(_snapV(start.dx), _snapV(start.dy));
        }
        createRect = Rect.fromPoints(start, end);
        notifyListeners();
        break;
      case _Mode.draw:
        if ((drawPoints.last - w).distance * scale > 3) {
          drawPoints = [...drawPoints, w];
          notifyListeners();
        }
        break;
      default:
        break;
    }
  }

  void _doMove(Offset raw) {
    final tops = topSelected().where((n) => !n.locked).toList();
    if (tops.isEmpty) return;
    var d = raw;
    guides = [];
    final b = _moveBounds.shift(raw);
    final movingIds = <String>{};
    for (final n in tops) {
      n.forEach((x) => movingIds.add(x.id));
    }
    var dx = 0.0, dy = 0.0;
    var snappedX = false, snappedY = false;
    if (showGuides) {
      final xs = <double>[0, canvasW / 2, canvasW.toDouble()];
      final ys = <double>[0, canvasH / 2, canvasH.toDouble()];
      void collect(List<Node> l) {
        for (final n in l) {
          if (!movingIds.contains(n.id) && !n.hidden) {
            final r = n.rect;
            if (n.type != NodeType.group) {
              xs.addAll([r.left, r.center.dx, r.right]);
              ys.addAll([r.top, r.center.dy, r.bottom]);
            }
          }
          collect(n.children);
        }
      }

      collect(nodes);
      final th = 6 / scale;
      var bx = th, by = th;
      for (final v in [b.left, b.center.dx, b.right]) {
        for (final c in xs) {
          if ((c - v).abs() < bx) {
            bx = (c - v).abs();
            dx = c - v;
            snappedX = true;
          }
        }
      }
      for (final v in [b.top, b.center.dy, b.bottom]) {
        for (final c in ys) {
          if ((c - v).abs() < by) {
            by = (c - v).abs();
            dy = c - v;
            snappedY = true;
          }
        }
      }
      if (snappedX) guides.add(Guide(true, b.left + dx + (_edgeFor(b, dx, xs))));
      if (snappedY) guides.add(Guide(false, b.top + dy + (_edgeForY(b, dy, ys))));
    }
    if (!snappedX && snapGrid) dx = _snapV(b.left) - b.left;
    if (!snappedY && snapGrid) dy = _snapV(b.top) - b.top;
    d = raw + Offset(dx, dy);
    final diff = d - _applied;
    if (diff == Offset.zero) return;
    for (final n in tops) {
      n.translate(diff.dx, diff.dy);
    }
    _applied = d;
    _gestureChanged = true;
    docRevision++;
    notifyListeners();
  }

  // Which of left/center/right matched, so the guide is drawn at the matched coordinate.
  double _edgeFor(Rect b, double dx, List<double> xs) {
    for (final off in [0.0, b.width / 2, b.width]) {
      final v = b.left + off + dx;
      if (xs.any((c) => (c - v).abs() < 0.001)) return off;
    }
    return 0;
  }

  double _edgeForY(Rect b, double dy, List<double> ys) {
    for (final off in [0.0, b.height / 2, b.height]) {
      final v = b.top + off + dy;
      if (ys.any((c) => (c - v).abs() < 0.001)) return off;
    }
    return 0;
  }

  void _restoreClones() {
    for (final entry in _clones.entries) {
      final live = find(entry.key);
      if (live != null) live.copyFrom(entry.value);
    }
  }

  void _doResize(Offset wpos) {
    final h = _handle!;
    final tops = topSelected().where((n) => !n.locked).toList();
    if (tops.isEmpty) return;
    const minSize = 8.0;
    final single = tops.length == 1 && !tops.first.isContainer;
    if (single) {
      final n = tops.first;
      final c0 = _startRect.center;
      final o = Offset(-h.sx * _startRect.width / 2, -h.sy * _startRect.height / 2);
      final d = Offset(h.sx * _startRect.width / 2, h.sy * _startRect.height / 2);
      final delta = _rot(wpos - _startWorld, -_startRot);
      final nd = d + delta;
      var nw = max(minSize, (nd.dx - o.dx) * h.sx);
      var nh = max(minSize, (nd.dy - o.dy) * h.sy);
      if (snapGrid && _startRot == 0) {
        final fixed = c0 + o;
        final dragged = Offset(_snapV(fixed.dx + h.sx * nw), _snapV(fixed.dy + h.sy * nh));
        nw = max(minSize, (dragged.dx - fixed.dx) * h.sx);
        nh = max(minSize, (dragged.dy - fixed.dy) * h.sy);
      }
      final fixedWorld = c0 + _rot(o, _startRot);
      final o2 = Offset(-h.sx * nw / 2, -h.sy * nh / 2);
      final c2 = fixedWorld - _rot(o2, _startRot);
      n.w = nw;
      n.h = nh;
      n.x = c2.dx - nw / 2;
      n.y = c2.dy - nh / 2;
    } else {
      _restoreClones();
      final fixed = Offset(
        h.sx > 0 ? _startRect.left : _startRect.right,
        h.sy > 0 ? _startRect.top : _startRect.bottom,
      );
      var dragged = Offset(
        (h.sx > 0 ? _startRect.right : _startRect.left) + (wpos.dx - _startWorld.dx),
        (h.sy > 0 ? _startRect.bottom : _startRect.top) + (wpos.dy - _startWorld.dy),
      );
      if (snapGrid) dragged = Offset(_snapV(dragged.dx), _snapV(dragged.dy));
      var nr = Rect.fromPoints(fixed, dragged);
      if (nr.width < minSize || nr.height < minSize) {
        nr = Rect.fromLTWH(nr.left, nr.top, max(nr.width, minSize), max(nr.height, minSize));
      }
      for (final n in tops) {
        n.scaleFrom(_startRect, nr);
      }
    }
    _gestureChanged = true;
    docRevision++;
    notifyListeners();
  }

  void _doRotate(Offset wpos) {
    final tops = topSelected();
    if (tops.length != 1) return;
    final n = tops.first;
    final c = _startRect.center;
    final a = (wpos - c).direction;
    var rot = _startRot + (a - _startAngle) * 180 / pi;
    final snapped = (rot / 15).round() * 15.0;
    if ((rot - snapped).abs() < 3) rot = snapped;
    while (rot > 180) {
      rot -= 360;
    }
    while (rot < -180) {
      rot += 360;
    }
    n.rotation = rot;
    _gestureChanged = true;
    docRevision++;
    notifyListeners();
  }

  void _finishSingle() {
    final mode = _mode;
    _mode = _Mode.none;
    guides = [];
    switch (mode) {
      case _Mode.move:
      case _Mode.resize:
      case _Mode.rotate:
        if (_gestureChanged && _preGesture != null) {
          _pushUndo(_preGesture!);
          _lastKey = null;
        }
        break;
      case _Mode.marquee:
        final m = marquee;
        marquee = null;
        if (m == null || !_moved) {
          if (!multi) selection = {};
        } else {
          final hits = <String>{};
          void walk(List<Node> l) {
            for (final n in l) {
              if (n.hidden || n.locked) continue;
              final r = n.rect;
              if (n.type == NodeType.group) {
                if (m.overlaps(r)) hits.add(n.id);
                continue;
              }
              if (n.type == NodeType.frame) {
                if (m.contains(r.topLeft) && m.contains(r.bottomRight)) hits.add(n.id);
              } else if (m.overlaps(r)) {
                hits.add(n.id);
              }
              walk(n.children);
            }
          }

          walk(nodes);
          selection = multi ? {...selection, ...hits} : hits;
        }
        break;
      case _Mode.create:
        _finishCreate();
        break;
      case _Mode.draw:
        _finishDraw();
        break;
      default:
        break;
    }
    _preGesture = null;
    _gestureChanged = false;
    notifyListeners();
  }

  static const _defaultSize = <Tool, Size>{
    Tool.frame: Size(360, 240),
    Tool.rect: Size(160, 120),
    Tool.ellipse: Size(140, 140),
    Tool.text: Size(220, 56),
    Tool.button: Size(220, 64),
    Tool.shape: Size(140, 140),
  };

  static const _toolType = <Tool, NodeType>{
    Tool.frame: NodeType.frame,
    Tool.rect: NodeType.rect,
    Tool.ellipse: NodeType.ellipse,
    Tool.text: NodeType.text,
    Tool.button: NodeType.button,
    Tool.shape: NodeType.shape,
  };

  void _finishCreate() {
    final type = _toolType[tool];
    var r = createRect;
    createRect = null;
    if (type == null || r == null) return;
    if (!_moved || r.width < 8 || r.height < 8) {
      final s = _defaultSize[tool]!;
      var c = _startWorld;
      if (snapGrid) c = Offset(_snapV(c.dx), _snapV(c.dy));
      r = Rect.fromCenter(center: c, width: s.width, height: s.height);
    }
    final n = Node.create(type, r, name: _nameFor(type));
    final container = _frameAt(r.center);
    if (_preGesture != null) _pushUndo(_preGesture!);
    _insertAt(container, n);
    selection = {n.id};
    tool = Tool.select;
    _lastKey = null;
    docRevision++;
  }

  void _finishDraw() {
    final pts = drawPoints;
    drawPoints = [];
    if (pts.length < 2) return;
    var b = Rect.fromPoints(pts.first, pts.first);
    for (final p in pts) {
      b = b.expandToInclude(Rect.fromPoints(p, p));
    }
    final w = max(1.0, b.width), h = max(1.0, b.height);
    final flat = <double>[];
    for (final p in pts) {
      flat
        ..add((p.dx - b.left) / w)
        ..add((p.dy - b.top) / h);
    }
    final n = Node.create(NodeType.path, Rect.fromLTWH(b.left, b.top, w, h), name: _nameFor(NodeType.path));
    n.points = flat;
    if (_preGesture != null) _pushUndo(_preGesture!);
    _insertAt(_frameAt(b.center), n);
    selection = {n.id};
    _lastKey = null;
    docRevision++;
  }

  // ---------------------------------------------------------------- assets

  /// Where a new asset of the given aspect ratio should land (center of the visible canvas area).
  Rect assetRect(double aspect) {
    var c = viewport.isEmpty ? Offset(canvasW / 2, canvasH / 2) : toWorld(Offset(viewport.width / 2, viewport.height / 2));
    c = Offset(c.dx.clamp(0, canvasW).toDouble(), c.dy.clamp(0, canvasH).toDouble());
    final base = min(canvasW, canvasH) * 0.25;
    final w = aspect >= 1 ? base * (aspect > 1.5 ? 1.6 : 1.0) : base * aspect;
    return Rect.fromCenter(center: c, width: w, height: w / aspect);
  }

  /// Adds a ready-made node (asset) to the design and selects it.
  void insertNode(Node n) {
    commit(() {
      _insertAt(_frameAt(n.rect.center), n);
      selection = {n.id};
    });
    tool = Tool.select;
    notifyListeners();
  }

  /// Replaces one color with another across everything selected (used to recolor assets).
  void recolor(int from, int to) {
    editSelected('recolor', (n) {
      n.forEach((x) {
        if (x.fill == from) x.fill = to;
        if (x.fill2 == from) x.fill2 = to;
        if (x.strokeColor == from) x.strokeColor = to;
        if (x.textColor == from) x.textColor = to;
      });
    });
  }

  // ---------------------------------------------------------------- component instances

  /// Replaces the selected instance with a fresh copy of its main component (same position and size).
  void resetInstance(UiComponent c) {
    final n = primary;
    if (n == null || n.componentId != c.id) return;
    commit(() {
      final list = parentList(n.id);
      if (list == null) return;
      final i = list.indexOf(n);
      final fresh = c.instantiate(n.rect);
      fresh.name = n.name;
      fresh.locked = n.locked;
      if (!fresh.isContainer) fresh.rotation = n.rotation;
      list[i] = fresh;
      selection = {fresh.id};
    });
  }

  /// Replaces every instance of [c] in this design with a fresh copy. Returns how many were updated.
  int updateInstances(UiComponent c) {
    var count = 0;
    void walk(List<Node> list) {
      for (var i = 0; i < list.length; i++) {
        final old = list[i];
        if (old.componentId == c.id) {
          final fresh = c.instantiate(old.rect);
          fresh.name = old.name;
          fresh.locked = old.locked;
          fresh.hidden = old.hidden;
          if (!fresh.isContainer) fresh.rotation = old.rotation;
          list[i] = fresh;
          count++;
        } else {
          walk(old.children);
        }
      }
    }

    final before = _snap();
    walk(nodes);
    if (count > 0) {
      _pushUndo(before);
      selection = {};
      _lastKey = null;
      _changed();
    }
    return count;
  }

  void detachInstance() => editSelected('detach', (n) => n.componentId = null);

  /// Links a freshly saved component to the layer it was made from.
  void linkSelectedTo(String componentId) {
    final n = primary;
    if (n == null || selectedNodes.length != 1) return;
    editSelected('link', (x) => x.componentId = componentId);
  }

  // ---------------------------------------------------------------- property edits

  /// Edits all selected nodes. Calls with the same [key] within a short time share one undo step.
  void editSelected(String key, void Function(Node n) fn) {
    final sel = selectedNodes;
    if (sel.isEmpty) return;
    final now = DateTime.now();
    if (key != _lastKey || now.difference(_lastEditAt).inMilliseconds > 800) {
      _pushUndo(_snap());
    }
    _lastKey = key;
    _lastEditAt = now;
    for (final n in sel) {
      fn(n);
    }
    _changed();
  }

  /// Move/size changes for a single selected node. Groups scale their children.
  void setGeometry({double? x, double? y, double? w, double? h}) {
    final n = primary;
    if (n == null || selectedNodes.length != 1) return;
    editSelected('geom', (n) {
      final r = n.rect;
      final nr = Rect.fromLTWH(x ?? r.left, y ?? r.top, max(1.0, w ?? r.width), max(1.0, h ?? r.height));
      if (n.isContainer && n.type == NodeType.group) {
        n.scaleFrom(r, nr);
      } else if (n.type == NodeType.frame) {
        final dx = nr.left - r.left, dy = nr.top - r.top;
        final sx = r.width == 0 ? 1.0 : nr.width / r.width;
        final sy = r.height == 0 ? 1.0 : nr.height / r.height;
        if (sx == 1.0 && sy == 1.0) {
          n.translate(dx, dy);
        } else {
          n.scaleFrom(r, nr);
        }
      } else {
        n.x = nr.left;
        n.y = nr.top;
        n.w = nr.width;
        n.h = nr.height;
      }
    });
  }

  // ---------------------------------------------------------------- commands

  void rename(String id, String name) {
    final n = find(id);
    if (n == null || name.trim().isEmpty) return;
    commit(() => n.name = name.trim());
  }

  void toggleLock(String id) {
    final n = find(id);
    if (n == null) return;
    commit(() => n.locked = !n.locked);
  }

  void toggleHide(String id) {
    final n = find(id);
    if (n == null) return;
    commit(() => n.hidden = !n.hidden);
  }

  void setLockSelected(bool v) {
    if (selection.isEmpty) return;
    commit(() {
      for (final n in selectedNodes) {
        n.locked = v;
      }
    });
  }

  void setHideSelected(bool v) {
    if (selection.isEmpty) return;
    commit(() {
      for (final n in selectedNodes) {
        n.hidden = v;
      }
      if (v) selection = {};
    });
  }

  void deleteSelected() {
    final tops = topSelected();
    if (tops.isEmpty) return;
    commit(() {
      for (final n in tops) {
        parentList(n.id)?.removeWhere((x) => x.id == n.id);
      }
      selection = {};
    });
  }

  void deleteNode(String id) {
    commit(() {
      parentList(id)?.removeWhere((x) => x.id == id);
      selection.remove(id);
    });
  }

  void duplicateSelected() {
    final tops = topSelected();
    if (tops.isEmpty) return;
    final ids = <String>{};
    commit(() {
      for (final n in tops) {
        final list = parentList(n.id)!;
        final copy = n.cloneWithNewIds()..translate(20, 20);
        copy.name = '${n.name} copy';
        list.insert(list.indexWhere((x) => x.id == n.id) + 1, copy);
        ids.add(copy.id);
      }
      selection = ids;
    });
  }

  void duplicateNode(String id) {
    selection = {id};
    duplicateSelected();
  }

  void copy() {
    final tops = topSelected();
    if (tops.isEmpty) return;
    _clipboard = tops.map((n) => jsonEncode(n.toJson())).toList();
    _pasteCount = 0;
  }

  bool get canPaste => _clipboard.isNotEmpty;

  void paste() {
    if (_clipboard.isEmpty) return;
    _pasteCount++;
    final ids = <String>{};
    commit(() {
      for (final s in _clipboard) {
        final n = Node.fromJson(jsonDecode(s) as Map<String, dynamic>);
        n.forEach((x) => x.id = newNodeId());
        n.translate(20.0 * _pasteCount, 20.0 * _pasteCount);
        nodes.add(n);
        ids.add(n.id);
      }
      selection = ids;
    });
  }

  /// Returns an error message, or null on success.
  String? groupSelected() {
    final tops = topSelected();
    if (tops.length < 2) return 'Select at least two layers to group.';
    final list = parentList(tops.first.id)!;
    if (!tops.every((n) => list.contains(n))) return 'Select layers inside the same frame or group.';
    commit(() {
      final indices = tops.map((n) => list.indexOf(n)).toList()..sort();
      final at = indices.last - (tops.length - 1);
      final ordered = indices.map((i) => list[i]).toList();
      for (final n in ordered) {
        list.remove(n);
      }
      final group = Node(type: NodeType.group, name: _nameFor(NodeType.group), children: ordered);
      list.insert(at.clamp(0, list.length), group);
      selection = {group.id};
    });
    return null;
  }

  String? ungroupSelected() {
    final groups = selectedNodes.where((n) => n.type == NodeType.group).toList();
    if (groups.isEmpty) return 'Select a group to ungroup.';
    final ids = <String>{};
    commit(() {
      for (final g in groups) {
        final list = parentList(g.id)!;
        final i = list.indexWhere((x) => x.id == g.id);
        list.removeAt(i);
        list.insertAll(i, g.children);
        ids.addAll(g.children.map((c) => c.id));
      }
      selection = ids;
    });
    return null;
  }

  void reorderStep(int delta) {
    final tops = topSelected();
    if (tops.isEmpty) return;
    commit(() {
      final ordered = delta > 0 ? tops.reversed.toList() : tops;
      for (final n in ordered) {
        final list = parentList(n.id)!;
        final i = list.indexOf(n);
        final j = (i + delta).clamp(0, list.length - 1);
        if (i == j) continue;
        list.removeAt(i);
        list.insert(j, n);
      }
    });
  }

  void toFront(bool front) {
    final tops = topSelected();
    if (tops.isEmpty) return;
    commit(() {
      for (final n in front ? tops : tops.reversed) {
        final list = parentList(n.id)!;
        list.remove(n);
        if (front) {
          list.add(n);
        } else {
          list.insert(0, n);
        }
      }
    });
  }

  /// Layers panel drag reorder. Indices are actual list indices (bottom = 0).
  void reorderIn(String? parentId, int oldIndex, int newIndex) {
    final list = parentId == null ? nodes : find(parentId)?.children;
    if (list == null || oldIndex == newIndex) return;
    commit(() {
      final n = list.removeAt(oldIndex);
      list.insert(newIndex.clamp(0, list.length), n);
    });
  }

  // ---------------------------------------------------------------- persistence

  Map<String, dynamic> toDocument() => {
        'elements': nodes.map((n) => n.toJson()).toList(),
        'schema': 1,
      };

  List<Node> snapshotNodes() => nodes.map((n) => n.clone()).toList();

  Map<String, ui.Image> get imageCache => Map.of(_images);

  @override
  void dispose() {
    super.dispose();
  }
}
