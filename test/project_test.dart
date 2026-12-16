import 'package:flutter_test/flutter_test.dart';
import 'package:rigma/models/project.dart';

void main() {
  test('project JSON round trip keeps fields', () {
    final now = DateTime.now();
    final p = RigmaProject(id: 'a1', name: 'Shop UI', width: 1920, height: 1080, createdAt: now, updatedAt: now);
    final back = RigmaProject.fromJson(p.toJson());
    expect(back.name, 'Shop UI');
    expect(back.sizeLabel, '1920 \u00D7 1080');
    expect(back.isLandscape, isTrue);
  });

  test('rejects files that are not Rigma projects', () {
    expect(() => RigmaProject.fromJson({'format': 'something-else'}), throwsFormatException);
  });
}
