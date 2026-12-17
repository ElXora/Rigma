import 'package:flutter/widgets.dart';

import '../settings/app_settings.dart';

class SettingsScope extends InheritedNotifier<AppSettings> {
  const SettingsScope({super.key, required AppSettings settings, required super.child}) : super(notifier: settings);

  static AppSettings of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SettingsScope>()!.notifier!;

  static AppSettings read(BuildContext context) => context.getInheritedWidgetOfExactType<SettingsScope>()!.notifier!;
}
