import 'package:flutter/widgets.dart';

import '../kits/kit_library.dart';

class KitScope extends InheritedNotifier<KitLibrary> {
  const KitScope({super.key, required KitLibrary kits, required super.child}) : super(notifier: kits);

  static KitLibrary of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<KitScope>()!.notifier!;

  static KitLibrary read(BuildContext context) => context.getInheritedWidgetOfExactType<KitScope>()!.notifier!;
}
