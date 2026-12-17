import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../models/project.dart';
import '../state/store_scope.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import '../widgets/new_project_sheet.dart';
import '../editor/node.dart';
import 'editor_screen.dart';
import 'export_screen.dart';

void showMessage(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

Future<void> openProject(BuildContext context, RigmaProject p) async {
  final store = StoreScope.of(context);
  try {
    await store.touch(p.id);
  } catch (_) {}
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EditorScreen(projectId: p.id)));
}

Future<void> startNewProject(BuildContext context) async {
  final store = StoreScope.of(context);
  final req = await showModalBottomSheet<NewProjectRequest>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const NewProjectSheet(),
  );
  if (req == null || !context.mounted) return;
  try {
    final p = await store.create(name: req.name, width: req.width, height: req.height);
    if (!context.mounted) return;
    await openProject(context, p);
  } catch (e) {
    if (context.mounted) showMessage(context, 'Could not create project: $e');
  }
}

Future<void> renameProject(BuildContext context, RigmaProject p) async {
  final store = StoreScope.of(context);
  final name = await promptText(context, title: 'Rename project', initial: p.name, action: 'Rename');
  if (name == null || name.isEmpty || name == p.name) return;
  try {
    await store.rename(p.id, name);
  } catch (e) {
    if (context.mounted) showMessage(context, 'Could not rename: $e');
  }
}

Future<void> duplicateProject(BuildContext context, RigmaProject p) async {
  final store = StoreScope.of(context);
  try {
    await store.duplicate(p.id);
    if (context.mounted) showMessage(context, 'Duplicated "${p.name}"');
  } catch (e) {
    if (context.mounted) showMessage(context, 'Could not duplicate: $e');
  }
}

Future<void> deleteProject(BuildContext context, RigmaProject p) async {
  final store = StoreScope.of(context);
  final ok = await confirm(
    context,
    title: 'Delete project?',
    message: '"${p.name}" will be permanently removed from this device. Export it first if you want a backup.',
    action: 'Delete',
  );
  if (!ok) return;
  try {
    await store.delete(p.id);
  } catch (e) {
    if (context.mounted) showMessage(context, 'Could not delete: $e');
  }
}

Future<void> exportProject(BuildContext context, RigmaProject p) async {
  final store = StoreScope.of(context);
  try {
    final path = await store.exportToTempFile(p);
    await Share.shareXFiles([XFile(path)], subject: '${p.name} (Rigma project)');
  } catch (e) {
    if (context.mounted) showMessage(context, 'Could not export: $e');
  }
}

Future<void> exportRoblox(BuildContext context, RigmaProject p) async {
  final store = StoreScope.read(context);
  final els = p.document['elements'];
  final nodes = els is List ? els.map((e) => Node.fromJson(Map<String, dynamic>.from(e as Map))).toList() : <Node>[];
  await Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => ExportScreen(projectName: p.name, width: p.width, height: p.height, nodes: nodes, imageDir: store.imagesDirPath),
  ));
}

Future<void> importProject(BuildContext context) async {
  final store = StoreScope.of(context);
  try {
    final res = await FilePicker.platform.pickFiles(type: FileType.any);
    final path = res?.files.single.path;
    if (path == null) return;
    final p = await store.importFromPath(path);
    if (context.mounted) showMessage(context, 'Imported "${p.name}"');
  } on FormatException catch (e) {
    if (context.mounted) showMessage(context, e.message);
  } catch (e) {
    if (context.mounted) showMessage(context, 'Could not import that file: $e');
  }
}

/// Bottom sheet that returns the project the user taps (or null).
Future<RigmaProject?> chooseProject(BuildContext context, String title) {
  final store = StoreScope.of(context);
  return showModalBottomSheet<RigmaProject>(
    context: context,
    useSafeArea: true,
    builder: (ctx) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 16),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(title, style: pixelStyle(20)),
        ),
        for (final proj in store.projects)
          ListTile(
            title: Text(proj.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(proj.sizeLabel, style: const TextStyle(color: RigmaColors.text2)),
            onTap: () => Navigator.pop(ctx, proj),
          ),
      ],
    ),
  );
}

/// Lets the user choose which project to export (used by the Home quick action).
Future<void> pickProjectToExport(BuildContext context) async {
  final store = StoreScope.of(context);
  if (store.projects.isEmpty) {
    showMessage(context, 'No projects yet. Create one first.');
    return;
  }
  final p = await showModalBottomSheet<RigmaProject>(
    context: context,
    useSafeArea: true,
    builder: (ctx) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 16),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text('Export which project?', style: pixelStyle(20)),
        ),
        for (final proj in store.projects)
          ListTile(
            title: Text(proj.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(proj.sizeLabel, style: const TextStyle(color: RigmaColors.text2)),
            trailing: const Icon(Icons.ios_share_rounded),
            onTap: () => Navigator.pop(ctx, proj),
          ),
      ],
    ),
  );
  if (p != null && context.mounted) await exportProject(context, p);
}

Future<void> handleProjectMenu(BuildContext context, String action, RigmaProject p) {
  switch (action) {
    case 'open':
      return openProject(context, p);
    case 'rename':
      return renameProject(context, p);
    case 'duplicate':
      return duplicateProject(context, p);
    case 'export':
      return exportProject(context, p);
    case 'roblox':
      return exportRoblox(context, p);
    case 'delete':
      return deleteProject(context, p);
  }
  return Future.value();
}
