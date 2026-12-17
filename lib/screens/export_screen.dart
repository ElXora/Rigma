import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../editor/node.dart';
import '../roblox/export_service.dart';
import '../roblox/exporter.dart';
import '../state/settings_scope.dart';
import '../theme.dart';

/// Validate and export a design to Roblox Studio (.rbxm model or .rbxl place).
class ExportScreen extends StatefulWidget {
  final String projectName;
  final int width;
  final int height;
  final List<Node> nodes;
  final String imageDir;
  const ExportScreen({super.key, required this.projectName, required this.width, required this.height, required this.nodes, required this.imageDir});

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  late ExportLayout _layout = SettingsScope.read(context).exportLayout;
  bool _place = false;
  bool _busy = false;
  String? _message;

  ExportReport get _preview => RobloxExporter(
        width: widget.width,
        height: widget.height,
        layout: _layout,
        guiName: widget.projectName,
      ).convert(widget.nodes, place: _place).report;

  Future<void> _share({required bool zip}) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final pkg = await buildExportPackage(
        projectName: widget.projectName,
        width: widget.width,
        height: widget.height,
        nodes: widget.nodes,
        layout: _layout,
        place: _place,
        imageDir: widget.imageDir,
      );
      final tmp = await getTemporaryDirectory();
      final name = zip ? pkg.zipFileName : pkg.modelFileName;
      final file = File('${tmp.path}/$name');
      await file.writeAsBytes(zip ? pkg.zipBytes : pkg.modelBytes, flush: true);
      final report = File('${tmp.path}/EXPORT_REPORT.txt');
      await report.writeAsString(pkg.reportText, flush: true);
      await Share.shareXFiles(zip ? [XFile(file.path)] : [XFile(file.path), XFile(report.path)], subject: 'Rigma export: ${widget.projectName}');
      if (mounted) setState(() => _message = 'Exported $name');
    } catch (e) {
      if (mounted) setState(() => _message = 'Export failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _preview;
    final ok = report.ok;
    return Scaffold(
      appBar: AppBar(title: const Text('Export to Roblox')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Text(widget.projectName, style: pixelStyle(22)),
          Text('${widget.width} \u00D7 ${widget.height}  \u00B7  ${report.layerCount} layers', style: const TextStyle(color: RigmaColors.text2)),
          const SizedBox(height: 16),
          const Text('File type', style: TextStyle(color: RigmaColors.accent, fontSize: 13)),
          const SizedBox(height: 6),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('.rbxm Model')),
              ButtonSegment(value: true, label: Text('.rbxl Place')),
            ],
            selected: {_place},
            onSelectionChanged: (s) => setState(() => _place = s.first),
          ),
          const SizedBox(height: 14),
          const Text('Layout', style: TextStyle(color: RigmaColors.accent, fontSize: 13)),
          const SizedBox(height: 6),
          SegmentedButton<ExportLayout>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: ExportLayout.scale, label: Text('Scales to screen')),
              ButtonSegment(value: ExportLayout.offset, label: Text('Fixed pixels')),
            ],
            selected: {_layout},
            onSelectionChanged: (s) => setState(() => _layout = s.first),
          ),
          const SizedBox(height: 18),
          _Box(
            title: ok ? 'Ready to export' : 'Cannot export yet',
            color: ok ? const Color(0xFF3DDC84) : RigmaColors.danger,
            lines: [
              if (!ok) ...report.errors,
              if (ok) '${report.instanceCount} Roblox instances will be written.',
              if (ok && report.images.isNotEmpty) '${report.images.length} image(s) must be uploaded to Roblox (the zip includes them).',
            ],
          ),
          if (report.warnings.isNotEmpty) ...[
            const SizedBox(height: 12),
            _Box(title: 'Not exactly representable', color: const Color(0xFFFFC83D), lines: report.warnings),
          ],
          const SizedBox(height: 12),
          _Box(
            title: 'Open it in Roblox Studio',
            color: RigmaColors.accent,
            lines: [
              _place
                  ? 'File > Open from File... and choose the .rbxl. Your UI is in StarterGui.'
                  : 'Right-click StarterGui in the Explorer > Insert from File... and choose the .rbxm.',
              'Test it in Studio before publishing. Report any layer that looks wrong.',
            ],
          ),
          const SizedBox(height: 18),
          if (_busy) const Center(child: CircularProgressIndicator()) else ...[
            FilledButton.icon(
              onPressed: ok ? () => _share(zip: false) : null,
              icon: const Icon(Icons.ios_share_rounded),
              label: Text(_place ? 'Share .rbxl file' : 'Share .rbxm file'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52), side: const BorderSide(color: RigmaColors.border)),
              onPressed: ok ? () => _share(zip: true) : null,
              icon: const Icon(Icons.folder_zip_outlined),
              label: const Text('Share full package (.zip with images)'),
            ),
          ],
          if (_message != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(_message!, style: const TextStyle(color: RigmaColors.accent))),
        ],
      ),
    );
  }
}

class _Box extends StatelessWidget {
  final String title;
  final Color color;
  final List<String> lines;
  const _Box({required this.title, required this.color, required this.lines});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: RigmaColors.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: pixelStyle(17, color: color)),
        const SizedBox(height: 6),
        for (final l in lines)
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(l, style: const TextStyle(height: 1.35, fontSize: 13.5))),
      ]),
    );
  }
}
