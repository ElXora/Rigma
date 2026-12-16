import 'package:flutter/widgets.dart';

import '../assets/asset_library.dart';

class LibraryScope extends InheritedNotifier<AssetLibrary> {
  const LibraryScope({super.key, required AssetLibrary library, required super.child}) : super(notifier: library);

  static AssetLibrary of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LibraryScope>()!.notifier!;

  static AssetLibrary read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LibraryScope>()!.notifier!;
}
