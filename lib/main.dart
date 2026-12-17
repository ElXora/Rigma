import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_info.dart';
import 'assets/asset_library.dart';
import 'kits/kit_library.dart';
import 'mcp/mcp_service.dart';
import 'screens/app_shell.dart';
import 'services/project_store.dart';
import 'settings/app_settings.dart';
import 'state/kit_scope.dart';
import 'state/library_scope.dart';
import 'state/mcp_scope.dart';
import 'state/settings_scope.dart';
import 'state/store_scope.dart';
import 'theme.dart';

Future<void> main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
    };
    ErrorWidget.builder = (details) => const _FriendlyError();
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: RigmaColors.bg2,
      systemNavigationBarIconBrightness: Brightness.light,
    ));
    final store = ProjectStore();
    final library = AssetLibrary();
    final kits = KitLibrary();
    final settings = AppSettings();
    final mcp = McpService(settings: settings, store: store, library: library, kits: kits);
    runApp(RigmaApp(store: store, library: library, kits: kits, settings: settings, mcp: mcp));
    store.load();
    library.load();
    kits.load();
    await settings.load();
    await mcp.init();
  }, (error, stack) {
    debugPrint('Unhandled error: $error\n$stack');
  });
}

class RigmaApp extends StatelessWidget {
  final ProjectStore store;
  final AssetLibrary library;
  final KitLibrary kits;
  final AppSettings settings;
  final McpService mcp;
  const RigmaApp({super.key, required this.store, required this.library, required this.kits, required this.settings, required this.mcp});

  @override
  Widget build(BuildContext context) {
    return SettingsScope(
      settings: settings,
      child: StoreScope(
        store: store,
        child: LibraryScope(
          library: library,
          child: KitScope(
            kits: kits,
            child: McpScope(
              service: mcp,
              child: MaterialApp(
                title: kAppName,
                debugShowCheckedModeBanner: false,
                theme: buildRigmaTheme(),
                home: const AppShell(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown instead of the red error screen if a widget fails to build.
class _FriendlyError extends StatelessWidget {
  const _FriendlyError();

  @override
  Widget build(BuildContext context) {
    return const Material(
      color: RigmaColors.bg,
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Something went wrong drawing this screen. Go back and try again.',
              textAlign: TextAlign.center, style: TextStyle(color: RigmaColors.text2)),
        ),
      ),
    );
  }
}
