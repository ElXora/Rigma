import 'package:flutter/widgets.dart';

import '../mcp/mcp_service.dart';

class McpScope extends InheritedNotifier<McpService> {
  const McpScope({super.key, required McpService service, required super.child}) : super(notifier: service);

  static McpService of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<McpScope>()!.notifier!;

  static McpService read(BuildContext context) => context.getInheritedWidgetOfExactType<McpScope>()!.notifier!;
}
