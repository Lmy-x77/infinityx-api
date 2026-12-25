<div align="center">

# Aegis

**Exploit security / anti-detection library for Luau.**

Single-file. Reversible. Feature-detected. Chains cleanly with Vanta (never intercepts `Kick`).

![Luau](https://img.shields.io/badge/Luau-Client--Side-00A2FF?style=flat-square)
![Build](https://img.shields.io/badge/Build-Single--File-111111?style=flat-square)
![License](https://img.shields.io/badge/License-MIT-6E7781?style=flat-square)

</div>

---

## Overview

Aegis hardens an exploit session against client-side detection vectors: memory telemetry spoofing, asset-scan filtering, hook/debug introspection masking, output/log filtering, anti-cheat remote suppression, and optional `__index` value spoofing.

It installs **one** `__namecall` dispatcher and **one** `__index` hook, both chaining the previous original. This means it coexists with Vanta's `AntiKick` (which also hooks `__namecall`) regardless of load order — Aegis never handles `Kick`.

> Use only in authorized / private environments. Defeating anti-cheat or moderation may violate platform rules and result in enforcement.

---

## Installation

```lua
local Aegis = loadstring(game:HttpGet("https://your-host/Aegis.lua"))()
Aegis.CreateSettings({})
```

Load **before or after** Vanta — both chain correctly.

---

## Security options

| Key | Type | Default | Description |
|---|---|---:|---|
| `GcSpoof` | boolean | `true` | Hooks `gcinfo` / `collectgarbage("count")` with an oscillating fake value. |
| `GcAmplitude` | number | `200` | Amplitude of the GC oscillation. |
| `StatsSpoof` | boolean | `true` | Spoofs `Stats:GetTotalMemoryUsageMb` / `GetMemoryUsageMbForTag` (namecall + `__index`). |
| `StatsJitter` | number | `10` | Random jitter added to spoofed memory. |
| `PreloadShield` | boolean | `true` | Filters `ContentProvider:PreloadAsync` scans of `CoreGui`/`game`, substituting shuffled benign asset lists. |
| `TextBoxShield` | boolean | `true` | `GetFocusedTextBox` returns `nil` for textboxes inside the hidden container. |
| `ProxyShield` | boolean | `true` | Keeps `newproxy` objects alive to defeat proxy-GC detection. |
| `HookShield` | boolean | `true` | Masks hooks from `debug.info`; wraps `hookfunction`/`hookmetamethod` with a registry. |
| `GcFilter` | boolean | `true` | `getgc` hides tables with `Detected`/`Anti`/`ACLI`/`MainDetection`. |
| `OutputShield` | boolean | `true` | Filters `print`/`warn` of exploit strings; `loadstring` returns `nil` for non-caller. |
| `LogShield` | boolean | `true` | Filters `LogService.MessageOut` / `ScriptContext.Error` connections. |
| `RemoteShield` | boolean | `true` | Swallows `FireServer` to remotes matching `RemotePatterns`. |
| `FpsReportShield` | boolean | `true` | Blocks `ReportPhysicsFPS` telemetry. |
| `AcNeutralize` | boolean | `false` | GC-scans and no-ops Adonis-style `Detected`/`Kill`/`AddLog`, clears `ACLI`. Aggressive. |
| `IndexShield` | boolean | `false` | `__index` spoofing for configured class/property values. |
| `IndexSpoofs` | table | `{}` | Map `{ [ClassName] = { [prop] = value } }`. |
| `RemotePatterns` | table | see source | Substrings matched against remote names. |
| `Verbose` | boolean | `false` | Diagnostic prints. |

---

## Examples

### Default hardening
```lua
Aegis.CreateSettings({})
```

### Spoof humanoid stats from detection reads
```lua
Aegis.CreateSettings({ IndexShield = true })
Aegis.AddIndexSpoof("Humanoid", "WalkSpeed", 16)
Aegis.AddIndexSpoof("Humanoid", "JumpPower", 50)
```

### Aggressive (private testing only)
```lua
Aegis.CreateSettings({
    AcNeutralize = true,
    RemotePatterns = { "detect", "check", "ban", "anticheat", "skidevent", "report", "log" },
})
```

### With Vanta
```lua
local Vanta = loadstring(game:HttpGet(".../Vanta.lua"))()
Vanta.CreateSettings({ AntiKick = true })

local Aegis = loadstring(game:HttpGet(".../Aegis.lua"))()
Aegis.CreateSettings({})   -- chains; Vanta keeps handling Kick
```

### Telemetry
```lua
local s = Aegis.Stats()
print(s.Blocked, s.Spoofed, s.Filtered, s.Neutralized)
```

### Unload
```lua
Aegis.Unload()   -- restores hooks, globals, connections
```

---

## API

| Method | Description |
|---|---|
| `Aegis.CreateSettings(cfg)` | Install enabled shields. |
| `Aegis.Set(key, value)` | Update a config key. |
| `Aegis.Get(key)` | Read a config key. |
| `Aegis.AddIndexSpoof(class, prop, value)` | Add an `__index` spoof and enable `IndexShield`. |
| `Aegis.Stats()` | Counters: Blocked / Spoofed / Filtered / Neutralized. |
| `Aegis.Unload()` | Restore everything. |

---

## Compatibility with Vanta

- Aegis never intercepts `Kick`; Vanta's `AntiKick` remains authoritative.
- Both `__namecall` hooks chain via stored originals; load order does not matter.
- `HookShield` wraps `hookfunction`/`hookmetamethod` globally; Vanta's hooks register automatically and are masked from `debug.info`.

---

## Limitations

- Requires `hookfunction` + `hookmetamethod`; degrades gracefully otherwise.
- Client-side only; cannot stop server-authoritative bans.
- `AcNeutralize` targets common Adonis-style layouts; custom anti-cheats may differ.
- `IndexShield` hooks all reads; keep `IndexSpoofs` minimal.
- Provided as-is; no guarantee against detection.
