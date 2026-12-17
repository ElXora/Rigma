import 'dart:math';
import 'dart:ui' show Rect;

import '../editor/node.dart';
import 'rbx_writer.dart';

/// How positions and sizes are written.
enum ExportLayout {
  /// Fractions of the parent (scales with any screen; a fitted aspect-ratio canvas keeps the design shape).
  scale,

  /// Fixed pixels from the design canvas.
  offset,
}

/// An image that must be rendered or copied and then uploaded to Roblox.
class RasterJob {
  final String name; // unique base name, also the ImageLabel's Name
  final Node? node; // layers to render (positioned at the origin)
  final double w, h;
  final String? sourceImage; // user image file already stored on the device
  RasterJob(this.name, this.node, this.w, this.h, {this.sourceImage});
  String get fileName => '$name.png';
}

class ExportReport {
  final List<String> errors = [];
  final List<String> infos = [];
  final Map<String, int> _warnCounts = {};
  final List<RasterJob> images = [];
  int instanceCount = 0;
  int layerCount = 0;

  void warn(String message) => _warnCounts[message] = (_warnCounts[message] ?? 0) + 1;

  List<String> get warnings => _warnCounts.entries.map((e) => e.value > 1 ? '${e.key} (${e.value} layers)' : e.key).toList();
  bool get ok => errors.isEmpty;

  String toText(String project, {required bool place}) {
    final b = StringBuffer()
      ..writeln('Rigma -> Roblox export report')
      ..writeln('Project: $project')
      ..writeln('File type: ${place ? '.rbxl (place)' : '.rbxm (model)'}')
      ..writeln('Layers converted: $layerCount, Roblox instances written: $instanceCount')
      ..writeln();
    if (errors.isNotEmpty) {
      b.writeln('ERRORS');
      for (final e in errors) {
        b.writeln(' - $e');
      }
      b.writeln();
    }
    if (warnings.isNotEmpty) {
      b.writeln('NOT EXACTLY REPRESENTED IN ROBLOX');
      for (final w in warnings) {
        b.writeln(' - $w');
      }
      b.writeln();
    }
    if (images.isNotEmpty) {
      b.writeln('IMAGES TO UPLOAD (${images.length})');
      b.writeln('Roblox UI files cannot contain pictures, so these layers are ImageLabels with an empty Image.');
      b.writeln('1. Upload the PNGs in the images/ folder with Studio > View > Asset Manager > Bulk Import.');
      b.writeln('2. Copy each image id, paste them into ApplyImages.lua, and run it in the Studio command bar.');
      for (final i in images) {
        b.writeln(' - ${i.fileName}');
      }
      b.writeln();
    }
    if (infos.isNotEmpty) {
      b.writeln('NOTES');
      for (final i in infos) {
        b.writeln(' - $i');
      }
    }
    return b.toString();
  }
}

class ExportResult {
  final List<RbxInstance> roots;
  final ExportReport report;
  final String guiName;
  ExportResult(this.roots, this.report, this.guiName);
}

class RobloxExporter {
  final int width;
  final int height;
  final ExportLayout layout;
  final String guiName;
  RobloxExporter({required this.width, required this.height, required this.layout, required this.guiName});

  final ExportReport _r = ExportReport();
  final Set<String> _usedImageNames = {};
  bool get _scale => layout == ExportLayout.scale;

  // ------------------------------------------------------------------ public

