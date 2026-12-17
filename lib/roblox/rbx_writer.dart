import 'dart:convert';
import 'dart:typed_data';

/// Pure-Dart writer for the Roblox binary model format (.rbxm / .rbxl).
/// Format: header, INST chunks (one per class), PROP chunks (one per class/property), PRNT chunk, END chunk.

class UDim {
  final double scale;
  final int offset;
  const UDim(this.scale, this.offset);
}

class UDim2 {
  final double sx;
  final int ox;
  final double sy;
  final int oy;
  const UDim2(this.sx, this.ox, this.sy, this.oy);
}

class Color3 {
  final double r, g, b;
  const Color3(this.r, this.g, this.b);
  factory Color3.argb(int argb) => Color3(((argb >> 16) & 255) / 255, ((argb >> 8) & 255) / 255, (argb & 255) / 255);
}

class Vec2 {
  final double x, y;
  const Vec2(this.x, this.y);
}

class RbxEnum {
  final int value;
  const RbxEnum(this.value);
}

class RbxFont {
  final String family;
  final int weight;
  final int style;
  const RbxFont(this.family, this.weight, [this.style = 0]);
}

class ColorKey {
  final double time;
  final Color3 color;
  const ColorKey(this.time, this.color);
}

class ColorSeq {
  final List<ColorKey> keys;
  const ColorSeq(this.keys);
}

class RbxInstance {
  final String className;
  final bool isService;
  final Map<String, Object> props = {};
  final List<RbxInstance> children = [];
  int referent = -1;

  RbxInstance(this.className, {String? name, this.isService = false}) {
    if (name != null) props['Name'] = name;
  }

  RbxInstance add(RbxInstance child) {
    children.add(child);
    return child;
  }

  RbxInstance set(String key, Object value) {
    props[key] = value;
    return this;
  }
}

const int _tString = 1, _tBool = 2, _tInt32 = 3, _tFloat32 = 4, _tUDim = 6, _tUDim2 = 7, _tColor3 = 12;
const int _tVector2 = 13, _tEnum = 18, _tColorSequence = 22, _tFont = 32;

int _typeOf(Object v) {
  if (v is String) return _tString;
  if (v is bool) return _tBool;
  if (v is int) return _tInt32;
  if (v is double) return _tFloat32;
  if (v is UDim) return _tUDim;
  if (v is UDim2) return _tUDim2;
  if (v is Color3) return _tColor3;
  if (v is Vec2) return _tVector2;
  if (v is RbxEnum) return _tEnum;
  if (v is ColorSeq) return _tColorSequence;
  if (v is RbxFont) return _tFont;
  throw ArgumentError('Unsupported property value: ${v.runtimeType}');
}

Object _defaultFor(int type) {
  switch (type) {
    case _tString:
      return '';
    case _tBool:
      return false;
    case _tInt32:
      return 0;
    case _tFloat32:
      return 0.0;
    case _tUDim:
      return const UDim(0, 0);
    case _tUDim2:
      return const UDim2(0, 0, 0, 0);
    case _tColor3:
      return const Color3(0, 0, 0);
    case _tVector2:
      return const Vec2(0, 0);
    case _tEnum:
      return const RbxEnum(0);
    case _tColorSequence:
      return const ColorSeq([ColorKey(0, Color3(1, 1, 1)), ColorKey(1, Color3(1, 1, 1))]);
    default:
      return const RbxFont('rbxasset://fonts/families/SourceSansPro.json', 400);
  }
}

class _Buf {
  final BytesBuilder _b = BytesBuilder(copy: false);
  void u8(int v) => _b.addByte(v & 255);
  void u16(int v) => _b
    ..addByte(v & 255)
    ..addByte((v >> 8) & 255);
  void u32(int v) => _b
    ..addByte(v & 255)
    ..addByte((v >> 8) & 255)
    ..addByte((v >> 16) & 255)
    ..addByte((v >> 24) & 255);
  void f32(double v) {
    final d = ByteData(4)..setFloat32(0, v, Endian.little);
    _b.add(d.buffer.asUint8List());
  }

  void bytes(List<int> v) => _b.add(v);
  void string(String s) {
    final enc = utf8.encode(s);
    u32(enc.length);
    _b.add(enc);
  }

  Uint8List take() => _b.toBytes();
  int get length => _b.length;
}

int _zigzag(int v) => ((v << 1) ^ (v >> 31)) & 0xFFFFFFFF;

int _rotatedFloatBits(double f) {
  final d = ByteData(4)..setFloat32(0, f, Endian.big);
  final bits = d.getUint32(0, Endian.big);
  return ((bits << 1) | (bits >> 31)) & 0xFFFFFFFF;
}

/// Writes 32-bit words as four byte planes (all most-significant bytes first).
void _interleave(_Buf out, List<int> words) {
  final n = words.length;
  final res = Uint8List(n * 4);
  for (var i = 0; i < n; i++) {
    final w = words[i];
    res[i] = (w >> 24) & 255;
    res[n + i] = (w >> 16) & 255;
    res[2 * n + i] = (w >> 8) & 255;
    res[3 * n + i] = w & 255;
  }
  out.bytes(res);
}

void _writeI32s(_Buf out, List<int> v) => _interleave(out, v.map(_zigzag).toList());
void _writeF32s(_Buf out, List<double> v) => _interleave(out, v.map(_rotatedFloatBits).toList());
void _writeReferents(_Buf out, List<int> refs) {
  final deltas = <int>[];
  for (var i = 0; i < refs.length; i++) {
    deltas.add(i == 0 ? refs[0] : refs[i] - refs[i - 1]);
  }
  _writeI32s(out, deltas);
}

