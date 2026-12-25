-- Vanta | universal performance + session library + status GUI
-- CreateSettings(config) -> Set/Get -> Rescan/Reapply/Restore -> Unload

local Vanta = { Version = "1.1.0" }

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

    ShowGui             = true,
    GuiToggleKey        = Enum.KeyCode.Insert,
    GuiAccent           = Color3.fromRGB(255, 59, 78),
    GuiUpdateHz         = 10,
    GuiOpacity          = 0.98,
    GuiScale            = 1,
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
local Stats       = Service("Stats")
local UIS         = Service("UserInputService")
local CoreGui     = Service("CoreGui")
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
local sessionStart = clock()

local gui, guiConn, guiKeyConn, guiDragConns = nil, nil, nil, {}
local guiRebind, guiLocked = false, false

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
                print(("[Vanta] sweep: %d instancias, %d efeitos"):format(processed, #effects))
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

--============================ STATUS GUI ==========================--

local COL = {
    bg     = Color3.fromRGB(14, 16, 21),
    panel  = Color3.fromRGB(20, 23, 29),
    card   = Color3.fromRGB(24, 27, 34),
    line   = Color3.fromRGB(38, 42, 52),
    text   = Color3.fromRGB(235, 238, 245),
    muted  = Color3.fromRGB(138, 143, 152),
    mem    = Color3.fromRGB(120, 126, 138),
    fps    = Color3.fromRGB(223, 227, 234),
}

local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end

local function corner(o, r) new("UICorner", { CornerRadius = UDim.new(0, r) }, o) end
local function stroke(o, c, t) new("UIStroke", { Color = c, Thickness = t or 1, Transparency = 0.4 }, o) end

local function guiParent()
    if gethui then local ok, r = pcall(gethui); if ok and r then return r end end
    if CoreGui then return CoreGui end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local function protect(g)
    if protectgui then pcall(protectgui, g)
    elseif syn and syn.protect_gui then pcall(syn.protect_gui, g) end
end

local function makeSpark(parent, color, n)
    local holder = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), ClipsDescendants = true }, parent)
    local segs = {}
    for i = 1, n - 1 do
        segs[i] = new("Frame", { BorderSizePixel = 0, BackgroundColor3 = color, AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, ZIndex = 5 }, holder)
        corner(segs[i], 1)
    end
    local buf, obj = {}, {}
    function obj.SetColor(c) for _, s in ipairs(segs) do s.BackgroundColor3 = c end end
    function obj.Push(v)
        buf[#buf + 1] = v
        if #buf > n then table.remove(buf, 1) end
        local W, H = holder.AbsoluteSize.X, holder.AbsoluteSize.Y
        if W < 4 or H < 4 then return end
        local lo, hi = math.huge, -math.huge
        for _, x in ipairs(buf) do lo = math.min(lo, x); hi = math.max(hi, x) end
        if hi - lo < 1e-3 then hi = lo + 1 end
        local pad = (hi - lo) * 0.15; lo -= pad; hi += pad
        for i = 1, n - 1 do
            local a, b = buf[i], buf[i + 1]
            local s = segs[i]
            if a and b then
                local x1 = (i - 1) / (n - 1) * W
                local x2 = i / (n - 1) * W
                local y1 = H - (a - lo) / (hi - lo) * H
                local y2 = H - (b - lo) / (hi - lo) * H
                local dx, dy = x2 - x1, y2 - y1
                local len = math.sqrt(dx * dx + dy * dy)
                s.Size = UDim2.fromOffset(len, 2)
                s.Position = UDim2.fromOffset((x1 + x2) * 0.5, (y1 + y2) * 0.5)
                s.Rotation = math.deg(math.atan2(dy, dx))
                s.Visible = true
            else
                s.Visible = false
            end
        end
    end
    function obj.Clear() table.clear(buf); for _, s in ipairs(segs) do s.Visible = false end end
    return obj
end

local function fmtTime(s)
    s = math.floor(s)
    return string.format("%02d:%02d:%02d", math.floor(s / 3600), math.floor(s / 60) % 60, s % 60)
end

local function buildGui()
    local accent = cfg.GuiAccent
    local screen = new("ScreenGui", {
        Name = "VantaStatus", ResetOnSpawn = false, IgnoreGuiInset = true,
        DisplayOrder = 999, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    protect(screen)
    screen.Parent = guiParent()

    local scale = cfg.GuiScale
    local root = new("Frame", {
        Name = "Root", BackgroundColor3 = COL.bg, BorderSizePixel = 0,
        Position = UDim2.fromOffset(24, 90), Size = UDim2.fromOffset(340 * scale, 252 * scale),
        BackgroundTransparency = 1 - cfg.GuiOpacity, ClipsDescendants = false,
    }, screen)
    corner(root, 10); stroke(root, COL.line, 1)
    local scaleObj = new("UIScale", { Scale = scale }, root)

    local header = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38) }, root)
    new("Frame", { BackgroundColor3 = COL.line, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1) }, header)

    local function tab(x, icon, label, active)
        local b = new("TextButton", { BackgroundTransparency = 1, Text = "", Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(86, 38) }, header)
        new("TextLabel", { BackgroundTransparency = 1, Text = icon, TextColor3 = active and accent or COL.muted, Font = Enum.Font.GothamBold, TextSize = 14, Position = UDim2.fromOffset(10, 0), Size = UDim2.fromOffset(18, 38) }, b)
        local t = new("TextLabel", { BackgroundTransparency = 1, Text = label, TextColor3 = active and COL.text or COL.muted, Font = Enum.Font.GothamMedium, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(30, 0), Size = UDim2.fromOffset(56, 38) }, b)
        local ul = new("Frame", { BackgroundColor3 = accent, BorderSizePixel = 0, Visible = active, Position = UDim2.new(0, 10, 1, -2), Size = UDim2.fromOffset(64, 2) }, b)
        corner(ul, 1)
        return b, t, ul
    end

    local statusTab, statusTxt, statusUl = tab(6, "∿", "Status", true)
    local optionsTab, optionsTxt, optionsUl = tab(96, "≡", "Options", false)

    local function iconBtn(x, glyph, tip)
        local b = new("TextButton", { BackgroundTransparency = 1, Text = glyph, TextColor3 = COL.muted, Font = Enum.Font.GothamBold, TextSize = 14, Position = UDim2.new(1, x, 0, 0), Size = UDim2.fromOffset(30, 38) }, header)
        b.MouseEnter:Connect(function() b.TextColor3 = COL.text end)
        b.MouseLeave:Connect(function() b.TextColor3 = COL.muted end)
        return b
    end
    local pinBtn = iconBtn(-96, "📌")
    local resetBtn = iconBtn(-64, "⟳")
    local closeBtn = iconBtn(-32, "✕")

    -- STATUS PAGE
    local statusPage = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 38), Size = UDim2.new(1, 0, 1, -38) }, root)
    local cards = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 78) }, statusPage)
    new("Frame", { BackgroundColor3 = COL.line, BorderSizePixel = 0, Size = UDim2.new(0, 1, 1, -16), Position = UDim2.new(1 / 3, 0, 0, 8) }, cards)
    new("Frame", { BackgroundColor3 = COL.line, BorderSizePixel = 0, Size = UDim2.new(0, 1, 1, -16), Position = UDim2.new(2 / 3, 0, 0, 8) }, cards)

    local function card(i, label, color)
        local f = new("Frame", { BackgroundTransparency = 1, Position = UDim2.new(i / 3, 0, 0, 0), Size = UDim2.new(1 / 3, 0, 1, 0) }, cards)
        new("TextLabel", { BackgroundTransparency = 1, Text = label, TextColor3 = COL.muted, Font = Enum.Font.Gotham, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -12, 0, 14) }, f)
        local val = new("TextLabel", { BackgroundTransparency = 1, Text = "--", TextColor3 = COL.text, Font = Enum.Font.GothamBold, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(12, 22), Size = UDim2.new(1, -12, 0, 24) }, f)
        local sparkHolder = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 50), Size = UDim2.new(1, -24, 0, 26) }, f)
        return val, makeSpark(sparkHolder, color, 40)
    end
    local cpuVal, cpuSpark = card(0, "CPU", accent)
    local memVal, memSpark = card(1, "Memory", COL.mem)
    local fpsVal, fpsSpark = card(2, "FPS", COL.fps)

    new("Frame", { BackgroundColor3 = COL.line, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 1), Position = UDim2.fromOffset(0, 78) }, statusPage)

    local rows = { "Game", "Username", "Session time", "Explorer rows", "Editor tabs" }
    local rowIcons = { "🎮", "👤", "🕒", "", "" }
    local rowVals = {}
    for i, label in ipairs(rows) do
        local y = 84 + (i - 1) * 32
        local r = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 32) }, statusPage)
        new("TextLabel", { BackgroundTransparency = 1, Text = rowIcons[i], TextColor3 = COL.muted, Font = Enum.Font.Gotham, TextSize = 13, Position = UDim2.fromOffset(12, 0), Size = UDim2.fromOffset(20, 32) }, r)
        new("TextLabel", { BackgroundTransparency = 1, Text = label, TextColor3 = COL.muted, Font = Enum.Font.Gotham, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(36, 0), Size = UDim2.new(0.5, 0, 1, 0) }, r)
        rowVals[label] = new("TextLabel", { BackgroundTransparency = 1, Text = "--", TextColor3 = COL.text, Font = Enum.Font.GothamMedium, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.new(0.5, -14, 1, 0) }, r)
    end

    -- OPTIONS PAGE
    local optionsPage = new("ScrollingFrame", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 38), Size = UDim2.new(1, 0, 1, -38),
        CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 4, ScrollBarImageColor3 = accent, ScrollBarImageTransparency = 0.3,
        BorderSizePixel = 0, Visible = false,
    }, root)
    new("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12) }, optionsPage)
    new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, optionsPage)

    local function sectionLabel(text)
        new("TextLabel", { BackgroundTransparency = 1, Text = text, TextColor3 = COL.muted, Font = Enum.Font.GothamBold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 16) }, optionsPage)
    end

    local function buttonRow(label, getText, onClick)
        local r = new("Frame", { BackgroundColor3 = COL.card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 34) }, optionsPage)
        corner(r, 6); stroke(r, COL.line, 1)
        new("TextLabel", { BackgroundTransparency = 1, Text = label, TextColor3 = COL.muted, Font = Enum.Font.Gotham, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0.5, 0, 1, 0) }, r)
        local b = new("TextButton", { BackgroundColor3 = COL.panel, BorderSizePixel = 0, Text = getText(), TextColor3 = COL.text, Font = Enum.Font.GothamMedium, TextSize = 12, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(110, 24) }, r)
        corner(b, 5)
        b.MouseButton1Click:Connect(function() onClick(b) end)
        return b
    end

    local function toggleRow(label, key)
        local r = new("Frame", { BackgroundColor3 = COL.card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 34) }, optionsPage)
        corner(r, 6); stroke(r, COL.line, 1)
        new("TextLabel", { BackgroundTransparency = 1, Text = label, TextColor3 = COL.muted, Font = Enum.Font.Gotham, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0.6, 0, 1, 0) }, r)
        local pill = new("TextButton", { Text = "", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(40, 20) }, r)
        corner(pill, 10)
        local knob = new("Frame", { BackgroundColor3 = COL.text, BorderSizePixel = 0, Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(2, 2) }, pill)
        corner(knob, 8)
        local function paint()
            local on = cfg[key] == true
            pill.BackgroundColor3 = on and accent or COL.line
            knob.Position = on and UDim2.fromOffset(22, 2) or UDim2.fromOffset(2, 2)
        end
        paint()
        pill.MouseButton1Click:Connect(function()
            Vanta.Set(key, not cfg[key])
            paint()
        end)
        return paint
    end

    local function sliderRow(label, key, min, max, fmt, onLive)
        local r = new("Frame", { BackgroundColor3 = COL.card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 46) }, optionsPage)
        corner(r, 6); stroke(r, COL.line, 1)
        new("TextLabel", { BackgroundTransparency = 1, Text = label, TextColor3 = COL.muted, Font = Enum.Font.Gotham, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(10, 4), Size = UDim2.new(0.6, 0, 0, 18) }, r)
        local val = new("TextLabel", { BackgroundTransparency = 1, Text = "", TextColor3 = COL.text, Font = Enum.Font.GothamMedium, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(0.6, 0, 0, 4), Size = UDim2.new(0.4, -10, 0, 18) }, r)
        local track = new("Frame", { BackgroundColor3 = COL.line, BorderSizePixel = 0, Position = UDim2.fromOffset(10, 30), Size = UDim2.new(1, -20, 0, 6) }, r)
        corner(track, 3)
        local fill = new("Frame", { BackgroundColor3 = accent, BorderSizePixel = 0, Size = UDim2.new(0, 0, 1, 0) }, track)
        corner(fill, 3)
        local knob = new("Frame", { BackgroundColor3 = COL.text, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(12, 12), ZIndex = 3 }, track)
        corner(knob, 6)
        local dragging = false
        local function setFromX(x, finished)
            local w = track.AbsoluteSize.X
            local t = math.clamp((x - track.AbsolutePosition.X) / w, 0, 1)
            local v = min + (max - min) * t
            if key == "GuiUpdateHz" or key == "TargetFPS" or key == "FpsCap" then v = math.floor(v + 0.5) end
            cfg[key] = v
            val.Text = fmt(v)
            fill.Size = UDim2.new(t, 0, 1, 0)
            knob.Position = UDim2.new(t, 0, 0.5, 0)
            if onLive then onLive(v, finished) end
            if finished and key ~= "GuiOpacity" and key ~= "GuiScale" and key ~= "GuiUpdateHz" then
                Vanta.Set(key, v)
            end
        end
        local function refresh()
            local t = (cfg[key] - min) / (max - min)
            val.Text = fmt(cfg[key]); fill.Size = UDim2.new(t, 0, 1, 0); knob.Position = UDim2.new(t, 0, 0.5, 0)
        end
        track.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                dragging = true; setFromX(i.Position.X, false)
            end
        end)
        UIS.InputChanged:Connect(function(i)
            if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
                setFromX(i.Position.X, false)
            end
        end)
        UIS.InputEnded:Connect(function(i)
            if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
                dragging = false; setFromX(i.Position.X, true)
            end
        end)
        refresh()
        return refresh
    end

    sectionLabel("KEYBIND")
    local keyBtn = buttonRow("Toggle key", function() return cfg.GuiToggleKey.Name end, function(b)
        guiRebind = true
        b.Text = "press a key…"
        b.TextColor3 = accent
    end)

    sectionLabel("APPEARANCE")
    local swatchRow = new("Frame", { BackgroundColor3 = COL.card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 34) }, optionsPage)
    corner(swatchRow, 6); stroke(swatchRow, COL.line, 1)
    new("TextLabel", { BackgroundTransparency = 1, Text = "Accent", TextColor3 = COL.muted, Font = Enum.Font.Gotham, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0.4, 0, 1, 0) }, swatchRow)
    local swatches = { Color3.fromRGB(255, 59, 78), Color3.fromRGB(64, 156, 255), Color3.fromRGB(52, 211, 153), Color3.fromRGB(255, 176, 32), Color3.fromRGB(236, 72, 153) }
    local accentRefresh = {}
    for i, c in ipairs(swatches) do
        local s = new("TextButton", { Text = "", BackgroundColor3 = c, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8 - (i - 1) * 24, 0.5, 0), Size = UDim2.fromOffset(18, 18) }, swatchRow)
        corner(s, 5)
        s.MouseButton1Click:Connect(function()
            cfg.GuiAccent = c
            for _, fn in ipairs(accentRefresh) do fn(c) end
        end)
    end

    local opacityRefresh = sliderRow("Opacity", "GuiOpacity", 0.6, 1, function(v) return string.format("%d%%", v * 100) end, function(v)
        root.BackgroundTransparency = 1 - v
    end)
    local scaleRefresh = sliderRow("Scale", "GuiScale", 0.8, 1.4, function(v) return string.format("%.2fx", v) end, function(v)
        scaleObj.Scale = v
    end)
    sliderRow("Update rate", "GuiUpdateHz", 5, 30, function(v) return v .. " Hz" end)

    sectionLabel("PERFORMANCE")
    toggleRow("Remove shadows", "RemoveShadows")
    toggleRow("Disable particles", "DisableParticles")
    toggleRow("Adaptive quality", "AdaptiveQuality")
    toggleRow("Keep awake", "KeepAwake")
    sliderRow("Target FPS", "TargetFPS", 30, 144, function(v) return tostring(v) end)
    sliderRow("FPS cap", "FpsCap", 0, 240, function(v) return v == 0 and "uncapped" or tostring(v) end)

    sectionLabel("ACTIONS")
    buttonRow("Rescan", function() return "run" end, function() Vanta.Rescan() end)
    buttonRow("Reapply", function() return "run" end, function() Vanta.Reapply() end)
    buttonRow("Restore", function() return "run" end, function() Vanta.Restore() end)

    -- accent refresh registry
    table.insert(accentRefresh, function(c)
        statusUl.BackgroundColor3 = c
        cpuSpark.SetColor(c)
        optionsPage.ScrollBarImageColor3 = c
        for _, d in ipairs(root:GetDescendants()) do
            if d:IsA("Frame") and d.BackgroundColor3 == cfg.GuiAccent then d.BackgroundColor3 = c end
        end
    end)

    -- tab switching
    local function setTab(status)
        statusPage.Visible = status
        optionsPage.Visible = not status
        statusUl.Visible = status
        optionsUl.Visible = not status
        statusTxt.TextColor3 = status and COL.text or COL.muted
        optionsTxt.TextColor3 = not status and COL.text or COL.muted
        root.Size = UDim2.fromOffset(340, status and 252 or 340)
    end
    statusTab.MouseButton1Click:Connect(function() setTab(true) end)
    optionsTab.MouseButton1Click:Connect(function() setTab(false) end)

    -- header buttons
    pinBtn.MouseButton1Click:Connect(function()
        guiLocked = not guiLocked
        pinBtn.TextColor3 = guiLocked and accent or COL.muted
    end)
    resetBtn.MouseButton1Click:Connect(function()
        cpuSpark.Clear(); memSpark.Clear(); fpsSpark.Clear()
        sessionStart = clock()
    end)
    closeBtn.MouseButton1Click:Connect(function() screen.Enabled = false end)

    -- drag
    local dragging, dragStart, startPos = false, nil, nil
    header.InputBegan:Connect(function(i)
        if guiLocked then return end
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true; dragStart = i.Position; startPos = root.Position
            i.Changed:Connect(function() if i.UserInputState == Enum.UserInputState.End then dragging = false end end)
        end
    end)
    table.insert(guiDragConns, UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - dragStart
            root.Position = UDim2.fromOffset(startPos.X.Offset + d.X, startPos.Y.Offset + d.Y)
        end
    end))

    -- keybind + rebind
    guiKeyConn = UIS.InputBegan:Connect(function(i, processed)
        if guiRebind then
            if i.UserInputType == Enum.UserInputType.Keyboard and i.KeyCode ~= Enum.KeyCode.Unknown then
                cfg.GuiToggleKey = i.KeyCode
                guiRebind = false
                keyBtn.Text = i.KeyCode.Name
                keyBtn.TextColor3 = COL.text
            end
            return
        end
        if processed then return end
        if i.KeyCode == cfg.GuiToggleKey then
            screen.Enabled = not screen.Enabled
        end
    end)

    -- sampling loop
    local acc, instAcc, instCount = 0, 0, 0
    guiConn = RunService.RenderStepped:Connect(function(dt)
        acc += dt; instAcc += dt
        local interval = 1 / math.max(1, cfg.GuiUpdateHz)
        if acc < interval then return end
        acc = 0

        local fps = 1 / math.max(emaDt, 1e-4)
        local cpu = math.clamp((emaDt / (1 / 60) - 1) * 100, 0, 100)
        local mem = 0
        pcall(function() mem = Stats:GetTotalMemoryUsageMb() end)

        cpuVal.Text = string.format("%.1f%%", cpu)
        memVal.Text = string.format("%dMB", math.floor(mem + 0.5))
        fpsVal.Text = tostring(math.floor(fps + 0.5))
        cpuSpark.Push(cpu); memSpark.Push(mem); fpsSpark.Push(fps)

        if instAcc >= 2 then
            instAcc = 0
            instCount = #Workspace:GetDescendants()
        end
        rowVals["Game"].Text = "Place " .. tostring(game.PlaceId)
        rowVals["Username"].Text = LocalPlayer.Name
        rowVals["Session time"].Text = fmtTime(clock() - sessionStart)
        rowVals["Explorer rows"].Text = tostring(instCount)
        rowVals["Editor tabs"].Text = "1"
    end)

    gui = screen
    return screen
