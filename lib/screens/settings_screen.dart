import 'package:flutter/material.dart';

import '../app_info.dart';
import '../roblox/exporter.dart';
import '../state/settings_scope.dart';
import '../theme.dart';
import '../widgets/rigma_logo.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = SettingsScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(children: [
            const RigmaLogo(size: 64),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('RIGMA', style: pixelStyle(26)),
                const SizedBox(height: 4),
                const Text(kTagline, style: TextStyle(color: RigmaColors.text2)),
              ]),
            ),
          ]),
          const SizedBox(height: 22),
          Text('Editor defaults', style: pixelStyle(18, color: RigmaColors.accent)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Snap to grid'),
            value: s.snapGrid,
            onChanged: (v) => s.update((x) => x.snapGrid = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Show grid'),
            value: s.showGrid,
            onChanged: (v) => s.update((x) => x.showGrid = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Alignment guides'),
            value: s.showGuides,
            onChanged: (v) => s.update((x) => x.showGuides = v),
          ),
          const Text('Applies the next time you open a project.', style: TextStyle(color: RigmaColors.text2, fontSize: 12.5)),
          const SizedBox(height: 22),
          Text('Roblox export', style: pixelStyle(18, color: RigmaColors.accent)),
          const SizedBox(height: 8),
          SegmentedButton<ExportLayout>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: ExportLayout.scale, label: Text('Scales to screen')),
              ButtonSegment(value: ExportLayout.offset, label: Text('Fixed pixels')),
            ],
            selected: {s.exportLayout},
            onSelectionChanged: (v) => s.update((x) => x.exportLayout = v.first),
          ),
          const SizedBox(height: 22),
          Text('About', style: pixelStyle(18, color: RigmaColors.accent)),
          const SizedBox(height: 8),
          const _Row('Version', kAppVersion),
          const _Row('Storage', 'Projects, images and settings are saved on this device and work fully offline.'),
          const _Row('Backups', 'Use Export on a project to save a .rigma.json copy, and Import to bring it back. Images you added stay on the device.'),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String value;
  const _Row(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: RigmaColors.accent, fontSize: 12.5)),
        const SizedBox(height: 3),
        Text(value, style: const TextStyle(height: 1.35)),
      ]),
    );
  }
}
