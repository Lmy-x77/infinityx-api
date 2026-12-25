-- Aegis | exploit security / anti-detection library + secure bootstrap
-- CreateSettings(config) -> safeloadstring/Services -> Set/Get -> Stats -> Unload

local Aegis = { Version = "1.3.0" }

local genv = (getgenv and getgenv()) or shared
if genv.Aegis and genv.Aegis.Unload then pcall(genv.Aegis.Unload) end

--============================ RAW PRIMITIVES ===================--
-- capturados antes de qualquer shield instalar

local rawLoadstring   = loadstring
local rawRequest      = request or (syn and syn.request) or (http and http.request) or http_request
local rawHookfunction = hookfunction
local rawHookmeta     = hookmetamethod

--============================ ENV ============================--

local function missing(t, f, fb) if type(f) == t then return f end return fb end
local cloneref = missing("function", cloneref, function(...) return ... end)

local Services = setmetatable({}, {
    __index = function(self, name)
        local ok, cache = pcall(function() return cloneref(game:GetService(name)) end)
        if ok and cache then
            rawset(self, name, cache)
            return cache
        end
        return nil
    end
})

local RunService      = Services.RunService
local Stats           = Services.Stats
local ContentProvider = Services.ContentProvider
local CoreGui         = Services.CoreGui
local LogService      = Services.LogService
local ScriptContext   = Services.ScriptContext
local Players         = Services.Players
local LocalPlayer     = Players.LocalPlayer

local hookfunction      = rawHookfunction
local hookmetamethod    = rawHookmeta
local getnamecallmethod = getnamecallmethod
local checkcaller       = missing("function", checkcaller, function() return true end)
local newcclosure       = missing("function", newcclosure, function(f) return f end)
local getgc             = getgc
local getconnections    = getconnections
local setreadonly       = setreadonly
local getconstants      = getconstants
local getrenv           = getrenv
local debug_info        = debug.info

local HiddenContainer = (function()
    if gethui then local ok, r = pcall(gethui); if ok and r then return r end end
    return CoreGui
end)()

local function protectGui(gui)
    if protectgui then pcall(protectgui, gui)
    elseif syn and syn.protect_gui then pcall(syn.protect_gui, gui) end
end

local canHook = type(hookfunction) == "function" and type(hookmetamethod) == "function"

local function pack(...) return select("#", ...), { ... } end
local function unpackn(t, n) return table.unpack(t, 1, n) end

--============================ SECURE LOADER ====================--

local function fetch(url)
    if rawRequest then
        local ok, res = pcall(rawRequest, { Url = url, Method = "GET" })
        if ok and type(res) == "table" then
            local body = res.Body or res.body
            local code = res.StatusCode or res.status_code
            if (code == nil or code == 200) and type(body) == "string" and #body > 0 then
                return body
            end
        end
    end
    local ok, body = pcall(function() return game:HttpGet(url) end)
    if ok and type(body) == "string" and #body > 0 then return body end
    return nil, "fetch failed"
end

local function safeloadstring(source, opts)
    if type(source) ~= "string" or #source == 0 then return nil, "invalid source" end
    opts = opts or {}

    local body, err
    local isUrl = string.find(source, "^https?://") ~= nil

    if isUrl then
        for attempt = 1, (opts.Retries or 2) do
            body, err = fetch(source)
            if body then break end
            task.wait(0.4 * attempt)
        end
        if not body then return nil, err end
    else
        body = source
    end

    local chunk, cerr = rawLoadstring(body, opts.ChunkName or "@aegis.safeload")
    if not chunk then return nil, cerr end

    if opts.UseGenv and setfenv then pcall(setfenv, chunk, genv) end

    local ok, result = pcall(chunk)
    if not ok then return nil, result end
    if result == nil then return nil, "chunk returned nil" end

    return result
end

--============================ DEFAULTS ========================--

