-- Aegis | exploit security / anti-detection library
-- CreateSettings(config) -> Set/Get -> Stats -> Unload

local Aegis = { Version = "1.1.0" }

local genv = (getgenv and getgenv()) or shared
if genv.Aegis and genv.Aegis.Unload then pcall(genv.Aegis.Unload) end

--============================ ENV ============================--

local function missing(t, f, fb) if type(f) == t then return f end return fb end
local cloneref = missing("function", cloneref, function(...) return ... end)

local Services = setmetatable({}, {
    __index = function(self, name)
        local ok, cache = pcall(function() return cloneref(game:GetService(name)) end)
        if ok then rawset(self, name, cache); return cache end
        error("Invalid Service: " .. tostring(name))
    end
})

local RunService     = Services.RunService
local Stats          = Services.Stats
local ContentProvider= Services.ContentProvider
local CoreGui        = Services.CoreGui
local LogService     = Services.LogService
local ScriptContext  = Services.ScriptContext
local Players        = Services.Players
local LocalPlayer    = Players.LocalPlayer

local hookfunction   = hookfunction
local hookmetamethod = hookmetamethod
local getnamecallmethod = getnamecallmethod
local checkcaller    = missing("function", checkcaller, function() return true end)
local newcclosure    = missing("function", newcclosure, function(f) return f end)
local getgc          = getgc
local getconnections = getconnections
local setreadonly    = setreadonly
local getconstants   = getconstants
local getrenv        = getrenv
local debug_info     = debug.info

local HiddenContainer = (function()
    if gethui then local ok, r = pcall(gethui); if ok and r then return r end end
    return CoreGui
end)()

local canHook = type(hookfunction) == "function" and type(hookmetamethod) == "function"

--============================ DEFAULTS ========================--

local defaults = {
    KickShield      = true,
    GcSpoof         = true,
    GcAmplitude     = 200,
    StatsSpoof      = true,
    StatsJitter     = 10,
    PreloadShield   = true,
    TextBoxShield   = true,
    ProxyShield     = true,
    HookShield      = true,
    GcFilter        = true,
    OutputShield    = true,
    LogShield       = true,
    RemoteShield    = true,
    FpsReportShield = true,
    AcNeutralize    = false,
    IndexShield     = false,
    IndexSpoofs     = {},
    RemotePatterns  = { "detect", "check", "ban", "anticheat", "skidevent", "report" },
}

--============================ STATE ===========================--

local cfg, running = {}, false
local restores = {}
local conns = {}
local stats = { Blocked = 0, Spoofed = 0, Filtered = 0, Neutralized = 0 }

