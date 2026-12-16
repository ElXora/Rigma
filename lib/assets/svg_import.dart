import 'dart:math';

import 'package:xml/xml.dart';

class SvgResult {
  final Map<String, dynamic> asset;
  final List<String> warnings;
  SvgResult(this.asset, this.warnings);
}

const _named = <String, int>{
  'black': 0x000000, 'white': 0xFFFFFF, 'red': 0xFF0000, 'green': 0x008000, 'blue': 0x0000FF,
  'yellow': 0xFFFF00, 'orange': 0xFFA500, 'purple': 0x800080, 'gray': 0x808080, 'grey': 0x808080,
  'pink': 0xFFC0CB, 'cyan': 0x00FFFF, 'magenta': 0xFF00FF, 'brown': 0xA52A2A, 'gold': 0xFFD700,
  'silver': 0xC0C0C0, 'lime': 0x00FF00, 'navy': 0x000080, 'teal': 0x008080, 'maroon': 0x800000,
};

double? _num(String? s) {
  if (s == null) return null;
  final m = RegExp(r'[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?').firstMatch(s.trim());
  return m == null ? null : double.tryParse(m.group(0)!);
}

/// Returns ARGB, or null for "none"/unsupported.
int? _color(String? raw, double alpha) {
  if (raw == null) return null;
  final s = raw.trim().toLowerCase();
  if (s.isEmpty || s == 'none' || s == 'transparent') return null;
  int? rgb;
  var a = alpha;
  if (s == 'currentcolor') {
    rgb = 0x000000;
  } else if (s.startsWith('#')) {
    var h = s.substring(1);
    if (h.length == 3 || h.length == 4) h = h.split('').map((c) => '$c$c').join();
    if (h.length == 6 || h.length == 8) {
      rgb = int.tryParse(h.substring(0, 6), radix: 16);
      if (h.length == 8) a *= (int.tryParse(h.substring(6), radix: 16) ?? 255) / 255;
    }
  } else if (s.startsWith('rgb')) {
    final nums = RegExp(r'[\d.]+%?').allMatches(s).map((m) => m.group(0)!).toList();
    if (nums.length >= 3) {
      int ch(String v) => v.endsWith('%') ? (double.parse(v.substring(0, v.length - 1)) * 2.55).round() : double.parse(v).round();
      rgb = (ch(nums[0]).clamp(0, 255).toInt() << 16) | (ch(nums[1]).clamp(0, 255).toInt() << 8) | ch(nums[2]).clamp(0, 255).toInt();
      if (nums.length >= 4) a *= double.parse(nums[3]);
    }
  } else {
    rgb = _named[s];
  }
  if (rgb == null) return null;
  return ((a.clamp(0.0, 1.0) * 255).round() << 24) | rgb;
}

Map<String, String> _styleOf(XmlElement e) {
  final m = <String, String>{};
  for (final a in e.attributes) {
    m[a.name.local] = a.value;
  }
  final st = e.getAttribute('style');
  if (st != null) {
    for (final part in st.split(';')) {
      final i = part.indexOf(':');
      if (i > 0) m[part.substring(0, i).trim()] = part.substring(i + 1).trim();
    }
  }
  return m;
}

class _St {
  final String fill;
  final String stroke;
  final double sw;
  final double opacity;
  final double fillOp;
  final double strokeOp;
  const _St(this.fill, this.stroke, this.sw, this.opacity, this.fillOp, this.strokeOp);

  _St over(Map<String, String> m) => _St(
        m['fill'] ?? fill,
        m['stroke'] ?? stroke,
        _num(m['stroke-width']) ?? sw,
        opacity * (_num(m['opacity']) ?? 1),
        _num(m['fill-opacity']) ?? fillOp,
        _num(m['stroke-opacity']) ?? strokeOp,
      );
}

String _n(double v) => v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

