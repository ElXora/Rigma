import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_info.dart';
import 'screens/app_shell.dart';
import 'assets/asset_library.dart';
import 'kits/kit_library.dart';
import 'services/project_store.dart';
import 'state/kit_scope.dart';
import 'state/library_scope.dart';
import 'state/store_scope.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: RigmaColors.bg2,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  final store = ProjectStore();
  final library = AssetLibrary();
  final kits = KitLibrary();
  runApp(RigmaApp(store: store, library: library, kits: kits));
  store.load();
  library.load();
  kits.load();
}

class RigmaApp extends StatelessWidget {
  final ProjectStore store;
  final AssetLibrary library;
  final KitLibrary kits;
  const RigmaApp({super.key, required this.store, required this.library, required this.kits});

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: store,
      child: LibraryScope(
        library: library,
        child: KitScope(
          kits: kits,
          child: MaterialApp(
            title: kAppName,
            debugShowCheckedModeBanner: false,
            theme: buildRigmaTheme(),
            home: const AppShell(),
          ),
        ),
      ),
    );
  }
}
