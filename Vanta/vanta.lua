-- Vanta | universal performance + session library
-- CreateSettings(config) -> Set/Get -> Rescan/Reapply/Restore -> Unload

local Vanta = { Version = "1.0.0" }

local genv = (getgenv and getgenv()) or shared
if genv.Vanta and genv.Vanta.Unload then pcall(genv.Vanta.Unload) end
if genv.FPSBooster and genv.FPSBooster.Unload then pcall(genv.FPSBooster.Unload) end
if genv.AntiAfk and genv.AntiAfk.Unload then pcall(genv.AntiAfk.Unload) end

--============================ DEFAULTS ============================--

local defaults = {
    QualityLevel        = 1,
    FpsCap              = 0,
    AdaptiveQuality     = false,
    TargetFPS           = 60,
    QualityFloor        = 1,
    QualityCeiling      = 10,
    MeshDetail          = true,
    SimplifyMaterials   = true,
    MaterialChoice      = "Plastic",
    RemoveTextures      = true,
    RemoveShadows       = true,
    DisablePostEffects  = true,
    RemoveAtmosphere    = true,
    DisableClouds       = true,
    TerrainWater        = true,
    RemoveGrass         = true,
    LightingTechnology  = nil,
    DisableParticles    = true,
    ParticleRateCap     = 0,
    TrailLifetimeCap    = 0,
    DisableLights       = false,
    LightRangeCap       = 0,
    RemoveAccessories   = false,
    RemoveClothing      = false,
    DeferredSignals     = false,
    AntiAfk             = true,
    AfkPulse            = false,
    AfkPulseInterval    = 120,
    MovePulse           = false,
    MovePulseInterval   = 90,
    KeepAwake           = true,
    KeepAwakeInterval   = 50,
    AntiKick            = false,
    AutoApplyNew        = true,
    Watchdog            = true,
    WatchdogInterval    = 5,
    ChunkBudgetMs       = 2,
    Verbose             = false,
}

--============================ SERVICES ============================--

local function Service(name)
    local ok, svc = pcall(game.GetService, game, name)
    if not ok then return nil end
    if cloneref then
        local ok2, ref = pcall(cloneref, svc)
        if ok2 and ref then return ref end
    end
    return svc
end

local Workspace   = Service("Workspace")
local Lighting    = Service("Lighting")
local RunService  = Service("RunService")
local Players     = Service("Players")
local VirtualUser = Service("VirtualUser")
local LocalPlayer = Players.LocalPlayer or Players.PlayerAdded:Wait()
local localUserId = LocalPlayer.UserId

local setHidden   = sethiddenproperty or set_hidden_property
local getHidden   = gethiddenproperty or get_hidden_property
local setFpsCap   = setfpscap
local mouseRel    = mousemoverel
local keyPress    = keypress
local keyRelease  = keyrelease
local hookMeta    = hookmetamethod
local getNamecall = getnamecallmethod
local newCC       = newcclosure
local setIdentity = setthreadidentity or setthreadcontext
local getIdentity = getthreadidentity or getthreadcontext
local clock       = os.clock

local awakeMode = mouseRel and "mouse" or (keyPress and keyRelease and "key") or nil

--============================ STATE ===============================--

local cfg, running = {}, false
local budget = 0.002

local registry     = setmetatable({}, { __mode = "k" })
local stash        = Instance.new("Folder")
local stashOrig    = setmetatable({}, { __mode = "k" })
local effects      = {}
local effectSet    = setmetatable({}, { __mode = "k" })
local settingsOrig = {}

local pending, head = {}, 1
local processed, prevented, pulses, awakePokes = 0, 0, 0, 0
local fpsChanged, initialDone = false, false
local qualityOverride, emaDt = nil, 1 / 60
local lastWatch, lastAdapt, lastPulse, lastMove, lastAwake = 0, 0, 0, 0, 0
local mouseFlip = false
local oldIdentity, namecallOld
local connHeart, connIdled, connAddedW, connAddedL

--============================ HELPERS =============================--

local function record(inst, prop, value)
    local r = registry[inst]
    if not r then r = {}; registry[inst] = r end
    if r[prop] == nil then r[prop] = value end
end

