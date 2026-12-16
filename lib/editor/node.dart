import 'dart:math';
import 'dart:ui';

enum NodeType { frame, rect, ellipse, text, button, image, shape, path, vector, group }

int _idCounter = 0;
String newNodeId() =>
    'n${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${(_idCounter++).toRadixString(36)}';

double _d(dynamic v, double def) => (v is num) ? v.toDouble() : def;
int _i(dynamic v, int def) => (v is num) ? v.toInt() : def;
bool _b(dynamic v, bool def) => (v is bool) ? v : def;

/// One element of the design. Coordinates are absolute (canvas space).
/// Groups have no geometry of their own: their rect is the union of their children.
class Node {
  String id;
  NodeType type;
  String name;
  double x, y, w, h;
  double rotation; // degrees, leaf nodes only
  double opacity;
  bool locked;
  bool hidden;

  // Fill / border / effects
  bool hasFill;
  int fill; // ARGB
  bool gradient;
  int fill2;
  double gradAngle; // degrees
  int strokeColor;
  double strokeWidth;
  double radius;
  double shadowBlur;
  double shadowX;
  double shadowY;
  int shadowColor;
  double blur;

  // Text / button
  String text;
  double fontSize;
  String fontFamily; // pixel | sans | serif | mono
  int textAlign; // 0 left, 1 center, 2 right
  int textColor;
  double padding;

  // Image
  String? imageFile;
  String imageFit; // contain | cover | fill

  // Shape
  int sides;
  bool star;

  // Path (normalized 0..1 points inside the node rect)
  List<double> points;

  // Vector (SVG path data drawn inside the node rect; view box maps onto the rect)
  String pathData;
  double viewX, viewY, viewW, viewH;

  List<Node> children;

  /// Set on the root of an instance of a reusable component.
  String? componentId;

  Node({
    String? id,
    required this.type,
    this.name = '',
    this.x = 0,
    this.y = 0,
    this.w = 100,
    this.h = 100,
    this.rotation = 0,
    this.opacity = 1,
    this.locked = false,
    this.hidden = false,
    this.hasFill = true,
    this.fill = 0xFF2583FF,
    this.gradient = false,
    this.fill2 = 0xFF40B4FF,
    this.gradAngle = 90,
    this.strokeColor = 0xFFFFFFFF,
    this.strokeWidth = 0,
    this.radius = 0,
    this.shadowBlur = 0,
    this.shadowX = 0,
    this.shadowY = 0,
    this.shadowColor = 0x66000000,
    this.blur = 0,
    this.text = '',
    this.fontSize = 28,
    this.fontFamily = 'sans',
    this.textAlign = 1,
    this.textColor = 0xFFFFFFFF,
    this.padding = 0,
    this.imageFile,
    this.imageFit = 'contain',
    this.sides = 5,
    this.star = true,
    this.pathData = '',
    this.viewX = 0,
    this.viewY = 0,
    this.viewW = 100,
    this.viewH = 100,
    this.componentId,
    List<double>? points,
    List<Node>? children,
  })  : id = id ?? newNodeId(),
        points = points ?? <double>[],
        children = children ?? <Node>[];

  /// A new node with sensible per-type defaults.
  factory Node.create(NodeType t, Rect r, {String name = ''}) {
    final n = Node(type: t, name: name, x: r.left, y: r.top, w: r.width, h: r.height);
    switch (t) {
      case NodeType.frame:
        n.fill = 0xFF142238;
        n.strokeColor = 0xFF2583FF;
        n.strokeWidth = 2;
        n.radius = 14;
        break;
      case NodeType.rect:
        n.radius = 12;
        break;
      case NodeType.ellipse:
        n.fill = 0xFF40B4FF;
        break;
      case NodeType.text:
        n.hasFill = false;
        n.text = 'Text';
        n.textAlign = 0;
        break;
      case NodeType.button:
        n.radius = 16;
        n.text = 'Button';
        n.fontSize = 24;
        n.fontFamily = 'pixel';
        n.shadowBlur = 12;
        n.shadowY = 4;
        break;
      case NodeType.image:
        n.hasFill = false;
        break;
      case NodeType.shape:
        n.fill = 0xFFFFC83D;
        break;
      case NodeType.path:
        n.hasFill = false;
        n.strokeColor = 0xFFFFFFFF;
        n.strokeWidth = 6;
        break;
      case NodeType.vector:
        break;
      case NodeType.group:
        break;
    }
    return n;
  }

  bool get isContainer => type == NodeType.group || type == NodeType.frame;

  Rect get rect {
    if (type == NodeType.group) {
      Rect? u;
      for (final c in children) {
        u = u == null ? c.rect : u.expandToInclude(c.rect);
      }
      return u ?? Rect.zero;
    }
    return Rect.fromLTWH(x, y, w, h);
  }

  void forEach(void Function(Node n) f) {
    f(this);
    for (final c in children) {
      c.forEach(f);
    }
  }

  void translate(double dx, double dy) {
    x += dx;
    y += dy;
    for (final c in children) {
      c.translate(dx, dy);
    }
  }