end

local function destroyGui()
    if guiConn then guiConn:Disconnect(); guiConn = nil end
    if guiKeyConn then guiKeyConn:Disconnect(); guiKeyConn = nil end
    for _, c in ipairs(guiDragConns) do c:Disconnect() end
    guiDragConns = {}
    if gui then pcall(function() gui:Destroy() end); gui = nil end
    guiRebind, guiLocked = false, false
end

--============================ LIFECYCLE (start/unload) ============--

local function start()
    budget = cfg.ChunkBudgetMs / 1000
    processed, prevented, pulses, awakePokes = 0, 0, 0, 0
    initialDone, qualityOverride, emaDt = false, nil, 1 / 60
    pending, head = {}, 1
    sessionStart = clock()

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

    if cfg.ShowGui then pcall(buildGui) end

    running = true
    genv.Vanta = Vanta
    genv.Settings = cfg
    Vanta.Settings = cfg

    if cfg.Verbose then
        print(("[Vanta] ativo | keep-awake: %s | gui: %s"):format(awakeMode or "indisponivel", cfg.ShowGui and "on" or "off"))
    end
end

local function Unload()
    if not running then return end
    running = false
    destroyGui()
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

function Vanta.Get(key) return cfg[key] end
function Vanta.Rescan() if running then fill() end end
function Vanta.Reapply() if running then applyGlobals(); reapplyEffects() end end
function Vanta.Restore() if running then restoreAll() end end

function Vanta.ToggleGui()
    if gui then gui.Enabled = not gui.Enabled end
end

function Vanta.SetGuiKey(keyCode)
    if typeof(keyCode) == "EnumItem" and keyCode.EnumType == Enum.KeyCode then
        cfg.GuiToggleKey = keyCode
        return true
    end
    return false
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
