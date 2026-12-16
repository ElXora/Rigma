import 'package:flutter/material.dart';

import '../theme.dart';

/// Honest label for sections that belong to a later roadmap phase.
class ComingSoonScreen extends StatelessWidget {
  final String title;
  final String phase;
  final IconData icon;
  final List<String> items;
  const ComingSoonScreen({super.key, required this.title, required this.phase, required this.icon, required this.items});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        children: [
          Center(
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: RigmaColors.blue.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: RigmaColors.blue.withValues(alpha: 0.6)),
              ),
              child: Icon(icon, size: 42, color: RigmaColors.accent),
            ),
          ),
          const SizedBox(height: 20),
          Center(child: Text('Arrives in $phase', style: pixelStyle(22))),
          const SizedBox(height: 6),
          const Center(child: Text('Not built yet in this version.', style: TextStyle(color: RigmaColors.text2))),
          const SizedBox(height: 24),
          for (final i in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.radio_button_unchecked_rounded, size: 18, color: RigmaColors.accent),
                  const SizedBox(width: 10),
                  Expanded(child: Text(i, style: const TextStyle(height: 1.35))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
