import 'package:flutter/foundation.dart';

import '../assets/asset_library.dart';
import '../editor/controller.dart';
import '../kits/kit_library.dart';
import '../services/project_store.dart';
import '../settings/app_settings.dart';
import 'mcp_server.dart';
import 'rigma_backend.dart';

/// Owns the MCP server, wires it to the app, and tracks the editor that is currently open.
class McpService extends ChangeNotifier {
  final AppSettings settings;
  final ProjectStore store;
  final AssetLibrary library;
  final KitLibrary kits;
  late final RigmaBackend backend;
  late final McpServer server;

  /// The editor that is open right now, so AI edits show up live. Null when no editor is open.
  EditorController? activeEditor;
  String? lastError;

  McpService({required this.settings, required this.store, required this.library, required this.kits}) {
    backend = RigmaBackend(this);
    server = McpServer(
      backend: backend,
      tokenProvider: () => settings.mcpToken,
      isAllowed: settings.allows,
    )..addListener(notifyListeners);
  }

  /// Starts the server at launch if it was left on.
  Future<void> init() async {
    if (settings.mcpEnabled) await _start();
  }

  Future<void> _start() async {
    try {
      await server.start(settings.mcpPort);
      lastError = null;
    } catch (e) {
      lastError = 'Could not start on port ${settings.mcpPort}: $e';
      settings.update((s) => s.mcpEnabled = false);
    }
    notifyListeners();
  }

  Future<void> setEnabled(bool on) async {
    settings.update((s) => s.mcpEnabled = on);
    if (on) {
      await _start();
    } else {
      await server.stop();
      lastError = null;
    }
    notifyListeners();
  }

  Future<void> setPort(int port) async {
    settings.update((s) => s.mcpPort = port);
    if (server.running) {
      await server.stop();
      await _start();
    }
  }

  void regenerateToken() {
    settings.update((s) => s.mcpToken = McpServer.generateToken());
  }
}
