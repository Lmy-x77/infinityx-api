<div align="center">

# Aegis

**Exploit security and anti-detection library for Luau.**

Single-file. Silent. Reversible. One chained `__namecall` dispatcher, one `__index` hook, full restore on unload.

![Luau](https://img.shields.io/badge/Luau-Client--Side-00A2FF?style=flat-square)
![Build](https://img.shields.io/badge/Build-Single--File-111111?style=flat-square)
![Version](https://img.shields.io/badge/Version-1.1.0-7C5CFF?style=flat-square)
![Output](https://img.shields.io/badge/Output-Silent-2EA043?style=flat-square)
![License](https://img.shields.io/badge/License-MIT-6E7781?style=flat-square)

</div>

---

## Overview

Aegis hardens an exploit session against client-side detection vectors. It consolidates a dozen scattered bypass snippets into one organized, feature-detected, reversible library.

Design goals:

1. **One hook per metamethod.** All namecall logic lives in a single dispatcher; all index spoofing in a single `__index` hook. Both chain the previous original, so Aegis coexists with other libraries.
2. **Reversible.** Every hook, global replacement and connection is recorded and undone by `Unload()`.
3. **Silent.** The library never prints or warns. `OutputShield` filters *other* scripts' output; Aegis itself emits nothing.
4. **Feature-detected.** Missing executor functions degrade gracefully instead of erroring.

> Use only in authorized or private environments. Defeating anti-cheat or moderation may violate platform rules and result in enforcement.

---

## Table of Contents

- [Ported & Improved](#ported--improved)
- [Requirements](#requirements)
- [Installation](#installation)
- [Quick Start](#quick-start)
- [Configuration Reference](#configuration-reference)
- [Modules](#modules)
- [API Reference](#api-reference)
- [Examples](#examples)
- [Load Order & Chaining](#load-order--chaining)
- [Troubleshooting](#troubleshooting)
- [Limitations](#limitations)
- [Changelog](#changelog)
- [License](#license)

---

## Ported & Improved

Mapping from the original standalone snippets to Aegis modules.

| Original snippet | Aegis module | Status | Improvements |
|---|---|---|---|
| `gcinfo` / `collectgarbage` oscillation | `GcSpoof` | Ported | Same `acos(cos(pi*t))` math, `newcclosure`, restore, counters, randomized amplitude loop. |
| `Stats:GetTotalMemoryUsageMb` (namecall + index) | `StatsSpoof` | Ported + fixed | Original `hookfunction` branch returned nothing when `checkcaller()` was true. Aegis falls back to the original. |
| `Stats:GetMemoryUsageMbForTag` | `StatsSpoof` | Ported + improved | Baseline cached **per tag** instead of a single Gui value. |
| `ContentProvider:PreloadAsync` asset substitution | `PreloadShield` | Ported | Both namecall and `__index` paths, shuffled tables, restore. |
| `GetFocusedTextBox` hide | `TextBoxShield` | Ported (different check) | Uses `IsDescendantOf(HiddenContainer)` instead of matching the identity-error string. |
| `newproxy` keepalive | `ProxyShield` | Ported | Pruning loop, restore. |
| HookPro `debug.info` mask | `HookShield` | Ported | Weak-keyed registry. |
| HookPro `hookfunction` / `hookmetamethod` wrappers | `HookShield` | Ported | Registry chains originals across nested hooks. |
| HookPro `getgc` filter | `GcFilter` | Ported | Filters `Detected` / `Anti` / `ACLI` / `MainDetection`. |
| HookPro `print` / `warn` / `loadstring` | `OutputShield` | Ported | Restore of all three globals. |
| HookPro `LogService` / `ScriptContext` filter | `LogShield` | Ported | Connection functions restored on unload. |
| HookPro `FireServer` detect-remote block | `RemoteShield` | Ported | Configurable `RemotePatterns`. |
| HookPro Adonis `Detected` / `Kill` / `AddLog` / `ACLI` | `AcNeutralize` | Ported | Budgeted GC scan (yields every 250 entries). |
| `ReportPhysicsFPS` block | `FpsReportShield` | Ported + fixed | Original compared `Args[1]` (the instance) instead of the argument, and used `wait(math.huge)` which hangs the calling thread. Aegis returns `nil`. |
| HookPro `GetAttribute` / `GetPropertyChangedSignal` block | — | **Not ported** | See [Limitations](#limitations). |
| HookPro `indexInstance` / `newindexInstance` / `namecallInstance` kick-table patch | — | **Not ported** | See [Limitations](#limitations). |
| — | `AntiKick` | New | Local-player `Kick` suppression inside the shared dispatcher. |
| — | `IndexShield` | New | Generic `__index` value spoofing by class/property. |

---

## Requirements

### Minimum

- Luau executor environment.
- `hookfunction` **and** `hookmetamethod` for full functionality.

If either is missing, `canHook` is false and hook-based modules are skipped. Non-hook modules (`OutputShield`, `LogShield`, `GcFilter`) still install where their dependencies exist.

### Optional executor functions

| Function | Used by |
|---|---|
| `newcclosure` | All hooks (falls back to identity wrapper). |
| `checkcaller` | All shields (falls back to `true`, which disables spoofing for safety). |
| `getrenv` | `GcSpoof`, `ProxyShield`. |
| `getgc` | `GcFilter`, `AcNeutralize`. |
| `getconnections` | `LogShield`. |
| `setreadonly` | `AcNeutralize`. |
| `cloneref` | Service isolation. |
| `gethui` | `TextBoxShield` hidden-container resolution. |

---

## Installation

```lua
local Aegis = loadstring(game:HttpGet("https://your-host/Aegis.lua"))()
Aegis.CreateSettings({})
```

Versioned:

```lua
local Aegis = loadstring(game:HttpGet("https://your-host/aegis/1.1.0/Aegis.lua"))()
```

Local:

```lua
local Aegis = loadstring(readfile("Aegis.lua"))()
```

`CreateSettings` unloads any previous Aegis instance first, so re-executing is safe.

---

## Quick Start

```lua
local Aegis = loadstring(game:HttpGet("https://your-host/Aegis.lua"))()

Aegis.CreateSettings({
    AntiKick      = true,
    GcSpoof       = true,
    StatsSpoof    = true,
    PreloadShield = true,
    HookShield    = true,
    RemoteShield  = true,
})
```

Nothing is printed. Inspect state through `Stats()`:

```lua
local s = Aegis.Stats()
-- s.Blocked, s.Spoofed, s.Filtered, s.Neutralized
```

Unload and restore everything:

```lua
Aegis.Unload()
```

---

## Configuration Reference

| Key | Type | Default | Description |
|---|---|---:|---|
| `AntiKick` | boolean | `true` | Swallow `Player:Kick` for the local player. |
| `GcSpoof` | boolean | `true` | Hook `gcinfo` and `collectgarbage("count")`. |
| `GcAmplitude` | number | `200` | Oscillation amplitude for the GC fake value. |
| `StatsSpoof` | boolean | `true` | Spoof `Stats` memory readouts. |
| `StatsJitter` | number | `10` | Random ± jitter on total memory. |
| `PreloadShield` | boolean | `true` | Substitute asset lists in `PreloadAsync` scans. |
| `TextBoxShield` | boolean | `true` | Hide focused textboxes inside the hidden container. |
| `ProxyShield` | boolean | `true` | Keep `newproxy` objects referenced. |
| `HookShield` | boolean | `true` | Mask hooks from `debug.info`; wrap hook APIs. |
| `GcFilter` | boolean | `true` | Hide anti-cheat tables from `getgc`. |
| `OutputShield` | boolean | `true` | Filter `print`/`warn`; gate `loadstring`. |
| `LogShield` | boolean | `true` | Filter `LogService` / `ScriptContext` connections. |
| `RemoteShield` | boolean | `true` | Swallow `FireServer` to matching remotes. |
| `FpsReportShield` | boolean | `true` | Block `ReportPhysicsFPS` telemetry. |
| `AcNeutralize` | boolean | `false` | No-op Adonis-style detection functions. Aggressive. |
| `IndexShield` | boolean | `false` | Enable `__index` value spoofing. |
| `IndexSpoofs` | table | `{}` | `{ [ClassName] = { [property] = value } }`. |
| `RemotePatterns` | table | see below | Lowercase substrings matched against remote names. |

Default `RemotePatterns`:

```lua
{ "detect", "check", "ban", "anticheat", "skidevent", "report" }
```

---

## Modules

### GcSpoof

Replaces the Lua GC readout with a smooth triangle wave:

```text
value = floor(base + (acos(cos(pi * t)) / pi * amp * 2) - amp)
```

`t` advances on `RunService.Stepped` at two rates depending on wave direction, producing a natural-looking rise/fall. Amplitude is re-randomized every 0.1–1.0 s around `GcAmplitude ± 200`.

Both `gcinfo()` and `collectgarbage("count")` return the same wave, so cross-checks agree.

### StatsSpoof

Covers both call styles:

- **Namecall:** `Stats:GetTotalMemoryUsageMb()`, `Stats:GetMemoryUsageMbForTag(tag)`.
- **Index:** `Stats.GetTotalMemoryUsageMb(Stats)`, same for the tag variant.

Total memory uses a frozen baseline plus per-frame jitter. Tag memory keeps a **per-tag baseline cache** captured lazily on first read, plus a small ±0.1 jitter.

`checkcaller()` is respected: your own scripts read real values.

### PreloadShield

At install, builds two asset tables:

- `coreAssets` — non-`rbxassetid://` entries reported by a `PreloadAsync({CoreGui})` pass.
- `gameAssets` — `rbxassetid://` images from `ImageLabel`s outside `CoreGui`.

When a game script calls `PreloadAsync` with `CoreGui` or `game` as the first element, Aegis swaps the list for a shuffled copy of the corresponding benign table. Both namecall and direct-index call paths are covered.

### TextBoxShield

Wraps `UserInputService:GetFocusedTextBox()`. If the returned textbox is a descendant of the hidden container (`gethui()` when available, else `CoreGui`), returns `nil`.

### ProxyShield

Hooks `newproxy` and keeps every created proxy referenced, defeating detection that watches for proxy collection. A `Stepped` loop prunes dead entries.

### HookShield

Three parts:

1. `debug.info` maps a hooked function back to its registered original before delegating.
2. `hookfunction` is wrapped so every replacement registers `replacement → original`.
3. `hookmetamethod` is wrapped the same way.

The registry is weak-keyed, so it does not retain dead closures. Hooks installed by **other** libraries after Aegis are registered automatically.

### GcFilter

Wraps `getgc` and drops tables containing `Detected`, `Anti`, `ACLI`, or `MainDetection`. Non-table entries pass through untouched.

### OutputShield

- `print` / `warn`: drop the call entirely if any argument matches an exploit pattern.
- `loadstring`: returns `nil` when `checkcaller()` is false.

Aegis itself never calls `print` or `warn`.

### LogShield

Rewrites the `Function` of every existing connection on `LogService.MessageOut` and `ScriptContext.Error`, dropping messages/stacks that match exploit patterns. Originals are restored on unload.

### RemoteShield / FpsReportShield

Inside the shared dispatcher:

- `FpsReportShield` blocks `FireServer("ReportPhysicsFPS")` on `RemoteEvent`.
- `RemoteShield` blocks `FireServer` when the remote's name matches any `RemotePatterns` substring.

Both return `nil` rather than yielding, so the calling thread continues normally.

### AcNeutralize

Budgeted `getgc(true)` scan (yields every 250 entries) that, for Adonis-style tables:

- hooks `Detected` → `false`
- hooks `Kill` → no-op (only when a `Variables` field is present)
- unlocks and clears `ACLI`, hooks `AddLog` → no-op

Off by default because it is the most invasive module.

### IndexShield

Single `__index` hook. When the caller is not you and `IndexSpoofs[self.ClassName][idx]` exists, that value is returned. Everything else delegates to the original.

Keep the spoof map small — this hook runs on every property read in the VM.

### AntiKick

Inside the same dispatcher: if the method is `Kick`, the instance is a `Player`, and `UserId` matches the local player, the call is swallowed and counted.

Set `AntiKick = false` when Vanta's `AntiKick` is enabled, so only one library owns the kick path.

---

## API Reference

### `Aegis.CreateSettings(config)`

Installs enabled modules. Unloads a running instance first. Fills missing keys from defaults.

```lua
Aegis.CreateSettings({ AcNeutralize = true })
```

Returns `Aegis`.

### `Aegis.Set(key, value)`

Updates a config key. Returns `false` for unknown keys.

```lua
Aegis.Set("StatsJitter", 6)
```

> Modules read `cfg` live, so toggles like `AntiKick`, `RemoteShield` and `IndexShield` take effect immediately. Modules that install hooks at start (`GcSpoof`, `HookShield`, …) require `CreateSettings` again to re-install.

### `Aegis.Get(key)`

```lua
local patterns = Aegis.Get("RemotePatterns")
```

### `Aegis.AddIndexSpoof(className, property, value)`

Adds a spoof entry and enables `IndexShield`.

```lua
Aegis.AddIndexSpoof("Humanoid", "WalkSpeed", 16)
```

### `Aegis.Stats()`

| Field | Meaning |
|---|---|
| `Blocked` | Kick / remote / textbox / loadstring calls suppressed. |
| `Spoofed` | Memory or index reads served a fake value. |
| `Filtered` | Output, log, GC or preload entries filtered. |
| `Neutralized` | Anti-cheat functions no-opped. |

### `Aegis.Unload()`

Disconnects connections, then runs restore closures in reverse order: metamethods, hooked functions, replaced globals, connection functions.

### `Aegis.Version`

Version string.

---

## Examples

> All examples avoid `print` / `warn`, matching the library's silent contract.

### 1. Aegis alone — full security

```lua
local Aegis = loadstring(game:HttpGet("https://your-host/Aegis.lua"))()

Aegis.CreateSettings({
    AntiKick        = true,
    GcSpoof         = true,
    GcAmplitude     = 220,
    StatsSpoof      = true,
    StatsJitter     = 8,
    PreloadShield   = true,
    TextBoxShield   = true,
    ProxyShield     = true,
    HookShield      = true,
    GcFilter        = true,
    OutputShield    = true,
    LogShield       = true,
    RemoteShield    = true,
    FpsReportShield = true,
    AcNeutralize    = true,
    IndexShield     = true,
    RemotePatterns  = { "detect", "check", "ban", "anticheat", "skidevent", "report", "log", "flag" },
})

Aegis.AddIndexSpoof("Humanoid", "WalkSpeed", 16)
Aegis.AddIndexSpoof("Humanoid", "JumpPower", 50)
Aegis.AddIndexSpoof("Humanoid", "JumpHeight", 7.2)
```

### 2. Aegis + Vanta — no kick conflict

```lua
local Vanta = loadstring(game:HttpGet("https://your-host/Vanta.lua"))()
Vanta.CreateSettings({
    AntiKick = true,
    ShowGui  = true,
})

local Aegis = loadstring(game:HttpGet("https://your-host/Aegis.lua"))()
Aegis.CreateSettings({
    AntiKick = false,   -- Vanta owns the kick path
})
```

### 3. Full stack — Vanta + Cortex + Aegis

```lua
local Aegis = loadstring(game:HttpGet("https://your-host/Aegis.lua"))()
Aegis.CreateSettings({ AntiKick = false, HookShield = true })

local Vanta = loadstring(game:HttpGet("https://your-host/Vanta.lua"))()
Vanta.CreateSettings({ AntiKick = true, QualityLevel = 1, ShowGui = true })

local Cortex = loadstring(game:HttpGet("https://your-host/Cortex.lua"))()
local esp = Cortex:Create("Players", { Players = true, Enabled = false })
Cortex:CreateGui(esp)
```

Aegis first so `HookShield` registers the hooks Vanta and Cortex install afterwards.

### 4. Memory-only profile

```lua
Aegis.CreateSettings({
    AntiKick      = false,
    GcSpoof       = true,
    StatsSpoof    = true,
    PreloadShield = false,
    TextBoxShield = false,
    ProxyShield   = false,
    HookShield    = false,
    GcFilter      = false,
    OutputShield  = false,
    LogShield     = false,
    RemoteShield  = false,
    FpsReportShield = false,
})
```

### 5. Low-footprint profile (weakest devices)

Disables the modules that add per-frame work or scan the GC.

```lua
Aegis.CreateSettings({
    AntiKick      = true,
    GcSpoof       = false,
    StatsSpoof    = false,
    ProxyShield   = false,
    AcNeutralize  = false,
    IndexShield   = false,
    PreloadShield = true,
    HookShield    = true,
    RemoteShield  = true,
})
```

### 6. Custom remote filtering

```lua
Aegis.CreateSettings({
    RemotePatterns = { "anticheat", "moderation", "staff", "flag", "telemetry" },
})
```

Extend at runtime:

```lua
local patterns = Aegis.Get("RemotePatterns")
patterns[#patterns + 1] = "watchdog"
```

### 7. Index spoofing without touching config tables

```lua
Aegis.CreateSettings({})

Aegis.AddIndexSpoof("Humanoid", "WalkSpeed", 16)
Aegis.AddIndexSpoof("Humanoid", "JumpPower", 50)
Aegis.AddIndexSpoof("Workspace", "Gravity", 196.2)
```

### 8. Live toggling

```lua
Aegis.Set("RemoteShield", false)   -- let a legit remote through
Aegis.Set("AntiKick", true)
Aegis.Set("StatsJitter", 4)
```

### 9. Surfacing counters in a GUI instead of the console

```lua
local label = Instance.new("TextLabel")
-- parent / style the label as needed

RunService.Heartbeat:Connect(function()
    local s = Aegis.Stats()
    label.Text = ("blocked %d | spoofed %d | filtered %d")
        :format(s.Blocked, s.Spoofed, s.Filtered)
end)
```

### 10. Session teardown

```lua
Aegis.Unload()
```

Re-applying a different profile later is a single call — `CreateSettings` unloads first.

```lua
Aegis.CreateSettings({ AntiKick = true, AcNeutralize = true })
```

---

## Load Order & Chaining

Aegis installs exactly one `__namecall` hook and one `__index` hook. Each stores the previous original and delegates to it for anything it does not handle.

```text
game.__namecall
    └── Aegis dispatcher        (AntiKick / Stats / Preload / TextBox / Remotes)
            └── Vanta hook      (AntiKick, if enabled)
                    └── original namecall
```

Consequences:

- Load order does not break anything; the chain is built automatically.
- Only one library should own `Kick`. Use `Aegis.AntiKick = false` when Vanta's is on.
- `HookShield` wraps the global hook APIs, so later hooks from any library register in the registry and are masked from `debug.info`.
- `Unload()` restores in reverse order, unwinding cleanly even with other libraries loaded afterwards.

---

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Nothing is spoofed. | `checkcaller` missing → fallback returns `true`. | Use an executor exposing `checkcaller`. |
| No hooks installed at all. | `hookfunction` / `hookmetamethod` missing. | Use a full-featured executor. |
| GC value looks flat. | `getrenv` missing. | Requires `getrenv`. |
| Preload shield does nothing. | Game passes a different first element. | Only `CoreGui` / `game` first elements are intercepted. |
| Textbox still detected. | GUI is not inside the hidden container. | Parent your GUI to `gethui()`. |
| Log filter misses messages. | Connections were created after install. | Re-run `CreateSettings` after the game finishes loading. |
| Kick still happens. | Server-side disconnect, or `AntiKick` disabled. | Client-side suppression cannot stop server disconnects. |
| Anti-cheat still reacts. | Custom layout, not Adonis-style. | `AcNeutralize` only matches common field names. |
| Frame drops after enabling. | `IndexShield` hooks every read; GC scan running. | Trim `IndexSpoofs`, disable `AcNeutralize`. |
| Legit remote stopped working. | Name matches `RemotePatterns`. | Narrow the pattern list. |

---

## Limitations

- **Not ported from HookPro:** `GetAttribute` / `GetAttributeChangedSignal` suppression, and `GetPropertyChangedSignal` / `Changed` suppression for `WalkSpeed` / `JumpPower`.
- **Not ported from HookPro:** Adonis `indexInstance` / `newindexInstance` / `namecallInstance` kick-table patching and the `getconstants` scan for the namecall detector.
- `GcSpoof` sets its baseline immediately at install; it does not wait for `game:IsLoaded()` or for GC to reach a peak. Install after the game settles for a more stable baseline.
- `TextBoxShield` only hides textboxes inside the hidden container, not arbitrary protected GUIs.
- `AcNeutralize` matches common Adonis field names; custom anti-cheats differ.
- Client-side only — server-authoritative bans cannot be prevented.
- No guarantee against detection. Provided as-is.

---

## Changelog

### 1.1.0
- Added `AntiKick` inside the shared namecall dispatcher, with a flag to defer to Vanta.

### 1.0.1
- Removed all library `print` / `warn` output and the `Verbose` option. Aegis is fully silent.

### 1.0.0
- Initial release. Consolidated GC spoof, Stats spoof, preload shield, textbox shield, proxy shield, hook shield, GC filter, output shield, log shield, remote shield, FPS-report shield, AC neutralize, index spoof.
- Fixed missing return in the Stats `hookfunction` branch.
- Fixed `ReportPhysicsFPS` argument comparison and removed the thread-hanging `wait(math.huge)`.
- Per-tag memory baseline cache.
- Single chained dispatcher, full restore on unload.

---

## License

MIT. Replace this section if you distribute under different terms.

---

## Disclaimer

Provided for authorized testing and private environments. You are responsible for how you use it. Do not use it to violate platform rules, experience rules, or moderation systems. Unauthorized use may result in account enforcement.
