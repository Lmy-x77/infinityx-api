<div align="center">

# Aegis

**Exploit security, anti-detection, and secure bootstrap library for Luau.**

Single-file. Silent. Reversible. One chained `__namecall` dispatcher, one `__index` hook — plus the loader and service layer your whole script runs on.

![Version](https://img.shields.io/badge/Version-1.3.0-7C5CFF?style=flat-square)
![Build](https://img.shields.io/badge/Build-Single--File-111111?style=flat-square)
![Output](https://img.shields.io/badge/Output-Silent-2EA043?style=flat-square)
![Bootstrap](https://img.shields.io/badge/Bootstrap-Built--in-00A2FF?style=flat-square)
![License](https://img.shields.io/badge/License-MIT-6E7781?style=flat-square)

</div>

---

## Overview

Aegis consolidates client-side hardening into one organized library: memory telemetry spoofing, asset-scan filtering, hook introspection masking, output/log filtering, remote suppression, generic anti-cheat neutralization, and optional `__index` value spoofing.

As of **1.3.0** it is also the **bootstrap layer**. Aegis exposes its own `cloneref` service cache, a never-throwing safe loader, a hidden GUI container, and the raw executor primitives — so your script does not need its own `safeloadstring`, its own service wrapper, or its own `gethui` resolution.

```lua
local Aegis = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Aegis/aegis.lua"))()
local Library = Aegis.safeloadstring("https://your-host/Library.lua")

local Services = Aegis.Services
local Players  = Services.Players
```

There is **no anti-cheat-specific function**. `AcNeutralize` is generic and marker-based; targeting a particular system is done purely through configuration. See the [Adonis examples](#adonis-examples).

> Server-side kicks and bans are network disconnects and cannot be blocked from the client. Use only in authorized or private environments.

---

## Table of Contents

- [New in 1.3.0](#new-in-130)
- [Fixed in 1.2.0](#fixed-in-120)
- [Requirements](#requirements)
- [Installation](#installation)
- [Bootstrap Layer](#bootstrap-layer)
- [Configuration](#configuration)
- [API](#api)
- [Examples](#examples)
- [Adonis Examples](#adonis-examples)
- [Chaining](#chaining)
- [Troubleshooting](#troubleshooting)
- [Limitations](#limitations)
- [Changelog](#changelog)
- [License](#license)

---

## New in 1.3.0

| Addition | Description |
|---|---|
| `Aegis.Services` | The internal `cloneref` service cache, exposed. Returns `nil` for an invalid service instead of throwing. |
| `Aegis.safeloadstring(source, opts)` | Never-throwing loader. Accepts a URL **or** raw source. Returns `result, err`. |
| `Aegis.safeload` | Alias of `safeloadstring`. |
| `Aegis.fetch(url)` | Raw HTTP fetch with `request` → `game:HttpGet` fallback. Returns `body, err`. |
| `Aegis.HiddenContainer` | Resolved hidden GUI container (`gethui()` when available, else `CoreGui`). |
| `Aegis.protectGui(gui)` | Applies `protectgui` / `syn.protect_gui` when present. |
| `Aegis.Raw` | Executor primitives captured **before** any shield installs: `loadstring`, `request`, `hookfunction`, `hookmetamethod`. |
| `Aegis.cloneref` / `Aegis.missing` | The internal helpers, exposed for your own code. |
| `genv.Aegis` at load | The bootstrap surface is usable immediately, before `CreateSettings`. |
| Raw `loadstring` in the loader | `safeloadstring` always uses the pre-shield `loadstring`, so it works even with `OutputShield` active. |
| `nil`-result guard | If a loaded chunk returns `nil`, the loader returns `nil, "chunk returned nil"` instead of silently handing back `nil`. |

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

### For the shields

- `hookfunction` **and** `hookmetamethod` — required for hook-based modules.
- `getgc` — `GcFilter`, `AcNeutralize`.
- `getrenv` — `GcSpoof`, `ProxyShield`.
- `getconnections` — `LogShield`.
- `getconstants` — namecall-detector attribution in `AcNeutralize`.
- `setreadonly` — only needed for `AcClearLogs`.
- `checkcaller` — if absent it falls back to `true`, which disables suppression for safety.
- `newcclosure`, `cloneref`, `gethui` — optional, used when present.

### For the bootstrap layer

- `loadstring` — required.
- `request` **or** `game:HttpGet` — at least one for URL loading.
- `setfenv` — only needed for the `UseGenv` option.
- `protectgui` / `syn.protect_gui` — optional, used by `protectGui`.

The bootstrap layer works even when `canHook` is false.

---

## Installation

```lua
local Aegis = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Aegis/aegis.lua"))()

if not game:IsLoaded() then game.Loaded:Wait() end

Aegis.CreateSettings({})
```

Re-executing is safe — `CreateSettings` unloads the previous instance first.

### As a full bootstrap

```lua
local Aegis = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Aegis/aegis.lua"))()

if not game:IsLoaded() then game.Loaded:Wait() end

Aegis.CreateSettings({
    KickShield   = true,
    HookShield   = true,
    GcFilter     = true,
    RemoteShield = true,
})

local Services    = Aegis.Services
local Players     = Services.Players
local RunService  = Services.RunService
local LocalPlayer = Players.LocalPlayer

local Library, err = Aegis.safeloadstring("https://your-host/Library.lua")
if not Library then return end

local gui = Instance.new("ScreenGui")
gui.Parent = Aegis.HiddenContainer
Aegis.protectGui(gui)
```

---

## Bootstrap Layer

### `Aegis.Services`

A memoizing service cache. Every lookup goes through `cloneref` when available and is cached with `rawset`.

```lua
local Services   = Aegis.Services
local Players    = Services.Players
local RunService = Services.RunService
local CoreGui    = Services.CoreGui
```

Invalid service names return `nil` rather than raising. Guard the result if the name is dynamic.

```lua
local svc = Services[someName]
if not svc then return end
```

### `Aegis.safeloadstring(source, opts)`

```lua
local result, err = Aegis.safeloadstring(source, opts)
```

**Accepts**

- A URL starting with `http://` or `https://` — fetched over the network.
- Raw Luau source — compiled directly, no network.

**Options**

| Option | Type | Default | Description |
|---|---|---:|---|
| `Retries` | number | `2` | Fetch attempts, with linear backoff (`0.4 * attempt`). |
| `ChunkName` | string | `"@aegis.safeload"` | Chunk name used in stack traces. |
| `UseGenv` | boolean | `false` | `setfenv(chunk, getgenv())` before running. |

**Returns**

- `result, nil` on success.
- `nil, err` on any failure. Never throws, never prints, never warns.

**Error strings**

| `err` | Meaning |
|---|---|
| `"invalid source"` | Not a non-empty string. |
| `"fetch failed"` | Both `request` and `game:HttpGet` failed or returned empty. |
| compile error text | `loadstring` rejected the source. |
| runtime error text | The chunk errored during execution. |
| `"chunk returned nil"` | The chunk ran but returned nothing. |

**Why it is safe**

- Uses `Aegis.Raw.loadstring`, captured before `OutputShield` replaces the global, so the gate never blocks your own loads.
- `request` is tried first, with `game:HttpGet` as fallback.
- Every stage is wrapped in `pcall`.
- The `nil`-result guard removes the classic `attempt to index nil with 'CreateSettings'` failure.

```lua
local Lib, err = Aegis.safeloadstring("https://your-host/Lib.lua", { Retries = 3 })
if not Lib then
    errorLabel.Text = err
    return
end
```

### `Aegis.fetch(url)`

Lower-level fetch, same fallback chain.

```lua
local body, err = Aegis.fetch("https://your-host/data.json")
if body then
    local data = HttpService:JSONDecode(body)
end
```

### `Aegis.HiddenContainer` / `Aegis.protectGui(gui)`

```lua
local screen = Instance.new("ScreenGui")
screen.ResetOnSpawn = false
screen.Parent = Aegis.HiddenContainer
Aegis.protectGui(screen)
```

`HiddenContainer` resolves once at load: `gethui()` when available, otherwise `CoreGui`.

### `Aegis.Raw`

Primitives captured before any shield installs.

| Field | Value |
|---|---|
| `Raw.loadstring` | Original `loadstring`. |
| `Raw.request` | `request` / `syn.request` / `http.request` / `http_request`, whichever exists. |
| `Raw.hookfunction` | Original `hookfunction`. |
| `Raw.hookmetamethod` | Original `hookmetamethod`. |

Use these when you want to hook **without** going through the `HookShield` wrapper (i.e. without registering in the mask registry).

```lua
local orig = Aegis.Raw.hookfunction(someFunction, replacement)
```

### `Aegis.cloneref` / `Aegis.missing`

```lua
local cloneref = Aegis.cloneref                       -- identity fallback if absent
local UIS      = Aegis.missing("function", setfpscap, function() end)
```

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

### Shields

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

### Bootstrap

| Member | Description |
|---|---|
| `Aegis.Services` | `cloneref` service cache. `nil` on invalid name. |
| `Aegis.safeloadstring(source, opts)` | Safe loader. Returns `result, err`. |
| `Aegis.safeload` | Alias of `safeloadstring`. |
| `Aegis.fetch(url)` | HTTP fetch with fallback. Returns `body, err`. |
| `Aegis.HiddenContainer` | Hidden GUI container. |
| `Aegis.protectGui(gui)` | Protect a GUI instance when supported. |
| `Aegis.Raw` | Pre-shield `loadstring`, `request`, `hookfunction`, `hookmetamethod`. |
| `Aegis.cloneref` | Isolated reference helper (identity fallback). |
| `Aegis.missing(t, f, fb)` | Type-checked fallback helper. |

Bootstrap members are available immediately after the library loads — `CreateSettings` is not required.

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
    HookShield       = true,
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
local RunService = Aegis.Services.RunService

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

### 11. Loading another library through Aegis

```lua
local Cortex, err = Aegis.safeloadstring("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Cortex/cortex.lua")
if not Cortex then
    statusLabel.Text = "load failed: " .. tostring(err)
    return
end

local esp = Cortex:Create("Players", { Players = true, Enabled = false })
Cortex:CreateGui(esp)
```

### 12. Loading raw source (no network)

```lua
local moduleSrc = readfile("MyModule.lua")
local Module, err = Aegis.safeloadstring(moduleSrc, { ChunkName = "@MyModule" })
if not Module then return end
```

### 13. Retries and environment control

```lua
local Lib, err = Aegis.safeloadstring("https://your-host/Lib.lua", {
    Retries   = 4,
    ChunkName = "@Lib",
    UseGenv   = false,
})
```

`UseGenv` is off by default. Aegis uses `getgenv()` internally and does not need it; forcing it can break libraries that expect a normal environment.

### 14. Fetching data without loading it

```lua
local body, err = Aegis.fetch("https://your-host/config.json")
if body then
    local config = Aegis.Services.HttpService:JSONDecode(body)
    Aegis.CreateSettings(config)
end
```

### 15. Protected GUI

```lua
local screen = Instance.new("ScreenGui")
screen.Name = "MyUI"
screen.ResetOnSpawn = false
screen.IgnoreGuiInset = true
screen.DisplayOrder = 999
screen.Parent = Aegis.HiddenContainer
Aegis.protectGui(screen)
```

### 16. Hooking without the mask registry

```lua
local orig = Aegis.Raw.hookfunction(targetFunction, function(...)
    return orig(...)
end)
```

Use `hookfunction` (the global) instead when you *want* the hook registered and masked by `HookShield`.

### 17. Full script skeleton

```lua
local Aegis = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Aegis/aegis.lua"))()
if not game:IsLoaded() then game.Loaded:Wait() end

local genv = getgenv()
if genv.MyScript and genv.MyScript.Unload then pcall(genv.MyScript.Unload) end

Aegis.CreateSettings({ KickShield = true, HookShield = true, GcFilter = true, RemoteShield = true })

local Services    = Aegis.Services
local Players     = Services.Players
local RunService  = Services.RunService
local LocalPlayer = Players.LocalPlayer

local MyScript, conns = {}, {}

function MyScript.Unload()
    for i = #conns, 1, -1 do pcall(function() conns[i]:Disconnect() end) end
    conns = {}
    genv.MyScript = nil
end

conns[#conns + 1] = RunService.Heartbeat:Connect(function()
    -- your loop
end)

genv.MyScript = MyScript
return MyScript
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
local Aegis = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Aegis/aegis.lua"))()
if not game:IsLoaded() then game.Loaded:Wait() end

Aegis.CreateSettings({
    KickShield   = false,   -- Vanta owns the kick path
    AcNeutralize = true,
    AcMinScore   = 3,
    HookShield   = true,
    GcFilter     = true,
    RemoteShield = true,
})

local Vanta = Aegis.safeloadstring("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Vanta/vanta.lua")
if Vanta then
    Vanta.CreateSettings({ AntiKick = true })
end
```

### A7. Full stack — Aegis + Vanta + Cortex

```lua
local Aegis = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Aegis/aegis.lua"))()
if not game:IsLoaded() then game.Loaded:Wait() end

Aegis.CreateSettings({
    KickShield   = false,
    AcNeutralize = true,
    AcMinScore   = 3,
    HookShield   = true,
    GcFilter     = true,
    RemoteShield = true,
})

local Vanta = Aegis.safeloadstring("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Vanta/vanta.lua")
if Vanta then
    Vanta.CreateSettings({ AntiKick = true, QualityLevel = 1, ShowGui = true })
end

local Cortex = Aegis.safeloadstring("https://raw.githubusercontent.com/Lmy-x77/infinityx-api/refs/heads/main/Cortex/cortex.lua")
if Cortex then
    local esp = Cortex:Create("Players", { Players = true, Enabled = false })
    Cortex:CreateGui(esp)
end
```

Load Aegis first so `HookShield` registers the hooks the other two install afterwards, and load them through `safeloadstring` so a dead URL degrades instead of crashing the whole script.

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
- Use `Aegis.Raw.hookfunction` / `Aegis.Raw.hookmetamethod` to opt out of that registration.
- `genv.Aegis` is set at load, so `Services` and `safeloadstring` work before `CreateSettings`.
- `Unload()` restores in reverse order. Bootstrap members remain usable afterwards.

---

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Cannot use '...' outside of a vararg function` | Old build. | Use 1.2.0+. |
| `attempt to index nil with 'CreateSettings'` | Loader returned `nil` and the error was ignored. | Check the second return: `local lib, err = Aegis.safeloadstring(...)`. |
| `err == "fetch failed"` | Both `request` and `HttpGet` failed. | Verify the URL, raise `Retries`. |
| `err == "chunk returned nil"` | The remote file has no `return`. | Ensure the library ends with `return Library`. |
| `err` is a compile message | Remote source is invalid or truncated. | Re-fetch; check the host serves raw text. |
| `Services.X` is `nil` | Invalid service name. | Guard the lookup; names are case-sensitive. |
| Nothing is spoofed. | `checkcaller` missing → fallback `true`. | Use an executor exposing `checkcaller`. |
| No hooks at all. | `hookfunction` / `hookmetamethod` missing. | Use a full-featured executor. Bootstrap still works. |
| `Neutralized` stays 0. | Score below threshold, or tables loaded late. | Lower `AcMinScore`, raise `AcRescanDuration`, call `Rescan()`. |
| GC value looks flat. | `getrenv` missing. | Requires `getrenv`. |
| Preload shield does nothing. | First element is not `CoreGui` / `game`. | Only those are intercepted. |
| Textbox still detected. | GUI outside the hidden container. | Parent to `Aegis.HiddenContainer`. |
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
- `Services` returns `nil` silently for invalid names; guard dynamic lookups.
- `safeloadstring` executes whatever the URL serves. Only load hosts you control or trust.
- `UseGenv` can break libraries that expect a normal environment; leave it off unless required.
- No guarantee of undetectability. Provided as-is.

---

## Changelog

### 1.3.0
- Added the bootstrap layer: `Services`, `safeloadstring` / `safeload`, `fetch`, `HiddenContainer`, `protectGui`, `Raw`, `cloneref`, `missing`.
- Raw primitives captured before any shield installs; the loader uses the pre-shield `loadstring`.
- `request` → `game:HttpGet` fallback with retries and linear backoff.
- Loader accepts a URL or raw source and never throws.
- `nil`-result guard returns `"chunk returned nil"`.
- `Services` returns `nil` instead of raising on an invalid name.
- `genv.Aegis` set at load, so the bootstrap works before `CreateSettings`.
- `OutputShield` loadstring gate now delegates to, and restores, the raw `loadstring`.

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
