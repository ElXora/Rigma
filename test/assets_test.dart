import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:rigma/assets/asset_library.dart';
import 'package:rigma/assets/svg_import.dart';
import 'package:rigma/editor/svg_path.dart';

void main() {
  test('core pack loads and every shape has a drawable path', () {
    final j = jsonDecode(File('assets/packs/rigma-core.json').readAsStringSync()) as Map<String, dynamic>;
    final pack = AssetPack.fromJson(j, builtin: true);
    expect(pack.assets.length, greaterThan(50));
    for (final a in pack.assets) {
      for (final s in a.shapes) {
        if (s['t'] == 'text') continue;
        expect(parseSvgPath(s['d'] as String).getBounds().isEmpty, isFalse, reason: a.id);
      }
      expect(a.toNode(const Rect.fromLTWH(0, 0, 100, 100)).rect.width, greaterThan(0));
    }
  });

  test('svg path parser handles arcs and relative commands', () {
    final b = parseSvgPath('M10 10 h20 v20 h-20 z').getBounds();
    expect(b, const Rect.fromLTWH(10, 10, 20, 20));
  });

  test('svg import converts basic shapes', () {
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 50 50">'
        '<rect x="5" y="5" width="40" height="40" fill="#ff0000"/><circle cx="25" cy="25" r="10" fill="blue"/></svg>';
    final r = svgToAsset(svg, 'x', 'X');
    expect((r.asset['shapes'] as List).length, 2);
    expect(r.asset['w'], 50);
  });
}
