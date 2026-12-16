import 'dart:math';

import 'package:flutter/material.dart';

import '../models/project.dart';
import '../state/store_scope.dart';
import '../theme.dart';

/// Shows the rendered preview saved by the editor, or a canvas outline for new projects.
class ProjectThumb extends StatelessWidget {
  final RigmaProject project;
  const ProjectThumb({super.key, required this.project});

  @override
  Widget build(BuildContext context) {
    final file = StoreScope.of(context).thumbFile(project.id);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: _ThumbPainter(project.width, project.height, file == null)),
          if (file != null)
            Padding(
              padding: const EdgeInsets.all(6),
              child: Image.file(file, key: ValueKey(project.updatedAt), fit: BoxFit.contain, gaplessPlayback: true),
            ),
        ],
      ),
    );
  }
}

class _ThumbPainter extends CustomPainter {
  final int w;
  final int h;
  final bool grid;
  _ThumbPainter(this.w, this.h, this.grid);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = RigmaColors.bg);
    final pad = size.shortestSide * 0.14;
    final s = min((size.width - pad * 2) / w, (size.height - pad * 2) / h);
    final r = Rect.fromCenter(center: size.center(Offset.zero), width: w * s, height: h * s);
    canvas.drawRect(r, Paint()..color = RigmaColors.panel);
    if (grid) {
      final g = Paint()
        ..color = RigmaColors.border.withValues(alpha: 0.7)
        ..strokeWidth = 1;
      final step = r.shortestSide / 5;
      for (double x = r.left + step; x < r.right - 1; x += step) {
        canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), g);
      }
      for (double y = r.top + step; y < r.bottom - 1; y += step) {
        canvas.drawLine(Offset(r.left, y), Offset(r.right, y), g);
      }
    }
    canvas.drawRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = RigmaColors.blue
          ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(_ThumbPainter old) => old.w != w || old.h != h || old.grid != grid;
}