  ExportResult convert(List<Node> nodes, {bool place = false}) {
    if (nodes.isEmpty) {
      _r.errors.add('The design has no layers. Add something to the canvas first.');
    }
    if (width < 1 || height < 1) _r.errors.add('The canvas size is invalid.');

    final gui = RbxInstance('ScreenGui', name: _cleanName(guiName, 'ScreenGui'))
      ..set('ResetOnSpawn', false)
      ..set('ZIndexBehavior', const RbxEnum(1))
      ..set('ScreenInsets', const RbxEnum(0));
    final canvas = RbxInstance('Frame', name: 'Canvas')
      ..set('Position', const UDim2(0.5, 0, 0.5, 0))
      ..set('AnchorPoint', const Vec2(0.5, 0.5))
      ..set('Size', _scale ? const UDim2(1, 0, 1, 0) : UDim2(0, width, 0, height))
      ..set('BackgroundColor3', const Color3(0, 0, 0))
      ..set('BackgroundTransparency', 1.0)
      ..set('BorderSizePixel', 0)
      ..set('ClipsDescendants', false)
      ..set('Rotation', 0.0)
      ..set('ZIndex', 1)
      ..set('Visible', true);
    gui.add(canvas);
    if (_scale) {
      canvas.add(RbxInstance('UIAspectRatioConstraint', name: 'UIAspectRatioConstraint')
        ..set('AspectRatio', width / height)
        ..set('AspectType', const RbxEnum(0))
        ..set('DominantAxis', const RbxEnum(0)));
      _r.infos.add('Canvas keeps the ${width}x$height shape on any screen (UIAspectRatioConstraint) and everything inside scales with it.');
    } else {
      _r.infos.add('Pixel layout: sizes and positions are fixed to the ${width}x$height design.');
    }

    final area = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    _convertList(nodes, canvas, area);

    _r.infos.add('Fonts are mapped to Roblox fonts: pixel -> Fredoka One, sans -> Gotham, serif -> Merriweather, mono -> Roboto Mono.');
    if (_r.images.isNotEmpty) {
      _r.infos.add('${_r.images.length} image(s) need uploading, see the list above.');
    }

    final RbxInstance root;
    final List<RbxInstance> roots;
    if (place) {
      final starter = RbxInstance('StarterGui', name: 'StarterGui', isService: true)..add(gui);
      final workspace = RbxInstance('Workspace', name: 'Workspace', isService: true);
      roots = [workspace, starter];
      root = starter;
    } else {
      roots = [gui];
      root = gui;
    }
    _r.instanceCount = _count(root) + (place ? 1 : 0);
    return ExportResult(roots, _r, gui.props['Name'] as String);
  }

  static String luauApplyScript(List<RasterJob> images, String guiName) {
    final b = StringBuffer()
      ..writeln('-- Run this in the Studio command bar after uploading the PNGs.')
      ..writeln('-- Replace each 0 with the asset id of the matching uploaded image.')
      ..writeln('local ids = {');
    for (final i in images) {
      b.writeln('\t["${i.name.replaceAll('"', '')}"] = 0,');
    }
    b
      ..writeln('}')
      ..writeln('local gui = game:GetService("StarterGui"):FindFirstChild("${guiName.replaceAll('"', '')}")')
      ..writeln('if not gui then warn("ScreenGui not found in StarterGui. Select it and edit this line.") return end')
      ..writeln('local applied = 0')
      ..writeln('for _, d in ipairs(gui:GetDescendants()) do')
      ..writeln('\tlocal id = ids[d.Name]')
      ..writeln('\tif d:IsA("ImageLabel") and id and id ~= 0 then')
      ..writeln('\t\td.Image = "rbxassetid://" .. tostring(id)')
      ..writeln('\t\tapplied += 1')
      ..writeln('\tend')
      ..writeln('end')
      ..writeln('print("Applied " .. applied .. " image(s)")');
    return b.toString();
  }

  // ------------------------------------------------------------------ helpers

  int _count(RbxInstance i) => 1 + i.children.fold(0, (s, c) => s + _count(c));

  String _cleanName(String s, String fallback) {
    final t = s.replaceAll(RegExp(r'[\u0000-\u001F]'), '').trim();
    return t.isEmpty ? fallback : (t.length > 100 ? t.substring(0, 100) : t);
  }

  String _imageName(String base) {
    var clean = base.replaceAll(RegExp(r'[^A-Za-z0-9 _\-]'), '').trim();
    if (clean.isEmpty) clean = 'Image';
    var name = clean, n = 2;
    while (_usedImageNames.contains(name.toLowerCase())) {
      name = '$clean $n';
      n++;
    }
    _usedImageNames.add(name.toLowerCase());
    return name;
  }

  double _transparency(int argb, double opacity) {
    final a = ((argb >> 24) & 255) / 255 * opacity.clamp(0.0, 1.0);
    return (1 - a).clamp(0.0, 1.0).toDouble();
  }

  UDim2 _pos(Rect r, Rect p, {bool center = false}) {
    final x = (center ? r.center.dx : r.left) - p.left;
    final y = (center ? r.center.dy : r.top) - p.top;
    if (_scale) return UDim2(p.width == 0 ? 0 : x / p.width, 0, p.height == 0 ? 0 : y / p.height, 0);
    return UDim2(0, x.round(), 0, y.round());
  }

