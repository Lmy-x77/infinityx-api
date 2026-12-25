<div align="center">

# Vanta

**Universal Luau performance and session-continuity library for authorized Roblox client environments.**

Single-file. Reversible. Feature-detected. Built for low-end devices, long sessions, and controlled private experiences.

![Luau](https://img.shields.io/badge/Luau-Client--Side-00A2FF?style=flat-square)
![Platform](https://img.shields.io/badge/Platform-Roblox-E2231A?style=flat-square)
![Build](https://img.shields.io/badge/Build-Single--File-111111?style=flat-square)
![API](https://img.shields.io/badge/API-Stable-2EA043?style=flat-square)
![License](https://img.shields.io/badge/License-MIT-6E7781?style=flat-square)

</div>

---

## Overview

Vanta is a professional-grade Luau library that combines aggressive client-side performance optimization with session-continuity utilities. It is designed to be loaded once, configured through a clean API, and unloaded without leaving the client in a modified state.

The library focuses on three goals:

1. **Reduce render cost** by simplifying materials, textures, shadows, particles, lights, terrain detail, and post-processing.
2. **Maintain session stability** through idle handling, optional activity pulses, and Windows keep-awake input where supported.
3. **Stay reversible and adaptive** using original-value registries, weak references, budgeted sweeps, watchdog reapplication, and dynamic quality scaling.

Vanta is intentionally universal. It does not depend on a specific game, place ID, entity layout, or remote schema. Optional executor capabilities are feature-detected and gracefully degraded when unavailable.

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
- [Presets](#presets)
- [Architecture](#architecture)
- [Runtime Systems](#runtime-systems)
- [Security and Compatibility](#security-and-compatibility)
- [Keep-Awake Behavior](#keep-awake-behavior)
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

### Performance

- Global quality reduction.
- Optional FPS uncapping through supported executor APIs.
- Adaptive quality scaling based on measured frame time.
- Mesh detail reduction.
- Material simplification.
- Texture removal for decals, textures, mesh parts, and special meshes.
- Shadow suppression.
- Post-processing disablement.
- Atmosphere removal.
- Cloud reduction.
- Terrain water simplification.
- Grass and decoration removal.
- Particle disablement or rate capping.
- Trail lifetime capping.
- Light shadow suppression, disablement, and range capping.
- Accessory and layered-clothing removal.
- Clothing texture removal.
- Deferred signal behavior option.
- Watchdog reapplication for games that reset client properties.
- Budgeted descendant processing to avoid frame spikes.

### Session Continuity

- Roblox idle-kick handling through `LocalPlayer.Idled`.
- Optional periodic synthetic input.
- Optional movement pulses for custom idle detection.
- Windows keep-awake through real OS input where supported.
- Optional `AntiKick` namecall interception for private testing environments.
- Session statistics and runtime state inspection.

### Engineering

- Single-file library.
- Clean public API.
- Live configuration updates.
- Full restore and unload support.
- Weak-keyed registries to reduce memory retention.
- Idempotent property writes.
- Feature-detected executor functions.
- `cloneref` service isolation where available.
- `newcclosure` wrapping for namecall hooks where available.
- Thread identity elevation and restoration where supported.
- No unnecessary global pollution.

---

## Feature Matrix

| Module | Capability | Default | Notes |
|---|---:|---:|---|
| Graphics | Quality level reduction | Enabled | Uses `settings().Rendering.QualityLevel`. |
| Graphics | FPS cap control | Uncapped | Requires executor `setfpscap`. |
| Graphics | Adaptive quality | Disabled | Adjusts quality based on frame time. |
| Graphics | Mesh detail reduction | Enabled | Uses hidden `RenderFidelity` where possible. |
| Graphics | Material simplification | Enabled | Defaults to `Plastic`. |
| Graphics | Texture removal | Enabled | Frees texture memory and reduces sampling cost. |
| Lighting | Global shadows | Removed | Also disables part cast shadows and light shadows. |
| Lighting | Post-effects | Disabled | Bloom, blur, depth of field, sun rays, color correction. |
| Lighting | Atmosphere | Removed | Stashed and restored on unload. |
| Lighting | Technology override | Disabled | Optional hidden-property override. |
| World | Terrain water | Simplified | Waves, reflectance, transparency. |
| World | Grass/decoration | Removed | Controlled separately from water. |
| World | Clouds | Reduced | Cover and density set to zero. |
| Effects | Particles | Disabled | Can also cap rate instead of full disablement. |
| Effects | Trails | Lifetime capped | Optional. |
| Effects | Lights | Shadows removed | Full disablement and range capping are optional. |
| Character | Accessories | Preserved | Removal is optional. |
| Character | Clothing textures | Preserved | Removal is optional. |
| Session | Idle handling | Enabled | Uses `VirtualUser`. |
| Session | Activity pulse | Disabled | Optional periodic input. |
| Session | Movement pulse | Disabled | Moves character briefly; use carefully. |
| Session | Keep-awake | Enabled | Windows only where OS input APIs exist. |
| Session | AntiKick | Disabled | High-risk option; private testing only. |
| System | Auto-apply new instances | Enabled | Hooks `DescendantAdded`. |
| System | Watchdog | Enabled | Reapplies global settings periodically. |
| System | Verbose logging | Disabled | Useful for debugging. |

---

## Requirements

### Minimum

- Roblox client environment capable of executing the library.
- Luau runtime.
- Access to `game:GetService`.
- Access to `Workspace`, `Lighting`, `RunService`, `Players`, and `VirtualUser`.

### Recommended

- Executor or environment with support for:
  - `getgenv`
  - `cloneref`
  - `sethiddenproperty`
  - `gethiddenproperty`
  - `setfpscap`
  - `setthreadidentity` / `setthreadcontext`
  - `getthreadidentity` / `getthreadcontext`

### Optional Windows Keep-Awake

For OS-level keep-awake behavior, the environment should expose at least one of:

- `mousemoverel`
- `keypress` and `keyrelease`

If neither exists, Vanta falls back to session-only behavior. Operating-system sleep settings must then be configured manually.

---

## Installation

### Hosted Load

Host the library as a raw Lua file and load it with `game:HttpGet`.

```lua
local Vanta = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Vanta/vanta.lua"))()
```

### Local Load

If your environment supports reading local files:

```lua
local Vanta = loadstring(readfile("vanta.lua"))()
```

### Direct Load

For testing, paste the library source into a `loadstring` call:

```lua
local Vanta = loadstring([[
    -- Vanta source here
]])()
```

### Loading Rules

- Load Vanta once per client session.
- Calling `CreateSettings` again performs a clean restart.
- Previous Vanta instances are unloaded automatically when detected.
- Legacy `FPSBooster` and `AntiAfk` globals are also unloaded if present.
- Do not load untrusted remote code.
- Pin versions when distributing to other users.

---

## Quick Start

```lua
local Vanta = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Vanta/vanta.lua"))()

Vanta.CreateSettings({
    QualityLevel = 1,
    FpsCap = 0,

    AdaptiveQuality = true,
    TargetFPS = 60,

    RemoveShadows = true,
    RemoveTextures = true,
    SimplifyMaterials = true,
    DisableParticles = true,
    DisablePostEffects = true,

    AntiAfk = true,
    KeepAwake = true,
    KeepAwakeInterval = 50,

    Verbose = false,
})
```

Inspect runtime state:

```lua
local stats = Vanta.Stats()

print(stats.FPS)
print(stats.Quality)
print(stats.Processed)
print(stats.Effects)
print(stats.Prevented)
print(stats.AwakeMode)
```

Change a setting live:

```lua
Vanta.Set("FpsCap", 120)
Vanta.Set("ParticleRateCap", 20)
Vanta.Set("LightRangeCap", 24)
```

Restore original values without stopping the library:

```lua
Vanta.Restore()
```

Fully unload:

```lua
Vanta.Unload()
```

---

## Configuration

Configuration is passed to `Vanta.CreateSettings`.

```lua
Vanta.CreateSettings({
    -- keys here
})
```

Unknown keys are ignored by the live setter. Missing keys are filled from defaults. The active configuration is exposed through:

```lua
Vanta.Settings
getgenv().Settings
```

---

### Graphics Settings

| Key | Type | Default | Description |
|---|---|---:|---|
| `QualityLevel` | number | `1` | Base rendering quality. Lower values reduce visual fidelity and GPU load. |
| `FpsCap` | number | `0` | FPS cap. `0` means uncapped where supported. Requires `setfpscap`. |
| `AdaptiveQuality` | boolean | `false` | Dynamically adjusts quality based on measured frame time. |
| `TargetFPS` | number | `60` | Target frame rate used by adaptive quality. |
| `QualityFloor` | number | `1` | Lowest quality level adaptive scaling may select. |
| `QualityCeiling` | number | `10` | Highest quality level adaptive scaling may select. |
| `MeshDetail` | boolean | `true` | Reduces mesh detail using hidden render fidelity and mesh detail settings. |
| `SimplifyMaterials` | boolean | `true` | Replaces expensive materials with a simpler material. |
| `MaterialChoice` | string | `"Plastic"` | Material used when simplification is enabled. Must be a valid `Enum.Material` name. |
| `RemoveTextures` | boolean | `true` | Clears textures from decals, textures, mesh parts, and special meshes. |
| `RemoveShadows` | boolean | `true` | Disables global shadows, part shadow casting, and light shadows. |
| `DisablePostEffects` | boolean | `true` | Disables bloom, blur, depth of field, sun rays, and color correction. |
| `RemoveAtmosphere` | boolean | `true` | Removes atmosphere instances from the active tree. |
| `DisableClouds` | boolean | `true` | Reduces cloud cover and density. |
| `TerrainWater` | boolean | `true` | Simplifies water waves, reflectance, and transparency. |
| `RemoveGrass` | boolean | `true` | Disables terrain decoration. |
| `LightingTechnology` | string or nil | `nil` | Optional lighting technology override. Example: `"Compatibility"`. |

#### Adaptive Quality

When enabled, Vanta measures frame time using an exponential moving average and adjusts quality every two seconds.

Behavior:

- If FPS falls below `TargetFPS * 0.85`, quality decreases.
- If FPS rises above `TargetFPS * 1.1`, quality increases.
- Quality never goes below `QualityFloor`.
- Quality never exceeds `QualityCeiling`.

Example:

```lua
Vanta.CreateSettings({
    AdaptiveQuality = true,
    TargetFPS = 75,
    QualityFloor = 1,
    QualityCeiling = 8,
})
```

---

### Effect Settings

| Key | Type | Default | Description |
|---|---|---:|---|
| `DisableParticles` | boolean | `true` | Disables particle emitters, beams, trails, fire, smoke, and sparkles. |
| `ParticleRateCap` | number | `0` | Caps particle emitter rate. `0` disables capping. |
| `TrailLifetimeCap` | number | `0` | Caps trail lifetime. `0` disables capping. |
| `DisableLights` | boolean | `false` | Fully disables point, spot, and surface lights. |
| `LightRangeCap` | number | `0` | Caps light range. `0` disables capping. |

#### Particle Rate Cap

Use this when you want to preserve some visual effects while reducing load.

```lua
Vanta.CreateSettings({
    DisableParticles = false,
    ParticleRateCap = 15,
})
```

#### Light Range Cap

Reducing light range can lower lighting cost while preserving nearby illumination.

```lua
Vanta.CreateSettings({
    DisableLights = false,
    LightRangeCap = 20,
})
```

---

### Character Settings

| Key | Type | Default | Description |
|---|---|---:|---|
| `RemoveAccessories` | boolean | `false` | Removes accessories, wrap layers, and wrap targets. |
| `RemoveClothing` | boolean | `false` | Clears shirt, pants, and shirt graphic textures. |

These options are disabled by default because they significantly change character appearance.

Example:

```lua
Vanta.CreateSettings({
    RemoveAccessories = true,
    RemoveClothing = false,
})
```

---

### Session Settings

| Key | Type | Default | Description |
|---|---|---:|---|
| `AntiAfk` | boolean | `true` | Handles Roblox idle detection through `LocalPlayer.Idled`. |
| `AfkPulse` | boolean | `false` | Sends periodic synthetic input through `VirtualUser`. |
| `AfkPulseInterval` | number | `120` | Seconds between activity pulses. |
| `MovePulse` | boolean | `false` | Briefly presses movement input. May move the character. |
| `MovePulseInterval` | number | `90` | Seconds between movement pulses. |
| `KeepAwake` | boolean | `true` | Sends real OS input where supported to prevent Windows sleep/display timeout. |
| `KeepAwakeInterval` | number | `50` | Seconds between keep-awake inputs. |
| `AntiKick` | boolean | `false` | Intercepts `LocalPlayer:Kick` namecalls. Private testing only. |

#### AntiAfk

Handles the standard Roblox idle timeout by responding to `LocalPlayer.Idled` with synthetic input.

```lua
Vanta.CreateSettings({
    AntiAfk = true,
})
```

#### Activity Pulse

Some experiences implement custom idle checks. Optional pulses can help in private or authorized environments.

```lua
Vanta.CreateSettings({
    AntiAfk = true,
    AfkPulse = true,
    AfkPulseInterval = 120,
})
```

#### Movement Pulse

Movement pulses are more invasive because they can move the character.

```lua
Vanta.CreateSettings({
    MovePulse = true,
    MovePulseInterval = 90,
})
```

Use only where movement will not cause falls, teleport triggers, or gameplay state changes.

#### AntiKick

`AntiKick` is disabled by default. It intercepts namecall-based kick attempts against the local player.

Important:

- It may block legitimate kicks.
- It may interfere with server moderation or experience flow.
- It is not a guarantee against server-side disconnects.
- It should only be used in owned or explicitly authorized private environments.

```lua
Vanta.CreateSettings({
    AntiKick = false,
})
```

---

### System Settings

| Key | Type | Default | Description |
|---|---|---:|---|
| `AutoApplyNew` | boolean | `true` | Applies optimization to newly added descendants. |
| `Watchdog` | boolean | `true` | Periodically reapplies global settings and tracked effects. |
| `WatchdogInterval` | number | `5` | Seconds between watchdog passes. |
| `ChunkBudgetMs` | number | `2` | Maximum milliseconds per frame spent processing queued instances. |
| `DeferredSignals` | boolean | `false` | Sets workspace signal behavior to deferred. May affect game scripts. |
| `Verbose` | boolean | `false` | Enables diagnostic prints. |

#### Chunk Budget

Large experiences can contain tens of thousands of descendants. Vanta avoids processing everything in one frame by using a time budget.

```lua
Vanta.CreateSettings({
    ChunkBudgetMs = 1.5,
})
```

Lower values reduce frame spikes but increase total sweep time.

#### Watchdog

Some experiences repeatedly reset lighting, quality, or effect properties. The watchdog reapplies Vanta's global settings and tracked effect states.

```lua
Vanta.CreateSettings({
    Watchdog = true,
    WatchdogInterval = 5,
})
```

---

## Status GUI

Vanta ships with a built-in status overlay modeled after a developer stats panel. It is created automatically when `ShowGui = true` and parented to a hidden container (`gethui()` when available, otherwise `CoreGui`), with `protectgui`/`syn.protect_gui` applied where supported.

### Layout

- **Header tabs** — `Status` (active, accent underline) and `Options`.
- **Header actions** — pin (locks dragging), reset (clears graphs + session timer), close (hides the panel).
- **Stat cards** — CPU, Memory, FPS, each with a live sparkline.
- **Info rows** — Game (`Place <PlaceId>`), Username, Session time (`HH:MM:SS`), Explorer rows (live workspace instance count), Editor tabs.
- **Options tab** — rebindable toggle key, accent swatches, opacity/scale/update-rate sliders, live performance toggles, Target FPS / FPS cap sliders, and Rescan/Reapply/Restore actions.

The panel is draggable by its header (unless pinned) and uses a themed scrollbar in the Options tab.

### Live graphs

| Card | Source | Notes |
|---|---|---|
| CPU | smoothed frame-time load vs 60 FPS budget | estimate; rises when the client falls behind |
| Memory | `Stats:GetTotalMemoryUsageMb()` | real client memory, MB |
| FPS | `1 / emaDt` from Heartbeat | smoothed real frame rate |

Sparklines are rendered as pooled rotated line segments (no Drawing API required) and auto-scale to their buffer.

### Keybind

Default toggle key: `Insert`. Change it live in **Options → Toggle key** (click, then press any key), or programmatically:

```lua
Vanta.SetGuiKey(Enum.KeyCode.RightShift)
Vanta.ToggleGui()
```

### GUI configuration

| Key | Type | Default | Description |
|---|---|---:|---|
| `ShowGui` | boolean | `true` | Create the status overlay on start. |
| `GuiToggleKey` | Enum.KeyCode | `Insert` | Key that shows/hides the panel. |
| `GuiAccent` | Color3 | `(255,59,78)` | Accent color (underline, CPU line, controls, scrollbar). |
| `GuiUpdateHz` | number | `10` | Graph/label refresh rate. |
| `GuiOpacity` | number | `0.98` | Panel background opacity. |
| `GuiScale` | number | `1` | UI scale multiplier. |

Example:

```lua
Vanta.CreateSettings({
    ShowGui = true,
    GuiToggleKey = Enum.KeyCode.RightShift,
    GuiAccent = Color3.fromRGB(64, 156, 255),
    GuiUpdateHz = 12,
})
```

### GUI API

| Method | Description |
|---|---|
| `Vanta.ToggleGui()` | Show/hide the panel. |
| `Vanta.SetGuiKey(keyCode)` | Rebind the toggle key. Returns `true` on success. |

`Unload()` destroys the GUI and disconnects its render/input connections.

---

## API Reference

### `Vanta.CreateSettings`

Initializes or restarts the library with the provided configuration.

```lua
Vanta.CreateSettings(config: table): Vanta
```

Behavior:

- Merges missing keys from defaults.
- Unloads any active Vanta instance first.
- Applies global settings.
- Queues existing descendants.
- Connects runtime hooks.
- Exposes `getgenv().Vanta` and `getgenv().Settings`.

Example:

```lua
Vanta.CreateSettings({
    QualityLevel = 1,
    FpsCap = 0,
    AntiAfk = true,
})
```

---

### `Vanta.Set`

Updates a known configuration key at runtime.

```lua
Vanta.Set(key: string, value: any): boolean
```

Returns:

- `true` if the key exists and was updated.
- `false` if the key is unknown.

Behavior:

- Updates the active configuration.
- Reapplies global settings.
- Requeues descendants for instance-level changes.
- Rebuilds the namecall hook when `AntiKick` changes.

Example:

```lua
Vanta.Set("FpsCap", 144)
Vanta.Set("RemoveTextures", false)
Vanta.Set("ParticleRateCap", 25)
```

---

### `Vanta.Get`

Reads a configuration value.

```lua
Vanta.Get(key: string): any
```

Example:

```lua
local cap = Vanta.Get("FpsCap")
local adaptive = Vanta.Get("AdaptiveQuality")
```

---

### `Vanta.Rescan`

Queues all current workspace and lighting descendants for processing.

```lua
Vanta.Rescan(): nil
```

Use after large map changes or when enabling instance-level features manually.

```lua
Vanta.Rescan()
```

---

### `Vanta.Reapply`

Reapplies global settings and tracked effect states.

```lua
Vanta.Reapply(): nil
```

Useful when the experience resets lighting or rendering properties.

```lua
Vanta.Reapply()
```

---

### `Vanta.Restore`

Restores recorded original values without disconnecting the library.

```lua
Vanta.Restore(): nil
```

Behavior:

- Restores instance properties.
- Restores stashed instances where possible.
- Restores rendering and user settings.
- Restores FPS cap if Vanta changed it.
- Clears registries.
- Keeps runtime connections active.

Use when you want to temporarily return the client to its original state.

```lua
Vanta.Restore()
```

---

### `Vanta.Stats`

Returns runtime statistics.

```lua
Vanta.Stats(): table
```

Fields:

| Field | Type | Description |
|---|---|---|
| `FPS` | number | Estimated frames per second from frame-time averaging. |
| `Quality` | number | Current effective quality level. |
| `Processed` | number | Number of instances processed. |
| `Effects` | number | Number of tracked effects. |
| `Prevented` | number | Number of idle events handled. |
| `Pulses` | number | Number of optional activity or movement pulses. |
| `AwakePokes` | number | Number of OS keep-awake inputs sent. |
| `AwakeMode` | string | `"mouse"`, `"key"`, or `"indisponivel"`. |

Example:

```lua
local stats = Vanta.Stats()

print(("FPS: %d | Quality: %d | Effects: %d")
    :format(stats.FPS, stats.Quality, stats.Effects))
```

---

### `Vanta.Unload`

Fully stops the library and restores original state.

```lua
Vanta.Unload(): nil
```

Behavior:

- Disconnects heartbeat and idle connections.
- Disconnects descendant hooks.
- Restores namecall hooks.
- Restores thread identity where supported.
- Restores recorded properties and settings.
- Restores stashed instances where possible.
- Destroys the internal stash folder.
- Clears global references.

Example:

```lua
Vanta.Unload()
```

---

### `Vanta.Version`

Library version string.

```lua
print(Vanta.Version)
```

---

## Presets

### Potato Mode

Maximum performance. Aggressive visual reduction.

```lua
Vanta.CreateSettings({
    QualityLevel = 1,
    FpsCap = 0,

    AdaptiveQuality = true,
    TargetFPS = 60,
    QualityFloor = 1,
    QualityCeiling = 3,

    MeshDetail = true,
    SimplifyMaterials = true,
    MaterialChoice = "Plastic",
    RemoveTextures = true,
    RemoveShadows = true,
    DisablePostEffects = true,
    RemoveAtmosphere = true,
    DisableClouds = true,
    TerrainWater = true,
    RemoveGrass = true,

    DisableParticles = true,
    ParticleRateCap = 0,
    TrailLifetimeCap = 0.25,
    DisableLights = true,
    LightRangeCap = 12,

    RemoveAccessories = true,
    RemoveClothing = false,

    AntiAfk = true,
    KeepAwake = true,
    KeepAwakeInterval = 45,

    ChunkBudgetMs = 1.5,
    Watchdog = true,
    WatchdogInterval = 5,
})
```

---

### Balanced Mode

Good performance while preserving basic visuals.

```lua
Vanta.CreateSettings({
    QualityLevel = 3,
    FpsCap = 120,

    AdaptiveQuality = true,
    TargetFPS = 90,
    QualityFloor = 2,
    QualityCeiling = 6,

    MeshDetail = true,
    SimplifyMaterials = true,
    MaterialChoice = "SmoothPlastic",
    RemoveTextures = false,
    RemoveShadows = true,
    DisablePostEffects = true,
    RemoveAtmosphere = true,
    DisableClouds = true,
    TerrainWater = true,
    RemoveGrass = true,

    DisableParticles = false,
    ParticleRateCap = 25,
    TrailLifetimeCap = 0.5,
    DisableLights = false,
    LightRangeCap = 24,

    RemoveAccessories = false,
    RemoveClothing = false,

    AntiAfk = true,
    KeepAwake = true,
    KeepAwakeInterval = 50,

    ChunkBudgetMs = 2,
})
```

---

### Visual Preservation Mode

Reduces expensive systems while keeping most textures and materials.

```lua
Vanta.CreateSettings({
    QualityLevel = 5,
    FpsCap = 144,

    AdaptiveQuality = true,
    TargetFPS = 120,
    QualityFloor = 3,
    QualityCeiling = 8,

    MeshDetail = true,
    SimplifyMaterials = false,
    RemoveTextures = false,
    RemoveShadows = true,
    DisablePostEffects = true,
    RemoveAtmosphere = false,
    DisableClouds = false,
    TerrainWater = true,
    RemoveGrass = true,

    DisableParticles = false,
    ParticleRateCap = 40,
    TrailLifetimeCap = 0.75,
    DisableLights = false,
    LightRangeCap = 32,

    RemoveAccessories = false,
    RemoveClothing = false,

    AntiAfk = true,
    KeepAwake = true,
})
```

---

### Session Mode

Focused on long-running sessions.

```lua
Vanta.CreateSettings({
    QualityLevel = 2,
    FpsCap = 0,

    AntiAfk = true,
    AfkPulse = false,
    AfkPulseInterval = 120,

    MovePulse = false,
    MovePulseInterval = 90,

    KeepAwake = true,
    KeepAwakeInterval = 45,

    AntiKick = false,

    Watchdog = true,
    WatchdogInterval = 5,
    Verbose = true,
})
```

---

### Private Testing Mode

For owned or explicitly authorized private environments.

```lua
Vanta.CreateSettings({
    QualityLevel = 1,
    FpsCap = 0,

    AntiAfk = true,
    AfkPulse = true,
    AfkPulseInterval = 90,

    MovePulse = false,

    KeepAwake = true,
    KeepAwakeInterval = 40,

    AntiKick = true,

    DeferredSignals = false,
    Verbose = true,
})
```

---

## Architecture

Vanta is organized into six internal layers.

```text
CreateSettings
    |
    +-- Configuration Merge
    |       +-- defaults + user config
    |
    +-- Environment Setup
    |       +-- service isolation
    |       +-- identity elevation
    |       +-- FPS cap
    |
    +-- Global Application
    |       +-- Lighting
    |       +-- Terrain
    |       +-- Rendering settings
    |       +-- User settings
    |
    +-- Instance Sweep
    |       +-- Workspace descendants
    |       +-- Lighting descendants
    |       +-- budgeted queue drain
    |
    +-- Session Hooks
    |       +-- Idled
    |       +-- DescendantAdded
    |       +-- optional namecall hook
    |       +-- optional OS input
    |
    +-- Runtime Loop
            +-- frame-time tracking
            +-- adaptive quality
            +-- watchdog
            +-- pulses
            +-- keep-awake
```

### Design Principles

- **Single file:** easy to distribute and audit.
- **Feature detection:** optional executor APIs are never assumed.
- **Reversibility:** original values are recorded before modification.
- **Budgeted work:** large sweeps are spread across frames.
- **Idempotence:** repeated processing avoids redundant writes.
- **Weak retention:** destroyed instances do not remain strongly referenced.
- **Clean unload:** connections, hooks, settings, and stashed objects are restored or released.

---

## Runtime Systems

### Budgeted Sweep

Vanta queues descendants and processes them using a per-frame time budget.

Default budget:

```lua
ChunkBudgetMs = 2
```

The queue uses a head index instead of repeated `table.remove(1)` calls. This keeps draining efficient even for very large experiences.

Processing checks the clock every 256 instances. If the budget is exceeded, processing continues on the next frame.

---

### Weak Registry

Original property values are stored in a weak-keyed registry.

```lua
registry = setmetatable({}, { __mode = "k" })
```

This allows destroyed instances to be garbage-collected without requiring manual registry cleanup for every object.

The registry records:

- Original instance properties.
- Original hidden properties where readable.
- Original stashed parents.
- Original rendering and user settings.

---

### Idempotent Handlers

Instance handlers check current values before writing.

Example behavior:

- If `CastShadow` is already false, no write occurs.
- If material is already the target material, no write occurs.
- If a texture is already empty, no write occurs.
- If render fidelity has already been recorded and applied, it is not repeatedly rewritten.

This reduces unnecessary property changes and render dirtying.

---

### Watchdog

The watchdog periodically reapplies:

- Lighting settings.
- Terrain settings.
- Rendering settings.
- User quality settings.
- Tracked effect enabled states.

This is useful in experiences where game scripts repeatedly reset client-side visuals.

Default interval:

```lua
WatchdogInterval = 5
```

---

### Adaptive Quality

Adaptive quality uses an exponential moving average of frame time.

```text
emaDt += (dt - emaDt) * 0.05
```

Every two seconds:

- Low FPS decreases quality.
- High FPS increases quality.
- Bounds are enforced by `QualityFloor` and `QualityCeiling`.

This allows Vanta to react to crowded areas, effects, or device thermal throttling.

---

### Effect Tracking

Disabled effects are tracked so the watchdog can re-disable them if the experience turns them back on.

Tracked effect types include:

- `ParticleEmitter`
- `Beam`
- `Trail`
- `Fire`
- `Smoke`
- `Sparkles`
- `BloomEffect`
- `BlurEffect`
- `ColorCorrectionEffect`
- `DepthOfFieldEffect`
- `SunRaysEffect`
- Optional lights when fully disabled

Dead or removed effects are pruned from the tracking list.

---

### Stashing

Some objects are removed from the active tree by parenting them to an internal folder.

Used for:

- `Atmosphere`
- `Accessory`
- `WrapLayer`
- `WrapTarget`

Original parents are recorded. On restore or unload, Vanta attempts to return them.

If the original parent was destroyed while stashed, restoration may fail safely.

---

## Security and Compatibility

Vanta uses defensive compatibility patterns rather than assuming a specific executor.

### Service Isolation

Services are obtained through a helper that uses `cloneref` when available.

```lua
local Workspace = Service("Workspace")
```

If `cloneref` is unavailable, the raw service reference is used.

---

### Hidden Properties

Hidden properties are accessed through feature-detected helpers:

- `sethiddenproperty`
- `set_hidden_property`
- `gethiddenproperty`
- `get_hidden_property`

Used for:

- `RenderFidelity`
- `Lighting.Technology`

If hidden-property APIs are unavailable, Vanta attempts safe direct writes where possible and silently degrades when blocked.

---

### Namecall Hooking

When `AntiKick` is enabled, Vanta uses:

- `hookmetamethod`
- `getnamecallmethod`
- `newcclosure` where available

The hook is restored during unload or when the setting is disabled.

This feature is intentionally optional and disabled by default.

---

### Thread Identity

Where supported, Vanta elevates thread identity during startup and restores the previous identity on unload.

Supported APIs:

- `setthreadidentity`
- `setthreadcontext`
- `getthreadidentity`
- `getthreadcontext`

---

### Error Containment

Optional operations are wrapped in `pcall`.

Examples:

- Hidden property reads/writes.
- Rendering settings.
- User settings.
- FPS cap changes.
- OS input calls.
- VirtualUser calls.
- Hook installation and restoration.
- Property restoration.

A missing executor function should not crash the library.

---

### Global State

Vanta exposes only:

```lua
getgenv().Vanta
getgenv().Settings
```

Internal state is local to the library chunk.

---

## Keep-Awake Behavior

Vanta cannot directly control operating-system power management from Luau.

On Windows, where supported, it uses real OS input to reset the system idle timer.

### Mouse Mode

If `mousemoverel` exists, Vanta moves the mouse by one pixel in alternating directions.

```text
+1px, 0
-1px, 0
+1px, 0
-1px, 0
```

Net displacement is zero.

### Key Mode

If mouse movement is unavailable but `keypress` and `keyrelease` exist, Vanta sends a virtual F15 key event.

F15 is used because it is rarely bound by applications.

### No OS Input API

If neither API exists, Vanta reports:

```lua
AwakeMode = "indisponivel"
```

In that case, configure the operating system manually.

#### Windows

Example power configuration:

```bat
powercfg /change standby-timeout-ac 0
powercfg /change monitor-timeout-ac 0
```

#### Android

Use system settings such as:

- Developer options: stay awake while charging.
- Display timeout settings.
- Battery optimization exceptions where appropriate.

#### iOS

Use:

- Settings -> Display & Brightness -> Auto-Lock -> Never.

Mobile operating systems do not expose a universal Luau API for preventing sleep.

---

## Performance Tuning

### Recommended Starting Point

For most low-end devices:

```lua
Vanta.CreateSettings({
    QualityLevel = 1,
    FpsCap = 0,
    AdaptiveQuality = true,
    TargetFPS = 60,

    RemoveShadows = true,
    RemoveTextures = true,
    SimplifyMaterials = true,
    DisableParticles = true,
    DisablePostEffects = true,
    RemoveAtmosphere = true,
    TerrainWater = true,
    RemoveGrass = true,

    ParticleRateCap = 0,
    LightRangeCap = 20,

    ChunkBudgetMs = 2,
})
```

### If FPS Is Still Low

Enable stronger reductions:

```lua
Vanta.Set("DisableLights", true)
Vanta.Set("RemoveAccessories", true)
Vanta.Set("TrailLifetimeCap", 0.25)
Vanta.Set("QualityCeiling", 3)
```

### If Visuals Are Too Degraded

Preserve textures and materials:

```lua
Vanta.Set("RemoveTextures", false)
Vanta.Set("SimplifyMaterials", false)
Vanta.Set("DisablePostEffects", false)
Vanta.Set("RemoveAtmosphere", false)
```

Then reduce expensive systems selectively:

```lua
Vanta.Set("RemoveShadows", true)
Vanta.Set("ParticleRateCap", 20)
Vanta.Set("LightRangeCap", 24)
```

### If the Client Stutters During Startup

Lower the sweep budget:

```lua
Vanta.Set("ChunkBudgetMs", 1)
```

This spreads initial processing over more frames.

### If the Game Resets Settings

Lower the watchdog interval:

```lua
Vanta.Set("WatchdogInterval", 3)
```

### If Adaptive Quality Oscillates

Increase the target gap by lowering `TargetFPS` or narrowing the quality range.

```lua
Vanta.Set("TargetFPS", 55)
Vanta.Set("QualityFloor", 1)
Vanta.Set("QualityCeiling", 4)
```

---

## Troubleshooting

| Symptom | Likely Cause | Fix |
|---|---|---|
| FPS cap does not change. | Executor lacks `setfpscap`. | Use manual FPS unlocker or executor settings. |
| Keep-awake does nothing. | No OS input API. | Configure OS power settings manually. |
| Mobile screen still turns off. | Luau cannot control mobile sleep. | Use OS display/sleep settings. |
| Mesh detail does not reduce. | Hidden property API unavailable. | Use executor with `sethiddenproperty`. |
| Lighting technology does not change. | Hidden property blocked or enum unsupported. | Leave `LightingTechnology` as `nil`. |
| Textures remain. | Game readds textures or objects. | Enable `AutoApplyNew` and `Watchdog`, then `Rescan`. |
| Effects turn back on. | Game scripts re-enable them. | Lower `WatchdogInterval`. |
| Initial load stutters. | Sweep budget too high for device. | Lower `ChunkBudgetMs`. |
| Character falls during idle. | `MovePulse` is enabled. | Disable `MovePulse`. |
| Game scripts behave strangely. | `DeferredSignals` may affect timing. | Disable `DeferredSignals`. |
| Kick still occurs. | Server-side disconnect or custom detection. | Client-side handling cannot guarantee prevention. |
| Restore does not fully recover. | Original parent was destroyed or property locked. | Rejoin the experience for a clean state. |
| `AntiKick` blocks normal flow. | Legitimate kicks are intercepted. | Disable `AntiKick`. |

---

## Limitations

- Vanta is client-side only.
- It cannot control server-authoritative state.
- It cannot guarantee protection from server-side disconnects.
- It cannot control mobile OS sleep from Luau.
- Some properties are locked or executor-dependent.
- Some experiences use custom idle or moderation systems.
- `AntiKick` may block legitimate kicks.
- `MovePulse` can move the character into hazards.
- `DeferredSignals` can change script timing behavior.
- Visual reduction may remove intended gameplay cues.
- Executor use may violate platform or experience rules.
- Account enforcement risk exists in unauthorized environments.

---

## FAQ

### Is Vanta game-specific?

No. It is universal and does not require place-specific offsets or remote definitions.

### Does Vanta require an executor?

The core performance logic can run in environments with sufficient Luau access, but full functionality depends on executor-style APIs such as `getgenv`, hidden property access, FPS capping, and OS input functions.

### Does Vanta work on mobile?

Graphics and session features may work where the environment supports them. OS-level keep-awake does not work through Luau on mobile. Use system settings instead.

### Can Vanta prevent every kick?

No. It handles client-side idle behavior and optional namecall kicks. Server-side disconnects cannot be guaranteed from the client.

### Does Vanta modify server state?

No. It operates on client-side instances, settings, and input APIs.

### Is Vanta reversible?

Yes. Recorded properties, stashed objects, hooks, identity changes, and settings are restored during `Restore` or `Unload` where possible.

### Should I enable AntiKick?

Only in owned or explicitly authorized private environments. It is disabled by default because it can block legitimate kicks.

### Should I enable MovePulse?

Only if character movement is safe. It can cause falls, trigger zones, or change gameplay state.

### What is the safest preset?

Balanced Mode is the safest general-purpose preset. Potato Mode is more aggressive and changes visuals significantly.

---

## Changelog

### 1.0.0

Initial stable release.

Added:

- Universal FPS optimization.
- Adaptive quality scaling.
- Texture and material simplification.
- Shadow and post-effect suppression.
- Particle, trail, and light budgeting.
- Terrain water and grass reduction.
- Atmosphere and cloud handling.
- Character accessory and clothing options.
- Idle handling.
- Optional activity and movement pulses.
- Windows keep-awake input.
- Optional AntiKick namecall interception.
- Live configuration API.
- Restore and unload lifecycle.
- Weak registries and budgeted sweeps.
- Feature-detected executor compatibility.
- Service isolation through `cloneref` where available.

---

## Roadmap

Potential future improvements:

- Preset manager.
- JSON configuration import/export.
- Per-module enable/disable API.
- Frame-time history buffer.
- Optional lightweight stats overlay.
- Device profile detection.
- Safer character-specific optimization.
- Config validation warnings.
- Module-level restore.
- Telemetry-free benchmark mode.

---

## License

MIT License.

You may use, modify, and distribute this library under the terms of the MIT license. Replace this section with your chosen license if distributing under different terms.

---

## Disclaimer

Vanta is provided for authorized testing, private experiences, accessibility research, and performance experimentation.

You are responsible for how you use it. Do not use it to violate platform rules, experience rules, moderation systems, or other users' expectations. Unauthorized executor use may result in account enforcement.

The library is provided as-is, without warranty or guarantee of compatibility, safety, or uninterrupted operation.
