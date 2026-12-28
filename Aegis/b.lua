-- Aegis | exploit security / anti-detection library + secure bootstrap
-- v1.5.2 — fix: reload/safeloadstring, RAW persistente, swapList + ícones no boot,
--           resolve() aplicando defaults, Unload sem guard restaurando genv

local Aegis = { Version = "1.5.2" }

local genv = (getgenv and getgenv()) or shared
if genv.Aegis and genv.Aegis.Unload then pcall(genv.Aegis.Unload) end

--============================ RAW PRIMITIVES ===================--
-- Guardados UMA vez em genv.__AegisRaw. Nunca recapturar depois de um reload,
-- senão o 2º load pega os wrappers do OutputShield/HookShield.

local RAW = type(genv.__AegisRaw) == "table" and genv.__AegisRaw or {}
genv.__AegisRaw = RAW

local function keepRaw(key, value)
  if RAW[key] == nil and value ~= nil then RAW[key] = value end
  return RAW[key]
end

local rawLoadstring   = keepRaw("loadstring", loadstring)
local rawRequest      = keepRaw("request", request or (syn and syn.request) or (http and http.request) or http_request)
local rawHookfunction = keepRaw("hookfunction", hookfunction)
local rawHookmeta     = keepRaw("hookmetamethod", hookmetamethod)
local rawGetgc        = keepRaw("getgc", getgc)
local rawGetsenv      = keepRaw("getsenv", getsenv)
local rawGetrenv      = keepRaw("getrenv", getrenv)
local rawGetrawmeta   = keepRaw("getrawmetatable", getrawmetatable)
local rawSetrawmeta   = keepRaw("setrawmetatable", setrawmetatable)
local rawSetreadonly  = keepRaw("setreadonly", setreadonly)
local rawGetconstants = keepRaw("getconstants", getconstants)
local rawGetconns     = keepRaw("getconnections", getconnections)
local rawGetnamecall  = keepRaw("getnamecallmethod", getnamecallmethod)
local rawCheckcaller  = keepRaw("checkcaller", checkcaller)
local rawNewcclosure  = keepRaw("newcclosure", newcclosure)
local rawCloneref     = keepRaw("cloneref", cloneref)
local rawPrint        = keepRaw("print", print)
local rawWarn         = keepRaw("warn", warn)
local rawDebuginfo    = keepRaw("debuginfo", debug and debug.info)

--============================ ENV ============================--

local function missing(t, f, fb) if type(f) == t then return f end return fb end
local cloneref = missing("function", rawCloneref, function(...) return ... end)

local hookfunction      = rawHookfunction
local hookmetamethod    = rawHookmeta
local getnamecallmethod = rawGetnamecall
local checkcaller       = missing("function", rawCheckcaller, function() return true end)
local newcclosure       = missing("function", rawNewcclosure, function(f) return f end)
local getgc             = rawGetgc
local getconnections    = rawGetconns
local setreadonly       = rawSetreadonly
local getconstants      = rawGetconstants
local getrenv           = rawGetrenv
local getsenv           = rawGetsenv
local getrawmetatable   = rawGetrawmeta
local setrawmetatable   = rawSetrawmeta
local debug_info        = rawDebuginfo

