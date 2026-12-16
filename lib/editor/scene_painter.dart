import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../theme.dart';
import 'node.dart';
import 'svg_path.dart';

typedef ImageLookup = ui.Image? Function(String file);

String? fontFamilyFor(String key) {
  switch (key) {
    case 'pixel':
      return kPixelFont;
    case 'serif':
      return 'serif';
    case 'mono':
      return 'monospace';
    default:
      return null;
  }
}

Path _starOrPolygon(Rect r, int sides, bool star) {
  final cx = r.center.dx, cy = r.center.dy;
  final rx = r.width / 2, ry = r.height / 2;
  final n = sides.clamp(3, 16);
  final count = star ? n * 2 : n;
  final path = Path();
  for (var i = 0; i < count; i++) {
    final a = -pi / 2 + i * 2 * pi / count;
    final k = star && i.isOdd ? 0.45 : 1.0;
    final p = Offset(cx + cos(a) * rx * k, cy + sin(a) * ry * k);
    if (i == 0) {
      path.moveTo(p.dx, p.dy);
    } else {
      path.lineTo(p.dx, p.dy);
    }
  }
  return path..close();
}

final Map<String, Path> _vectorCache = {};

Path? _vectorPath(Node n) {
  if (n.pathData.isEmpty) return null;
  final base = _vectorCache.putIfAbsent(n.pathData, () => parseSvgPath(n.pathData));
  final sx = n.w / max(0.0001, n.viewW);
  final sy = n.h / max(0.0001, n.viewH);
  final m = Float64List(16)
    ..[0] = sx
    ..[5] = sy
    ..[10] = 1
    ..[12] = n.x - n.viewX * sx
    ..[13] = n.y - n.viewY * sy
    ..[15] = 1;
  return base.transform(m);
}

/// Outline used for fill, stroke and shadow. Null for text-only nodes without a background.
Path? nodeOutline(Node n) {
  final r = Rect.fromLTWH(n.x, n.y, n.w, n.h);
  switch (n.type) {
    case NodeType.ellipse:
      return Path()..addOval(r);
    case NodeType.shape:
      return _starOrPolygon(r, n.sides, n.star);
    case NodeType.path:
      if (n.points.length < 4) return null;
      final p = Path()..moveTo(r.left + n.points[0] * r.width, r.top + n.points[1] * r.height);
      for (var i = 2; i + 1 < n.points.length; i += 2) {
        p.lineTo(r.left + n.points[i] * r.width, r.top + n.points[i + 1] * r.height);
      }
      return p;
    case NodeType.vector:
      return _vectorPath(n);
    case NodeType.group:
      return null;
    default:
      final rad = min(n.radius, min(r.width, r.height) / 2);
      return Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(max(0, rad))));
  }
}

Paint _fillPaint(Node n, Rect r) {
  final p = Paint()..isAntiAlias = true;
  if (n.gradient && !r.isEmpty) {
    final a = n.gradAngle * pi / 180;
    final dir = Offset(cos(a), sin(a));
    final len = (r.width * dir.dx.abs() + r.height * dir.dy.abs()) / 2;
    p.shader = ui.Gradient.linear(
      r.center - dir * len,
      r.center + dir * len,
      [Color(n.fill), Color(n.fill2)],
    );
  } else {
    p.color = Color(n.fill);
  }
  return p;
}

void _paintText(Canvas canvas, Node n, Rect r) {
  if (n.text.isEmpty) return;
  final align = n.textAlign == 0 ? TextAlign.left : (n.textAlign == 2 ? TextAlign.right : TextAlign.center);
  final tp = TextPainter(
    text: TextSpan(
      text: n.text,
      style: TextStyle(
        fontFamily: fontFamilyFor(n.fontFamily),
        fontSize: n.fontSize,
        color: Color(n.textColor),
        height: 1.15,
      ),
    ),
    textAlign: align,
    textDirection: TextDirection.ltr,
  )..layout(minWidth: 0, maxWidth: max(1.0, r.width - n.padding * 2));
  final dx = r.left + n.padding;
  final dy = r.top + (r.height - tp.height) / 2;
  canvas.save();
  canvas.clipRect(r);
  // Align inside the padded box.
  final boxW = max(1.0, r.width - n.padding * 2);
  final ox = align == TextAlign.center ? (boxW - tp.width) / 2 : (align == TextAlign.right ? boxW - tp.width : 0.0);
  tp.paint(canvas, Offset(dx + ox, dy));
  canvas.restore();
}

