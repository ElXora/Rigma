import 'package:flutter_test/flutter_test.dart';
import 'package:rigma/editor/node.dart';
import 'package:rigma/mcp/design_ops.dart';

void main() {
  test('add, update, group and delete layers', () {
    final nodes = <Node>[];
    final ops = DesignOps(nodes, 1920, 1080);
    final a = ops.add({'type': 'rect', 'x': 10, 'y': 10, 'width': 100, 'height': 50, 'fill': '#FF0000'});
    final b = ops.add({'type': 'text', 'text': 'Hi'});
    expect(a.fill, 0xFFFF0000);
    ops.update(b.id, {'font_size': 40, 'text_align': 'left'});
    expect(b.fontSize, 40);
    final g = ops.group([a.id, b.id], 'Pair');
    expect(g.children.length, 2);
    ops.delete(g.id);
    expect(nodes, isEmpty);
  });

  test('bad input gives readable errors', () {
    final ops = DesignOps(<Node>[], 100, 100);
    expect(() => ops.add({'type': 'banana'}), throwsArgumentError);
    expect(() => parseColor('nope'), throwsArgumentError);
  });
}
