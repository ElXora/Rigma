import 'package:flutter/material.dart';

import '../models/project.dart';
import '../screens/project_actions.dart';
import '../theme.dart';
import 'project_thumb.dart';

class ProjectCard extends StatelessWidget {
  final RigmaProject project;
  const ProjectCard({super.key, required this.project});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: RigmaColors.panel,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: RigmaColors.border),
      ),
      child: InkWell(
        onTap: () => openProject(context, project),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              SizedBox(width: 96, height: 72, child: ProjectThumb(project: project)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(project.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: pixelStyle(18)),
                    const SizedBox(height: 6),
                    Text('${project.sizeLabel}  \u00B7  ${project.isLandscape ? 'Landscape' : 'Portrait'}',
                        style: const TextStyle(color: RigmaColors.accent, fontSize: 12.5)),
                    const SizedBox(height: 2),
                    Text('Edited ${timeAgo(project.updatedAt)}',
                        style: const TextStyle(color: RigmaColors.text2, fontSize: 12.5)),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Project options',
                color: RigmaColors.bg2,
                icon: const Icon(Icons.more_vert_rounded, color: RigmaColors.text2),
                onSelected: (a) => handleProjectMenu(context, a, project),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'open', child: Text('Open')),
                  PopupMenuItem(value: 'rename', child: Text('Rename')),
                  PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                  PopupMenuItem(value: 'roblox', child: Text('Export to Roblox...')),
                  PopupMenuItem(value: 'export', child: Text('Export (.rigma.json)')),
                  PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: RigmaColors.danger))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