  /// Maps this subtree from rect [a] to rect [b] (used for resizing groups and multi-selections).
  void scaleFrom(Rect a, Rect b) {
    final sx = a.width == 0 ? 1.0 : b.width / a.width;
    final sy = a.height == 0 ? 1.0 : b.height / a.height;
    forEach((n) {
      n.x = b.left + (n.x - a.left) * sx;
      n.y = b.top + (n.y - a.top) * sy;
      n.w = max(1.0, n.w * sx);
      n.h = max(1.0, n.h * sy);
    });
  }

  /// Scales sizes that are not positions (type size, borders, radius, shadows) by [k].
  void scaleStyle(double k) {
    forEach((n) {
      n.fontSize *= k;
      n.strokeWidth *= k;
      n.radius *= k;
      n.shadowBlur *= k;
      n.shadowX *= k;
      n.shadowY *= k;
      n.padding *= k;
      n.blur *= k;
    });
  }

  Node clone() => Node.fromJson(toJson());

  Node cloneWithNewIds() {
    final c = clone();
    c.forEach((n) => n.id = newNodeId());
    return c;
  }

  void copyFrom(Node o) {
    final j = o.toJson();
    final c = Node.fromJson(j);
    x = c.x;
    y = c.y;
    w = c.w;
    h = c.h;
    rotation = c.rotation;
    children = c.children;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'name': name,
        'x': x,
        'y': y,
        'w': w,
        'h': h,
        'rotation': rotation,
        'opacity': opacity,
        'locked': locked,
        'hidden': hidden,
        'hasFill': hasFill,
        'fill': fill,
        'gradient': gradient,
        'fill2': fill2,
        'gradAngle': gradAngle,
        'strokeColor': strokeColor,
        'strokeWidth': strokeWidth,
        'radius': radius,
        'shadowBlur': shadowBlur,
        'shadowX': shadowX,
        'shadowY': shadowY,
        'shadowColor': shadowColor,
        'blur': blur,
        'text': text,
        'fontSize': fontSize,
        'fontFamily': fontFamily,
        'textAlign': textAlign,
        'textColor': textColor,
        'padding': padding,
        'imageFile': imageFile,
        'imageFit': imageFit,
        'sides': sides,
        'star': star,
        'points': points,
        'componentId': componentId,
        'pathData': pathData,
        'viewX': viewX,
        'viewY': viewY,
        'viewW': viewW,
        'viewH': viewH,
        'children': children.map((c) => c.toJson()).toList(),
      };

  factory Node.fromJson(Map<String, dynamic> j) {
    final typeName = j['type'] as String? ?? 'rect';
    return Node(
      id: j['id'] as String?,
      type: NodeType.values.firstWhere((t) => t.name == typeName, orElse: () => NodeType.rect),
      name: j['name'] as String? ?? '',
      x: _d(j['x'], 0),
      y: _d(j['y'], 0),
      w: _d(j['w'], 100),
      h: _d(j['h'], 100),
      rotation: _d(j['rotation'], 0),
      opacity: _d(j['opacity'], 1),
      locked: _b(j['locked'], false),
      hidden: _b(j['hidden'], false),
      hasFill: _b(j['hasFill'], true),
      fill: _i(j['fill'], 0xFF2583FF),
      gradient: _b(j['gradient'], false),
      fill2: _i(j['fill2'], 0xFF40B4FF),
      gradAngle: _d(j['gradAngle'], 90),
      strokeColor: _i(j['strokeColor'], 0xFFFFFFFF),
      strokeWidth: _d(j['strokeWidth'], 0),
      radius: _d(j['radius'], 0),
      shadowBlur: _d(j['shadowBlur'], 0),
      shadowX: _d(j['shadowX'], 0),
      shadowY: _d(j['shadowY'], 0),
      shadowColor: _i(j['shadowColor'], 0x66000000),
      blur: _d(j['blur'], 0),
      text: j['text'] as String? ?? '',
      fontSize: _d(j['fontSize'], 28),
      fontFamily: j['fontFamily'] as String? ?? 'sans',
      textAlign: _i(j['textAlign'], 1),
      textColor: _i(j['textColor'], 0xFFFFFFFF),
      padding: _d(j['padding'], 0),
      imageFile: j['imageFile'] as String?,
      imageFit: j['imageFit'] as String? ?? 'contain',
      sides: _i(j['sides'], 5),
      star: _b(j['star'], true),
      componentId: j['componentId'] as String?,
      pathData: j['pathData'] as String? ?? '',
      viewX: _d(j['viewX'], 0),
      viewY: _d(j['viewY'], 0),
      viewW: _d(j['viewW'], 100),
      viewH: _d(j['viewH'], 100),
      points: ((j['points'] as List?) ?? const []).map((e) => (e as num).toDouble()).toList(),
      children: ((j['children'] as List?) ?? const [])
          .map((e) => Node.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}

String defaultNameFor(NodeType t) {
  switch (t) {
    case NodeType.frame:
      return 'Frame';
    case NodeType.rect:
      return 'Rectangle';
    case NodeType.ellipse:
      return 'Circle';
    case NodeType.text:
      return 'Text';
    case NodeType.button:
      return 'Button';
    case NodeType.image:
      return 'Image';
    case NodeType.shape:
      return 'Shape';
    case NodeType.path:
      return 'Drawing';
    case NodeType.vector:
      return 'Vector';
    case NodeType.group:
      return 'Group';
  }
}