String _rectPath(double x, double y, double w, double h, double rx, double ry) {
  rx = min(rx, w / 2);
  ry = min(ry, h / 2);
  if (rx <= 0 || ry <= 0) return 'M${_n(x)} ${_n(y)}H${_n(x + w)}V${_n(y + h)}H${_n(x)}Z';
  return 'M${_n(x + rx)} ${_n(y)}H${_n(x + w - rx)}A${_n(rx)} ${_n(ry)} 0 0 1 ${_n(x + w)} ${_n(y + ry)}'
      'V${_n(y + h - ry)}A${_n(rx)} ${_n(ry)} 0 0 1 ${_n(x + w - rx)} ${_n(y + h)}H${_n(x + rx)}'
      'A${_n(rx)} ${_n(ry)} 0 0 1 ${_n(x)} ${_n(y + h - ry)}V${_n(y + ry)}A${_n(rx)} ${_n(ry)} 0 0 1 ${_n(x + rx)} ${_n(y)}Z';
}

String _ellipsePath(double cx, double cy, double rx, double ry) =>
    'M${_n(cx - rx)} ${_n(cy)}A${_n(rx)} ${_n(ry)} 0 1 0 ${_n(cx + rx)} ${_n(cy)}A${_n(rx)} ${_n(ry)} 0 1 0 ${_n(cx - rx)} ${_n(cy)}Z';

