import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../editor/node.dart';
import '../editor/scene_painter.dart';
import 'exporter.dart';
import 'rbx_writer.dart';
import 'zip_writer.dart';

class ExportPackage {
  final String modelFileName;
  final Uint8List modelBytes;
  final String zipFileName;
  final Uint8List zipBytes;
  final ExportReport report;
  final String reportText;
  ExportPackage(this.modelFileName, this.modelBytes, this.zipFileName, this.zipBytes, this.report, this.reportText);
}

String safeFileStem(String name) {
  final s = name.replaceAll(RegExp(r'[^A-Za-z0-9_\- ]'), '').trim().replaceAll(' ', '_');
  return s.isEmpty ? 'RigmaDesign' : s;
}

Future<Uint8List> _pngFromImageFile(String path) async {
  final bytes = await File(path).readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  final img = (await codec.getNextFrame()).image;
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawImage(img, ui.Offset.zero, ui.Paint());
  final out = await rec.endRecording().toImage(img.width, img.height);
  final data = await out.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  out.dispose();
  return data!.buffer.asUint8List();
}

/// Converts the design and builds every file of the export (model/place, images, report, helper script).
Future<ExportPackage> buildExportPackage({
  required String projectName,
  required int width,
  required int height,
  required List<Node> nodes,
  required ExportLayout layout,
  required bool place,
  required String imageDir,
}) async {
  final result = RobloxExporter(width: width, height: height, layout: layout, guiName: projectName).convert(nodes, place: place);
  final report = result.report;
  final reportText = report.toText(projectName, place: place);
  if (!report.ok) {
    throw StateError(report.errors.join('\n'));
  }
  final stem = safeFileStem(projectName);
  final ext = place ? 'rbxl' : 'rbxm';
  final model = RbxWriter.write(result.roots);
  final files = <ZipFile>[ZipFile('$stem.$ext', model)];

  for (final job in report.images) {
    Uint8List png;
    if (job.sourceImage != null) {
      png = await _pngFromImageFile('$imageDir/${job.sourceImage}');
    } else {
      final scale = min(2.0, 1024 / max(job.w, job.h));
      png = await renderScenePng(
        nodes: [job.node!],
        width: max(1, job.w.ceil()),
        height: max(1, job.h.ceil()),
        scale: scale,
        images: (_) => null,
      );
    }
    files.add(ZipFile('images/${job.fileName}', png));
  }
  if (report.images.isNotEmpty) {
    files.add(ZipFile.text('ApplyImages.lua', RobloxExporter.luauApplyScript(report.images, result.guiName)));
  }
  files.add(ZipFile.text('EXPORT_REPORT.txt', reportText));
  files.add(ZipFile.text('README.txt', _readme(stem, ext, report.images.isNotEmpty)));
  return ExportPackage('$stem.$ext', model, '${stem}_roblox.zip', buildZip(files), report, reportText);
}

String _readme(String stem, String ext, bool hasImages) {
  final b = StringBuffer()
    ..writeln('Rigma export: $stem')
    ..writeln()
    ..writeln(ext == 'rbxm'
        ? 'Open in Roblox Studio: right-click StarterGui in the Explorer > Insert from File... > choose $stem.rbxm.'
        : 'Open in Roblox Studio: File > Open from File... > choose $stem.rbxl (it contains your UI in StarterGui).');
  if (hasImages) {
    b
      ..writeln()
      ..writeln('Images: some layers are ImageLabels with an empty Image (vector art and your own pictures).')
      ..writeln('1. Studio > View > Asset Manager > Bulk Import, choose the PNGs in the images folder.')
      ..writeln('2. Copy each image id into ApplyImages.lua and run it in the command bar (View > Command Bar).');
  }
  b
    ..writeln()
    ..writeln('See EXPORT_REPORT.txt for anything Roblox cannot represent exactly.');
  return b.toString();
}
