import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:rigma/editor/node.dart';

void main() {
  test('node JSON round trip keeps nested children', () {
    final child = Node.create(NodeType.rect, const Rect.fromLTWH(10, 20, 30, 40), name: 'A');
    final group = Node(type: NodeType.group, name: 'G', children: [child]);
    final back = Node.fromJson(group.toJson());
    expect(back.children.length, 1);
    expect(back.children.first.name, 'A');
    expect(back.rect, const Rect.fromLTWH(10, 20, 30, 40));
  });

  test('scaleFrom maps a subtree between rects', () {
    final n = Node.create(NodeType.rect, const Rect.fromLTWH(0, 0, 100, 100));
    n.scaleFrom(const Rect.fromLTWH(0, 0, 100, 100), const Rect.fromLTWH(50, 50, 200, 200));
    expect(n.rect, const Rect.fromLTWH(50, 50, 200, 200));
  });
}