  UDim2 _size(Rect r, Rect p) {
    final w = max(1.0, r.width), h = max(1.0, r.height);
    if (_scale) return UDim2(p.width == 0 ? 0 : w / p.width, 0, p.height == 0 ? 0 : h / p.height, 0);
    return UDim2(0, w.round(), 0, h.round());
  }

  UDim _radius(double radius, Rect r) {
    final m = min(r.width, r.height);
    if (_scale) return UDim(m <= 0 ? 0 : min(0.5, radius / m), 0);
    return UDim(0, min(radius, m / 2).round());
  }

  RbxFont _font(String key) {
    switch (key) {
      case 'pixel':
        return const RbxFont('rbxasset://fonts/families/FredokaOne.json', 400);
      case 'serif':
        return const RbxFont('rbxasset://fonts/families/Merriweather.json', 400);
      case 'mono':
        return const RbxFont('rbxasset://fonts/families/RobotoMono.json', 400);
      default:
        return const RbxFont('rbxasset://fonts/families/GothamSSm.json', 500);
    }
  }

  // ------------------------------------------------------------------ conversion

  void _convertList(List<Node> list, RbxInstance parent, Rect parentRect) {
    var z = 0;
    for (final n in list) {
      for (final inst in _convertNode(n, parentRect)) {
        z++;
        if (inst.props.containsKey('ZIndex')) inst.props['ZIndex'] = z;
        parent.add(inst);
      }
    }
  }

  bool _isRasterLeaf(Node n) => n.type == NodeType.vector || n.type == NodeType.shape || n.type == NodeType.path;

  bool _assetLike(Node n) {
    if (n.type == NodeType.text || _isRasterLeaf(n)) return true;
    if (n.type != NodeType.group || n.children.isEmpty) return false;
    return n.children.every(_assetLike);
  }

  bool _hasRaster(Node n) => _isRasterLeaf(n) || n.children.any(_hasRaster);

  /// Frames with no fill and no border are layout containers: wrap their children exactly.
  Rect _effectiveRect(Node n) {
    var r = n.rect;
    final invisible = (!n.hasFill || (n.fill >>> 24) == 0) && (n.strokeWidth <= 0 || (n.strokeColor >>> 24) == 0);
    if (n.type == NodeType.frame && invisible && n.children.isNotEmpty) {
      for (final c in n.children) {
        r = r.expandToInclude(c.rect);
      }
    }
    return r;
  }

  List<RbxInstance> _convertNode(Node n, Rect parent) {
    _r.layerCount++;
    final rect = _effectiveRect(n);
    if (n.type == NodeType.group) {
      if (_assetLike(n) && _hasRaster(n)) return _convertAssetGroup(n, parent);
      final f = _frame(n, rect, parent, transparent: true);
      _convertList(n.children, f, rect);
      return [f];
    }
    if (_isRasterLeaf(n)) return [_rasterLabel(n, rect, parent, n.name, [n])];

    switch (n.type) {
      case NodeType.text:
      case NodeType.button:
        final t = _textInstance(n, rect, parent);
        _convertList(n.children, t, rect);
        return [t];
      case NodeType.image:
        return [_imageNode(n, rect, parent)];
      default:
        final f = _frame(n, rect, parent);
        if (n.type == NodeType.ellipse) f.add(_corner(const UDim(0.5, 0)));
        _convertList(n.children, f, rect);
        return [f];
    }
  }

  RbxInstance _corner(UDim r) => RbxInstance('UICorner', name: 'UICorner')..set('CornerRadius', r);

