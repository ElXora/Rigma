# Rigma architecture

## Why Flutter

- Rigma's core is a custom 2D canvas with touch gestures (pan, pinch, drag, rotate, resize). Flutter's `CustomPainter`, gesture system and
  Skia/Impeller renderer are built for exactly this, and run natively on Android (no WebView).
- One Dart codebase also holds the Roblox serializer (binary byte writing) and the project model, which keeps them easy to unit test.
- A Flutter app builds on a stock GitHub Actions runner with `subosito/flutter-action`, which fits the "build without a computer" requirement.

Kotlin + Jetpack Compose would also work, but would mean writing the canvas engine, gesture handling and serializer with less tooling for custom 2D rendering.

## Layers

1. **Model**: `RigmaProject` (metadata + `document` scene graph). The scene graph is versioned JSON so old projects keep opening.
2. **Services**: `ProjectStore` persists projects (atomic write: temp file then rename). Later: asset packs, component library, exporters.
3. **UI**: screens read state through `StoreScope`. The editor has its own controller holding the scene graph, selection,
   and an undo/redo command stack; the canvas is one `CustomPainter` plus a gesture layer.

## Scene graph (implemented in lib/editor/node.dart)

Nodes: frame, rect, ellipse, text, button, image, shape, path, group. Coordinates are absolute (canvas space); The Roblox exporter converts to parent-relative UDim2 at export. Each node has id, name, locked, hidden, x, y, w, h, rotation, opacity, and style
(fill, gradient, stroke, radius, shadow, blur, padding). Nodes nest, so groups and frames map directly onto Roblox hierarchy.

## Risks

- **Roblox .rbxm/.rbxl**: the binary format uses chunks (META, INST, PROP, PRNT, END) with typed, interleaved property encodings and optional LZ4.
  Chunks may be stored uncompressed, so no LZ4 dependency is required. The risk is exact property encodings (UDim2, Color3, Font, enums). Plan: implement the writer
  against the published format spec, unit-test byte output, and verify by opening real files in Roblox Studio (done outside Studio with an independent reader; Studio itself still to be tested).
  Features Roblox cannot represent (for example blur, some shadows) will be listed in an export report instead of silently dropped.
- **MCP on Android**: Android apps cannot spawn stdio MCP servers. Realistic options are Rigma acting as an MCP client to a remote HTTP/SSE server,
  or Rigma hosting a local HTTP server while the app is open, which outside tools can only reach on the same device/LAN or through a tunnel.
  Rigma hosts a token-protected HTTP server (Streamable HTTP, JSON) for tools on the same Wi-Fi. Connection status will only show "connected" after a real handshake.
- **Large projects**: rendering will use repaint boundaries and cached images for the asset layer.
