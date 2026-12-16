import 'package:flutter/material.dart';

import '../app_info.dart';
import '../theme.dart';
import '../widgets/rigma_logo.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
          const SizedBox(height: 24),
          const _Row('Version', kAppVersion),
          const _Row('Build', kBuildPhase),
          const _Row('Storage', 'Projects are saved on this device and work fully offline.'),
          const _Row('Backups', 'Use Export on a project to save a .rigma.json copy, and Import to bring it back.'),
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
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: RigmaColors.accent, fontSize: 12.5)),
        const SizedBox(height: 3),
        Text(value, style: const TextStyle(height: 1.35)),
      ]),
    );
  }
}