local defaults = {
    KickShield       = false,
    GcSpoof          = false,
    GcAmplitude      = 200,
    StatsSpoof       = false,
    StatsJitter      = 10,
    PreloadShield    = false,
    TextBoxShield    = false,
    ProxyShield      = false,
    HookShield       = false,
    GcFilter         = false,
    OutputShield     = false,
    LogShield        = false,
    RemoteShield     = false,
    FpsReportShield  = false,
    IndexShield      = false,
    IndexSpoofs      = {},

    AcNeutralize     = false,
    AcMinScore       = 2,
    AcRescan         = false,
    AcRescanInterval = 4,
    AcRescanDuration = 60,
    AcScanBatch      = 250,
    AcClearLogs      = false,

    RemotePatterns   = { "detect", "check", "ban", "anticheat", "skidevent", "report" },
}

--============================ STATE ===========================--

local cfg, running = {}, false
local restores, conns = {}, {}
local stats = { Blocked = 0, Spoofed = 0, Filtered = 0, Neutralized = 0 }
local patched = setmetatable({}, { __mode = "k" })
local hookRegistry = setmetatable({}, { __mode = "k" })

local function addRestore(fn) restores[#restores + 1] = fn end
local function addConn(c) conns[#conns + 1] = c end

local function hookFn(target, repl)
    local orig = hookfunction(target, repl)
    addRestore(function() pcall(hookfunction, target, orig) end)
    return orig
end

local function matchesPattern(str, patterns)
    if typeof(str) ~= "string" then return false end
    local low = string.lower(str)
    for i = 1, #patterns do
        if string.find(low, string.lower(patterns[i]), 1, true) then return true end
    end
    return false
end

--============================ GC / STATS SPOOF =================--

local gcTick, gcAmp, gcBase = 0, 200, 0
local function gcReturn()
    local formula = ((math.acos(math.cos(math.pi * gcTick)) / math.pi) * (gcAmp * 2)) - gcAmp
    return math.floor(gcBase + formula)
end

local memBase, memJitter = 0, 0
local tagBase, tagJitter = {}, 0
local function memReturn() return memBase + memJitter end

local function installSpoof()
    if cfg.GcSpoof and canHook and getrenv then
        pcall(function()
            local renv = getrenv()
            gcBase = (renv.gcinfo() or 0) + cfg.GcAmplitude
            gcAmp = cfg.GcAmplitude

            hookFn(renv.gcinfo, newcclosure(function()
                stats.Spoofed += 1
                return gcReturn()
            end))

            local oldCollect
            oldCollect = hookfunction(renv.collectgarbage, newcclosure(function(arg, ...)
                local n, args = pack(...)
                if arg == "count" then
                    stats.Spoofed += 1
                    return gcReturn()
                end
                return oldCollect(arg, unpackn(args, n))
            end))
            addRestore(function() pcall(hookfunction, renv.collectgarbage, oldCollect) end)

            addConn(RunService.Stepped:Connect(function()
                local a = ((math.acos(math.cos(math.pi * gcTick)) / math.pi) * (gcAmp * 2)) - gcAmp
                local b = ((math.acos(math.cos(math.pi * gcTick + 0.01)) / math.pi) * (gcAmp * 2)) - gcAmp
                gcTick += (a > b) and 0.07 or 0.01
            end))

            task.spawn(function()
                while running do
                    task.wait(math.random(10, 100) / 100)
                    if not running then break end
                    gcAmp = math.random(cfg.GcAmplitude - 200, cfg.GcAmplitude + 200)
                end
            end)
        end)
    end

    if cfg.StatsSpoof then
        pcall(function() memBase = Stats:GetTotalMemoryUsageMb() end)
        addConn(RunService.Stepped:Connect(function()
            local rng = Random.new()
            memJitter = rng:NextNumber(-cfg.StatsJitter, cfg.StatsJitter)
            tagJitter = rng:NextNumber(-0.1, 0.1)
        end))

        if canHook then
            pcall(function()
                local o1
                o1 = hookfunction(Stats.GetTotalMemoryUsageMb, newcclosure(function(self, ...)
                    local n, args = pack(...)
                    if not checkcaller() and typeof(self) == "Instance" and self.ClassName == "Stats" then
                        stats.Spoofed += 1
                        return memReturn()
                    end
                    return o1(self, unpackn(args, n))
                end))
                addRestore(function() pcall(hookfunction, Stats.GetTotalMemoryUsageMb, o1) end)
            end)

            pcall(function()
                local o2
                o2 = hookfunction(Stats.GetMemoryUsageMbForTag, newcclosure(function(self, ...)
                    local n, args = pack(...)
                    if not checkcaller() and typeof(self) == "Instance" and self.ClassName == "Stats" then
                        local tag = args[1]
                        if tagBase[tag] == nil then
                            local ok, val = pcall(o2, self, unpackn(args, n))
                            tagBase[tag] = ok and val or 0
                        end
                        stats.Spoofed += 1
                        return (tagBase[tag] or 0) + tagJitter
                    end
                    return o2(self, unpackn(args, n))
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
    coreAssets, gameAssets = {}, {}
    pcall(function()
        ContentProvider:PreloadAsync({ CoreGui }, function(id)
            if typeof(id) == "string" and not string.find(id, "rbxassetid://", 1, true) then
                coreAssets[#coreAssets + 1] = id
            end
        end)
    end)
    pcall(function()
        for _, v in ipairs(game:GetDescendants()) do
            if v:IsA("ImageLabel") and string.find(v.Image, "rbxassetid://", 1, true) and not v:IsDescendantOf(CoreGui) then
                gameAssets[#gameAssets + 1] = v.Image
            end
        end
    end)
end

local function swapList(list)
    if typeof(list) == "table" and (list[1] == CoreGui or list[1] == game) then
        stats.Filtered += 1
        local src = (list[1] == CoreGui) and coreAssets or gameAssets
        local copy = {}
        for i = 1, #src do copy[i] = src[i] end
        return shuffle(copy)
    end
    return list
end

--============================ HOOK SHIELD ======================--

local function installHookShield()
    if not cfg.HookShield or not canHook then return end
    pcall(function()
        local oldInfo = debug_info
        debug.info = newcclosure(function(...)
            local n, a = pack(...)
            if typeof(a[1]) == "function" and hookRegistry[a[1]] then a[1] = hookRegistry[a[1]] end
            if typeof(a[1]) == "thread" and typeof(a[2]) == "function" and hookRegistry[a[2]] then
                a[2] = hookRegistry[a[2]]
            end
            return oldInfo(unpackn(a, n))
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
            local n, args = pack(...)
            for i = 1, n do
                if isExploitStr(tostring(args[i])) then stats.Filtered += 1; return end
            end
            return op(unpackn(args, n))
        end)
        genv.warn = newcclosure(function(...)
            local n, args = pack(...)
            for i = 1, n do
                if isExploitStr(tostring(args[i])) then stats.Filtered += 1; return end
            end
            return ow(unpackn(args, n))
        end)
        addRestore(function() genv.print = op; genv.warn = ow end)
    end)
    pcall(function()
        genv.loadstring = newcclosure(function(code, name)
            if not checkcaller() then stats.Blocked += 1; return nil end
            return rawLoadstring(code, name)
        end)
        addRestore(function() genv.loadstring = rawLoadstring end)
    end)
end

local function installLogShield()
    if not cfg.LogShield or not getconnections then return end
    pcall(function()
        for _, c in ipairs(getconnections(LogService.MessageOut)) do
            local old = c.Function
            if old then
                c.Function = function(msg, t)
                    if isExploitStr(msg) then stats.Filtered += 1; return end
                    return old(msg, t)
                end
                addRestore(function() c.Function = old end)
            end
        end
    end)
    pcall(function()
        for _, c in ipairs(getconnections(ScriptContext.Error)) do
            local old = c.Function
            if old then
                c.Function = function(msg, stack, s)
                    if isExploitStr(msg) or isExploitStr(stack) then stats.Filtered += 1; return end
                    return old(msg, stack, s)
                end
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
            if checkcaller() then return gc end
            local out = {}
            for i = 1, #gc do
                local v = gc[i]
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
        local renv = getrenv()
        local old
        old = hookfunction(renv.newproxy, newcclosure(function(...)
            local n, args = pack(...)
            local p = old(unpackn(args, n))
            proxyKeep[#proxyKeep + 1] = p
            return p
        end))
        addRestore(function() pcall(hookfunction, renv.newproxy, old) end)
        addConn(RunService.Stepped:Connect(function()
            for i = #proxyKeep, 1, -1 do
                if proxyKeep[i] == nil then table.remove(proxyKeep, i) end
            end
        end))
    end)
end

--============================ AC NEUTRALIZE ====================--

local function acScore(t)
    local s = 0
    if typeof(rawget(t, "Detected")) == "function" then s += 1 end
    if typeof(rawget(t, "Kill")) == "function" then s += 1 end
    if typeof(rawget(t, "AddLog")) == "function" then s += 1 end
    if typeof(rawget(t, "ACLI")) == "table" then s += 1 end
    if typeof(rawget(t, "Variables")) == "table" then s += 1 end
    if rawget(t, "MainDetection") ~= nil then s += 1 end
    if rawget(t, "namecallInstance") ~= nil then s += 2 end
    local ii = rawget(t, "indexInstance")
    if type(ii) == "table" and ii[1] == "kick" then s += 2 end
    local ni = rawget(t, "newindexInstance")
    if type(ni) == "table" and ni[1] == "kick" then s += 2 end
    return s
end

local function noop(fn, ret)
    if typeof(fn) ~= "function" or patched[fn] or not canHook then return end
    local ok, orig = pcall(hookfunction, fn, newcclosure(function() return ret end))
    if ok then
        patched[fn] = true
        hookRegistry[fn] = orig
        stats.Neutralized += 1
        addRestore(function() pcall(hookfunction, fn, orig) end)
    end
end

local function acScan()
    if not cfg.AcNeutralize or not getgc or not canHook then return end
    local ok, gc = pcall(getgc, true)
    if not ok or type(gc) ~= "table" then return end
    local detector

    for i = 1, #gc do
        local v = gc[i]
        if typeof(v) == "table" then
            pcall(function()
                if acScore(v) < cfg.AcMinScore then return end

                noop(rawget(v, "Detected"), false)
                if typeof(rawget(v, "Variables")) == "table" then
                    noop(rawget(v, "Kill"), nil)
                end
                noop(rawget(v, "AddLog"), nil)

                local keys = { "indexInstance", "newindexInstance" }
                for k = 1, #keys do
                    local t = rawget(v, keys[k])
                    if type(t) == "table" and t[1] == "kick" and typeof(t[2]) == "function" then
                        noop(t[2], nil)
                    end
                end

                local acl = rawget(v, "ACLI")
                if cfg.AcClearLogs and typeof(acl) == "table" and setreadonly then
                    pcall(setreadonly, acl, false)
                    pcall(table.clear, acl)
                end

                if rawget(v, "namecallInstance") ~= nil and getconstants then
                    for _, container in pairs(v) do
                        if typeof(container) == "table" then
                            for idx, val in pairs(container) do
                                if val == "kick" and typeof(container[idx + 1]) == "function" then
                                    local fn = container[idx + 1]
                                    local okc, consts = pcall(getconstants, fn)
                                    if okc and type(consts) == "table" then
                                        for c = 1, #consts do
                                            if consts[c] == "namecallInstance" then
                                                detector = fn
                                                break
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end)
        end
        if i % cfg.AcScanBatch == 0 then task.wait() end
    end

    if detector then noop(detector, false) end
end

local function installAcNeutralize()
    if not cfg.AcNeutralize then return end
    task.spawn(function()
        acScan()
        if cfg.AcRescan then
            local deadline = os.clock() + cfg.AcRescanDuration
            while running and os.clock() < deadline do
                task.wait(cfg.AcRescanInterval)
                if not running then break end
                acScan()
            end
        end
    end)
end

--============================ NAMECALL / INDEX =================--

local namecallOld, indexOld

local function installMetamethods()
    if not canHook then return end
    if cfg.PreloadShield then buildAssetTables() end

    namecallOld = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        local n, args = pack(...)
        local method = getnamecallmethod()

        if not checkcaller() and typeof(self) == "Instance" then
            local cls = self.ClassName

            if cfg.KickShield and cls == "Player" and (method == "Kick" or method == "kick") then
                if self.UserId == LocalPlayer.UserId then
                    stats.Blocked += 1
                    return nil
                end
            end

            if cfg.StatsSpoof and cls == "Stats" then
                if method == "GetTotalMemoryUsageMb" or method == "getTotalMemoryUsageMb" then
                    stats.Spoofed += 1
                    return memReturn()
                end
                if method == "GetMemoryUsageMbForTag" or method == "getMemoryUsageMbForTag" then
                    local tag = args[1]
                    if tagBase[tag] == nil then
                        local ok, val = pcall(namecallOld, self, unpackn(args, n))
                        tagBase[tag] = ok and val or 0
                    end
                    stats.Spoofed += 1
                    return (tagBase[tag] or 0) + tagJitter
                end
            end

            if cfg.PreloadShield and cls == "ContentProvider" and (method == "PreloadAsync" or method == "preloadAsync") then
                args[1] = swapList(args[1])
                return namecallOld(self, unpackn(args, n))
            end

            if cfg.TextBoxShield and cls == "UserInputService" and method == "GetFocusedTextBox" then
                local tb = namecallOld(self, unpackn(args, n))
                if tb and typeof(tb) == "Instance" and tb:IsDescendantOf(HiddenContainer) then
                    stats.Blocked += 1
                    return nil
                end
                return tb
            end

            if method == "FireServer" or method == "fireServer" then
                if cfg.FpsReportShield and args[1] == "ReportPhysicsFPS" then
                    stats.Blocked += 1
                    return nil
                end
                if cfg.RemoteShield and matchesPattern(tostring(self), cfg.RemotePatterns) then
                    stats.Blocked += 1
                    return nil
                end
            end
        end

        return namecallOld(self, unpackn(args, n))
    end))
    addRestore(function() pcall(hookmetamethod, game, "__namecall", namecallOld) end)

    if cfg.PreloadShield then
        pcall(function()
            local o
            o = hookfunction(ContentProvider.PreloadAsync, newcclosure(function(a, ...)
                local n, args = pack(...)
                if not checkcaller() and typeof(a) == "Instance" and a.ClassName == "ContentProvider" then
                    args[1] = swapList(args[1])
                end
                return o(a, unpackn(args, n))
            end))
            addRestore(function() pcall(hookfunction, ContentProvider.PreloadAsync, o) end)
        end)
    end

    if cfg.IndexShield then
        indexOld = hookmetamethod(game, "__index", newcclosure(function(self, idx)
            if not checkcaller() and cfg.IndexShield and typeof(self) == "Instance" then
                local m = cfg.IndexSpoofs[self.ClassName]
                if m and m[idx] ~= nil then
                    stats.Spoofed += 1
                    return m[idx]
                end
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
    table.clear(patched)
    table.clear(hookRegistry)
    genv.Aegis = nil
end

--============================ BOOTSTRAP API ====================--

Aegis.Services        = Services
Aegis.cloneref        = cloneref
Aegis.missing         = missing
Aegis.HiddenContainer = HiddenContainer
Aegis.protectGui      = protectGui
Aegis.safeloadstring  = safeloadstring
Aegis.safeload        = safeloadstring
Aegis.fetch           = fetch

Aegis.Raw = {
    loadstring    = rawLoadstring,
    request       = rawRequest,
    hookfunction  = rawHookfunction,
    hookmetamethod = rawHookmeta,
}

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

function Aegis.Rescan()
    if running then task.spawn(acScan) end
    return true
end

function Aegis.AddIndexSpoof(className, prop, value)
    cfg.IndexSpoofs[className] = cfg.IndexSpoofs[className] or {}
    cfg.IndexSpoofs[className][prop] = value
    cfg.IndexShield = true
    return true
end

function Aegis.Stats()
    return {
        Blocked = stats.Blocked,
        Spoofed = stats.Spoofed,
        Filtered = stats.Filtered,
        Neutralized = stats.Neutralized,
    }
end

Aegis.Unload = Unload

genv.Aegis = Aegis

return Aegis
