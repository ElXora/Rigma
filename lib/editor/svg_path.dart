import 'dart:ui';

final RegExp _tok = RegExp(r'[MmLlHhVvCcSsQqTtAaZz]|[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?');
final RegExp _isCmd = RegExp(r'^[A-Za-z]$');

/// Parses SVG path data (M L H V C S Q T A Z, absolute and relative) into a [Path].
/// Malformed data returns whatever was parsed before the problem.
Path parseSvgPath(String d) {
  final path = Path();
  final t = _tok.allMatches(d).map((m) => m.group(0)!).toList();
  var i = 0;
  double next() {
    if (i >= t.length || _isCmd.hasMatch(t[i])) throw const FormatException('path');
    return double.parse(t[i++]);
  }

  double cx = 0, cy = 0, sx = 0, sy = 0; // current point, subpath start
  double lx = 0, ly = 0; // last control point
  String lastC = '';
  var cmd = '';
  try {
    while (i < t.length) {
      if (_isCmd.hasMatch(t[i])) {
        cmd = t[i++];
      } else if (cmd.isEmpty) {
        break;
      }
      final rel = cmd == cmd.toLowerCase();
      final c = cmd.toUpperCase();
      final ox = rel ? cx : 0.0, oy = rel ? cy : 0.0;
      switch (c) {
        case 'M':
          final x = next() + ox, y = next() + oy;
          path.moveTo(x, y);
          cx = sx = x;
          cy = sy = y;
          cmd = rel ? 'l' : 'L';
          break;
        case 'L':
          final x = next() + ox, y = next() + oy;
          path.lineTo(x, y);
          cx = x;
          cy = y;
          break;
        case 'H':
          final x = next() + ox;
          path.lineTo(x, cy);
          cx = x;
          break;
        case 'V':
          final y = next() + oy;
          path.lineTo(cx, y);
          cy = y;
          break;
        case 'C':
          final x1 = next() + ox, y1 = next() + oy, x2 = next() + ox, y2 = next() + oy;
          final x = next() + ox, y = next() + oy;
          path.cubicTo(x1, y1, x2, y2, x, y);
          lx = x2;
          ly = y2;
          cx = x;
          cy = y;
          break;
        case 'S':
          final x2 = next() + ox, y2 = next() + oy;
          final x = next() + ox, y = next() + oy;
          final refl = lastC == 'C' || lastC == 'S';
          final x1 = refl ? 2 * cx - lx : cx, y1 = refl ? 2 * cy - ly : cy;
          path.cubicTo(x1, y1, x2, y2, x, y);
          lx = x2;
          ly = y2;
          cx = x;
          cy = y;
          break;
        case 'Q':
          final x1 = next() + ox, y1 = next() + oy;
          final x = next() + ox, y = next() + oy;
          path.quadraticBezierTo(x1, y1, x, y);
          lx = x1;
          ly = y1;
          cx = x;
          cy = y;
          break;
        case 'T':
          final x = next() + ox, y = next() + oy;
          final refl = lastC == 'Q' || lastC == 'T';
          final x1 = refl ? 2 * cx - lx : cx, y1 = refl ? 2 * cy - ly : cy;
          path.quadraticBezierTo(x1, y1, x, y);
          lx = x1;
          ly = y1;
          cx = x;
          cy = y;
          break;
        case 'A':
          final rx = next(), ry = next(), rot = next();
          final large = next() != 0, sweep = next() != 0;
          final x = next() + ox, y = next() + oy;
          if (rx == 0 || ry == 0) {
            path.lineTo(x, y);
          } else {
            path.arcToPoint(Offset(x, y),
                radius: Radius.elliptical(rx.abs(), ry.abs()), rotation: rot, largeArc: large, clockwise: sweep);
          }
          cx = x;
          cy = y;
          break;
        case 'Z':
          path.close();
          cx = sx;
          cy = sy;
          break;
        default:
          return path;
      }
      lastC = c;
    }
  } on FormatException {
    // Keep the partial path.
  }
  return path;
}
