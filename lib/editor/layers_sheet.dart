import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/dialogs.dart';
import 'controller.dart';
import 'node.dart';

Future<void> showLayersSheet(BuildContext context, EditorController ctl) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    barrierColor: Colors.black26,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.55,
      minChildSize: 0.25,
      maxChildSize: 0.92,
      builder: (ctx, scroll) => ListenableBuilder(
        listenable: ctl,
        builder: (_, __) => _LayersBody(ctl: ctl, scroll: scroll),
      ),
    ),
  );
}

IconData _iconFor(NodeType t) {
  switch (t) {
    case NodeType.frame:
      return Icons.crop_free_rounded;
    case NodeType.rect:
      return Icons.rectangle_outlined;
    case NodeType.ellipse:
      return Icons.circle_outlined;
    case NodeType.text:
      return Icons.title_rounded;
    case NodeType.button:
      return Icons.smart_button_rounded;
    case NodeType.image:
      return Icons.image_outlined;
    case NodeType.shape:
      return Icons.star_outline_rounded;
    case NodeType.path:
      return Icons.gesture_rounded;
    case NodeType.vector:
      return Icons.category_outlined;
    case NodeType.group:
      return Icons.folder_outlined;
  }
}

class _LayersBody extends StatefulWidget {
  final EditorController ctl;
  final ScrollController scroll;
  const _LayersBody({required this.ctl, required this.scroll});

  @override
  State<_LayersBody> createState() => _LayersBodyState();
}

class _LayersBodyState extends State<_LayersBody> {
  final Set<String> _collapsed = {};

  EditorController get ctl => widget.ctl;

  void _msg(String? m) {
    if (m != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Widget _level(String? parentId, List<Node> list, int depth) {
    final len = list.length;
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: len,
      onReorder: (o, nw) {
        if (nw > o) nw -= 1;
        ctl.reorderIn(parentId, len - 1 - o, len - 1 - nw);
      },
      itemBuilder: (context, i) {
        final n = list[len - 1 - i];
        final open = n.isContainer && n.children.isNotEmpty && !_collapsed.contains(n.id);
        return Column(
          key: ValueKey(n.id),
          children: [
            _row(n, depth, i),
            if (open)
              Padding(
                padding: const EdgeInsets.only(left: 18),
                child: _level(n.id, n.children, depth + 1),
              ),
          ],
        );
      },
    );
  }

  Widget _row(Node n, int depth, int index) {
    final selected = ctl.selection.contains(n.id);
    const btn = BoxConstraints.tightFor(width: 38, height: 42);
    return Material(
      color: selected ? RigmaColors.blue.withValues(alpha: 0.22) : Colors.transparent,
      child: InkWell(
        onTap: () => ctl.multi ? ctl.toggleSelect(n.id) : ctl.selectOnly(n.id),
        child: SizedBox(
          height: 46,
          child: Row(children: [
            ReorderableDragStartListener(
              index: index,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(Icons.drag_indicator_rounded, size: 20, color: RigmaColors.text2),
              ),
            ),
            if (n.isContainer && n.children.isNotEmpty)
              InkWell(
                onTap: () => setState(() {
                  if (!_collapsed.remove(n.id)) _collapsed.add(n.id);
                }),
                child: Icon(_collapsed.contains(n.id) ? Icons.chevron_right_rounded : Icons.expand_more_rounded, size: 22),
              )
            else
              const SizedBox(width: 22),
            const SizedBox(width: 4),
            Icon(n.componentId != null ? Icons.widgets_outlined : _iconFor(n.type), size: 20, color: RigmaColors.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                n.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: n.hidden ? RigmaColors.text2 : Colors.white),
              ),
            ),
            IconButton(
              iconSize: 20,
              padding: EdgeInsets.zero,
              constraints: btn,
              tooltip: n.hidden ? 'Show' : 'Hide',
              icon: Icon(n.hidden ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: n.hidden ? RigmaColors.text2 : Colors.white),
              onPressed: () => ctl.toggleHide(n.id),
            ),
            IconButton(
              iconSize: 20,
              padding: EdgeInsets.zero,
              constraints: btn,
              tooltip: n.locked ? 'Unlock' : 'Lock',
              icon: Icon(n.locked ? Icons.lock_rounded : Icons.lock_open_rounded, color: n.locked ? RigmaColors.accent : RigmaColors.text2),
              onPressed: () => ctl.toggleLock(n.id),
            ),
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              color: RigmaColors.bg2,
              icon: const Icon(Icons.more_vert_rounded, size: 20, color: RigmaColors.text2),
              onSelected: (a) async {
                if (a == 'rename') {
                  final name = await promptText(context, title: 'Rename layer', initial: n.name, action: 'Rename');
                  if (name != null) ctl.rename(n.id, name);
                } else if (a == 'duplicate') {
                  ctl.duplicateNode(n.id);
                } else if (a == 'delete') {
                  ctl.deleteNode(n.id);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('Rename')),
                PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: RigmaColors.danger))),
              ],
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: widget.scroll,
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(children: [
            Text('Layers', style: pixelStyle(22)),
            const Spacer(),
            TextButton.icon(
              onPressed: () => _msg(ctl.groupSelected()),
              icon: const Icon(Icons.folder_copy_outlined, size: 18),
              label: const Text('Group'),
            ),
            TextButton(onPressed: () => _msg(ctl.ungroupSelected()), child: const Text('Ungroup')),
          ]),
        ),
        if (ctl.nodes.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('No layers yet. Pick a tool and draw on the canvas.', style: TextStyle(color: RigmaColors.text2)),
          )
        else
          _level(null, ctl.nodes, 0),
      ],
    );
  }
}
