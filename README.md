# Rigma - Mobile Game UI Studio

**Design. Create. Export.**

Rigma is a native Android app (Flutter, not a WebView) for designing game interfaces on your phone and exporting them to Roblox Studio.

## What it does

- **Editor**: touch canvas (two fingers pan and zoom), frames, rectangles, circles, text, buttons, images, shapes and freehand drawing. Select, multi-select, move, resize, rotate, snap to grid, alignment guides, copy/paste, group, lock, hide, undo/redo, properties panel, nested layers panel, autosave, PNG export (0.5x to 3x).
- **Asset library**: 83 built-in vector game assets (coins, gems, swords, HUD bars, buttons...), search, favorites, recents, SVG/PNG/JPG import, installable packs, recolor. See `docs/ASSET_PACKS.md` and `docs/rigma-core-preview.png`.
- **Templates and components**: 20 editable templates (`docs/rigma-templates-preview.png`) and 21 reusable components (`docs/rigma-components-preview.png`), plus your own components with instances (reset, update main, update all, detach).
- **Roblox export**: real `.rbxm` model and `.rbxl` place files (ScreenGui, Frame, TextLabel, TextButton, ImageLabel, UICorner, UIStroke, UIGradient, UIPadding, UIAspectRatioConstraint, UITextSizeConstraint) plus a zip with images and a helper script. See `docs/ROBLOX_EXPORT.md`.
- **MCP server**: let Claude Code or Claude Desktop read and edit your designs over Wi-Fi, with a token and Read/Edit/Export switches, connection test and activity log. See `docs/MCP.md`.

## Honest status

Checked outside the app: the Roblox serializer, the converter and the MCP server run against the real Dart analyzer and runtime; all 80 template exports are read back by an independent Roblox file reader with 0 schema problems; the MCP server answers real HTTP requests in automated checks. The Flutter screens are compiled only by the GitHub Actions build. **Nothing has been tried on a phone or opened in Roblox Studio yet**, so expect small issues and report them.

Known limits: groups and frames cannot be rotated; `.rigma.json` project exports do not include imported images or installed asset packs; Roblox UI cannot contain vectors, shadows or blur (see the export report); MCP runs only while Rigma is open and uses plain HTTP on your local network.

## Build the APK with GitHub Actions (no computer needed)

1. Create a GitHub repository and upload every file from this project to the repository root.
   Make sure `.github/workflows/build-apk.yml` is included (hidden folders are sometimes skipped by phone file managers).
2. Open the **Actions** tab, choose **Build Rigma APK**, then **Run workflow**. It also runs on every push to `main`.
3. When it finishes, download the **Rigma-APK** artifact, unzip it and install `app-release.apk`.

The workflow generates the Android platform folder (`flutter create`), forces a recent compile SDK for all plugins, adds the INTERNET permission (for MCP), creates launcher icons from the Rigma logo, runs analysis (non-blocking) and builds a release APK signed with the debug key, which is fine for sideloading.

## Build locally (optional)

```
flutter create --platforms=android --org com.mrawo --project-name rigma .
flutter pub get
dart run flutter_launcher_icons
flutter run
```

## Project layout

```
lib/
  main.dart, theme.dart, app_info.dart
  models/      projects, canvas presets
  services/    ProjectStore (JSON files on device)
  editor/      scene graph (node.dart), controller (gestures, undo), canvas, painter, properties, layers
  assets/      asset library, SVG import
  kits/        templates and components
  roblox/      binary writer, converter, export service, zip writer
  mcp/         HTTP MCP server, design operations, tools backend
  settings/    app settings
  screens/     home, projects, editor, assets, templates, components, export, MCP, settings
  widgets/     logo, thumbnails, cards, dialogs
assets/        logo, font, asset pack, templates, components
tools/         generators for the built-in pack, templates and components
docs/          architecture, asset packs, Roblox export, MCP
```

## Credits

Heading font: Pixelify Sans (SIL Open Font License, see `assets/fonts/OFL.txt`).