local function recordHidden(inst, prop)
    local r = registry[inst]
    if r and r[prop] ~= nil then return end
    local ok, cur
    if getHidden then ok, cur = pcall(getHidden, inst, prop)
    else ok, cur = pcall(function() return inst[prop] end) end
    if ok then record(inst, prop, cur) end
end

local function trySet(inst, prop, value)
    if setHidden then pcall(setHidden, inst, prop, value)
    else pcall(function() inst[prop] = value end) end
end

local function stashInst(inst)
    if stashOrig[inst] == nil then
        stashOrig[inst] = inst.Parent
        inst.Parent = stash
    end
end

local function trackEffect(inst)
    if not effectSet[inst] then
        effectSet[inst] = true
        effects[#effects + 1] = inst
    end
end

local function saveSetting(obj, prop, value)
    local ok, cur = pcall(function() return obj[prop] end)
    if not ok then return end
    local r = settingsOrig[obj]
    if not r then r = {}; settingsOrig[obj] = r end
    if r[prop] == nil then r[prop] = cur end
    pcall(function() obj[prop] = value end)
end

--============================ HANDLERS ============================--

local PARTICLE_CLASSES = {
    ParticleEmitter = true, Beam = true, Trail = true,
    Fire = true, Smoke = true, Sparkles = true,
}
local POST_CLASSES = {
    BloomEffect = true, BlurEffect = true, ColorCorrectionEffect = true,
    DepthOfFieldEffect = true, SunRaysEffect = true,
}
local LIGHT_CLASSES = { PointLight = true, SpotLight = true, SurfaceLight = true }

local function handleBasePart(inst, cn)
    if cfg.RemoveShadows and inst.CastShadow then
        record(inst, "CastShadow", true)
        inst.CastShadow = false
    end
    if cfg.SimplifyMaterials then
        local mat = Enum.Material[cfg.MaterialChoice] or Enum.Material.Plastic
        if inst.Material ~= mat then
            record(inst, "Material", inst.Material)
            inst.Material = mat
        end
        if inst.Reflectance ~= 0 then
            record(inst, "Reflectance", inst.Reflectance)
            inst.Reflectance = 0
        end
        if inst.MaterialVariant ~= "" then
            record(inst, "MaterialVariant", inst.MaterialVariant)
            inst.MaterialVariant = ""
        end
    end
    if cn == "MeshPart" and cfg.RemoveTextures and inst.TextureID ~= "" then
        record(inst, "TextureID", inst.TextureID)
        inst.TextureID = ""
    end
    if cfg.MeshDetail and (cn == "MeshPart" or cn == "UnionOperation") then
        local r = registry[inst]
        if not (r and r.RenderFidelity ~= nil) then
            recordHidden(inst, "RenderFidelity")
            trySet(inst, "RenderFidelity", Enum.RenderFidelity.Performance)
        end
    end
end

local function handleEffect(inst)
    if inst.Enabled then
        record(inst, "Enabled", true)
        inst.Enabled = false
    end
    trackEffect(inst)
end

local function handleLight(inst)
    if cfg.RemoveShadows and inst.Shadows then
        record(inst, "Shadows", true)
        inst.Shadows = false
    end
    if cfg.DisableLights and inst.Enabled then
        record(inst, "Enabled", true)
        inst.Enabled = false
        trackEffect(inst)
    end
    if cfg.LightRangeCap > 0 and inst.Range > cfg.LightRangeCap then
        record(inst, "Range", inst.Range)
        inst.Range = cfg.LightRangeCap
    end
end

local function process(inst)
    local cn = inst.ClassName
    if cn == "Terrain" then return end
    if inst:IsA("BasePart") then
        handleBasePart(inst, cn)
    elseif PARTICLE_CLASSES[cn] then
        if cfg.DisableParticles then handleEffect(inst) end
        if cn == "ParticleEmitter" and cfg.ParticleRateCap > 0 and inst.Rate > cfg.ParticleRateCap then
            record(inst, "Rate", inst.Rate)
            inst.Rate = cfg.ParticleRateCap
        elseif cn == "Trail" and cfg.TrailLifetimeCap > 0 and inst.Lifetime > cfg.TrailLifetimeCap then
            record(inst, "Lifetime", inst.Lifetime)
            inst.Lifetime = cfg.TrailLifetimeCap
        end
    elseif POST_CLASSES[cn] then
        if cfg.DisablePostEffects then handleEffect(inst) end
    elseif LIGHT_CLASSES[cn] then
        handleLight(inst)
    elseif cn == "Decal" or cn == "Texture" then
        if cfg.RemoveTextures and inst.Texture ~= "" then
            record(inst, "Texture", inst.Texture)
            inst.Texture = ""
        end
    elseif cn == "SpecialMesh" then
        if cfg.RemoveTextures and inst.TextureId ~= "" then
            record(inst, "TextureId", inst.TextureId)
            inst.TextureId = ""
        end
    elseif cn == "Explosion" or cn == "ForceField" then
        if cfg.DisableParticles and inst.Visible then
            record(inst, "Visible", true)
            inst.Visible = false
        end
    elseif cn == "Atmosphere" then
        if cfg.RemoveAtmosphere then stashInst(inst) end
    elseif cn == "Clouds" then
        if cfg.DisableClouds then
            if inst.Cover ~= 0 then record(inst, "Cover", inst.Cover); inst.Cover = 0 end
            if inst.Density ~= 0 then record(inst, "Density", inst.Density); inst.Density = 0 end
        end
    elseif cn == "Accessory" or cn == "WrapLayer" or cn == "WrapTarget" then
        if cfg.RemoveAccessories then stashInst(inst) end
    elseif cn == "Shirt" then
        if cfg.RemoveClothing and inst.ShirtTemplate ~= "" then
            record(inst, "ShirtTemplate", inst.ShirtTemplate)
            inst.ShirtTemplate = ""
        end
    elseif cn == "Pants" then
        if cfg.RemoveClothing and inst.PantsTemplate ~= "" then
            record(inst, "PantsTemplate", inst.PantsTemplate)
            inst.PantsTemplate = ""
        end
    elseif cn == "ShirtGraphic" then
        if cfg.RemoveClothing and inst.Graphic ~= "" then
            record(inst, "Graphic", inst.Graphic)
            inst.Graphic = ""
        end
    end
    processed += 1
end

--============================ GLOBALS =============================--

local function applyGlobals()
    if cfg.RemoveShadows then
        if Lighting.GlobalShadows then
            record(Lighting, "GlobalShadows", true)
            Lighting.GlobalShadows = false
        end
        if Lighting.ShadowSoftness ~= 0 then
            record(Lighting, "ShadowSoftness", Lighting.ShadowSoftness)
            Lighting.ShadowSoftness = 0
        end
        if Lighting.EnvironmentDiffuseScale ~= 0 then
            record(Lighting, "EnvironmentDiffuseScale", Lighting.EnvironmentDiffuseScale)
            Lighting.EnvironmentDiffuseScale = 0
        end
        if Lighting.EnvironmentSpecularScale ~= 0 then
            record(Lighting, "EnvironmentSpecularScale", Lighting.EnvironmentSpecularScale)
            Lighting.EnvironmentSpecularScale = 0
        end
    end

    local terrain = Workspace.Terrain
    if cfg.TerrainWater then
        if terrain.WaterWaveSize ~= 0 then record(terrain, "WaterWaveSize", terrain.WaterWaveSize); terrain.WaterWaveSize = 0 end
        if terrain.WaterWaveSpeed ~= 0 then record(terrain, "WaterWaveSpeed", terrain.WaterWaveSpeed); terrain.WaterWaveSpeed = 0 end
        if terrain.WaterReflectance ~= 0 then record(terrain, "WaterReflectance", terrain.WaterReflectance); terrain.WaterReflectance = 0 end
        if terrain.WaterTransparency ~= 1 then record(terrain, "WaterTransparency", terrain.WaterTransparency); terrain.WaterTransparency = 1 end
    end
    if cfg.RemoveGrass and terrain.Decoration then
        record(terrain, "Decoration", true)
        terrain.Decoration = false
    end

    if cfg.DeferredSignals and Workspace.SignalBehavior ~= Enum.SignalBehavior.Deferred then
        record(Workspace, "SignalBehavior", Workspace.SignalBehavior)
        pcall(function() Workspace.SignalBehavior = Enum.SignalBehavior.Deferred end)
    end

    if cfg.LightingTechnology then
        pcall(function()
            local tech = Enum.Technology[cfg.LightingTechnology]
            if not tech then return end
            local r = registry[Lighting]
            if not (r and r.Technology ~= nil) then
                recordHidden(Lighting, "Technology")
                trySet(Lighting, "Technology", tech)
            end
        end)
    end

    pcall(function()
        local rendering = settings().Rendering
        saveSetting(rendering, "QualityLevel", qualityOverride or cfg.QualityLevel)
        saveSetting(rendering, "EnableFRM", true)
        if cfg.MeshDetail then
            saveSetting(rendering, "MeshPartDetailLevel", Enum.MeshPartDetailLevel.Level04)
        end
    end)

    pcall(function()
        local ugs = UserSettings():GetService("UserGameSettings")
        saveSetting(ugs, "SavedQualityLevel", Enum.SavedQualitySetting.QualityLevel1)
    end)
end

--============================ SESSION =============================--

local function poke()
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new(0, 0))
    end)
