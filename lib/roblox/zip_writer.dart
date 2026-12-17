import 'dart:convert';
import 'dart:typed_data';

/// Minimal ZIP writer (stored, no compression). Enough for packaging an export.
class ZipFile {
  final String name;
  final Uint8List data;
  ZipFile(this.name, this.data);
  ZipFile.text(String name, String text) : this(name, Uint8List.fromList(utf8.encode(text)));
}

final List<int> _crcTable = () {
  final t = List<int>.filled(256, 0);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1);
    }
    t[n] = c;
  }
  return t;
}();

int crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

Uint8List buildZip(List<ZipFile> files) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  void u16(BytesBuilder b, int v) => b
    ..addByte(v & 255)
    ..addByte((v >> 8) & 255);
  void u32(BytesBuilder b, int v) {
    u16(b, v & 0xFFFF);
    u16(b, (v >> 16) & 0xFFFF);
  }

  var offset = 0;
  for (final f in files) {
    final name = utf8.encode(f.name);
    final crc = crc32(f.data);
    final local = BytesBuilder();
    u32(local, 0x04034B50);
    u16(local, 20); // version needed
    u16(local, 0x0800); // UTF-8 names
    u16(local, 0); // stored
    u16(local, 0); // time
    u16(local, 0x21); // date (1980-01-01)
    u32(local, crc);
    u32(local, f.data.length);
    u32(local, f.data.length);
    u16(local, name.length);
    u16(local, 0);
    local.add(name);
    local.add(f.data);
    final bytes = local.toBytes();
    out.add(bytes);

    u32(central, 0x02014B50);
    u16(central, 20);
    u16(central, 20);
    u16(central, 0x0800);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0x21);
    u32(central, crc);
    u32(central, f.data.length);
    u32(central, f.data.length);
    u16(central, name.length);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u32(central, 0);
    u32(central, offset);
    central.add(name);
    offset += bytes.length;
  }
  final cd = central.toBytes();
  out.add(cd);
  u32(out, 0x06054B50);
  u16(out, 0);
  u16(out, 0);
  u16(out, files.length);
  u16(out, files.length);
  u32(out, cd.length);
  u32(out, offset);
  u16(out, 0);
  return out.toBytes();
}