local Services = setmetatable({}, {
  __index = function(self, name)
    local ok, cache = pcall(function() return cloneref(game:GetService(name)) end)
    if ok and cache then rawset(self, name, cache); return cache end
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
local HttpService     = Services.HttpService
local LocalPlayer     = Players.LocalPlayer

local HiddenContainer = (function()
  if gethui then local ok, r = pcall(gethui); if ok and r then return r end end
  return CoreGui
end)()

local function protectGui(gui)
  if protectgui then pcall(protectgui, gui)
  elseif syn and syn.protect_gui then pcall(syn.protect_gui, gui) end
end

local canHook = type(hookfunction) == "function" and type(hookmetamethod) == "function"
local rng = Random.new()

local function pack(...) return select("#", ...), { ... } end
local function unpackn(t, n) return table.unpack(t, 1, n) end

--============================ SECURE LOADER ====================--

local function coerceBody(body)
  if type(body) == "string" then return body end
  if typeof(body) == "Instance" then
    if body:IsA("StringValue") then return body.Value end
    for _, prop in ipairs({ "Value", "Text", "Body" }) do
      local ok, v = pcall(function() return body[prop] end)
      if ok and type(v) == "string" and #v > 0 then return v end
    end
  end
  return nil
end

local function fetch(url)
  if rawRequest then
    local ok, res = pcall(rawRequest, { Url = url, Method = "GET" })
    if ok and type(res) == "table" then
      local body = coerceBody(res.Body or res.body)
      local code = res.StatusCode or res.status_code
      if (code == nil or code == 200) and body and #body > 0 then
        return body
      end
    end
  end
  local ok, body = pcall(function() return game:HttpGet(url) end)
  if ok then
    local coerced = coerceBody(body)
    if coerced and #coerced > 0 then return coerced end
  end
  return nil, "fetch failed"
end

local function hashBody(body)
  if type(body) ~= "string" then return nil end
  if crypt and crypt.sha256 then
    local ok, h = pcall(crypt.sha256, body)
    if ok and type(h) == "string" then return h end
  end
  if hash and type(hash) == "function" then
    local ok, h = pcall(hash, body)
    if ok and type(h) == "string" then return h end
  end
  if syn and syn.crypt and syn.crypt.sha256 then
    local ok, h = pcall(syn.crypt.sha256, body)
    if ok and type(h) == "string" then return h end
  end
  return nil
end

local function fetchVerified(url, expectedSha256)
  local body, err = fetch(url)
  if not body then return nil, err end
  if expectedSha256 then
    local h = hashBody(body)
    if not h then return nil, "hash unavailable in executor" end
    if string.lower(h) ~= string.lower(expectedSha256) then
      return nil, "hash mismatch"
    end
  end
  return body
end

local loadSeq = 0

local function safeloadstring(source, opts)
  if type(source) ~= "string" or #source == 0 then return nil, "invalid source" end
  opts = type(opts) == "table" and opts or {}

  local body, err
  if string.find(source, "^https?://") ~= nil then
    local retries = opts.Retries or 2
    for attempt = 1, retries do
      body, err = fetchVerified(source, opts.Sha256)
      if body then break end
      if attempt < retries then pcall(task.wait, 0.4 * attempt) end
    end
    if not body then return nil, err or "fetch failed" end
  else
    body = source
  end

  loadSeq += 1
  local chunk, cerr = rawLoadstring(body, opts.ChunkName or ("@aegis.safeload_" .. loadSeq))
  if not chunk then return nil, "compile: " .. tostring(cerr) end
  if opts.UseGenv and setfenv then pcall(setfenv, chunk, genv) end

  local n, r = pack(pcall(chunk))
  if not r[1] then return nil, r[2] end      -- erro real do chunk
  if n == 1 then return true end             -- chunk sem return = sucesso
  return table.unpack(r, 2, n)               -- preserva todos os retornos
end

--============================ SCHEMA ===========================--

local defaults = {
  KickShield       = true,
  GcSpoof          = true,
  GcAmplitude      = 200,
  StatsSpoof       = true,
  StatsJitter      = 10,
  PreloadShield    = true,
  TextBoxShield    = true,
  ProxyShield      = true,
  HookShield       = true,
  GcFilter         = true,
  OutputShield     = true,
  LogShield        = true,
  RemoteShield     = true,
  FpsReportShield  = true,
  IndexShield      = false,
  IndexSpoofs      = {},

  AcNeutralize     = false,
  AcMinScore       = 2,
  AcRescan         = true,
  AcRescanInterval = 4,
  AcRescanDuration = 60,
  AcScanBatch      = 250,
  AcClearLogs      = false,

  RemotePatterns   = { "detect", "check", "ban", "anticheat", "skidevent", "report" },
}

local auxParent = {
  GcAmplitude      = "GcSpoof",
  StatsJitter      = "StatsSpoof",
  RemotePatterns   = "RemoteShield",
  IndexSpoofs      = "IndexShield",
  AcMinScore       = "AcNeutralize",
  AcRescan         = "AcNeutralize",
  AcRescanInterval = "AcNeutralize",
  AcRescanDuration = "AcNeutralize",
  AcScanBatch      = "AcNeutralize",
  AcClearLogs      = "AcNeutralize",
}

local function copyTable(t)
  local r = {}
  for k, v in pairs(t) do
    r[k] = type(v) == "table" and copyTable(v) or v
  end
  return r
end

local function cloneValue(v)
  if type(v) == "table" then return copyTable(v) end
  return v
end

local function typeMatches(val, def)
  local td, tv = type(def), type(val)
  if td == "boolean" and tv ~= "boolean" then return false end
  if td == "number" and tv ~= "number" then return false end
  if td == "string" and tv ~= "string" then return false end
  if td == "table" and tv ~= "table" then return false end
  return true
end

local function resolve(user)
  local out = {}
  for key, def in pairs(defaults) do
    local uv = user[key]
    if type(def) == "boolean" then
      out[key] = (uv == nil) and def or (uv == true)
    elseif uv ~= nil and typeMatches(uv, def) then
      out[key] = cloneValue(uv)
    else
      out[key] = cloneValue(def)
    end
  end
  for key, parent in pairs(auxParent) do
    if out[parent] ~= true then
      out[key] = cloneValue(defaults[key])
    end
  end
  return out
end

--============================ STATE ===========================--

local cfg, running = {}, false
local restores, conns = {}, {}
local installed = {}
local stats = { Blocked = 0, Spoofed = 0, Filtered = 0, Neutralized = 0, Probes = 0 }
local patched = setmetatable({}, { __mode = "k" })
local hookRegistry = setmetatable({}, { __mode = "k" })
local namecallOld, indexOld, indexPlayerOld

local function addRestore(fn) restores[#restores + 1] = fn end
local function addConn(c) conns[#conns + 1] = c end

local function hookFn(target, repl)
  local orig = hookfunction(target, repl)
  addRestore(function() pcall(rawHookfunction, target, orig) end)
  return orig
end

local function matchesPattern(str, patterns)
  if typeof(str) ~= "string" or not patterns then return false end
  local low = string.lower(str)
  for i = 1, #patterns do
    if string.find(low, string.lower(patterns[i]), 1, true) then return true end
  end
  return false
end

--============================ GC / STATS SPOOF =================--

local gcTick, gcAmp, gcBase, gcReal = 0, 200, 0, 0
local function gcReturn()
  local formula = ((math.acos(math.cos(math.pi * gcTick)) / math.pi) * (gcAmp * 2)) - gcAmp
  return math.floor(gcBase + formula)
end

local memBase, memJitter = 0, 0
local tagBase, tagJitter = {}, 0
local function memReturn() return memBase + memJitter end

local function installSpoof()
  if installed.Spoof then return end
  installed.Spoof = true

  if cfg.GcSpoof and canHook and getrenv then
    pcall(function()
      local renv = getrenv()
      local realGcinfo = renv.gcinfo
      gcReal = realGcinfo() or 0
      gcBase = gcReal + (cfg.GcAmplitude or 200)
      gcAmp = cfg.GcAmplitude or 200

      hookFn(renv.gcinfo, newcclosure(function()
        stats.Spoofed += 1
        return gcReturn()
      end))

      local oldCollect
      oldCollect = rawHookfunction(renv.collectgarbage, newcclosure(function(arg, ...)
        if arg == "count" then
          stats.Spoofed += 1
          return gcReturn()
        end
        return oldCollect(arg, ...)
      end))
      addRestore(function() pcall(rawHookfunction, renv.collectgarbage, oldCollect) end)

      addConn(RunService.Heartbeat:Connect(function()
        local real = realGcinfo() or 0
        if real > gcReal then gcReal = real end
        gcBase = gcReal + (cfg.GcAmplitude or 200)
      end))

      addConn(RunService.Stepped:Connect(function()
        local a = ((math.acos(math.cos(math.pi * gcTick)) / math.pi) * (gcAmp * 2)) - gcAmp
        local b = ((math.acos(math.cos(math.pi * gcTick + 0.01)) / math.pi) * (gcAmp * 2)) - gcAmp
        gcTick += (a > b) and 0.07 or 0.01
      end))
    end)
  end

  if cfg.StatsSpoof then
    pcall(function() memBase = Stats:GetTotalMemoryUsageMb() end)
    addConn(RunService.Stepped:Connect(function()
      local j = cfg.StatsJitter or 10
      memJitter = rng:NextNumber(-j, j)
      tagJitter = rng:NextNumber(-0.1, 0.1)
    end))

    if canHook then
      pcall(function()
        local o1
        o1 = rawHookfunction(Stats.GetTotalMemoryUsageMb, newcclosure(function(self, ...)
          if not checkcaller() and typeof(self) == "Instance" and self.ClassName == "Stats" then
            stats.Spoofed += 1
            return memReturn()
          end
          return o1(self, ...)
        end))
        addRestore(function() pcall(rawHookfunction, Stats.GetTotalMemoryUsageMb, o1) end)
      end)

      pcall(function()
        local o2
        o2 = rawHookfunction(Stats.GetMemoryUsageMbForTag, newcclosure(function(self, ...)
          if not checkcaller() and typeof(self) == "Instance" and self.ClassName == "Stats" then
            local tag = select(1, ...)
            if tagBase[tag] == nil then
              local ok, val = pcall(o2, self, ...)
              tagBase[tag] = ok and val or 0
            end
            stats.Spoofed += 1
            return (tagBase[tag] or 0) + tagJitter
          end
          return o2(self, ...)
        end))
        addRestore(function() pcall(rawHookfunction, Stats.GetMemoryUsageMbForTag, o2) end)
      end)
    end
  end
end

--============================ PRELOAD SHIELD ===================--

local coreAssets, gameAssets = {}, {}
local buildingAssets = false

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
  if buildingAssets then return end
  buildingAssets = true
  coreAssets, gameAssets = {}, {}
  pcall(function()
    ContentProvider:PreloadAsync({ CoreGui }, function(id)
      if typeof(id) == "string" and string.find(id, "rbxassetid://", 1, true) then
        coreAssets[#coreAssets + 1] = id
      end
    end)
  end)
  pcall(function()
    for _, v in ipairs(game:GetDescendants()) do
      if (v:IsA("ImageLabel") or v:IsA("ImageButton") or v:IsA("Decal") or v:IsA("Texture"))
        and string.find(v.Image or v.Texture or "", "rbxassetid://", 1, true)
        and not v:IsDescendantOf(CoreGui) then
        gameAssets[#gameAssets + 1] = (v:IsA("ImageLabel") or v:IsA("ImageButton")) and v.Image or v.Texture
      end
    end
  end)
  buildingAssets = false
end

local function swapList(list)
  if typeof(list) == "table" and (list[1] == CoreGui or list[1] == game) then
    buildAssetTables()                      -- monta na hora, não usa snapshot do boot
    local src = (list[1] == CoreGui) and coreAssets or gameAssets
    if #src == 0 then src = (#gameAssets > 0) and gameAssets or coreAssets end
    if #src == 0 then return list end       -- nunca devolve lista vazia
    local copy = {}
    for i = 1, #src do copy[i] = src[i] end
    stats.Filtered += 1
    return shuffle(copy)
  end
  return list
end

--============================ HOOK SHIELD ======================--

local function installHookShield()
  if not cfg.HookShield or not canHook or installed.HookShield then return end
  installed.HookShield = true
  pcall(function()
    local oldInfo = RAW.debuginfo or debug.info
    debug.info = newcclosure(function(...)
      local n, a = pack(...)
      if typeof(a[1]) == "function" and hookRegistry[a[1]] then a[1] = hookRegistry[a[1]] end
      if typeof(a[1]) == "thread" and typeof(a[2]) == "function" and hookRegistry[a[2]] then
        a[2] = hookRegistry[a[2]]
      end
      return oldInfo(unpackn(a, n))
    end)
    addRestore(function() debug.info = RAW.debuginfo or oldInfo end)

    local oldHF = RAW.hookfunction
    genv.hookfunction = newcclosure(function(target, repl)
      local orig = oldHF(target, repl)
      hookRegistry[repl] = hookRegistry[target] or orig
      return orig
    end)
    addRestore(function() genv.hookfunction = RAW.hookfunction end)

    local oldHM = RAW.hookmetamethod
    genv.hookmetamethod = newcclosure(function(obj, method, repl)
      local orig = oldHM(obj, method, repl)
      hookRegistry[repl] = hookRegistry[orig] or orig
      return orig
    end)
    addRestore(function() genv.hookmetamethod = RAW.hookmetamethod end)

    if RAW.getsenv then
      genv.getsenv = newcclosure(function(...)
        local env = RAW.getsenv(...)
        if type(env) == "table" and env.__namecall == namecallOld then
          env.__namecall = newcclosure(function(...) return nil end)
        end
        return env
      end)
      addRestore(function() genv.getsenv = RAW.getsenv end)
    end

    if RAW.getrawmetatable then
      genv.getrawmetatable = newcclosure(function(obj)
        local mt = RAW.getrawmetatable(obj)
        if obj == game and type(mt) == "table" and mt.__namecall == namecallOld then
          local proxy = {}
          for k, v in pairs(mt) do proxy[k] = v end
          proxy.__namecall = newcclosure(function(...) return nil end)
          return proxy
        end
        return mt
      end)
      addRestore(function() genv.getrawmetatable = RAW.getrawmetatable end)
    end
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
  if not cfg.OutputShield or installed.OutputShield then return end
  installed.OutputShield = true
  pcall(function()
    local op, ow = RAW.print, RAW.warn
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
    addRestore(function() genv.print = RAW.print; genv.warn = RAW.warn end)
  end)
  pcall(function()
    genv.loadstring = newcclosure(function(code, name)
      if not checkcaller() then stats.Blocked += 1; return nil end
      return rawLoadstring(code, name)
    end)
    addRestore(function() genv.loadstring = RAW.loadstring end)
  end)
end

local function installLogShield()
  if not cfg.LogShield or not getconnections or installed.LogShield then return end
  installed.LogShield = true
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
  if not cfg.GcFilter or not rawGetgc or installed.GcFilter then return end
  installed.GcFilter = true
  pcall(function()
    genv.getgc = newcclosure(function(includeTables)
      local gc = rawGetgc(includeTables)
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
    addRestore(function() genv.getgc = RAW.getgc end)
  end)
end

--============================ PROXY SHIELD =====================--

local proxyKeep = {}
local function installProxyShield()
  if not cfg.ProxyShield or not canHook or not getrenv or installed.ProxyShield then return end
  installed.ProxyShield = true
  pcall(function()
    local renv = getrenv()
    local old
    old = rawHookfunction(renv.newproxy, newcclosure(function(...)
      local p = old(...)
      proxyKeep[#proxyKeep + 1] = p
      return p
    end))
    addRestore(function() pcall(rawHookfunction, renv.newproxy, old) end)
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
  for k, v in pairs(t) do
    if typeof(v) == "function" then
      local ok, info = pcall(debug_info, v, "s")
      if ok and type(info) == "string" then
        if string.find(info, "Detect", 1, true) or string.find(info, "Kick", 1, true) then
          s += 1
        end
      end
    end
  end
  local mt = getmetatable(t)
  if type(mt) == "table" and rawget(mt, "__index") then s += 1 end
  return s
end

local function noop(fn, ret)
  if typeof(fn) ~= "function" or patched[fn] or not canHook then return end
  local ok, orig = pcall(rawHookfunction, fn, newcclosure(function() return ret end))
  if ok then
    patched[fn] = true
    hookRegistry[fn] = orig
    stats.Neutralized += 1
    addRestore(function() pcall(rawHookfunction, fn, orig) end)
  end
end

local function acScan()
  if not cfg.AcNeutralize or not rawGetgc or not canHook then return end
  local ok, gc = pcall(rawGetgc, true)
  if not ok or type(gc) ~= "table" then return end
  local detector
  local minScore = cfg.AcMinScore or 2
  local batch = cfg.AcScanBatch or 250

  for i = 1, #gc do
    local v = gc[i]
    if typeof(v) == "table" then
      pcall(function()
        if acScore(v) < minScore then return end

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
    if i % batch == 0 then task.wait() end
  end

  if detector then noop(detector, false) end
end

local function installAcNeutralize()
  if not cfg.AcNeutralize or installed.AcNeutralize then return end
  installed.AcNeutralize = true
  task.spawn(function()
    acScan()
    if cfg.AcRescan then
      local deadline = os.clock() + (cfg.AcRescanDuration or 60)
      while running and os.clock() < deadline do
        task.wait(cfg.AcRescanInterval or 4)
        if not running then break end
        acScan()
      end
    end
  end)
end

--============================ NAMECALL / INDEX =================--

local function needsNamecall()
  return cfg.KickShield or cfg.StatsSpoof or cfg.PreloadShield
    or cfg.TextBoxShield or cfg.RemoteShield or cfg.FpsReportShield
end

local function installPreloadHook()
  if not cfg.PreloadShield or installed.PreloadHook then return end
  installed.PreloadHook = true
  pcall(function()
    local o
    o = rawHookfunction(ContentProvider.PreloadAsync, newcclosure(function(a, ...)
      if not checkcaller() and typeof(a) == "Instance" and a.ClassName == "ContentProvider" then
        local n, args = pack(...)
        args[1] = swapList(args[1])
        return o(a, unpackn(args, n))
      end
      return o(a, ...)
    end))
    addRestore(function() pcall(rawHookfunction, ContentProvider.PreloadAsync, o) end)
  end)
end

local function installIndexShield()
  if not cfg.IndexShield or not canHook or installed.IndexShield then return end
  installed.IndexShield = true
  pcall(function()
    indexOld = hookmetamethod(game, "__index", newcclosure(function(self, idx)
      if not checkcaller() and cfg.IndexSpoofs then
        local cls = indexOld(self, "ClassName")
        local m = cls and cfg.IndexSpoofs[cls]
        if m and m[idx] ~= nil then
          stats.Spoofed += 1
          return m[idx]
        end
      end
      return indexOld(self, idx)
    end))
    addRestore(function() pcall(rawHookmeta, game, "__index", indexOld) end)
  end)
end

local function installMetamethods()
  if not canHook then return end
  if installed.Metamethods then return end
  installed.Metamethods = true

  if needsNamecall() then
    namecallOld = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
      local method = getnamecallmethod()

      if method == "HttpGet" or method == "HttpGetAsync" then
        local res = namecallOld(self, ...)
        if typeof(res) == "Instance" then
          if res:IsA("StringValue") then
            return res.Value
          end
          for _, prop in ipairs({ "Value", "Text", "Body" }) do
            local ok, v = pcall(function() return res[prop] end)
            if ok and type(v) == "string" then
              return v
            end
          end
          return ""
        end
        return res
      end

      if not checkcaller() and typeof(self) == "Instance" then
        stats.Probes += 1

        local function getClass()
          if indexPlayerOld then
            local ok, cls = pcall(indexPlayerOld, self, "ClassName")
            if ok and type(cls) == "string" then return cls end
          end
          local ok2, cls2 = pcall(function() return self.ClassName end)
          if ok2 and type(cls2) == "string" then return cls2 end
          return ""
        end

        if cfg.KickShield and (method == "Kick" or method == "kick") then
          if self == LocalPlayer then
            stats.Blocked += 1
            return nil
          end
        end

        if cfg.StatsSpoof and getClass() == "Stats" then
          if method == "GetTotalMemoryUsageMb" or method == "getTotalMemoryUsageMb" then
            stats.Spoofed += 1
            return memReturn()
          end
          if method == "GetMemoryUsageMbForTag" or method == "getMemoryUsageMbForTag" then
            local tag = select(1, ...)
            if tagBase[tag] == nil then
              local ok, val = pcall(namecallOld, self, ...)
              tagBase[tag] = ok and val or 0
            end
            stats.Spoofed += 1
            return (tagBase[tag] or 0) + tagJitter
          end
        end

        if cfg.PreloadShield and (method == "PreloadAsync" or method == "preloadAsync") then
          if getClass() == "ContentProvider" then
            local n, args = pack(...)
            args[1] = swapList(args[1])
            return namecallOld(self, unpackn(args, n))
          end
        end

        if cfg.TextBoxShield and method == "GetFocusedTextBox" then
          if getClass() == "UserInputService" then
            local tb = namecallOld(self)
            if tb and typeof(tb) == "Instance" and tb:IsDescendantOf(HiddenContainer) then
              stats.Blocked += 1
              return nil
            end
            return tb
          end
        end

        if method == "FireServer" or method == "fireServer" then
          local first = select(1, ...)
          if cfg.FpsReportShield and first == "ReportPhysicsFPS" then
            stats.Blocked += 1
            return nil
          end
          if cfg.RemoteShield and matchesPattern(tostring(self), cfg.RemotePatterns) then
            stats.Blocked += 1
            return nil
          end
        end
      end

      return namecallOld(self, ...)
    end))
    addRestore(function() pcall(rawHookmeta, game, "__namecall", namecallOld) end)
  end

  installPreloadHook()

  if cfg.KickShield and getrawmetatable then
    pcall(function()
      local mt = getrawmetatable(game)
      if type(mt) == "table" then
        local oldIdx = mt.__index
        if type(oldIdx) == "function" then
          indexPlayerOld = oldIdx
          if setreadonly then pcall(setreadonly, mt, false) end
          mt.__index = newcclosure(function(self, idx)
            if (idx == "Kick" or idx == "kick") and not checkcaller() and self == LocalPlayer then
              stats.Blocked += 1
              return function() end
            end
            return oldIdx(self, idx)
          end)
          if setreadonly then pcall(setreadonly, mt, true) end
          addRestore(function()
            if setreadonly then pcall(setreadonly, mt, false) end
            mt.__index = oldIdx
            if setreadonly then pcall(setreadonly, mt, true) end
          end)
        end
      end
    end)
  end

  installIndexShield()
end

--============================ LIFECYCLE ========================--

local function start()
  running = true
  installHookShield()
  installSpoof()
  installOutputShield()
  installLogShield()
  installGcFilter()
  installProxyShield()
  installMetamethods()
  installAcNeutralize()
  genv.Aegis = Aegis
  genv.AegisSettings = cfg
end

local function restoreGenv()
  if RAW.loadstring ~= nil then genv.loadstring = RAW.loadstring end
  if RAW.print ~= nil then genv.print = RAW.print end
  if RAW.warn ~= nil then genv.warn = RAW.warn end
  if RAW.getgc ~= nil then genv.getgc = RAW.getgc end
  if RAW.getsenv ~= nil then genv.getsenv = RAW.getsenv end
  if RAW.getrawmetatable ~= nil then genv.getrawmetatable = RAW.getrawmetatable end
  if RAW.hookfunction ~= nil then genv.hookfunction = RAW.hookfunction end
  if RAW.hookmetamethod ~= nil then genv.hookmetamethod = RAW.hookmetamethod end
end

local function Unload()
  running = false
  for i = #conns, 1, -1 do pcall(function() conns[i]:Disconnect() end) end
  conns = {}
  for i = #restores, 1, -1 do pcall(restores[i]) end
  restores = {}
  table.clear(proxyKeep)
  table.clear(patched)
  table.clear(hookRegistry)
  table.clear(installed)
  namecallOld, indexOld, indexPlayerOld = nil, nil, nil
  restoreGenv()
  genv.Aegis, genv.AegisSettings = nil, nil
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
Aegis.fetchVerified   = fetchVerified
Aegis.hashBody        = hashBody

Aegis.Raw = {
  loadstring     = rawLoadstring,
  request        = rawRequest,
  hookfunction   = rawHookfunction,
  hookmetamethod = rawHookmeta,
  getgc          = rawGetgc,
  getsenv        = rawGetsenv,
  getrenv        = rawGetrenv,
  getrawmetatable = rawGetrawmeta,
  print          = rawPrint,
  warn           = rawWarn,
}

--============================ API ==============================--

function Aegis.CreateSettings(user)
  if running or genv.Aegis == Aegis or next(installed) ~= nil then Unload() end
  if type(user) ~= "table" then user = {} end
  cfg = resolve(user)
  start()
  return Aegis
end

function Aegis.Set(key, value)
  if defaults[key] == nil then return false end
  if not typeMatches(value, defaults[key]) then return false end
  local was = cfg[key]
  cfg[key] = value
  if running and was ~= value then
    if key == "AcNeutralize" and value then
      installed.AcNeutralize = nil
      installAcNeutralize()
    elseif key == "IndexShield" and value then
      installed.IndexShield = nil
      installIndexShield()
    elseif key == "PreloadShield" and value then
      installed.PreloadHook = nil
      installPreloadHook()
    elseif (key == "KickShield" or key == "TextBoxShield" or key == "RemoteShield" or key == "FpsReportShield") and value then
      if not installed.Metamethods then installMetamethods() end
    elseif (key == "GcSpoof" or key == "StatsSpoof") and value then
      installed.Spoof = nil
      installSpoof()
    elseif key == "HookShield" and value then
      installed.HookShield = nil
      installHookShield()
    elseif key == "OutputShield" and value then
      installed.OutputShield = nil
      installOutputShield()
    elseif key == "LogShield" and value then
      installed.LogShield = nil
      installLogShield()
    elseif key == "GcFilter" and value then
      installed.GcFilter = nil
      installGcFilter()
    elseif key == "ProxyShield" and value then
      installed.ProxyShield = nil
      installProxyShield()
    end
  end
  return true
end

function Aegis.Get(key) return cfg[key] end
function Aegis.GetSettings() return copyTable(cfg) end

function Aegis.Rescan()
  if running then task.spawn(acScan) end
  return true
end

function Aegis.AddIndexSpoof(className, prop, value)
  cfg.IndexSpoofs = cfg.IndexSpoofs or {}
  cfg.IndexSpoofs[className] = cfg.IndexSpoofs[className] or {}
  cfg.IndexSpoofs[className][prop] = value
  cfg.IndexShield = true
  if running and not installed.IndexShield then
    installIndexShield()
  end
  return true
end

function Aegis.Stats()
  return {
    Blocked = stats.Blocked,
    Spoofed = stats.Spoofed,
    Filtered = stats.Filtered,
    Neutralized = stats.Neutralized,
    Probes = stats.Probes,
  }
end

Aegis.Unload = Unload

--============================ CONFIG PERSISTENCE ===============--

local ConfigFolder = "Aegis/Configs"

local function hasFS()
  return type(writefile) == "function"
    and type(readfile) == "function"
    and type(makefolder) == "function"
    and type(isfolder) == "function"
end

local function ensureFolder()
  if not isfolder("Aegis") then pcall(makefolder, "Aegis") end
  if not isfolder(ConfigFolder) then pcall(makefolder, ConfigFolder) end
end

local function sanitize(name)
  if type(name) ~= "string" or #name == 0 then return nil end
  return (string.gsub(name, "[^%w_%-]", "_"))
end

local function configPath(name)
  local s = sanitize(name)
  if not s then return nil end
  return ConfigFolder .. "/" .. s .. ".json"
end

function Aegis.SaveSettings(name)
  if not hasFS() then return false, "file functions unavailable" end
  local path = configPath(name)
  if not path then return false, "invalid name" end
  if not running then return false, "no active settings" end
  ensureFolder()
  local ok, json = pcall(function() return HttpService:JSONEncode(cfg) end)
  if not ok or type(json) ~= "string" then return false, "encode failed" end
  local wok, werr = pcall(writefile, path, json)
  if not wok then return false, werr end
  return true
end

function Aegis.LoadSettings(name)
  if not hasFS() then return false, "file functions unavailable" end
  local path = configPath(name)
  if not path then return false, "invalid name" end
  if not isfile(path) then return false, "config not found" end
  local rok, content = pcall(readfile, path)
  if not rok or type(content) ~= "string" then return false, "read failed" end
  local dok, data = pcall(function() return HttpService:JSONDecode(content) end)
  if not dok or type(data) ~= "table" then return false, "decode failed" end
  Aegis.CreateSettings(data)
  return true
end

function Aegis.HasSettings(name)
  if not hasFS() or not isfile then return false end
  local path = configPath(name)
  return path ~= nil and isfile(path)
end

function Aegis.DeleteSettings(name)
  if not hasFS() or not delfile then return false, "file functions unavailable" end
  local path = configPath(name)
  if not path then return false, "invalid name" end
  if not isfile(path) then return false, "config not found" end
  local ok, err = pcall(delfile, path)
  if not ok then return false, err end
  return true
end

function Aegis.ListSettings()
  if not hasFS() or not listfiles then return {} end
  if not isfolder(ConfigFolder) then return {} end
  local ok, files = pcall(listfiles, ConfigFolder)
  if not ok or type(files) ~= "table" then return {} end
  local out = {}
  for _, f in ipairs(files) do
    local n = string.match(f, "([^/\\]+)%.json$")
    if n then out[#out + 1] = n end
  end
  return out
end

function Aegis.ExportSettings()
  if not running then return nil, "no active settings" end
  local ok, json = pcall(function() return HttpService:JSONEncode(cfg) end)
  if not ok then return nil, "encode failed" end
  return json
end

function Aegis.ImportSettings(json)
  if type(json) ~= "string" then return false, "invalid json" end
  local ok, data = pcall(function() return HttpService:JSONDecode(json) end)
  if not ok or type(data) ~= "table" then return false, "decode failed" end
  Aegis.CreateSettings(data)
  return true
end

Aegis.ConfigFolder = ConfigFolder
function Aegis.GetConfigPath(name) return configPath(name) end

genv.Aegis = Aegis
return Aegis
