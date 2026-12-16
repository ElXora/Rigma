import 'package:flutter/widgets.dart';

import '../services/project_store.dart';

class StoreScope extends InheritedNotifier<ProjectStore> {
  const StoreScope({super.key, required ProjectStore store, required super.child}) : super(notifier: store);

  static ProjectStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  /// Reads the store without rebuilding when it changes (safe in initState).
  static ProjectStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
