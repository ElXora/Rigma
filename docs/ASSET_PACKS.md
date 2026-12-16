# Rigma asset packs

Rigma ships with the **Rigma Core** pack (83 vector game assets, see `docs/rigma-core-preview.png`).
You can install more packs from the Assets tab: **+ > Install asset pack**, then pick a `.json` file.

Assets are drawn from real vector shapes, so they scale without blurring and drop into a design as
editable layers (a group of Vector and Text layers). Select the group and use **Properties > Recolor**
to change a color everywhere it appears.

## Pack file format

```json
{
  "format": "rigma-pack",
  "version": 1,
  "id": "my-pack",
  "name": "My Pack",
  "author": "You",
  "description": "Optional text",
  "assets": [
    {
      "id": "red-button",
      "name": "Red Button",
      "category": "Actions",
      "tags": ["button", "red"],
      "w": 200, "h": 80,
      "shapes": [
        { "d": "M20 8H180A32 32 0 0 1 180 72H20A32 32 0 0 1 20 8Z",
          "fill": 4294923926, "fill2": 4291167790, "angle": 90,
          "stroke": 4287834650, "sw": 3, "op": 1 },
        { "t": "text", "text": "GO", "x": 0, "y": 8, "w": 200, "h": 64,
          "size": 30, "color": 4294967295, "font": "pixel", "align": 1 }
      ]
    }
  ]
}
```

- `id` (pack): 2-41 characters, lowercase letters, digits, `-` or `_`. `rigma-core` and `my-assets` are reserved.
- `w`, `h`: the size of the asset's drawing box. Shape coordinates use this box. Optional `vx`, `vy` shift the box origin.
- Shape `d`: SVG path data. Supported commands: M L H V C S Q T A Z (absolute and relative).
- Colors are integers in `0xAARRGGBB` form (for example white is `4294967295`).
- `fill` / `fill2` / `angle`: solid fill, or a two-color linear gradient (angle in degrees, 90 = top to bottom). Omit `fill` for stroke-only shapes.
- `stroke` / `sw`: outline color and width (in box units). `op`: shape opacity (0 to 1).
- Text shapes use `"t": "text"`, with `font` one of `pixel`, `sans`, `serif`, `mono` and `align` 0 left, 1 center, 2 right.
- An asset can instead point at an image already stored on the device with `"image": "<file>"`; this is what imported PNG/JPG assets use.

## Importing your own

- **SVG**: Assets tab, **+ > Import SVG**. Supported: path, rect, circle, ellipse, line, polygon, polyline, groups, solid colors,
  two-stop linear/radial gradients, opacity. Not supported yet: transforms, text, filters, masks, clip paths, `<use>`.
  Anything skipped is reported after import.
- **PNG / JPG**: **+ > Import image**. Transparent PNGs keep their transparency. Imported items appear under *Imported* (pack *My Assets*).

## Regenerating the core pack

`python3 tools/gen_pack.py` rebuilds `assets/packs/rigma-core.json` and the preview sheet (`pip install cairosvg` for the preview).
