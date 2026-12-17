import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../mcp/mcp_server.dart';
import '../state/mcp_scope.dart';
import '../state/settings_scope.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';

/// Turn on the Rigma MCP server so AI tools on the same Wi-Fi can read and edit your designs.
class McpScreen extends StatefulWidget {
  const McpScreen({super.key});

  @override
  State<McpScreen> createState() => _McpScreenState();
}

class _McpScreenState extends State<McpScreen> {
  List<String> _urls = [];
  String? _testResult;
  bool _testing = false;
  bool _showToken = false;
  late final TextEditingController _port = TextEditingController(text: '${SettingsScope.read(context).mcpPort}');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshUrls());
  }

  @override
  void dispose() {
    _port.dispose();
    super.dispose();
  }

  Future<void> _refreshUrls() async {
    final u = await McpScope.read(context).server.urls();
    if (mounted) setState(() => _urls = u);
  }

  void _copy(String text, String what) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$what copied')));
  }

  @override
  Widget build(BuildContext context) {
    final svc = McpScope.of(context);
    final settings = SettingsScope.of(context);
    final server = svc.server;
    final connected = server.status.startsWith('Connected');
    final url = _urls.isNotEmpty ? _urls.first : 'http://PHONE_IP:${settings.mcpPort}/mcp';
    final desktopConfig = '''{
  "mcpServers": {
    "rigma": {
      "command": "npx",
      "args": ["-y", "mcp-remote", "$url", "--allow-http", "--header", "Authorization:\${RIGMA_AUTH}"],
      "env": { "RIGMA_AUTH": "Bearer ${settings.mcpToken}" }
    }
  }
}''';
    final claudeCode = 'claude mcp add --transport http rigma $url --header "Authorization: Bearer ${settings.mcpToken}"';

    return Scaffold(
      appBar: AppBar(title: const Text('MCP')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          const Text(
            'MCP lets AI tools (Claude Desktop, Claude Code and others) read and edit your designs. '
            'Rigma runs the server on this phone. The computer and the phone must be on the same Wi-Fi, and Rigma must stay open.',
            style: TextStyle(color: RigmaColors.text2, height: 1.4),
          ),
          const SizedBox(height: 14),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Enable MCP server'),
            subtitle: Text(server.status, style: TextStyle(color: connected ? const Color(0xFF3DDC84) : RigmaColors.text2)),
            value: settings.mcpEnabled,
            onChanged: (v) async {
              await svc.setEnabled(v);
              await _refreshUrls();
            },
          ),
          if (svc.lastError != null) Text(svc.lastError!, style: const TextStyle(color: RigmaColors.danger)),
          if (server.running) ...[
            const SectionLabel('Address'),
            for (final u in _urls) _CopyRow(text: u, onCopy: () => _copy(u, 'Address')),
            if (_urls.isEmpty) const Text('No network address found. Connect to Wi-Fi.', style: TextStyle(color: RigmaColors.text2)),
          ],
          const SectionLabel('Access token'),
          _CopyRow(
            text: _showToken ? settings.mcpToken : '\u2022' * 24,
            onCopy: () => _copy(settings.mcpToken, 'Token'),
            extra: IconButton(
              tooltip: _showToken ? 'Hide' : 'Show',
              icon: Icon(_showToken ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 20),
              onPressed: () => setState(() => _showToken = !_showToken),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Generate a new token'),
              onPressed: () async {
                final ok = await confirm(context,
                    title: 'New token?', message: 'Tools using the old token will be disconnected until you update them.', action: 'Generate');
                if (ok) svc.regenerateToken();
              },
            ),
          ),
          const SectionLabel('Port'),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _port,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(isDense: true, hintText: '8765'),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(80, 48)),
              onPressed: () async {
                final p = int.tryParse(_port.text.trim());
                if (p == null || p < 1024 || p > 65535) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Use a port between 1024 and 65535.')));
                  return;
                }
                await svc.setPort(p);
                await _refreshUrls();
              },
              child: const Text('Apply'),
            ),
          ]),
          const SectionLabel('What AI tools may do'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Read designs'),
            subtitle: const Text('List projects, read layers, search assets and templates'),
            value: settings.mcpRead,
            onChanged: (v) => settings.update((s) => s.mcpRead = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Edit designs'),
            subtitle: const Text('Create projects, add and change layers, insert assets'),
            value: settings.mcpEdit,
            onChanged: (v) => settings.update((s) => s.mcpEdit = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Export to Roblox'),
            subtitle: const Text('Create .rbxm / .rbxl files on this device'),
            value: settings.mcpExport,
            onChanged: (v) => settings.update((s) => s.mcpExport = v),
          ),
          const SectionLabel('Test'),
          FilledButton.icon(
            onPressed: !server.running || _testing
                ? null
                : () async {
                    setState(() {
                      _testing = true;
                      _testResult = null;
                    });
                    final r = await server.selfTest();
                    if (mounted) {
                      setState(() {
                        _testing = false;
                        _testResult = r;
                      });
                    }
                  },
            icon: const Icon(Icons.network_check_rounded),
            label: const Text('Test connection'),
          ),
          if (!server.running) const Padding(padding: EdgeInsets.only(top: 6), child: Text('Turn the server on to test it.', style: TextStyle(color: RigmaColors.text2))),
          if (_testResult != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_testResult!, style: TextStyle(color: _testResult!.startsWith('OK') ? const Color(0xFF3DDC84) : RigmaColors.danger)),
            ),
          const SectionLabel('Connect Claude Code'),
          _CodeBox(text: claudeCode, onCopy: () => _copy(claudeCode, 'Command')),
          const SectionLabel('Connect Claude Desktop (needs Node.js)'),
          const Text('Add this to claude_desktop_config.json, then restart Claude Desktop.', style: TextStyle(color: RigmaColors.text2, fontSize: 13)),
          const SizedBox(height: 6),
          _CodeBox(text: desktopConfig, onCopy: () => _copy(desktopConfig, 'Config')),
          const SectionLabel('Tools AI can use'),
          for (final t in svc.backend.tools)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(t.description, style: const TextStyle(color: RigmaColors.text2, fontSize: 12.5)),
              trailing: _Perm(t.permission),
            ),
          const SectionLabel('Recent activity'),
          if (server.log.isEmpty) const Text('Nothing yet.', style: TextStyle(color: RigmaColors.text2)),
          for (final e in server.log.take(30))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(e.ok ? Icons.check_circle_rounded : Icons.error_rounded, size: 16, color: e.ok ? const Color(0xFF3DDC84) : RigmaColors.danger),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('${e.tool ?? e.method}: ${e.detail}', style: const TextStyle(fontSize: 12.5)),
                ),
              ]),
            ),
          const SizedBox(height: 14),
          const Text(
            'Security: anyone on your Wi-Fi who has the token can edit your designs. Use a trusted network, keep the token private, '
            'and turn the server off when you are done. Traffic is plain HTTP on your local network.',
            style: TextStyle(color: RigmaColors.text2, fontSize: 12.5, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 6),
        child: Text(text, style: pixelStyle(17, color: RigmaColors.accent)),
      );
}

