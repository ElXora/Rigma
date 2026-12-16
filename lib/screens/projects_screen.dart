import 'package:flutter/material.dart';

import '../state/store_scope.dart';
import '../theme.dart';
import '../widgets/project_card.dart';
import 'project_actions.dart';

class ProjectsScreen extends StatelessWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final Widget body;
    if (!store.loaded) {
      body = const Center(child: CircularProgressIndicator());
    } else if (store.loadError != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(store.loadError!, style: const TextStyle(color: RigmaColors.danger)),
        ),
      );
    } else if (store.projects.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.folder_open_rounded, size: 56, color: RigmaColors.text2),
            const SizedBox(height: 14),
            Text('No projects yet', style: pixelStyle(22)),
            const SizedBox(height: 6),
            const Text('Create a project to start designing a game UI.',
                textAlign: TextAlign.center, style: TextStyle(color: RigmaColors.text2)),
          ]),
        ),
      );
    } else {
      body = ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        itemCount: store.projects.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) => ProjectCard(project: store.projects[i]),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Projects'),
        actions: [
          IconButton(
            tooltip: 'Import project',
            icon: const Icon(Icons.file_download_outlined),
            onPressed: () => importProject(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => startNewProject(context),
        backgroundColor: RigmaColors.blue,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New project'),
      ),
      body: body,
    );
  }
}