BoxFit _fit(String f) => f == 'cover' ? BoxFit.cover : (f == 'fill' ? BoxFit.fill : BoxFit.contain);

void paintNode(Canvas canvas, Node n, ImageLookup images) {
  if (n.hidden) return;
  final isGroup = n.type == NodeType.group;
  final r = isGroup ? n.rect : Rect.fromLTWH(n.x, n.y, n.w, n.h);
  final leaf = !n.isContainer;

  canvas.save();
  if (leaf && n.rotation != 0) {
    final c = r.center;
    canvas.translate(c.dx, c.dy);
    canvas.rotate(n.rotation * pi / 180);
    canvas.translate(-c.dx, -c.dy);
  }
  final needLayer = n.opacity < 0.999 || n.blur > 0;
  if (needLayer) {
    final lp = Paint()..color = Color.fromRGBO(0, 0, 0, n.opacity.clamp(0.0, 1.0));
    if (n.blur > 0) {
      lp.imageFilter = ui.ImageFilter.blur(sigmaX: n.blur, sigmaY: n.blur, tileMode: TileMode.decal);
    }
    final bounds = n.isContainer
        ? null
        : r.inflate(n.blur * 3 + n.shadowBlur * 2 + n.shadowX.abs() + n.shadowY.abs() + n.strokeWidth + 8);
    canvas.saveLayer(bounds, lp);
  }

  if (n.type != NodeType.group) {
    final outline = nodeOutline(n);
    final canFill = n.hasFill && n.type != NodeType.path && n.type != NodeType.image;
    if (outline != null) {
      if (canFill && n.shadowColor >>> 24 > 0 && (n.shadowBlur > 0 || n.shadowX != 0 || n.shadowY != 0)) {
        canvas.drawPath(
          outline.shift(Offset(n.shadowX, n.shadowY)),
          Paint()
            ..color = Color(n.shadowColor)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, max(0.01, n.shadowBlur / 2)),
        );
      }
      if (canFill) canvas.drawPath(outline, _fillPaint(n, n.type == NodeType.vector ? outline.getBounds() : r));
    }
    if (n.type == NodeType.image && outline != null) {
      final img = n.imageFile == null ? null : images(n.imageFile!);
      canvas.save();
      canvas.clipPath(outline);
      if (img != null) {
        paintImage(canvas: canvas, rect: r, image: img, fit: _fit(n.imageFit), filterQuality: FilterQuality.high);
      } else {
        canvas.drawRect(r, Paint()..color = const Color(0xFF1B2D4A));
      }
      canvas.restore();
    }
    if ((n.type == NodeType.text || n.type == NodeType.button)) _paintText(canvas, n, r);
    if (outline != null && n.strokeWidth > 0) {
      canvas.drawPath(
        outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = n.strokeWidth
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Color(n.strokeColor)
          ..isAntiAlias = true,
      );
    }
  }
  for (final c in n.children) {
    paintNode(canvas, c, images);
  }
  if (needLayer) canvas.restore();
  canvas.restore();
}

void paintScene(Canvas canvas, List<Node> nodes, ImageLookup images) {
  for (final n in nodes) {
    paintNode(canvas, n, images);
  }
}

/// Renders the design to PNG bytes. [scale] multiplies the canvas size.
Future<Uint8List> renderScenePng({
  required List<Node> nodes,
  required int width,
  required int height,
  required double scale,
  required ImageLookup images,
  Color? background,
}) async {
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  canvas.scale(scale);
  if (background != null) {
    canvas.drawRect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), Paint()..color = background);
  }
  paintScene(canvas, nodes, images);
  final pic = rec.endRecording();
  final img = await pic.toImage(max(1, (width * scale).round()), max(1, (height * scale).round()));
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  pic.dispose();
  return data!.buffer.asUint8List();
}

/// Small preview image for project cards.
Future<Uint8List> renderThumbPng(List<Node> nodes, int width, int height, {ImageLookup? images}) {
  return renderScenePng(
    nodes: nodes,
    width: width,
    height: height,
    scale: 320 / max(width, height),
    images: images ?? (_) => null,
    background: const Color(0xFF0E1626),
  );
}
