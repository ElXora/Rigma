import 'package:flutter/material.dart';

import '../theme.dart';
import 'coming_soon_screen.dart';
import 'components_screen.dart';
import 'mcp_screen.dart';
import 'settings_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String title, String subtitle, Widget Function() page) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          leading: Icon(icon, color: RigmaColors.accent),
          title: Text(title),
          subtitle: Text(subtitle, style: const TextStyle(color: RigmaColors.text2)),
          trailing: const Icon(Icons.chevron_right_rounded, color: RigmaColors.text2),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page())),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        children: [
          tile(Icons.widgets_rounded, 'Components', 'Reusable buttons, cards, HUD parts', () => const ComponentsScreen()),
          tile(Icons.groups_rounded, 'Community', 'Share and download UI kits', () => const ComingSoonScreen(
                title: 'Community',
                phase: 'a later release',
                icon: Icons.groups_rounded,
                items: ['Needs an online service, so it is planned after the offline editor is solid'],
              )),
          tile(Icons.hub_rounded, 'MCP', 'Let AI tools edit your designs', () => const McpScreen()),
          tile(Icons.settings_rounded, 'Settings', 'Editor defaults, Roblox export, about', () => const SettingsScreen()),
        ],
      ),
    );
  }
}