class _ClassInfo {
  final int id;
  final String name;
  final bool service;
  final List<RbxInstance> instances = [];
  _ClassInfo(this.id, this.name, this.service);
}

class RbxWriter {
  /// Serializes the given top-level instances (and all descendants).
  static Uint8List write(List<RbxInstance> roots) {
    // Assign referents depth-first and group instances by class.
    final all = <RbxInstance>[];
    final parentOf = <RbxInstance, RbxInstance?>{};
    void walk(RbxInstance i, RbxInstance? p) {
      i.referent = all.length;
      all.add(i);
      parentOf[i] = p;
      for (final c in i.children) {
        walk(c, i);
      }
    }

    for (final r in roots) {
      walk(r, null);
    }
    final classes = <String, _ClassInfo>{};
    for (final i in all) {
      final key = '${i.className}|${i.isService}';
      classes.putIfAbsent(key, () => _ClassInfo(classes.length, i.className, i.isService)).instances.add(i);
    }

    final chunks = BytesBuilder();
    void chunk(String name, Uint8List data) {
      final h = _Buf();
      h.bytes(ascii.encode(name.padRight(4, '\u0000')));
      h.u32(0); // 0 = stored uncompressed
      h.u32(data.length);
      h.u32(0);
      chunks.add(h.take());
      chunks.add(data);
    }

    for (final c in classes.values) {
      final b = _Buf();
      b.u32(c.id);
      b.string(c.name);
      b.u8(c.service ? 1 : 0);
      b.u32(c.instances.length);
      _writeReferents(b, c.instances.map((i) => i.referent).toList());
      if (c.service) {
        for (var k = 0; k < c.instances.length; k++) {
          b.u8(1);
        }
      }
      chunk('INST', b.take());
    }

    for (final c in classes.values) {
      final names = <String>[];
      final types = <String, int>{};
      for (final inst in c.instances) {
        for (final e in inst.props.entries) {
          if (!types.containsKey(e.key)) {
            names.add(e.key);
            types[e.key] = _typeOf(e.value);
          }
        }
      }
      for (final prop in names) {
        final type = types[prop]!;
        final values = c.instances.map((i) => i.props[prop] ?? _defaultFor(type)).toList();
        final b = _Buf();
        b.u32(c.id);
        b.string(prop);
        b.u8(type);
        _writeValues(b, type, values);
        chunk('PROP', b.take());
      }
    }

    final prnt = _Buf();
    prnt.u8(0);
    prnt.u32(all.length);
    _writeReferents(prnt, all.map((i) => i.referent).toList());
    _writeReferents(prnt, all.map((i) => parentOf[i]?.referent ?? -1).toList());
    chunk('PRNT', prnt.take());
    chunk('END', Uint8List.fromList(ascii.encode('</roblox>')));

    final out = _Buf();
    out.bytes(ascii.encode('<roblox!'));
    out.bytes(const [0x89, 0xFF, 0x0D, 0x0A, 0x1A, 0x0A]);
    out.u16(0);
    out.u32(classes.length);
    out.u32(all.length);
    out.bytes(Uint8List(8));
    out.bytes(chunks.toBytes());
    return out.take();
  }

  static void _writeValues(_Buf b, int type, List<Object> v) {
    switch (type) {
      case _tString:
        for (final s in v) {
          b.string(s as String);
        }
        break;
      case _tBool:
        for (final x in v) {
          b.u8((x as bool) ? 1 : 0);
        }
        break;
      case _tInt32:
        _writeI32s(b, v.map((x) => x as int).toList());
        break;
      case _tFloat32:
        _writeF32s(b, v.map((x) => x as double).toList());
        break;
      case _tUDim:
        _writeF32s(b, v.map((x) => (x as UDim).scale).toList());
        _writeI32s(b, v.map((x) => (x as UDim).offset).toList());
        break;
      case _tUDim2:
        _writeF32s(b, v.map((x) => (x as UDim2).sx).toList());
        _writeF32s(b, v.map((x) => (x as UDim2).sy).toList());
        _writeI32s(b, v.map((x) => (x as UDim2).ox).toList());
        _writeI32s(b, v.map((x) => (x as UDim2).oy).toList());
        break;
      case _tColor3:
        _writeF32s(b, v.map((x) => (x as Color3).r).toList());
        _writeF32s(b, v.map((x) => (x as Color3).g).toList());
        _writeF32s(b, v.map((x) => (x as Color3).b).toList());
        break;
      case _tVector2:
        _writeF32s(b, v.map((x) => (x as Vec2).x).toList());
        _writeF32s(b, v.map((x) => (x as Vec2).y).toList());
        break;
      case _tEnum:
        _interleave(b, v.map((x) => (x as RbxEnum).value).toList());
        break;
      case _tColorSequence:
        for (final x in v) {
          final keys = (x as ColorSeq).keys;
          b.u32(keys.length);
          for (final k in keys) {
            b.f32(k.time);
            b.f32(k.color.r);
            b.f32(k.color.g);
            b.f32(k.color.b);
            b.f32(0);
          }
        }
        break;
      case _tFont:
        for (final x in v) {
          final f = x as RbxFont;
          b.string(f.family);
          b.u16(f.weight);
          b.u8(f.style);
          b.string('');
        }
        break;
    }
  }
}
