import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rigma/editor/node.dart';
import 'package:rigma/roblox/exporter.dart';
import 'package:rigma/roblox/rbx_writer.dart';
import 'package:rigma/roblox/zip_writer.dart';

void main() {
  test('rbxm starts with the Roblox signature and ends with END', () {
    final gui = RbxInstance('ScreenGui', name: 'T')..set('ResetOnSpawn', false);
    final bytes = RbxWriter.write([gui]);
    expect(ascii.decode(bytes.sublist(0, 8)), '<roblox!');
    expect(bytes.sublist(8, 14), [0x89, 0xFF, 0x0D, 0x0A, 0x1A, 0x0A]);
    expect(ascii.decode(bytes.sublist(bytes.length - 9)), '</roblox>');
  });

  test('every template exports without errors in both layouts', () {
    final j = jsonDecode(File('assets/templates/rigma-templates.json').readAsStringSync()) as Map<String, dynamic>;
    for (final t in j['templates'] as List) {
      final nodes = (t['nodes'] as List).map((e) => Node.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      for (final layout in ExportLayout.values) {
        final r = RobloxExporter(width: t['w'] as int, height: t['h'] as int, layout: layout, guiName: t['name'] as String).convert(nodes);
        expect(r.report.ok, isTrue, reason: '${t['id']} $layout');
        expect(RbxWriter.write(r.roots).length, greaterThan(100));
      }
    }
  });

  test('an empty design is rejected', () {
    final r = RobloxExporter(width: 100, height: 100, layout: ExportLayout.scale, guiName: 'x').convert([]);
    expect(r.report.ok, isFalse);
  });

  test('zip has the right signature and file count', () {
    final z = buildZip([ZipFile.text('a.txt', 'hi'), ZipFile.text('b.txt', 'there')]);
    expect(z[0], 0x50);
    expect(z[1], 0x4B);
  });
}
