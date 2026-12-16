import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:rigma/kits/kit_library.dart';

void main() {
  test('all templates load with a valid canvas size and layers', () {
    final j = jsonDecode(File('assets/templates/rigma-templates.json').readAsStringSync()) as Map<String, dynamic>;
    final list = (j['templates'] as List).map((e) => UiTemplate.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    expect(list.length, 20);
    for (final t in list) {
      expect(t.w, greaterThan(0), reason: t.id);
      expect(t.nodes, isNotEmpty, reason: t.id);
    }
  });

  test('component instance is scaled into the target rect and linked', () {
    final j = jsonDecode(File('assets/templates/rigma-components.json').readAsStringSync()) as Map<String, dynamic>;
    final comps = (j['components'] as List).map((e) => UiComponent.fromJson(Map<String, dynamic>.from(e as Map), builtin: true)).toList();
    final c = comps.firstWhere((x) => x.id == 'popup');
    final node = c.instantiate(const Rect.fromLTWH(100, 200, 400, 260));
    expect(node.componentId, 'popup');
    expect(node.rect.left, closeTo(100, 0.01));
    expect(node.rect.width, closeTo(400, 0.5));
    expect(c.root.id == node.id, isFalse);
  });
}