  /// Shared GuiObject properties.
  RbxInstance _base(String cls, Node n, Rect rect, Rect parent) {
    final rotated = !n.isContainer && n.rotation != 0;
    final i = RbxInstance(cls, name: _cleanName(n.name, defaultNameFor(n.type)))
      ..set('Position', _pos(rect, parent, center: rotated))
      ..set('Size', _size(rect, parent))
      ..set('AnchorPoint', rotated ? const Vec2(0.5, 0.5) : const Vec2(0, 0))
      ..set('Rotation', rotated ? n.rotation : 0.0)
      ..set('ZIndex', 1)
      ..set('Visible', !n.hidden)
      ..set('BorderSizePixel', 0)
      ..set('ClipsDescendants', false);
    if (n.opacity < 0.999 && n.isContainer) {
      _r.warn('Opacity on a frame or group only affects its own background, not what is inside it');
    }
    if (n.blur > 0) _r.warn('Layer blur is not supported in Roblox and was dropped');
    if (n.hasFill && (n.shadowBlur > 0 || n.shadowX != 0 || n.shadowY != 0) && (n.shadowColor >>> 24) > 0 && n.type != NodeType.group) {
      _r.warn('Drop shadows are not supported on Roblox UI and were dropped');
    }
    return i;
  }

  void _applyFill(RbxInstance i, Node n, Rect rect, {required bool allowFill}) {
    if (allowFill && n.hasFill && (n.fill >>> 24) > 0) {
      if (n.gradient) {
        i
          ..set('BackgroundColor3', const Color3(1, 1, 1))
          ..set('BackgroundTransparency', _transparency(n.fill, n.opacity));
        i.add(RbxInstance('UIGradient', name: 'UIGradient')
          ..set('Color', ColorSeq([ColorKey(0, Color3.argb(n.fill)), ColorKey(1, Color3.argb(n.fill2))]))
          ..set('Rotation', n.gradAngle));
      } else {
        i
          ..set('BackgroundColor3', Color3.argb(n.fill))
          ..set('BackgroundTransparency', _transparency(n.fill, n.opacity));
      }
    } else {
      i
        ..set('BackgroundColor3', const Color3(0, 0, 0))
        ..set('BackgroundTransparency', 1.0);
    }
    if (n.radius > 0 && n.type != NodeType.ellipse) i.add(_corner(_radius(n.radius, rect)));
    if (n.strokeWidth > 0 && (n.strokeColor >>> 24) > 0) {
      i.add(RbxInstance('UIStroke', name: 'UIStroke')
        ..set('Thickness', n.strokeWidth)
        ..set('Color', Color3.argb(n.strokeColor))
        ..set('Transparency', _transparency(n.strokeColor, n.opacity))
        ..set('ApplyStrokeMode', const RbxEnum(1)));
    }
  }

  RbxInstance _frame(Node n, Rect rect, Rect parent, {bool transparent = false}) {
    final f = _base('Frame', n, rect, parent);
    if (transparent) {
      f
        ..set('BackgroundColor3', const Color3(0, 0, 0))
        ..set('BackgroundTransparency', 1.0);
    } else {
      _applyFill(f, n, rect, allowFill: true);
    }
    return f;
  }

  RbxInstance _textInstance(Node n, Rect rect, Rect parent) {
    final isButton = n.type == NodeType.button;
    final t = _base(isButton ? 'TextButton' : 'TextLabel', n, rect, parent);
    _applyFill(t, n, rect, allowFill: true);
    final size = n.fontSize.clamp(1.0, 100.0).toDouble();
    if (n.fontSize > 100) _r.warn('Text larger than 100 was reduced to 100 (the Roblox maximum)');
    final align = n.textAlign == 0 ? 0 : (n.textAlign == 2 ? 1 : 2); // Roblox: Left 0, Right 1, Center 2
    t
      ..set('Text', n.text)
      ..set('TextColor3', Color3.argb(n.textColor))
      ..set('TextTransparency', _transparency(n.textColor, n.opacity))
      ..set('TextSize', size)
      ..set('TextScaled', _scale)
      ..set('TextWrapped', true)
      ..set('RichText', false)
      ..set('TextXAlignment', RbxEnum(align))
      ..set('TextYAlignment', const RbxEnum(1))
      ..set('FontFace', _font(n.fontFamily));
    if (isButton) t.set('AutoButtonColor', false);
    if (_scale) {
      t.add(RbxInstance('UITextSizeConstraint', name: 'UITextSizeConstraint')
        ..set('MaxTextSize', size.round())
        ..set('MinTextSize', 1));
    }
    if (n.padding > 0) {
      final p = _scale ? UDim(0, n.padding.round()) : UDim(0, n.padding.round());
      t.add(RbxInstance('UIPadding', name: 'UIPadding')
        ..set('PaddingTop', p)
        ..set('PaddingBottom', p)
        ..set('PaddingLeft', p)
        ..set('PaddingRight', p));
    }
    return t;
  }

