<div align="center">

# Cortex

**Professional ESP and visual-overlay library for Luau.**

Single-file. Reversible. Feature-detected. Built for players, models, and parts with zero per-frame table allocation in the hot path.

![Luau](https://img.shields.io/badge/Luau-Client--Side-00A2FF?style=flat-square)
![Platform](https://img.shields.io/badge/Platform-Roblox-E2231A?style=flat-square)
![Renderer](https://img.shields.io/badge/Renderer-Drawing%20%7C%20Highlight%20%7C%20Billboard-7C5CFF?style=flat-square)
![Build](https://img.shields.io/badge/Build-Single--File-111111?style=flat-square)
![License](https://img.shields.io/badge/License-MIT-6E7781?style=flat-square)

</div>

---

## Overview

Cortex is a clean, professional ESP library for Roblox client environments. It renders boxes, corner brackets, 3D bounds, tracers, skeletons, highlights, and titles over any `Model`, `BasePart`, or player character.

The library is designed around three principles:

1. **Correct rendering** — accurate world-space bounds, viewport projection, and on-screen culling.
2. **Performance** — cached merged options, reused scratch tables, a single per-frame origin lookup, and direct hot-path property writes.
3. **Safety and reversibility** — no global pollution, isolated service references, protected GUI containers, contained errors, and full teardown.

Cortex is a drop-in refactor of the original source. The public API and configuration keys are preserved, so existing scripts continue to work without changes.

> Executor use can flag accounts; run only in authorized, private, or owned environments.

---

## Table of Contents

- [Features](#features)
- [Feature Matrix](#feature-matrix)
- [Requirements](#requirements)
- [Installation](#installation)
- [Quick Start](#quick-start)
- [Configuration](#configuration)
- [API Reference](#api-reference)
- [Examples](#examples)
- [Architecture](#architecture)
- [Runtime Systems](#runtime-systems)
- [Security and Compatibility](#security-and-compatibility)
- [Performance Tuning](#performance-tuning)
- [Troubleshooting](#troubleshooting)
- [Limitations](#limitations)
- [FAQ](#faq)
- [Changelog](#changelog)
- [Roadmap](#roadmap)
- [License](#license)
- [Disclaimer](#disclaimer)

---

## Features

### Visual Layers

- **2D box** — screen-space rectangle from projected bounds.
- **Corner brackets** — stylized corner-only box (default).
- **3D box** — full world-space wireframe with 12 edges.
- **Tracers** — lines from a screen origin (top, center, bottom) to the target.
- **Skeleton** — R15 and R6 bone lines, auto-detected.
- **Highlight** — engine `Highlight` adornee with fill/outline control and depth mode.
- **Titles** — Drawing-based text or a styled `BillboardGui` tag.
- **Distance labels** — optional stud distance appended to titles.

### Targeting

- Add any `Model`, `BasePart`, or character.
- Bulk add with `AddMany`.
- Automatic player tracking (`Players` flag) with character respawn handling.
- Optional local-player inclusion.
- Per-target option overrides merged over the global config.
- Per-target distance culling via `MaxDistance`.

### Engineering

- Single file, clean public API.
- No global variable leakage.
- `cloneref` service isolation where available.
- Hidden GUI container via `gethui` / `protectgui` where available.
- Cached merged options (no per-frame table merges).
- Reused scratch tables for corners and projection (zero hot-path table allocation).
- Single per-frame local-origin computation.
- Contained errors via `pcall` at creation, removal, and frame boundaries.
- Weak instance registry and reload guard.
- Full `Destroy` and `DestroyAll` teardown.

---

## Feature Matrix

| Layer | Capability | Default | Backend |
|---|---|---:|---|
| Box | 2D / Corners / 3D / None | Corners | Drawing |
| Tracer | Top / Center / Bottom origin | Off | Drawing |
| Skeleton | R15 / R6 auto-detect | Off | Drawing |
| Title | Drawing text or Billboard tag | On (Drawing) | Drawing / BillboardGui |
| Highlight | Fill + outline, depth mode | Off | Highlight |
| Distance | Stud label on title | Off | Title layer |
| Players | Auto-track all characters | Off | Players service |
| Culling | Max distance + off-screen | On | Projection |
| Security | cloneref / hidden container | Auto | Feature-detected |
| Lifecycle | Destroy / DestroyAll | Available | API |

---

## Requirements

### Minimum

- Roblox client environment capable of executing the library.
- Luau runtime.
- Access to `Players`, `RunService`, `CoreGui`, and `Workspace`.

### Backend Requirements by Layer

| Layer | Requires |
|---|---|
| Box / Tracer / Skeleton / Drawing title | Executor `Drawing` API |
| Highlight | `Instance.new("Highlight")` + adornee |
| Billboard title | `Instance.new("BillboardGui")` |
| Player tracking | `Players` service signals |

If the `Drawing` API is unavailable, Cortex degrades gracefully: Drawing-based layers are skipped, while Highlight and Billboard layers still function.

### Recommended

- Executor with support for:
  - `getgenv`
  - `cloneref`
  - `gethui`
  - `protectgui` / `syn.protect_gui`
  - `Drawing`

---

## Installation

### Hosted Load

```lua
local Cortex = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Cortex/cortex.lua"))()
```

### Local Load

```lua
local Cortex = loadstring(readfile("Cortex.lua"))()
```

### Direct Load

```lua
local Cortex = loadstring([[
    -- Cortex source here
]])()
```

### Loading Rules

- Load once per client session.
- On reload, the previous `getgenv().Cortex` instance is destroyed automatically.
- Multiple ESP objects can coexist; each owns its own render connection.
- Call `Destroy` or `DestroyAll` before unloading to remove all drawings and GUIs.
- Do not load untrusted remote code; pin versions when distributing.

---

## Quick Start

```lua
local Cortex = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Cortex/cortex.lua"))()

local esp = Cortex:Create("Players", {
    Players = true,
    IncludeLocalPlayer = false,

    Color = Color3.fromRGB(170, 110, 255),
    BoxType = "Corners",
    BoxThickness = 1.5,

    Title = true,
    TitleMode = "Drawing",
    TitleProperty = "DisplayName",
    ShowDistance = true,

    Tracer = true,
    TracerOrigin = "Bottom",

    Skeleton = true,
    Highlight = false,
})
```

Toggle at runtime:

```lua
esp:SetEnabled(false)
esp:SetEnabled(true)
esp:SetColor(Color3.fromRGB(255, 90, 90))
```

Clean teardown:

```lua
esp:Destroy()
-- or remove every Cortex object
Cortex:DestroyAll()
```

---

## Configuration

Options are passed to `Cortex:Create(name, options)` and merged over defaults. Per-target options passed to `Add`/`Update` override the global config for that target only.

### Core

| Key | Type | Default | Description |
|---|---|---:|---|
| `Enabled` | boolean | `true` | Master switch for the object. |
| `Players` | boolean | `false` | Auto-track all player characters. |
| `IncludeLocalPlayer` | boolean | `false` | Include the local player when `Players` is on. |

### Box

| Key | Type | Default | Description |
|---|---|---:|---|
| `Color` | Color3 | `(170,110,255)` | Primary color for box, tracer, skeleton, and fallback highlight. |
| `BoxType` | string | `"Corners"` | `"Corners"`, `"Corner"`, `"2D"`, `"3D"`, or `"None"`. |
| `BoxThickness` | number | `1.5` | Line thickness. |
| `BoxTransparency` | number | `1` | Line transparency (Drawing convention: 1 = opaque). |

### Tracer

| Key | Type | Default | Description |
|---|---|---:|---|
| `Tracer` | boolean | `false` | Draw a tracer line to the target. |
| `TracerOrigin` | string | `"Bottom"` | `"Top"`, `"Center"`, or `"Bottom"`. |
| `TracerThickness` | number | `1.25` | Tracer line thickness. |
| `TracerTransparency` | number | `1` | Tracer transparency. |

### Highlight

| Key | Type | Default | Description |
|---|---|---:|---|
| `Highlight` | boolean | `false` | Enable engine Highlight adornee. |
| `FillColor` | Color3 or nil | `nil` | Fill color; falls back to `Color`. |
| `OutlineColor` | Color3 or nil | `nil` | Outline color; falls back to `Color`. |
| `FillTransparency` | number | `0.82` | Highlight fill transparency. |
| `OutlineTransparency` | number | `0` | Highlight outline transparency. |
| `DepthMode` | Enum.HighlightDepthMode | `AlwaysOnTop` | `AlwaysOnTop` or `Occluded`. |

### Title

| Key | Type | Default | Description |
|---|---|---:|---|
| `Title` | boolean | `true` | Show a title/tag. |
| `TitleMode` | string | `"Drawing"` | `"Drawing"` or `"Billboard"`. |
| `TitleProperty` | string | `"DisplayName"` | `"DisplayName"` or `"Name"` for players. |
| `TitleText` | string or nil | `nil` | Static override; ignores player property when set. |
| `TitlePrefix` | string | `""` | Prepended to the title. |
| `TitleSuffix` | string | `""` | Appended to the title. |
| `TitleColor` | Color3 | `(232,232,238)` | Title text color. |
| `TitleSize` | number | `13` | Text size. |
| `TitleOffset` | number | `5` | Vertical offset above the box (Drawing mode). |
| `TitleOutline` | boolean | `true` | Text stroke/outline. |
| `TitleRichText` | boolean | `true` | RichText for Billboard mode. |
| `BillboardOffset` | Vector3 | `(0,2.9,0)` | Studs offset for Billboard mode. |

### Distance

| Key | Type | Default | Description |
|---|---|---:|---|
| `ShowDistance` | boolean | `false` | Append distance to the title. |
| `DistanceUnit` | string | `"studs"` | Unit label shown after the number. |
| `MaxDistance` | number | `math.huge` | Cull targets beyond this distance. |

### Skeleton

| Key | Type | Default | Description |
|---|---|---:|---|
| `Skeleton` | boolean | `false` | Draw bone lines. |
| `SkeletonThickness` | number | `1.25` | Bone line thickness. |
| `SkeletonTransparency` | number | `1` | Bone line transparency. |

---

## API Reference

### Library

#### `Cortex:Create(name, options)`

Creates an ESP object and starts its render connection.

```lua
local esp = Cortex:Create("Players", { Players = true })
```

Returns: `ESPObject`.

#### `Cortex.new(name, options)`

Alias for `Create`.

```lua
local esp = Cortex.new("Players", { Players = true })
```

#### `Cortex:DestroyAll()`

Destroys every active Cortex object and clears the registry.

```lua
Cortex:DestroyAll()
```

#### `Cortex.Version`

Version string.

```lua
print(Cortex.Version)
```

---

### ESP Object

#### `esp:Add(target, options)`

Adds a `Model`, `BasePart`, or character. Returns a state table, or `nil` if invalid.

```lua
esp:Add(workspace.BossModel, { Color = Color3.fromRGB(255, 170, 0), BoxType = "3D" })
```

If the target already exists, its options are updated instead.

#### `esp:AddMany(targets)`

Adds an array of targets. Returns the number added.

```lua
local count = esp:AddMany({ workspace.A, workspace.B, workspace.C })
```

#### `esp:Remove(target)`

Removes a target and destroys its drawings/GUIs. Returns `true` if removed.

```lua
esp:Remove(workspace.BossModel)
```

#### `esp:Update(target, options)`

Merges per-target options and marks the target dirty.

```lua
esp:Update(workspace.BossModel, { Color = Color3.fromRGB(0, 255, 120) })
```

#### `esp:Update(settings)`

When passed a table instead of an Instance, behaves as `SetOptions`.

```lua
esp:Update({ BoxType = "2D", Tracer = true })
```

#### `esp:SetOptions(options)`

Merges global options and invalidates cached merges for all targets.

```lua
esp:SetOptions({ Skeleton = true, Highlight = true })
```

#### `esp:SetColor(color)`

Sets the global primary color.

```lua
esp:SetColor(Color3.fromRGB(255, 255, 255))
```

#### `esp:SetEnabled(value)`

Enables or disables rendering. Hides all layers when disabled.

```lua
esp:SetEnabled(false)
```

#### `esp:SetPlayersEnabled(value)`

Enables or disables automatic player tracking, wiring `CharacterAdded`, `CharacterRemoving`, `PlayerAdded`, and `PlayerRemoving`.

```lua
esp:SetPlayersEnabled(true)
```

#### `esp:Refresh()`

Re-collects parts and rebuilds part maps for all targets; removes dead targets.

```lua
esp:Refresh()
```

Use after a target's children change (e.g., accessories added/removed).

#### `esp:GetTargets()`

Returns an array of current targets.

```lua
for _, target in ipairs(esp:GetTargets()) do
    print(target:GetFullName())
end
```

#### `esp:Destroy()`

Disconnects the render loop, stops player tracking, removes all targets and their drawings/GUIs, and unregisters the object.

```lua
esp:Destroy()
```

---

## Settings GUI + ESP Previewer

### Player tracking fix
Characters are now added reliably: `Add` retries until parts stream in, and `DescendantAdded` marks the target for part refresh. All players (including late joiners and respawns) receive ESP.

### Object ESP
`esp:WatchFolder(folder, options)` adds every current `Model`/`BasePart` child and auto-tracks `ChildAdded`/`ChildRemoved`.

### Colors
- `SetColor(color)` — global color.
- `SetTargetColor(target, color)` — per-target override.
- `TeamColor = true` — uses the player's `TeamColor`.
- `Rainbow = true` — animated hue cycle.

### Health bar
`HealthBar = true` draws a vertical health bar left of the box (Humanoid-based).

### Settings GUI + Previewer
```lua
local Cortex = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Cortex/cortex.lua"))()
local esp = Cortex:Create("Players", { Players = true })
Cortex:CreateGui(esp)
```
- Left: live **ESP preview** — a rig in a `ViewportFrame` with box/tracer/skeleton/highlight/title/health rendered over it, updating as you change settings.
- Right: full settings — dropdowns (BoxType, TracerOrigin, TitleMode, TitleProperty, DepthMode), toggles (Players, IncludeLocal, TeamColor, Rainbow, Tracer, Skeleton, HealthBar, Highlight, Title, Distance), sliders (thickness, fill transparency, title size, max distance), and a color picker.
- Header **Enabled** pill applies/disables the live ESP object.
- Lilac premium theme, Nebula/Lucide icons (with fallback), drag, `Insert` keybind, mobile floating button, auto-scale, `gethui`/`protectgui`.

### New API
| Method | Description |
|---|---|
| `esp:WatchFolder(folder, options)` | Track all models/parts in a folder. |
| `esp:SetTargetColor(target, color)` | Per-target color override. |
| `Cortex:CreateGui(espObject)` | Open the settings/preview GUI bound to an ESP object. |

### New options
`Rainbow`, `TeamColor`, `HealthBar`, `HealthBarThickness`.

---

## Examples

### Players ESP (corners + title + distance)

```lua
local esp = Cortex:Create("Players", {
    Players = true,
    BoxType = "Corners",
    Title = true,
    ShowDistance = true,
    Tracer = false,
    Skeleton = false,
    Highlight = false,
})
```

### Full players ESP

```lua
local esp = Cortex:Create("Players", {
    Players = true,
    BoxType = "2D",
    Tracer = true,
    TracerOrigin = "Bottom",
    Skeleton = true,
    Highlight = true,
    FillTransparency = 0.85,
    Title = true,
    ShowDistance = true,
})
```

### 3D bounds on a model

```lua
local esp = Cortex:Create("Objects", { Players = false })
esp:Add(workspace.Vehicle, {
    BoxType = "3D",
    Color = Color3.fromRGB(0, 200, 255),
    Title = true,
    TitleText = "Vehicle",
})
```

### Highlight-only (no Drawing API)

```lua
local esp = Cortex:Create("Glow", {
    Players = true,
    BoxType = "None",
    Title = false,
    Tracer = false,
    Skeleton = false,
    Highlight = true,
    FillColor = Color3.fromRGB(170, 110, 255),
    OutlineColor = Color3.fromRGB(255, 255, 255),
    FillTransparency = 0.8,
    DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
})
```

### Billboard titles

```lua
local esp = Cortex:Create("Tags", {
    Players = true,
    BoxType = "None",
    Title = true,
    TitleMode = "Billboard",
    TitleProperty = "DisplayName",
    ShowDistance = true,
    BillboardOffset = Vector3.new(0, 3.2, 0),
})
```

### Per-target color overrides

```lua
local esp = Cortex:Create("Mixed", { Players = true, Color = Color3.fromRGB(170, 110, 255) })

-- override a specific target
esp:Update(workspace.SpecialModel, { Color = Color3.fromRGB(255, 80, 80), BoxType = "3D" })
```

### Manual target list

```lua
local esp = Cortex:Create("Custom", { Players = false, BoxType = "Corners" })
esp:AddMany({ workspace.NPC1, workspace.NPC2, workspace.Crate })
```

---

## Architecture

```text
Cortex:Create
    |
    +-- Config Merge (defaults + options)
    |
    +-- Object Setup
    |       +-- Targets / PlayerTargets / PlayerConnections
    |       +-- RenderStepped connection
    |       +-- optional player tracking
    |
    +-- Render Frame
    |       +-- camera + local origin (once per frame)
    |       +-- per target:
    |       |       +-- merged options (cached, dirty-flag)
    |       |       +-- bounds -> world corners -> projection
    |       |       +-- culling (distance / off-screen / min-size)
    |       |       +-- box / tracer / skeleton / title / highlight
    |       +-- prune dead targets
    |
    +-- Teardown
            +-- Destroy / DestroyAll
            +-- disconnect + remove drawings + destroy GUIs
```

### Design Principles

- **Single file** — easy to distribute and audit.
- **Drop-in API** — original methods and keys preserved.
- **Feature detection** — Drawing, cloneref, gethui, protectgui are optional.
- **Zero hot-path allocation** — scratch tables and cached merges.
- **Containment** — errors at creation/removal/frame boundaries do not kill the loop.
- **Reversibility** — every drawing, highlight, and GUI is removed on teardown.

---

## Runtime Systems

### Render Loop

Each object owns one `RunService.RenderStepped` connection. The frame body is invoked through `pcall` so an unexpected error is contained and the loop continues next frame.

Per frame:
1. Read `Workspace.CurrentCamera`.
2. Compute the local origin once (local character root, else camera).
3. Iterate targets, render or hide, prune dead targets.

### Cached Merged Options

Global config and per-target options are merged once and cached on the target state. A `Dirty` flag triggers re-merge only when config or options change (`SetOptions`, `SetColor`, `SetEnabled`, `Update`, `Refresh`). This removes the original per-frame, per-target table merge.

### Scratch Tables

Each target state preallocates `_world` (8 world corners) and `_proj` (8 projected points) with `table.create(8)`. These are filled in place every frame, eliminating per-frame table allocation for geometry.

### Per-Frame Origin

Distance origin is computed once per frame instead of once per target, removing repeated `FindFirstChild` lookups.

### Drawing Lifecycle

- **Create** — `Drawing.new` wrapped in `pcall`; initial properties set once.
- **Update** — direct property writes in the hot path (no per-write `pcall`).
- **Hide** — `Visible = false` when a layer is disabled or culled.
- **Remove** — `:Remove()` wrapped in `pcall` on teardown.

### Player Tracking

When `Players` is enabled:
- Existing players are added.
- `PlayerAdded` / `PlayerRemoving` manage per-player connections.
- `CharacterAdded` / `CharacterRemoving` add/remove characters on respawn.
- Disabling or destroying disconnects all player connections and removes player targets.

### Hidden Container

Highlights and Billboard GUIs are parented to a hidden container resolved via `gethui()` when available, otherwise `CoreGui`. `protectgui` / `syn.protect_gui` is applied where supported.

---

## Security and Compatibility

### No Global Pollution

All helpers, services, and state are local. The only intentional global is `getgenv().Cortex` for reload safety.

### Service Isolation

Services are cached through a metatable that applies `cloneref` when available, falling back to the raw service otherwise.

### Protected GUIs

GUIs are parented to the hidden container and protected where the executor exposes `protectgui` or `syn.protect_gui`.

### Error Containment

`pcall` guards:
- Drawing creation and removal.
- Highlight/Billboard creation and destruction.
- Property writes on non-hot-path objects.
- The per-frame render body.

A missing executor function degrades gracefully rather than crashing.

### Weak Registry

Active objects are tracked in a weak-keyed table (`Library._instances`). Destroyed objects are removed explicitly and do not leak.

### Reload Guard

On load, any existing `getgenv().Cortex` with `DestroyAll` is destroyed before the new library initializes.

---

## Performance Tuning

### Lightest Profile

```lua
Cortex:Create("Light", {
    Players = true,
    BoxType = "Corners",
    Title = false,
    Tracer = false,
    Skeleton = false,
    Highlight = false,
    MaxDistance = 300,
})
```

### Reduce Cost Further

- Lower `MaxDistance` to cull far targets early.
- Disable `Skeleton` (most lines per target).
- Disable `Tracer` and `Highlight`.
- Use `BoxType = "Corners"` or `"2D"` instead of `"3D"`.
- Use `TitleMode = "Drawing"` instead of `"Billboard"` (no GUI instance per target).

### When Drawing Is Unavailable

Use Highlight + Billboard layers only:

```lua
Cortex:Create("NoDrawing", {
    Players = true,
    BoxType = "None",
    Title = true,
    TitleMode = "Billboard",
    Highlight = true,
})
```

### Large Target Counts

- Keep `Refresh` calls event-driven, not per-frame.
- Avoid per-frame `Update` calls; batch option changes.
- Prefer a single object with `Players = true` over many objects.

---

## Troubleshooting

| Symptom | Likely Cause | Fix |
|---|---|---|
| No boxes/tracers/skeletons. | `Drawing` API missing. | Use an executor with Drawing, or use Highlight/Billboard layers. |
| Highlights not visible. | `DepthMode` occluded or adornee invalid. | Use `AlwaysOnTop`; ensure target has parts. |
| Titles not showing (Drawing). | No Drawing API or `Title=false`. | Enable Title; use Drawing-capable executor or switch to Billboard. |
| Billboard tag not visible. | Root missing or GUI culled. | Ensure target has a root part; check `BillboardOffset`. |
| Skeleton missing limbs. | R6/R15 part names differ. | Call `Refresh` after character changes; custom rigs may not match. |
| Players not tracked. | `Players` flag off. | `SetPlayersEnabled(true)`. |
| Local player not shown. | `IncludeLocalPlayer` false. | Set `IncludeLocalPlayer = true`. |
| Tracer from wrong place. | `TracerOrigin` value. | Use `"Top"`, `"Center"`, or `"Bottom"`. |
| Leftover drawings after stop. | `Destroy` not called. | Call `esp:Destroy()` or `Cortex:DestroyAll()`. |
| FPS drop with many targets. | Too many layers/distance. | Lower `MaxDistance`, disable Skeleton/Tracer/Highlight. |
| Target not added. | Not an Instance or no parts. | Ensure a valid `Model`/`BasePart` with descendants. |

---

## Limitations

- Client-side only; no server state is read or written.
- Drawing-based layers require an executor `Drawing` API.
- No built-in team filtering; use per-target options or separate objects.
- No off-screen arrows; targets behind the camera are culled.
- Skeleton matching relies on standard R6/R15 part names.
- Bounds use `Model:GetBoundingBox` when available; otherwise a part-corner fallback.
- Executor use may violate platform or experience rules; account enforcement risk exists.

---

## FAQ

### Is Cortex game-specific?

No. It works with any `Model`, `BasePart`, or player character.

### Does it work without the Drawing API?

Yes, for Highlight and Billboard layers. Box/tracer/skeleton/Drawing-title layers are skipped.

### Can I track players automatically?

Yes. Set `Players = true`. Respawns are handled automatically.

### Can I override color per target?

Yes. Pass options to `Add` or `Update`; they merge over the global config for that target.

### Is it reversible?

Yes. `Destroy` removes all drawings, highlights, and GUIs and disconnects everything.

### Does it write to game memory or server state?

No. It only creates client-side Drawing objects and Instances.

### Is it safe to reload?

Yes. The reload guard destroys the previous instance before initializing.

### What is the default box style?

Corner brackets (`BoxType = "Corners"`).

---

## Changelog

### 1.1.0

Refactor release. Drop-in compatible with the original API.

Changed:
- Removed global leakage (`missing`, `cloneref`, `Services` now local).
- Local `cloneref` with fallback; cached service metatable.
- Hidden GUI container via `gethui` / `protectgui` where available.
- Cached merged options with dirty-flag invalidation (no per-frame merges).
- Reused scratch tables for world corners and projection (zero hot-path table allocation).
- Single per-frame local-origin computation.
- Direct hot-path Drawing writes; `pcall` only at creation/removal/frame boundaries.
- Added `Library:DestroyAll()` and weak instance registry.
- Added reload guard via `getgenv().Cortex`.
- Billboard GUIs parented to the hidden container instead of the target.
- Cleaner sectioning and consistent naming.

### 1.0.0f

Initial beta source.

---

## Roadmap

Potential future additions:

- Team / whitelist filtering helpers.
- Health bars and status text.
- Off-screen direction arrows.
- Config profiles and JSON import/export.
- Level-of-detail by distance (auto-disable skeleton/tracer far away).
- Optional snapline styles and dashed tracers.
- Per-layer transparency pulses and chams material options.

---

## License

MIT License.

You may use, modify, and distribute this library under the terms of the MIT license. Replace this section with your chosen license if distributing under different terms.

---

## Disclaimer

Cortex is provided for authorized testing, private experiences, accessibility/visual-debugging research, and performance experimentation.

You are responsible for how you use it. Do not use it to violate platform rules, experience rules, or other users' expectations. Unauthorized executor use may result in account enforcement.

The library is provided as-is, without warranty or guarantee of compatibility, safety, or uninterrupted operation.
