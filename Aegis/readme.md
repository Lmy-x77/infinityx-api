<div align="center">

# Aegis

**Exploit security and anti-detection library for Luau.**

Single-file. Silent. Reversible. One chained `__namecall` dispatcher, one `__index` hook.

![Version](https://img.shields.io/badge/Version-1.2.0-7C5CFF?style=flat-square)
![Build](https://img.shields.io/badge/Build-Single--File-111111?style=flat-square)
![Output](https://img.shields.io/badge/Output-Silent-2EA043?style=flat-square)
![License](https://img.shields.io/badge/License-MIT-6E7781?style=flat-square)

</div>

---

## Overview

Aegis consolidates client-side hardening into one organized library: memory telemetry spoofing, asset-scan filtering, hook introspection masking, output/log filtering, remote suppression, generic anti-cheat neutralization, and optional `__index` value spoofing.

There is **no anti-cheat-specific function**. `AcNeutralize` is generic and marker-based; targeting a particular system is done purely through configuration. See the [Adonis examples](#adonis-examples).

> Server-side kicks and bans are network disconnects and cannot be blocked from the client. Use only in authorized or private environments.

---

## Table of Contents

- [Fixed in 1.2.0](#fixed-in-120)
- [Requirements](#requirements)
- [Installation](#installation)
- [Configuration](#configuration)
- [API](#api)
- [Examples](#examples)
- [Adonis Examples](#adonis-examples)
- [Chaining](#chaining)
- [Troubleshooting](#troubleshooting)
- [Limitations](#limitations)
- [Changelog](#changelog)

---

## Fixed in 1.2.0

| Issue | Fix |
|---|---|
| `Cannot use '...' outside of a vararg function` | All bare `(...)` removed. Every hook captures `select("#", ...)` into a table and forwards with `table.unpack(args, 1, n)`. |
| `collectgarbage` wrapper called the original twice on failure | Single forward path; `"count"` short-circuits before calling. |
| `debug.info` used `table.unpack(a)` without a count | Uses the captured count, so `nil` holes no longer truncate. |
| `getgc` filter hid tables from your own scripts | Now returns the untouched list when `checkcaller()` is true. |
| `AcNeutralize` was a one-shot scan | Rescan loop (`AcRescan`, `AcRescanInterval`, `AcRescanDuration`) + manual `Rescan()`. |
| Rescans re-hooked the same functions | Weak-keyed `patched` set dedupes. |
| Any table with a `Detected` field was hooked | Marker scoring with `AcMinScore`. |
| `table.clear(ACLI)` wiped admin state unconditionally | Opt-in via `AcClearLogs` (default `false`). |
| Preload namecall path dropped extra arguments | Argument list is mutated in place and forwarded intact. |
| `Unload` left registries populated | `patched` and `hookRegistry` are cleared. |

---

## Requirements

- `hookfunction` **and** `hookmetamethod` — required for hook-based modules.
- `getgc` — `GcFilter`, `AcNeutralize`.
- `getrenv` — `GcSpoof`, `ProxyShield`.
- `getconnections` — `LogShield`.
- `getconstants` — namecall-detector attribution in `AcNeutralize`.
- `setreadonly` — only needed for `AcClearLogs`.
- `checkcaller` — if absent it falls back to `true`, which disables suppression for safety.
- `newcclosure`, `cloneref`, `gethui` — optional, used when present.

---

## Installation

```lua
local Aegis = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Aegis/aegis.lua"))()

if not game:IsLoaded() then game.Loaded:Wait() end

Aegis.CreateSettings({})
```

Re-executing is safe — `CreateSettings` unloads the previous instance first.

---

## Configuration

### Shields

| Key | Type | Default | Description |
|---|---|---:|---|
| `KickShield` | boolean | `true` | Swallow client-side `Player:Kick` for the local player. |
| `GcSpoof` | boolean | `true` | Oscillating fake value for `gcinfo` / `collectgarbage("count")`. |
| `GcAmplitude` | number | `200` | Wave amplitude. |
| `StatsSpoof` | boolean | `true` | Spoof `Stats` memory readouts (namecall + index). |
| `StatsJitter` | number | `10` | ± jitter on total memory. |
| `PreloadShield` | boolean | `true` | Substitute asset lists in `PreloadAsync` scans. |
| `TextBoxShield` | boolean | `true` | Hide focused textboxes inside the hidden container. |
| `ProxyShield` | boolean | `true` | Keep `newproxy` objects referenced. |
| `HookShield` | boolean | `true` | Mask hooks from `debug.info`; wrap hook APIs. |
| `GcFilter` | boolean | `true` | Hide anti-cheat tables from other scripts' `getgc`. |
| `OutputShield` | boolean | `true` | Filter `print`/`warn`; gate `loadstring`. |
| `LogShield` | boolean | `true` | Filter `LogService` / `ScriptContext` connections. |
| `RemoteShield` | boolean | `true` | Swallow `FireServer` to matching remotes. |
| `FpsReportShield` | boolean | `true` | Block `ReportPhysicsFPS`. |
| `IndexShield` | boolean | `false` | `__index` value spoofing. |
| `IndexSpoofs` | table | `{}` | `{ [ClassName] = { [prop] = value } }`. |
| `RemotePatterns` | table | see source | Remote-name substrings. |

### Anti-cheat neutralization

| Key | Type | Default | Description |
|---|---|---:|---|
| `AcNeutralize` | boolean | `false` | Enable the marker-based scan. |
| `AcMinScore` | number | `2` | Minimum marker score before a table is touched. |
| `AcRescan` | boolean | `true` | Repeat the scan after install. |
| `AcRescanInterval` | number | `4` | Seconds between rescans. |
| `AcRescanDuration` | number | `60` | Total rescan window. |
| `AcScanBatch` | number | `250` | GC entries before yielding. |
| `AcClearLogs` | boolean | `false` | Also clear the `ACLI` log table. Destructive. |

### Marker scoring

| Marker | Points |
|---|---:|
| `Detected` is a function | 1 |
| `Kill` is a function | 1 |
| `AddLog` is a function | 1 |
| `ACLI` is a table | 1 |
| `Variables` is a table | 1 |
| `MainDetection` present | 1 |
| `namecallInstance` present | 2 |
| `indexInstance` shaped `{"kick", fn}` | 2 |
| `newindexInstance` shaped `{"kick", fn}` | 2 |

Actions on a matched table: `Detected` → `false`, `Kill` → no-op (only with `Variables`), `AddLog` → no-op, kick-table handlers → no-op, and a `getconstants`-confirmed namecall detector → `false`.

---

## API

| Method | Description |
|---|---|
| `Aegis.CreateSettings(cfg)` | Install; unloads previous instance first. |
| `Aegis.Set(key, value)` | Update a key. `false` for unknown keys. |
| `Aegis.Get(key)` | Read a key. |
| `Aegis.Rescan()` | Run an extra anti-cheat scan now. |
| `Aegis.AddIndexSpoof(class, prop, value)` | Add an index spoof and enable `IndexShield`. |
| `Aegis.Stats()` | `{ Blocked, Spoofed, Filtered, Neutralized }`. |
| `Aegis.Unload()` | Restore all hooks, globals and connections. |
| `Aegis.Version` | Version string. |

---

## Examples

### 1. Default hardening

```lua
local Aegis = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Aegis/aegis.lua"))()
if not game:IsLoaded() then game.Loaded:Wait() end
Aegis.CreateSettings({})
```

### 2. Everything on

```lua
Aegis.CreateSettings({
    KickShield      = true,
    GcSpoof         = true,
    StatsSpoof      = true,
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
})

Aegis.AddIndexSpoof("Humanoid", "WalkSpeed", 16)
Aegis.AddIndexSpoof("Humanoid", "JumpPower", 50)
```

### 3. Memory-only

```lua
Aegis.CreateSettings({
    GcSpoof       = true,
    GcAmplitude   = 260,
    StatsSpoof    = true,
    StatsJitter   = 6,
    KickShield    = false,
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

### 4. Low footprint (weak devices)

```lua
Aegis.CreateSettings({
    GcSpoof      = false,
    StatsSpoof   = false,
    ProxyShield  = false,
    IndexShield  = false,
    AcNeutralize = false,
    KickShield   = true,
    HookShield   = true,
    RemoteShield = true,
})
```

### 5. Stealth-only (no telemetry spoofing)

```lua
Aegis.CreateSettings({
    GcSpoof       = false,
    StatsSpoof    = false,
    PreloadShield = true,
    TextBoxShield = true,
    HookShield    = true,
    GcFilter      = true,
    OutputShield  = true,
    LogShield     = true,
})
```

### 6. Custom remote patterns

```lua
Aegis.CreateSettings({
    RemotePatterns = { "anticheat", "moderation", "watchdog", "telemetry", "staff" },
})
```

Extend at runtime:

```lua
local p = Aegis.Get("RemotePatterns")
p[#p + 1] = "reportabuse"
```

### 7. Index spoofing

```lua
Aegis.CreateSettings({ IndexShield = true })
Aegis.AddIndexSpoof("Humanoid", "WalkSpeed", 16)
Aegis.AddIndexSpoof("Humanoid", "JumpHeight", 7.2)
Aegis.AddIndexSpoof("Workspace", "Gravity", 196.2)
```

### 8. Live toggling

```lua
Aegis.Set("RemoteShield", false)
Aegis.Set("StatsJitter", 4)
Aegis.Set("KickShield", true)
```

### 9. Counters in a GUI (no console output)

```lua
RunService.Heartbeat:Connect(function()
    local s = Aegis.Stats()
    label.Text = ("blocked %d | spoofed %d | filtered %d | neutralized %d")
        :format(s.Blocked, s.Spoofed, s.Filtered, s.Neutralized)
end)
```

### 10. Teardown and re-apply

```lua
Aegis.Unload()
Aegis.CreateSettings({ AcNeutralize = true, AcMinScore = 3 })
```

---

## Adonis Examples

All of these use the **generic** options. There is no Adonis-specific function.

### A1. Standard Adonis profile

```lua
local Aegis = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Aegis/aegis.lua"))()
if not game:IsLoaded() then game.Loaded:Wait() end

Aegis.CreateSettings({
    AcNeutralize     = true,
    AcMinScore       = 3,
    AcRescan         = true,
    AcRescanInterval = 4,
    AcRescanDuration = 60,

    KickShield       = true,
    HookShield       = true,
    GcFilter         = true,
    RemoteShield     = true,
    RemotePatterns   = { "detect", "check", "ban", "anticheat", "skidevent", "flag", "log" },

    GcSpoof          = false,
    StatsSpoof       = false,
    PreloadShield    = false,
    TextBoxShield    = false,
    ProxyShield      = false,
    OutputShield     = false,
    LogShield        = false,
    FpsReportShield  = false,
    IndexShield      = false,
})
```

### A2. Strict attribution (least intrusive)

Only tables with strong multi-marker evidence are touched.

```lua
Aegis.CreateSettings({
    AcNeutralize   = true,
    AcMinScore     = 5,
    AcClearLogs    = false,
    KickShield     = true,
    HookShield     = true,
    GcFilter       = true,
    RemoteShield   = false,
})
```

### A3. Late-loading Adonis

```lua
Aegis.CreateSettings({
    AcNeutralize     = true,
    AcMinScore       = 3,
    AcRescan         = true,
    AcRescanInterval = 5,
    AcRescanDuration = 180,
})

task.delay(30, function()
    if getgenv().Aegis then Aegis.Rescan() end
end)
```

### A4. Aggressive (private testing only)

```lua
Aegis.CreateSettings({
    AcNeutralize     = true,
    AcMinScore       = 2,
    AcClearLogs      = true,
    AcRescanInterval = 3,
    AcRescanDuration = 120,

    KickShield       = true,
    HookShield       = true,
    GcFilter         = true,
    RemoteShield     = true,
    FpsReportShield  = true,
    RemotePatterns   = { "detect", "check", "ban", "anticheat", "skidevent", "flag", "log", "report" },
})
```

### A5. Adonis + movement spoofing

```lua
Aegis.CreateSettings({
    AcNeutralize = true,
    AcMinScore   = 3,
    IndexShield  = true,
    KickShield   = true,
    HookShield   = true,
})

Aegis.AddIndexSpoof("Humanoid", "WalkSpeed", 16)
Aegis.AddIndexSpoof("Humanoid", "JumpPower", 50)
```

### A6. Adonis + Vanta (no kick conflict)

```lua
local Vanta = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Vanta/vanta.lua"))()
Vanta.CreateSettings({ AntiKick = true })

local Aegis = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Aegis/aegis.lua"))()
Aegis.CreateSettings({
    KickShield   = false,   -- Vanta owns the kick path
    AcNeutralize = true,
    AcMinScore   = 3,
    HookShield   = true,
    GcFilter     = true,
    RemoteShield = true,
})
```

### A7. Full stack — Aegis + Vanta + Cortex

```lua
local Aegis = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Aegis/aegis.lua"))()
Aegis.CreateSettings({ KickShield = false, AcNeutralize = true, AcMinScore = 3, HookShield = true })

local Vanta = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Vanta/vanta.lua"))()
Vanta.CreateSettings({ AntiKick = true, QualityLevel = 1, ShowGui = true })

local Cortex = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Cortex/cortex.lua"))()
local esp = Cortex:Create("Players", { Players = true, Enabled = false })
Cortex:CreateGui(esp)
```

Load Aegis first so `HookShield` registers the hooks the other two install afterwards.

### A8. Verifying coverage without prints

```lua
local s = Aegis.Stats()
statusLabel.Text = ("neutralized %d | blocked %d"):format(s.Neutralized, s.Blocked)
```

If `Neutralized` stays at `0`, the tables did not reach `AcMinScore` — lower it or extend `AcRescanDuration`.

---

## Chaining

Aegis installs exactly one `__namecall` hook and one `__index` hook, each delegating to the previous original.

```text
game.__namecall
    └── Aegis dispatcher
            └── Vanta hook (if loaded after)
                    └── original namecall
```

- Load order does not break the chain.
- Only one library should own `Kick`: set `KickShield = false` when Vanta's `AntiKick` is on.
- `HookShield` wraps the global hook APIs, so later hooks from any library are registered and masked from `debug.info`.
- `Unload()` restores in reverse order.

---

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Cannot use '...' outside of a vararg function` | Old build. | Use 1.2.0. |
| Nothing is spoofed. | `checkcaller` missing → fallback `true`. | Use an executor exposing `checkcaller`. |
| No hooks at all. | `hookfunction` / `hookmetamethod` missing. | Use a full-featured executor. |
| `Neutralized` stays 0. | Score below threshold, or tables loaded late. | Lower `AcMinScore`, raise `AcRescanDuration`, call `Rescan()`. |
| GC value looks flat. | `getrenv` missing. | Requires `getrenv`. |
| Preload shield does nothing. | First element is not `CoreGui` / `game`. | Only those are intercepted. |
| Textbox still detected. | GUI outside the hidden container. | Parent your GUI to `gethui()`. |
| Log filter misses messages. | Connections created after install. | Re-run `CreateSettings` later. |
| Legit remote stopped working. | Name matches `RemotePatterns`. | Narrow the list. |
| Still kicked. | Server-side disconnect. | Not blockable client-side. |

---

## Limitations

- Server-authoritative kicks, bans and disconnects cannot be prevented from the client.
- `AcNeutralize` is heuristic and marker-based; renamed or custom builds may score below threshold.
- `GcSpoof` sets its baseline at install; install after the game settles for a stabler baseline.
- `TextBoxShield` only covers the hidden container.
- `IndexShield` hooks every property read — keep `IndexSpoofs` small.
- `AcClearLogs` is destructive and off by default.
- No guarantee of undetectability. Provided as-is.

---

## Changelog

### 1.2.0
- Fixed the vararg compile error across all hooks.
- Fixed double-call in the `collectgarbage` wrapper.
- Fixed `debug.info` argument truncation.
- `getgc` filter now respects `checkcaller`.
- `AcNeutralize`: marker scoring, rescan loop, dedupe, opt-in log clearing, `newcclosure` wrapping.
- Preload path forwards all arguments intact.
- Added `Aegis.Rescan()`.
- `Unload` clears all registries.

### 1.1.0
- Added local-player kick suppression to the shared dispatcher.

### 1.0.1
- Removed all library `print` / `warn` output.

### 1.0.0
- Initial release.

---

## License

MIT.

---

## Disclaimer

For authorized testing and private environments only. You are responsible for how you use it. Unauthorized use may violate platform or experience rules and result in account enforcement.
