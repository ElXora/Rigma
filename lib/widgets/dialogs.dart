import 'package:flutter/material.dart';

import '../theme.dart';

Future<String?> promptText(BuildContext context,
    {required String title, required String initial, required String action}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _PromptDialog(title: title, initial: initial, action: action),
  );
}

class _PromptDialog extends StatefulWidget {
  final String title;
  final String initial;
  final String action;
  const _PromptDialog({required this.title, required this.initial, required this.action});

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  late final TextEditingController _c = TextEditingController(text: widget.initial);

  @override
  void initState() {
    super.initState();
    _c.selection = TextSelection(baseOffset: 0, extentOffset: widget.initial.length);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _c.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: RigmaColors.bg2,
      title: Text(widget.title, style: pixelStyle(20)),
      content: TextField(
        controller: _c,
        autofocus: true,
        maxLength: 60,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: Text(widget.action)),
      ],
    );
  }
}

Future<bool> confirm(BuildContext context,
    {required String title, required String message, required String action}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: RigmaColors.bg2,
      title: Text(title, style: pixelStyle(20)),
      content: Text(message, style: const TextStyle(color: RigmaColors.text2)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: RigmaColors.danger),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return r ?? false;
}
