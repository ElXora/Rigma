# Rigma - Mobile Game UI Studio

**Design. Create. Export.**

Rigma is a native Android app (Flutter) for designing game interfaces on your phone and exporting them to Roblox Studio.
It is not a website and does not use a WebView.

## Status

| Phase | Scope | State |
|---|---|---|
| 1 | Foundation: branding, home, project create/rename/duplicate/delete/reopen, import/export of projects, APK workflow | **In this build** |
| 2 | Editor: canvas, tools, selection, layers, properties, undo/redo, PNG export | **In this build (needs on-device testing)** |
| 3 | Game asset library: 83 vector assets, search, favorites, recents, SVG/PNG/JPG import, installable packs, recolor | **In this build (needs on-device testing)** |
| 4 | Templates (20) and reusable components (21 built-in + your own) | **In this build (needs on-device testing)** |
| 5 | Roblox export (.rbxm / .rbxl) | Planned |
| 6 | MCP | Planned |
| 7 | Polish and release | Planned |

## Editor (Phase 2)

- Canvas: one finger edits, two fingers pan and zoom. Grid, grid snapping, alignment guides.
- Tools: Select, Frame, Rectangle, Circle, Text, Button, Image, Shape (polygon/star), Draw (freehand). Drag to size, or tap to place a default size. New elements land inside the frame under them.
- Selection: tap, marquee drag on empty space, or the Multi toggle. Move, resize (corner handles), rotate (top handle, snaps every 15 degrees).
- Actions: duplicate, copy/paste, delete, group/ungroup, forward/backward, lock, hide, undo/redo (100 steps).
- Properties sheet: position, size, rotation, opacity, fill, gradient, border, corner radius, shadow, layer blur, text content/size/font/alignment/color/padding, image fit, shape points.
- Layers sheet: nested tree, drag to reorder, rename, hide, lock, duplicate, delete, group.
- Autosave with a rendered thumbnail. Export PNG (0.5x to 3x, transparent) from the editor menu.

Known limits: groups and frames cannot be rotated; imported images are stored on the device and are not yet included in `.rigma.json` exports (a bundled project format comes in Phase 7).

## Asset library (Phase 3)

- Assets tab and the editor's **Assets** button: search, category filters, favorites, recently used.
- 83 built-in vector game assets (currencies, shop, rewards, items, HUD, actions, social, UI). Preview: `docs/rigma-core-preview.png`.
- Inserted as editable layers; resize like any group and recolor from Properties. Import SVG, PNG and JPG; install extra packs. Format: `docs/ASSET_PACKS.md`.

## Templates and components (Phase 4)

- **Templates tab**: 20 editable screens (Simulator, Tycoon, RPG, FPS, Fighting, Sword Fighting, Survival, Obby, Pet Simulator, Inventory, Shop, Main Menu, Settings, Loading, Profile, Leaderboard, Quests, Trading, Battle Pass, Mobile HUD). "Use this template" creates a project at the template's canvas size. Preview: `docs/rigma-templates-preview.png`.
- **Components** (More > Components, or the editor's Components button): 21 built-in pieces (buttons, currency, bars, slots, cards, popups, nav bars, rows). Select layers in the editor and tap **Make comp.** to save your own; they are available in every project.
- **Instances** remember their main component. In Properties you can Reset to main, Update main from this layer (your own components), Update all instances in the design, or Detach.

Templates and components are plain layer trees (`tools/gen_kits.py` generates the built-in ones), so every color, text, icon and position is editable.

## Build the APK with GitHub Actions (no computer needed)

1. Create a new GitHub repository and upload every file from this project to the repository root.
   Make sure the `.github/workflows/build-apk.yml` file is included (hidden folders are sometimes skipped by phone file managers).
2. Open the **Actions** tab, choose **Build Rigma APK**, then **Run workflow**. It also runs on every push to `main`.
3. When it finishes, open the run and download the **Rigma-APK** artifact. Unzip it and install `app-release.apk`.

The workflow runs `flutter create` to generate the Android platform folder, creates the launcher icons from the Rigma logo,
and builds a release APK (signed with the debug key, which is fine for sideloading).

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
  main.dart            app entry, theme, store
  theme.dart           colors, pixel heading style, ThemeData
  models/              RigmaProject, canvas presets
  services/            ProjectStore (JSON files on device)
  state/               StoreScope (InheritedNotifier)
  screens/             shell, home, projects, editor, more, settings
  widgets/             logo, thumbnail, project card, dialogs, new-project sheet
docs/ARCHITECTURE.md   technical decisions and risks
```

## Project files

Projects are stored as `<id>.rigma.json` in the app documents folder. Export shares a copy; Import adds it as a new project.

## Credits

Heading font: Pixelify Sans (SIL Open Font License, see `assets/fonts/OFL.txt`).
