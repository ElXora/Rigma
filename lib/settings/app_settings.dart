import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../mcp/mcp_server.dart';
import '../roblox/exporter.dart';

/// User preferences, saved as settings.json next to the projects.
class AppSettings extends ChangeNotifier {
  ExportLayout exportLayout = ExportLayout.scale;
  bool snapGrid = true;
  bool showGrid = true;
  bool showGuides = true;

  bool mcpEnabled = false;
  int mcpPort = 8765;
  String mcpToken = '';
  bool mcpRead = true;
  bool mcpEdit = true;
  bool mcpExport = true;

  bool loaded = false;
  File? _file;

  bool allows(String permission) {
    switch (permission) {
      case 'read':
        return mcpRead;
      case 'edit':
        return mcpEdit;
      case 'export':
        return mcpExport;
    }
    return false;
  }

  Future<void> load() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      _file = File('${docs.path}/settings.json');
      if (await _file!.exists()) {
        final j = jsonDecode(await _file!.readAsString()) as Map<String, dynamic>;
        exportLayout = j['exportLayout'] == 'offset' ? ExportLayout.offset : ExportLayout.scale;
        snapGrid = j['snapGrid'] as bool? ?? true;
        showGrid = j['showGrid'] as bool? ?? true;
        showGuides = j['showGuides'] as bool? ?? true;
        mcpEnabled = j['mcpEnabled'] as bool? ?? false;
        mcpPort = (j['mcpPort'] as num?)?.toInt() ?? 8765;
        mcpToken = j['mcpToken'] as String? ?? '';
        mcpRead = j['mcpRead'] as bool? ?? true;
        mcpEdit = j['mcpEdit'] as bool? ?? true;
        mcpExport = j['mcpExport'] as bool? ?? true;
      }
    } catch (_) {
      // Fall back to defaults.
    }
    if (mcpToken.isEmpty) {
      mcpToken = McpServer.generateToken();
      await save();
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> save() async {
    try {
      await _file?.writeAsString(
        jsonEncode({
          'exportLayout': exportLayout.name,
          'snapGrid': snapGrid,
          'showGrid': showGrid,
          'showGuides': showGuides,
          'mcpEnabled': mcpEnabled,
          'mcpPort': mcpPort,
          'mcpToken': mcpToken,
          'mcpRead': mcpRead,
          'mcpEdit': mcpEdit,
          'mcpExport': mcpExport,
        }),
        flush: true,
      );
    } catch (_) {}
  }

  /// Change settings, then save and notify listeners.
  void update(void Function(AppSettings s) change) {
    change(this);
    notifyListeners();
    save();
  }
}