/// Converts a (simple) SVG document into a Rigma asset JSON map.
/// Supported: path, rect, circle, ellipse, line, polygon, polyline, g, solid colors, linear/radial gradients (2 stops),
/// opacity. Not supported: transforms, text, filters, masks, clip paths, <use>.
SvgResult svgToAsset(String svg, String id, String name) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(svg);
  } on XmlException {
    throw const FormatException('That file is not a valid SVG.');
  }
  final root = doc.rootElement;
  if (root.name.local != 'svg') throw const FormatException('That file is not an SVG.');

  var vx = 0.0, vy = 0.0, vw = 0.0, vh = 0.0;
  final vb = root.getAttribute('viewBox');
  if (vb != null) {
    final p = vb.trim().split(RegExp(r'[\s,]+')).map(double.tryParse).toList();
    if (p.length == 4 && p.every((e) => e != null)) {
      vx = p[0]!;
      vy = p[1]!;
      vw = p[2]!;
      vh = p[3]!;
    }
  }
  if (vw <= 0 || vh <= 0) {
    vw = _num(root.getAttribute('width')) ?? 100;
    vh = _num(root.getAttribute('height')) ?? 100;
  }

  final warnings = <String>[];
  final warned = <String>{};
  void warn(String m) {
    if (warned.add(m)) warnings.add(m);
  }

  // Gradients
  final grads = <String, Map<String, dynamic>>{};
  for (final g in root.descendants.whereType<XmlElement>()) {
    final tag = g.name.local;
    if (tag != 'linearGradient' && tag != 'radialGradient') continue;
    final gid = g.getAttribute('id');
    if (gid == null) continue;
    final stops = g.childElements.where((e) => e.name.local == 'stop').toList();
    if (stops.isEmpty) continue;
    int? stopColor(XmlElement s) {
      final m = _styleOf(s);
      return _color(m['stop-color'] ?? '#000000', _num(m['stop-opacity']) ?? 1);
    }

    final c1 = stopColor(stops.first), c2 = stopColor(stops.last);
    var angle = 90.0;
    if (tag == 'linearGradient') {
      final x1 = _num(g.getAttribute('x1')) ?? 0, y1 = _num(g.getAttribute('y1')) ?? 0;
      final x2 = _num(g.getAttribute('x2')) ?? 1, y2 = _num(g.getAttribute('y2')) ?? 0;
      angle = atan2(y2 - y1, x2 - x1) * 180 / pi;
    }
    if (c1 != null) grads[gid] = {'c1': c1, 'c2': c2 ?? c1, 'angle': angle};
  }

  final shapes = <Map<String, dynamic>>[];

  void add(String d, _St st) {
    if (shapes.length >= 150) {
      warn('Only the first 150 shapes were imported.');
      return;
    }
    final shape = <String, dynamic>{'d': d};
    final f = st.fill.trim();
    if (f.startsWith('url(')) {
      final gid = RegExp(r'#([^)\s]+)').firstMatch(f)?.group(1);
      final g = gid == null ? null : grads[gid];
      if (g != null) {
        shape['fill'] = g['c1'];
        shape['fill2'] = g['c2'];
        shape['angle'] = g['angle'];
      } else {
        warn('A gradient could not be read and was skipped.');
      }
    } else {
      final c = _color(f, st.fillOp * st.opacity);
      if (c != null) shape['fill'] = c;
    }
    final sc = st.stroke.trim();
    final stroke = sc.startsWith('url(') ? null : _color(sc, st.strokeOp * st.opacity);
    if (stroke != null && st.sw > 0) {
      shape['stroke'] = stroke;
      shape['sw'] = st.sw;
    }
    if (shape['fill'] == null && shape['stroke'] == null) return;
    shapes.add(shape);
  }

  void walk(XmlElement e, _St parent) {
    final m = _styleOf(e);
    if (m.containsKey('transform')) warn('Transforms were ignored; some shapes may be misplaced.');
    final st = parent.over(m);
    switch (e.name.local) {
      case 'svg':
      case 'g':
      case 'a':
        for (final c in e.childElements) {
          walk(c, st);
        }
        break;
      case 'path':
        final d = m['d'];
        if (d != null) add(d, st);
        break;
      case 'rect':
        final w = _num(m['width']) ?? 0, h = _num(m['height']) ?? 0;
        var rx = _num(m['rx']), ry = _num(m['ry']);
        rx ??= ry ?? 0;
        ry ??= rx;
        if (w > 0 && h > 0) add(_rectPath(_num(m['x']) ?? 0, _num(m['y']) ?? 0, w, h, rx, ry), st);
        break;
      case 'circle':
        final r = _num(m['r']) ?? 0;
        if (r > 0) add(_ellipsePath(_num(m['cx']) ?? 0, _num(m['cy']) ?? 0, r, r), st);
        break;
      case 'ellipse':
        final rx = _num(m['rx']) ?? 0, ry = _num(m['ry']) ?? 0;
        if (rx > 0 && ry > 0) add(_ellipsePath(_num(m['cx']) ?? 0, _num(m['cy']) ?? 0, rx, ry), st);
        break;
      case 'line':
        add('M${_n(_num(m['x1']) ?? 0)} ${_n(_num(m['y1']) ?? 0)}L${_n(_num(m['x2']) ?? 0)} ${_n(_num(m['y2']) ?? 0)}',
            _St('none', st.stroke == 'none' ? '#000000' : st.stroke, st.sw, st.opacity, st.fillOp, st.strokeOp));
        break;
      case 'polygon':
      case 'polyline':
        final nums = RegExp(r'[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?')
            .allMatches(m['points'] ?? '')
            .map((x) => double.parse(x.group(0)!))
            .toList();
        if (nums.length >= 4) {
          final b = StringBuffer('M${_n(nums[0])} ${_n(nums[1])}');
          for (var i = 2; i + 1 < nums.length; i += 2) {
            b.write('L${_n(nums[i])} ${_n(nums[i + 1])}');
          }
          if (e.name.local == 'polygon') b.write('Z');
          add(b.toString(), st);
        }
        break;
      case 'defs':
      case 'linearGradient':
      case 'radialGradient':
      case 'clipPath':
      case 'mask':
      case 'title':
      case 'desc':
      case 'metadata':
      case 'style':
        break;
      default:
        warn('Some elements (${e.name.local}) are not supported and were skipped.');
    }
  }

  walk(root, const _St('#000000', 'none', 1, 1, 1, 1));
  if (shapes.isEmpty) throw const FormatException('No supported shapes were found in that SVG.');

  return SvgResult({
    'id': id,
    'name': name,
    'category': 'Imported',
    'tags': ['svg', 'imported'],
    'w': vw,
    'h': vh,
    'vx': vx,
    'vy': vy,
    'shapes': shapes,
  }, warnings);
}