  RbxInstance _imageLabel(String name, Rect rect, Rect parent, {double rotation = 0, bool hidden = false, double opacity = 1}) {
    final rotated = rotation != 0;
    return RbxInstance('ImageLabel', name: name)
      ..set('Position', _pos(rect, parent, center: rotated))
      ..set('Size', _size(rect, parent))
      ..set('AnchorPoint', rotated ? const Vec2(0.5, 0.5) : const Vec2(0, 0))
      ..set('Rotation', rotation)
      ..set('ZIndex', 1)
      ..set('Visible', !hidden)
      ..set('BackgroundColor3', const Color3(0, 0, 0))
      ..set('BackgroundTransparency', 1.0)
      ..set('BorderSizePixel', 0)
      ..set('ClipsDescendants', false)
      ..set('Image', '')
      ..set('ScaleType', const RbxEnum(0))
      ..set('ImageTransparency', (1 - opacity.clamp(0.0, 1.0)).toDouble());
  }

  RbxInstance _imageNode(Node n, Rect rect, Rect parent) {
    final name = _imageName(n.name);
    final label = _imageLabel(name, rect, parent, rotation: n.rotation, hidden: n.hidden, opacity: n.opacity);
    final fit = n.imageFit == 'cover' ? 4 : (n.imageFit == 'contain' ? 3 : 0);
    label.set('ScaleType', RbxEnum(fit));
    if (n.radius > 0) label.add(_corner(_radius(n.radius, rect)));
    if (n.strokeWidth > 0) {
      label.add(RbxInstance('UIStroke', name: 'UIStroke')
        ..set('Thickness', n.strokeWidth)
        ..set('Color', Color3.argb(n.strokeColor))
        ..set('Transparency', _transparency(n.strokeColor, n.opacity))
        ..set('ApplyStrokeMode', const RbxEnum(1)));
    }
    _r.images.add(RasterJob(name, null, rect.width, rect.height, sourceImage: n.imageFile));
    _r.warn('Your own images must be uploaded to Roblox and assigned (listed below)');
    return label;
  }

  /// Renders the given layers to one image; returns an ImageLabel placed at their union rect.
  RbxInstance _rasterLabel(Node source, Rect rect, Rect parent, String name, List<Node> parts) {
    final imgName = _imageName(name);
    final clones = parts.map((p) => p.clone()).toList();
    final union = parts.map((p) => p.rect).reduce((a, b) => a.expandToInclude(b));
    for (final c in clones) {
      c.hidden = false;
      c.translate(-union.left, -union.top);
      if (!c.isContainer) c.rotation = parts.length == 1 ? 0 : c.rotation;
    }
    final root = clones.length == 1 ? clones.first : Node(type: NodeType.group, name: imgName, children: clones);
    final rotation = parts.length == 1 && !source.isContainer ? source.rotation : 0.0;
    _r.images.add(RasterJob(imgName, root, max(1.0, union.width), max(1.0, union.height)));
    _r.warn('Vector art, shapes and drawings cannot be Roblox UI, so they were exported as images');
    return _imageLabel(imgName, union, parent, rotation: rotation, hidden: source.hidden, opacity: source.opacity);
  }

  List<RbxInstance> _convertAssetGroup(Node g, Rect parent) {
    final rect = g.rect;
    final texts = g.children.where((c) => c.type == NodeType.text).toList();
    final art = g.children.where((c) => c.type != NodeType.text).toList();
    if (art.isEmpty) {
      final f = _frame(g, rect, parent, transparent: true);
      _convertList(g.children, f, rect);
      return [f];
    }
    final image = _rasterLabel(g, rect, parent, g.name, art);
    if (texts.isEmpty) {
      image.props['Name'] = _cleanName(image.props['Name'] as String, 'Image');
      if (g.hidden) image.props['Visible'] = false;
      return [image];
    }
    final f = _frame(g, rect, parent, transparent: true);
    // The image is positioned relative to the wrapper frame.
    final union = art.map((p) => p.rect).reduce((a, b) => a.expandToInclude(b));
    image
      ..props['Position'] = _pos(union, rect)
      ..props['Size'] = _size(union, rect)
      ..props['Visible'] = true;
    f.add(image);
    _convertList(texts, f, rect);
    return [f];
  }
}
