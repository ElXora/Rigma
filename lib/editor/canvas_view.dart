import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'controller.dart';
import 'node.dart';
import 'scene_painter.dart';

class CanvasView extends StatelessWidget {
  final EditorController ctl;
  const CanvasView({super.key, required this.ctl});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final size = Size(c.maxWidth, c.maxHeight);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (ctl.viewport != size) ctl.setViewport(size);
      });
      return ClipRect(
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => ctl.pointerDown(e.pointer, e.localPosition),
          onPointerMove: (e) => ctl.pointerMove(e.pointer, e.localPosition),
          onPointerUp: (e) => ctl.pointerUp(e.pointer),
          onPointerCancel: (e) => ctl.pointerCancel(e.pointer),
          child: CustomPaint(
            size: Size.infinite,
            painter: _ViewPainter(ctl),
          ),
        ),
      );
    });
  }
}

class _ViewPainter extends CustomPainter {
  final EditorController ctl;
  _ViewPainter(this.ctl) : super(repaint: ctl);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = RigmaColors.bg);
    final s = ctl.scale;
    final canvasRect = Rect.fromLTWH(0, 0, ctl.canvasW.toDouble(), ctl.canvasH.toDouble());

    canvas.save();
    canvas.translate(ctl.offset.dx, ctl.offset.dy);
    canvas.scale(s);

    // Canvas surface with soft shadow
    canvas.drawRect(
      canvasRect.shift(Offset(0, 6 / s)),
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 / s),
    );
    canvas.drawRect(canvasRect, Paint()..color = const Color(0xFF0E1626));

    if (ctl.showGrid) _paintGrid(canvas, size, canvasRect, s);

    paintScene(canvas, ctl.nodes, (f) => ctl.imageFor(f));

    canvas.drawRect(
      canvasRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = RigmaColors.blue.withValues(alpha: 0.7)
        ..strokeWidth = 1.5 / s,
    );
    canvas.restore();

    _paintOverlays(canvas);
  }

  void _paintGrid(Canvas canvas, Size size, Rect canvasRect, double s) {
    var step = ctl.gridSize;
    while (step * s < 10) {
      step *= 5;
    }
    final visible = Rect.fromLTWH(-ctl.offset.dx / s, -ctl.offset.dy / s, size.width / s, size.height / s)
        .intersect(canvasRect);
    if (visible.isEmpty) return;
    final minor = Paint()
      ..color = RigmaColors.border.withValues(alpha: 0.28)
      ..strokeWidth = 1 / s;
    final major = Paint()
      ..color = RigmaColors.border.withValues(alpha: 0.6)
      ..strokeWidth = 1 / s;
    for (var x = (visible.left / step).floor() * step; x <= visible.right; x += step) {
      if (x < 0) continue;
      canvas.drawLine(Offset(x, visible.top), Offset(x, visible.bottom), (x / step) % 5 == 0 ? major : minor);
    }
    for (var y = (visible.top / step).floor() * step; y <= visible.bottom; y += step) {
      if (y < 0) continue;
      canvas.drawLine(Offset(visible.left, y), Offset(visible.right, y), (y / step) % 5 == 0 ? major : minor);
    }
  }

  Path _boxPath(Rect r, double rot) {
    final c = r.center;
    final a = rot * pi / 180;
    Offset p(double sx, double sy) {
      final v = Offset(sx * r.width / 2, sy * r.height / 2);
      final rv = Offset(v.dx * cos(a) - v.dy * sin(a), v.dx * sin(a) + v.dy * cos(a));
      return ctl.toScreen(c + rv);
    }

    return Path()
      ..moveTo(p(-1, -1).dx, p(-1, -1).dy)
      ..lineTo(p(1, -1).dx, p(1, -1).dy)
      ..lineTo(p(1, 1).dx, p(1, 1).dy)
      ..lineTo(p(-1, 1).dx, p(-1, 1).dy)
      ..close();
  }

  void _paintOverlays(Canvas canvas) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = RigmaColors.accent;

    // Selection outlines
    final tops = ctl.topSelected();
    for (final n in tops) {
      final leaf = !n.isContainer;
      canvas.drawPath(_boxPath(n.rect, leaf ? n.rotation : 0), line);
    }

    final box = ctl.selBox;
    if (box != null) {
      if (!box.single) canvas.drawPath(_boxPath(box.rect, 0), line);
      if (box.canTransform) {
        final fill = Paint()..color = Colors.white;
        final edge = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = RigmaColors.blue;
        for (final sx in const [-1.0, 1.0]) {
          for (final sy in const [-1.0, 1.0]) {
            final a = box.rot * pi / 180;
            final v = Offset(sx * box.rect.width / 2, sy * box.rect.height / 2);
            final rv = Offset(v.dx * cos(a) - v.dy * sin(a), v.dx * sin(a) + v.dy * cos(a));
            final sp = ctl.toScreen(box.rect.center + rv);
            canvas.drawCircle(sp, 9, fill);
            canvas.drawCircle(sp, 9, edge);
          }
        }
        if (box.canRotate) {
          final top = ctl.toScreen(ctl.rotateHandleWorld(box));
          final a = box.rot * pi / 180;
          final edgeMid = ctl.toScreen(box.rect.center +
              Offset(-(-box.rect.height / 2) * sin(a), (-box.rect.height / 2) * cos(a)));
          canvas.drawLine(edgeMid, top, line);
          canvas.drawCircle(top, 11, Paint()..color = RigmaColors.blue);
          canvas.drawCircle(top, 11, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Colors.white);
          canvas.drawCircle(top, 3, Paint()..color = Colors.white);
        }
      }
    }

    // Alignment guides
    if (ctl.guides.isNotEmpty) {
      final gp = Paint()
        ..color = const Color(0xFFFF4DA6)
        ..strokeWidth = 1;
      for (final g in ctl.guides) {
        if (g.vertical) {
          final x = ctl.toScreen(Offset(g.pos, 0)).dx;
          canvas.drawLine(Offset(x, 0), Offset(x, 99999), gp);
        } else {
          final y = ctl.toScreen(Offset(0, g.pos)).dy;
          canvas.drawLine(Offset(0, y), Offset(99999, y), gp);
        }
      }
    }

    // Marquee
    final m = ctl.marquee;
    if (m != null) {
      final r = Rect.fromPoints(ctl.toScreen(m.topLeft), ctl.toScreen(m.bottomRight));
      canvas.drawRect(r, Paint()..color = RigmaColors.blue.withValues(alpha: 0.14));
      canvas.drawRect(r, line);
    }

    // Create preview
    final cr = ctl.createRect;
    if (cr != null) {
      final r = Rect.fromPoints(ctl.toScreen(cr.topLeft), ctl.toScreen(cr.bottomRight));
      final prev = Paint()..color = RigmaColors.accent.withValues(alpha: 0.2);
      if (ctl.tool == Tool.ellipse) {
        canvas.drawOval(r, prev);
        canvas.drawOval(r, line);
      } else {
        canvas.drawRect(r, prev);
        canvas.drawRect(r, line);
      }
    }

    // Freehand preview
    if (ctl.drawPoints.length > 1) {
      final p = Path()
        ..moveTo(ctl.toScreen(ctl.drawPoints.first).dx, ctl.toScreen(ctl.drawPoints.first).dy);
      for (final pt in ctl.drawPoints.skip(1)) {
        final sp = ctl.toScreen(pt);
        p.lineTo(sp.dx, sp.dy);
      }
      canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6 * ctl.scale
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ViewPainter old) => true;
}
