# Roblox export

Rigma writes the real Roblox binary model format (`<roblox!` header, INST / PROP / PRNT / END chunks). Nothing is a renamed PNG or JSON file.

## How a design becomes Roblox instances

| Rigma | Roblox |
|---|---|
| Project canvas | `ScreenGui` > `Frame "Canvas"` (+ `UIAspectRatioConstraint` in Scale layout) |
| Frame, Rectangle, Group | `Frame` |
| Circle | `Frame` + `UICorner` (50%) |
| Text | `TextLabel` |
| Button | `TextButton` (AutoButtonColor off) |
| Image (your own picture) | `ImageLabel` (picture must be uploaded) |
| Vector assets, shapes, drawings | `ImageLabel` with a rendered PNG (Roblox UI has no vector shapes) |
| Corner radius | `UICorner` |
| Border | `UIStroke` (Border mode) |
| Gradient | `UIGradient` (+ white background so the gradient shows) |
| Text padding | `UIPadding` |
| Text size (Scale layout) | `TextScaled` + `UITextSizeConstraint` (max = design size) |
| Rotation | `Rotation` (anchor point centered) |
| Hidden layer | `Visible = false` |
| Layer order | `ZIndex` (ZIndexBehavior Sibling) |

Names and hierarchy are preserved. Positions and sizes are written as fractions of the parent (**Scales to screen**) or fixed pixels (**Fixed pixels**).

## What cannot be represented (reported in the export screen and in EXPORT_REPORT.txt)

- Drop shadows and layer blur (dropped)
- Opacity on a frame or group only affects its own background, not its children
- Text larger than 100 (Roblox maximum) is reduced to 100
- Pictures cannot live inside a Roblox UI file. The zip contains the PNGs and `ApplyImages.lua`: upload the PNGs with Asset Manager > Bulk Import, paste the ids into the script, run it in the command bar.
- The pixel font has no Roblox equivalent (mapped to Fredoka One); sans is Gotham, serif is Merriweather, mono is Roboto Mono.

## Opening the file

- `.rbxm`: right-click **StarterGui** in the Explorer > **Insert from File...**
- `.rbxl`: **File > Open from File...** (a minimal place with your UI in StarterGui)

## Verification status

The serializer and converter are checked outside the app with the real Dart analyzer and runtime, and the output of all 20 built-in templates (scale and pixel layout, model and place = 80 files) is read back by an independent open-source Roblox file reader. Every property name and type (72,000+ checks) matches the reader's Roblox class schema. **The files have not yet been opened in Roblox Studio itself**, so please test one and report anything that looks off.