class _CopyRow extends StatelessWidget {
  final String text;
  final VoidCallback onCopy;
  final Widget? extra;
  const _CopyRow({required this.text, required this.onCopy, this.extra});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(color: RigmaColors.panel, borderRadius: BorderRadius.circular(12), border: Border.all(color: RigmaColors.border)),
      child: Row(children: [
        Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'monospace', fontSize: 13))),
        if (extra != null) extra!,
        IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy_rounded, size: 20), onPressed: onCopy),
      ]),
    );
  }
}

class _CodeBox extends StatelessWidget {
  final String text;
  final VoidCallback onCopy;
  const _CodeBox({required this.text, required this.onCopy});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: RigmaColors.bg2, borderRadius: BorderRadius.circular(12), border: Border.all(color: RigmaColors.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SelectableText(text, style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.4)),
        ),
        Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: onCopy, icon: const Icon(Icons.copy_rounded, size: 16), label: const Text('Copy'))),
      ]),
    );
  }
}

class _Perm extends StatelessWidget {
  final String permission;
  const _Perm(this.permission);

  @override
  Widget build(BuildContext context) {
    final c = permission == 'read' ? RigmaColors.accent : (permission == 'edit' ? const Color(0xFFFFC83D) : const Color(0xFFFF8A96));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
      child: Text(permission, style: TextStyle(fontSize: 11.5, color: c)),
    );
  }
}
