import 'package:flutter/material.dart';

import '../app_info.dart';
import '../state/library_scope.dart';
import '../state/store_scope.dart';
import '../theme.dart';
import '../widgets/project_card.dart';
import '../widgets/rigma_logo.dart';
import 'assets_screen.dart';
import 'project_actions.dart';

class HomeScreen extends StatelessWidget {
  final void Function(int tab) onNavigate;
  const HomeScreen({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final recent = store.projects.take(3).toList();
    final lib = LibraryScope.of(context);
    final recentAssets = lib.recentAssets.take(10).toList();

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: [
            Row(children: [
              const RigmaLogo(size: 58),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('RIGMA', style: pixelStyle(34)),
                  const SizedBox(height: 4),
                  const Text(kTagline, style: TextStyle(color: RigmaColors.text2)),
                ]),
              ),
            ]),
            const SizedBox(height: 22),
            Material(
              color: Colors.transparent,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: Ink(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [RigmaColors.blue, RigmaColors.accent]),
                ),
                child: InkWell(
                  onTap: () => startNewProject(context),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(children: [
                      const Icon(Icons.add_box_rounded, size: 36, color: Colors.white),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Create New Project', style: pixelStyle(21)),
                          const SizedBox(height: 4),
                          Text('Pick a canvas size and start designing',
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13)),
                        ]),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: Colors.white),
                    ]),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              _QuickAction(Icons.folder_open_rounded, 'Open', () => onNavigate(1)),
              const SizedBox(width: 10),
              _QuickAction(Icons.file_download_outlined, 'Import', () => importProject(context)),
              const SizedBox(width: 10),
              _QuickAction(Icons.ios_share_rounded, 'Export', () => pickProjectToExport(context)),
              const SizedBox(width: 10),
              _QuickAction(Icons.dashboard_customize_rounded, 'Templates', () => onNavigate(2)),
            ]),
            const SizedBox(height: 26),
            Row(children: [
              Expanded(child: Text('Recent Projects', style: pixelStyle(20))),
              if (store.projects.length > 3) TextButton(onPressed: () => onNavigate(1), child: const Text('See all')),
            ]),
            const SizedBox(height: 10),
            if (!store.loaded)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else if (recent.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: RigmaColors.panel,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: RigmaColors.border),
                ),
                child: const Text('No projects yet. Tap "Create New Project" to make your first game UI.',
                    style: TextStyle(color: RigmaColors.text2, height: 1.35)),
              )
            else
              for (final p in recent)
                Padding(padding: const EdgeInsets.only(bottom: 10), child: ProjectCard(project: p)),
            if (recentAssets.isNotEmpty) ...[
              const SizedBox(height: 18),
              Row(children: [
                Expanded(child: Text('Recently Used Assets', style: pixelStyle(20))),
                TextButton(onPressed: () => onNavigate(3), child: const Text('Browse')),
              ]),
              const SizedBox(height: 8),
              SizedBox(
                height: 86,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: recentAssets.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) => InkWell(
                    onTap: () => onNavigate(3),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 86,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: RigmaColors.panel,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: RigmaColors.border),
                      ),
                      child: AssetPreview(asset: recentAssets[i], library: lib),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            Text('Getting Started', style: pixelStyle(20)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: RigmaColors.panel,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: RigmaColors.border),
              ),
              child: const Column(children: [
                _Step('1', 'Create a project and choose a canvas preset, or enter a custom size.'),
                _Step('2', 'Open it and draw: one finger edits, two fingers pan and zoom. Tap Assets in the editor for coins, gems, buttons and more.'),
                _Step('3', 'Back up or move a project with Export and Import (.rigma.json).'),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _QuickAction(this.icon, this.label, this.onTap);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: RigmaColors.panel,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: RigmaColors.border),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(children: [
              Icon(icon, color: RigmaColors.accent),
              const SizedBox(height: 6),
              Text(label, style: const TextStyle(fontSize: 12)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final String n;
  final String text;
  const _Step(this.n, this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: RigmaColors.blue, borderRadius: BorderRadius.circular(8)),
          child: Text(n, style: pixelStyle(15)),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
      ]),
    );
  }
}