end

local function moveTap()
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:SetKeyDown("w")
        task.wait(0.12)
        VirtualUser:SetKeyUp("w")
    end)
end

local function osPoke()
    if awakeMode == "mouse" then
        mouseFlip = not mouseFlip
        pcall(mouseRel, mouseFlip and 1 or -1, 0)
    elseif awakeMode == "key" then
        pcall(keyPress, 0x7E)
        pcall(keyRelease, 0x7E)
    else
        return
    end
    awakePokes += 1
end

local function setupHook()
    if namecallOld then
        pcall(hookMeta, game, "__namecall", namecallOld)
        namecallOld = nil
    end
    if cfg.AntiKick and hookMeta and getNamecall then
        local wrap = newCC or function(f) return f end
        local ok, old = pcall(hookMeta, game, "__namecall", wrap(function(self, ...)
            if getNamecall() == "Kick" and typeof(self) == "Instance"
                and self:IsA("Player") and self.UserId == localUserId then
                return nil
            end
            return namecallOld(self, ...)
        end))
        if ok then namecallOld = old end
    end
end

--============================ SWEEP ===============================--

local function drain()
    local limit = #pending
    if head > limit then return end
    local deadline = clock() + budget
    while head <= limit do
        local inst = pending[head]
        pending[head] = nil
        head += 1
        if inst.Parent ~= nil then process(inst) end
        if head % 256 == 0 and clock() >= deadline then break end
    end
    if head > #pending then
        table.clear(pending)
        head = 1
        if not initialDone then
            initialDone = true
            if cfg.Verbose then
                print(("[Vanta] sweep: %d instâncias, %d efeitos"):format(processed, #effects))
            end
        end
    end
end

local function reapplyEffects()
    local n, i = #effects, 1
    while i <= n do
        local inst = effects[i]
        if inst.Parent == nil then
            effects[i] = effects[n]
            effects[n] = nil
            effectSet[inst] = nil
            n -= 1
        else
            if inst.Enabled then inst.Enabled = false end
            i += 1
        end
    end
end

local function enqueue(inst)
    pending[#pending + 1] = inst
end

local function fill()
    local d = Workspace:GetDescendants()
    for i = 1, #d do pending[#pending + 1] = d[i] end
    d = Lighting:GetDescendants()
    for i = 1, #d do pending[#pending + 1] = d[i] end
end

local function adaptiveStep()
    local fps = 1 / emaDt
    local q = qualityOverride or cfg.QualityLevel
    if fps < cfg.TargetFPS * 0.85 and q > cfg.QualityFloor then
        qualityOverride = q - 1
    elseif fps > cfg.TargetFPS * 1.1 and q < cfg.QualityCeiling then
        qualityOverride = q + 1
    else
        return
    end
    pcall(function()
        saveSetting(settings().Rendering, "QualityLevel", qualityOverride)
    end)
end

--============================ LIFECYCLE ===========================--

local function restoreAll()
    for inst, props in pairs(registry) do
        for prop, val in pairs(props) do
            if prop == "RenderFidelity" or prop == "Technology" then
                trySet(inst, prop, val)
            else
                pcall(function() inst[prop] = val end)
            end
        end
    end
    for inst, parent in pairs(stashOrig) do
        pcall(function() inst.Parent = parent end)
    end
    for obj, props in pairs(settingsOrig) do
        for prop, val in pairs(props) do
            pcall(function() obj[prop] = val end)
        end
    end
    if fpsChanged and setFpsCap then pcall(setFpsCap, 60) end
    fpsChanged = false
    stash:ClearAllChildren()
    table.clear(registry)
    table.clear(stashOrig)
    table.clear(settingsOrig)
    table.clear(effects)
    table.clear(effectSet)
end

local function start()
    budget = cfg.ChunkBudgetMs / 1000
    processed, prevented, pulses, awakePokes = 0, 0, 0, 0
    initialDone, qualityOverride, emaDt = false, nil, 1 / 60
    pending, head = {}, 1

    if setIdentity then
        if getIdentity then local ok, id = pcall(getIdentity); if ok then oldIdentity = id end end
        pcall(setIdentity, 8)
    end

    if setFpsCap then fpsChanged = pcall(setFpsCap, cfg.FpsCap) end

    applyGlobals()
    fill()
    setupHook()

    if cfg.AntiAfk then
        connIdled = LocalPlayer.Idled:Connect(function()
            poke()
            prevented += 1
        end)
    end

    if cfg.AutoApplyNew then
        connAddedW = Workspace.DescendantAdded:Connect(enqueue)
        connAddedL = Lighting.DescendantAdded:Connect(enqueue)
    end

    local now = clock()
    lastWatch, lastAdapt, lastPulse, lastMove, lastAwake = now, now, now, now, now

    connHeart = RunService.Heartbeat:Connect(function(dt)
        emaDt += (dt - emaDt) * 0.05
        local t = clock()
        drain()
        if cfg.Watchdog and t - lastWatch >= cfg.WatchdogInterval then
            lastWatch = t
            applyGlobals()
            reapplyEffects()
        end
        if cfg.AdaptiveQuality and t - lastAdapt >= 2 then
            lastAdapt = t
            adaptiveStep()
        end
        if cfg.AfkPulse and t - lastPulse >= cfg.AfkPulseInterval then
            lastPulse = t
            poke()
            pulses += 1
        end
        if cfg.MovePulse and t - lastMove >= cfg.MovePulseInterval then
            lastMove = t
            moveTap()
            pulses += 1
        end
        if cfg.KeepAwake and awakeMode and t - lastAwake >= cfg.KeepAwakeInterval then
            lastAwake = t
            osPoke()
        end
    end)

    running = true
    genv.Vanta = Vanta
    genv.Settings = cfg
    Vanta.Settings = cfg

    if cfg.Verbose then
        print(("[Vanta] ativo | keep-awake: %s"):format(awakeMode or "indisponivel"))
    end
end

local function Unload()
    if not running then return end
    running = false
    if connHeart then connHeart:Disconnect() end
    if connIdled then connIdled:Disconnect() end
    if connAddedW then connAddedW:Disconnect() end
    if connAddedL then connAddedL:Disconnect() end
    if namecallOld then pcall(hookMeta, game, "__namecall", namecallOld); namecallOld = nil end
    if oldIdentity and setIdentity then pcall(setIdentity, oldIdentity) end
    restoreAll()
    table.clear(pending)
    stash:Destroy()
    genv.Vanta = nil
end

--============================ API ================================--

function Vanta.CreateSettings(user)
    if running then Unload() end
    if type(user) ~= "table" then user = {} end
    for k, v in pairs(defaults) do
        if user[k] == nil then user[k] = v end
    end
    cfg = user
    start()
    return Vanta
end

function Vanta.Set(key, value)
    if defaults[key] == nil then return false end
    cfg[key] = value
    if running then
        if key == "AntiKick" then setupHook() end
        applyGlobals()
        fill()
    end
    return true
end

function Vanta.Get(key)
    return cfg[key]
end

function Vanta.Rescan()
    if running then fill() end
end

function Vanta.Reapply()
    if running then applyGlobals(); reapplyEffects() end
end

function Vanta.Restore()
    if running then restoreAll() end
end

function Vanta.Stats()
    return {
        FPS = math.floor(1 / emaDt + 0.5),
        Quality = qualityOverride or cfg.QualityLevel,
        Processed = processed,
        Effects = #effects,
        Prevented = prevented,
        Pulses = pulses,
        AwakePokes = awakePokes,
        AwakeMode = awakeMode or "indisponivel",
    }
end

Vanta.Unload = Unload

return Vanta