local function addRestore(fn) restores[#restores + 1] = fn end
local function addConn(c) conns[#conns + 1] = c end

local function hookFn(target, repl)
    local orig = hookfunction(target, repl)
    addRestore(function() pcall(hookfunction, target, orig) end)
    return orig
end

local function matchesPattern(str, patterns)
    if typeof(str) ~= "string" then return false end
    local low = str:lower()
    for _, p in ipairs(patterns) do
        if low:find(p:lower(), 1, true) then return true end
    end
    return false
end

--============================ GC / STATS SPOOF =================--

local gcTick, gcAmp, gcBase = 0, 200, 0
local function gcReturn()
    local formula = ((math.acos(math.cos(math.pi * gcTick)) / math.pi) * (gcAmp * 2)) + -gcAmp
    return math.floor(gcBase + formula)
end

local memBase, memJitter = 0, 0
local tagBase, tagJitter = {}, 0
local function memReturn() return memBase + memJitter end

local function installSpoof()
    if cfg.GcSpoof and canHook and getrenv then
        pcall(function()
            gcBase = (getrenv().gcinfo() or 0) + cfg.GcAmplitude
            gcAmp = cfg.GcAmplitude
            hookFn(getrenv().gcinfo, newcclosure(function() stats.Spoofed += 1; return gcReturn() end))
            local oldCollect
            oldCollect = hookfunction(getrenv().collectgarbage, newcclosure(function(arg, ...)
                local ok, res = pcall(oldCollect, arg, ...)
                if ok and arg == "count" then stats.Spoofed += 1; return gcReturn() end
                if ok then return res end
                return oldCollect(arg, ...)
            end))
            addRestore(function() pcall(hookfunction, getrenv().collectgarbage, oldCollect) end)
            addConn(RunService.Stepped:Connect(function()
                local a = ((math.acos(math.cos(math.pi * gcTick)) / math.pi) * (gcAmp * 2)) + -gcAmp
                local b = ((math.acos(math.cos(math.pi * gcTick + .01)) / math.pi) * (gcAmp * 2)) + -gcAmp
                gcTick += (a > b) and 0.07 or 0.01
            end))
            task.spawn(function()
                while running do
                    task.wait(math.random(10, 100) / 100)
                    gcAmp = math.random(cfg.GcAmplitude - 200, cfg.GcAmplitude + 200)
                end
            end)
        end)
    end

    if cfg.StatsSpoof then
        pcall(function() memBase = Stats:GetTotalMemoryUsageMb() end)
        addConn(RunService.Stepped:Connect(function()
            memJitter = Random.new():NextNumber(-cfg.StatsJitter, cfg.StatsJitter)
            tagJitter = Random.new():NextNumber(-0.1, 0.1)
        end))
        if canHook then
            pcall(function()
                local o1 = hookfunction(Stats.GetTotalMemoryUsageMb, newcclosure(function(self, ...)
                    if not checkcaller() and typeof(self) == "Instance" and self.ClassName == "Stats" then
                        stats.Spoofed += 1; return memReturn()
                    end
                    return o1(self, ...)
                end))
                addRestore(function() pcall(hookfunction, Stats.GetTotalMemoryUsageMb, o1) end)
            end)
            pcall(function()
                local o2 = hookfunction(Stats.GetMemoryUsageMbForTag, newcclosure(function(self, tag, ...)
                    if not checkcaller() and typeof(self) == "Instance" and self.ClassName == "Stats" then
                        stats.Spoofed += 1
                        if not tagBase[tag] then pcall(function() tagBase[tag] = o2(self, tag) end) end
                        return (tagBase[tag] or 0) + tagJitter
                    end
                    return o2(self, tag, ...)
                end))
                addRestore(function() pcall(hookfunction, Stats.GetMemoryUsageMbForTag, o2) end)
            end)
        end
    end
end

--============================ PRELOAD SHIELD ===================--

local coreAssets, gameAssets = {}, {}
local function shuffle(t)
    local n = #t
    while n > 0 do
        local k = math.random(n)
        t[n], t[k] = t[k], t[n]
        n -= 1
    end
    return t
end
local function buildAssetTables()
    pcall(function()
        ContentProvider:PreloadAsync({ CoreGui }, function(id)
            if not id:find("rbxassetid://") then coreAssets[#coreAssets + 1] = id end
        end)
    end)
    pcall(function()
        for _, v in ipairs(game:GetDescendants()) do
            if v:IsA("ImageLabel") and v.Image:find("rbxassetid://") and not v:IsDescendantOf(CoreGui) then
                gameAssets[#gameAssets + 1] = v.Image
            end
        end
    end)
end
local function preloadArgs(self, list, ...)
    if typeof(list) == "table" and list[1] then
        if list[1] == CoreGui or list[1] == game then
            stats.Filtered += 1
            local src = (list[1] == CoreGui) and coreAssets or gameAssets
            return shuffle({ table.unpack(src) }), ...
        end
    end
    return list, ...
end

--============================ HOOK SHIELD ======================--

local hookRegistry = setmetatable({}, { __mode = "k" })
local function installHookShield()
    if not cfg.HookShield or not canHook then return end
    pcall(function()
        local oldInfo = debug_info
        debug.info = newcclosure(function(...)
            local a = { ... }
            if typeof(a[1]) == "function" and hookRegistry[a[1]] then a[1] = hookRegistry[a[1]] end
            if typeof(a[1]) == "thread" and typeof(a[2]) == "function" and hookRegistry[a[2]] then a[2] = hookRegistry[a[2]] end
            return oldInfo(table.unpack(a))
        end)
        addRestore(function() debug.info = oldInfo end)

        local oldHF = hookfunction
        genv.hookfunction = newcclosure(function(target, repl)
            local orig = oldHF(target, repl)
            hookRegistry[repl] = hookRegistry[target] or orig
            return orig
        end)
        addRestore(function() genv.hookfunction = oldHF end)

        local oldHM = hookmetamethod
        genv.hookmetamethod = newcclosure(function(obj, method, repl)
            local orig = oldHM(obj, method, repl)
            hookRegistry[repl] = hookRegistry[orig] or orig
            return orig
        end)
        addRestore(function() genv.hookmetamethod = oldHM end)
    end)
end

--============================ OUTPUT / LOG / GC ================--

local EXPLOIT_PATTERNS = {
    "hookmetamethod", "hookfunction", "httpget", "newcclosure", "getrawmetatable", "setrawmetatable",
    "getnamecallmethod", "gethui", "cloneref", "checkcaller", "getgenv", "getrenv", "getsenv",
    "identifyexecutor", "getconnections", "sethiddenproperty", "setthreadcontext", "fireserver",
    "infinite yield", "reviz", "shattervast", "dex", "remote spy", "unc environment",
}
local function isExploitStr(s) return matchesPattern(s, EXPLOIT_PATTERNS) end

local function installOutputShield()
    if not cfg.OutputShield then return end
    pcall(function()
        local op, ow = print, warn
        genv.print = newcclosure(function(...)
            for _, a in ipairs({ ... }) do if isExploitStr(tostring(a)) then stats.Filtered += 1; return end end
            return op(...)
        end)
        genv.warn = newcclosure(function(...)
            for _, a in ipairs({ ... }) do if isExploitStr(tostring(a)) then stats.Filtered += 1; return end end
            return ow(...)
        end)
        addRestore(function() genv.print = op; genv.warn = ow end)
    end)
    pcall(function()
        local ol = loadstring
        genv.loadstring = newcclosure(function(code, name)
            if not checkcaller() then stats.Blocked += 1; return nil end
            return ol(code, name)
        end)
        addRestore(function() genv.loadstring = ol end)
    end)
end

local function installLogShield()
    if not cfg.LogShield or not getconnections then return end
    pcall(function()
        for _, c in ipairs(getconnections(LogService.MessageOut)) do
            local old = c.Function
            if old then
                c.Function = function(msg, t) if isExploitStr(msg) then stats.Filtered += 1; return end return old(msg, t) end
                addRestore(function() c.Function = old end)
            end
        end
    end)
    pcall(function()
        for _, c in ipairs(getconnections(ScriptContext.Error)) do
            local old = c.Function
            if old then
                c.Function = function(msg, stack, s) if isExploitStr(msg) or isExploitStr(stack) then stats.Filtered += 1; return end return old(msg, stack, s) end
                addRestore(function() c.Function = old end)
            end
        end
    end)
end

local function installGcFilter()
    if not cfg.GcFilter or not getgc then return end
    pcall(function()
        local og = getgc
        genv.getgc = newcclosure(function(includeTables)
            local gc = og(includeTables)
            local out = {}
            for _, v in ipairs(gc) do
                if typeof(v) == "table" then
                    local ac = rawget(v, "Detected") or rawget(v, "Anti") or rawget(v, "ACLI") or rawget(v, "MainDetection")
                    if not ac then out[#out + 1] = v end
                else
                    out[#out + 1] = v
                end
            end
            stats.Filtered += 1
            return out
        end)
        addRestore(function() genv.getgc = og end)
    end)
end

--============================ PROXY SHIELD =====================--

local proxyKeep = {}
local function installProxyShield()
    if not cfg.ProxyShield or not canHook or not getrenv then return end
    pcall(function()
        local old = hookfunction(getrenv().newproxy, newcclosure(function(...)
            local p = old(...)
            proxyKeep[#proxyKeep + 1] = p
            return p
        end))
        addRestore(function() pcall(hookfunction, getrenv().newproxy, old) end)
        addConn(RunService.Stepped:Connect(function()
            for i = #proxyKeep, 1, -1 do if proxyKeep[i] == nil then table.remove(proxyKeep, i) end end
        end))
    end)
end

--============================ AC NEUTRALIZE ====================--

local function installAcNeutralize()
    if not cfg.AcNeutralize or not getgc or not canHook then return end
    task.spawn(function()
        local ok, gc = pcall(getgc, true)
        if not ok then return end
        for i, v in ipairs(gc) do
            if typeof(v) == "table" then
                pcall(function()
                    local det, kill, acl = rawget(v, "Detected"), rawget(v, "Kill"), rawget(v, "ACLI")
                    if typeof(det) == "function" then hookfunction(det, function() return false end); stats.Neutralized += 1 end
                    if rawget(v, "Variables") and typeof(kill) == "function" then hookfunction(kill, function() return end); stats.Neutralized += 1 end
                    if typeof(acl) == "table" and setreadonly then
                        setreadonly(acl, false); table.clear(acl)
                        local log = rawget(v, "AddLog")
                        if typeof(log) == "function" then hookfunction(log, function() return end) end
                    end
                end)
            end
            if i % 250 == 0 then task.wait() end
        end
    end)
end

--============================ NAMECALL / INDEX =================--

local namecallOld, indexOld
local function installMetamethods()
    if not canHook then return end

    if cfg.PreloadShield then buildAssetTables() end

    namecallOld = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        local method = getnamecallmethod()
        if not checkcaller() and typeof(self) == "Instance" then
            local cls = self.ClassName

            if cfg.KickShield and (method == "Kick" or method == "kick") and cls == "Player" then
                if self.UserId == LocalPlayer.UserId then
                    stats.Blocked += 1
                    return nil
                end
            end

            if cfg.StatsSpoof and cls == "Stats" then
                if method == "GetTotalMemoryUsageMb" or method == "getTotalMemoryUsageMb" then
                    stats.Spoofed += 1; return memReturn()
                end
                if method == "GetMemoryUsageMbForTag" or method == "getMemoryUsageMbForTag" then
                    local tag = ...
                    if not tagBase[tag] then pcall(function() tagBase[tag] = namecallOld(self, ...) end) end
                    stats.Spoofed += 1; return (tagBase[tag] or 0) + tagJitter
                end
            end

            if cfg.PreloadShield and cls == "ContentProvider" and (method == "PreloadAsync" or method == "preloadAsync") then
                local list, rest = preloadArgs(self, ...)
                return namecallOld(self, list, rest)
            end

            if cfg.TextBoxShield and cls == "UserInputService" and method == "GetFocusedTextBox" then
                local tb = namecallOld(self, ...)
                if tb and typeof(tb) == "Instance" and tb:IsDescendantOf(HiddenContainer) then
                    stats.Blocked += 1; return nil
                end
                return tb
            end

            if method == "FireServer" or method == "fireServer" then
                if cfg.FpsReportShield and tostring(self) == "RemoteEvent" and (...) == "ReportPhysicsFPS" then
                    stats.Blocked += 1; return nil
                end
                if cfg.RemoteShield and matchesPattern(tostring(self), cfg.RemotePatterns) then
                    stats.Blocked += 1; return nil
                end
            end
        end
        return namecallOld(self, ...)
    end))
    addRestore(function() pcall(hookmetamethod, game, "__namecall", namecallOld) end)

    if cfg.PreloadShield then
        pcall(function()
            local o = hookfunction(ContentProvider.PreloadAsync, newcclosure(function(a, b, c)
                if not checkcaller() and typeof(a) == "Instance" and a.ClassName == "ContentProvider" and typeof(b) == "table" then
                    if b[1] == CoreGui or b[1] == game then
                        stats.Filtered += 1
                        local src = (b[1] == CoreGui) and coreAssets or gameAssets
                        return o(a, shuffle({ table.unpack(src) }), c)
                    end
                end
                return o(a, b, c)
            end))
            addRestore(function() pcall(hookfunction, ContentProvider.PreloadAsync, o) end)
        end)
    end

    if cfg.IndexShield then
        indexOld = hookmetamethod(game, "__index", newcclosure(function(self, idx)
            if not checkcaller() and cfg.IndexShield and typeof(self) == "Instance" then
                local m = cfg.IndexSpoofs[self.ClassName]
                if m and m[idx] ~= nil then stats.Spoofed += 1; return m[idx] end
            end
            return indexOld(self, idx)
        end))
        addRestore(function() pcall(hookmetamethod, game, "__index", indexOld) end)
    end
end

--============================ LIFECYCLE ========================--

local function start()
    installHookShield()
    installSpoof()
    installOutputShield()
    installLogShield()
    installGcFilter()
    installProxyShield()
    installMetamethods()
    installAcNeutralize()
    running = true
    genv.Aegis = Aegis
    genv.AegisSettings = cfg
end

local function Unload()
    if not running then return end
    running = false
    for i = #conns, 1, -1 do pcall(function() conns[i]:Disconnect() end) end
    conns = {}
    for i = #restores, 1, -1 do pcall(restores[i]) end
    restores = {}
    table.clear(proxyKeep)
    genv.Aegis = nil
end

--============================ API ==============================--

function Aegis.CreateSettings(user)
    if running then Unload() end
    if type(user) ~= "table" then user = {} end
    for k, v in pairs(defaults) do if user[k] == nil then user[k] = v end end
    cfg = user
    start()
    return Aegis
end

function Aegis.Set(key, value)
    if defaults[key] == nil then return false end
    cfg[key] = value
    return true
end
function Aegis.Get(key) return cfg[key] end

function Aegis.AddIndexSpoof(className, prop, value)
    cfg.IndexSpoofs[className] = cfg.IndexSpoofs[className] or {}
    cfg.IndexSpoofs[className][prop] = value
    cfg.IndexShield = true
    return true
end

function Aegis.Stats()
    return { Blocked = stats.Blocked, Spoofed = stats.Spoofed, Filtered = stats.Filtered, Neutralized = stats.Neutralized }
end

Aegis.Unload = Unload

return Aegis
