class CanvasPreset {
  final String label;
  final int width;
  final int height;
  const CanvasPreset(this.label, this.width, this.height);
  String get sizeLabel => '$width \u00D7 $height';
}

const List<CanvasPreset> kCanvasPresets = [
  CanvasPreset('Landscape HD', 1920, 1080),
  CanvasPreset('Landscape', 1280, 720),
  CanvasPreset('Portrait HD', 1080, 1920),
  CanvasPreset('Portrait', 720, 1280),
];

class RigmaProject {
  final String id;
  String name;
  int width;
  int height;
  final DateTime createdAt;
  DateTime updatedAt;

  /// Scene graph (layers, elements). Empty in Phase 1, filled by the editor in Phase 2.
  Map<String, dynamic> document;

  RigmaProject({
    required this.id,
    required this.name,
    required this.width,
    required this.height,
    required this.createdAt,
    required this.updatedAt,
    Map<String, dynamic>? document,
  }) : document = document ?? <String, dynamic>{'elements': <dynamic>[]};

  String get sizeLabel => '$width \u00D7 $height';
  bool get isLandscape => width >= height;

  Map<String, dynamic> toJson() => {
        'format': 'rigma-project',
        'version': 1,
        'id': id,
        'name': name,
        'width': width,
        'height': height,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'document': document,
      };

  factory RigmaProject.fromJson(Map<String, dynamic> j) {
    if (j['format'] != 'rigma-project') {
      throw const FormatException('This file is not a Rigma project.');
    }
    return RigmaProject(
      id: j['id'] as String,
      name: j['name'] as String,
      width: j['width'] as int,
      height: j['height'] as int,
      createdAt: DateTime.parse(j['createdAt'] as String),
      updatedAt: DateTime.parse(j['updatedAt'] as String),
      document: Map<String, dynamic>.from(j['document'] as Map? ?? {'elements': []}),
    );
  }
}

String timeAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays == 1) return 'Yesterday';
  if (d.inDays < 7) return '${d.inDays} days ago';
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${m[t.month - 1]} ${t.day}, ${t.year}';
}
