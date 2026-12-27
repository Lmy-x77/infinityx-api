-- Vanta | universal performance + session library + status GUI rework (lilac / mobile)
-- CreateSettings(config) -> Set/Get -> Rescan/Reapply/Restore -> Unload

local Vanta = { Version = "1.3.0" }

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
    GuiAccent           = Color3.fromRGB(170, 140, 220),
    GuiUpdateHz         = 10,
    GuiOpacity          = 0.98,
    GuiScale            = 1,
    GuiAutoScale        = true,
    GuiMobileButton     = true,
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
local Tween       = Service("TweenService")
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
local isTouch   = UIS.TouchEnabled and not UIS.KeyboardEnabled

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
    bg = Color3.fromRGB(9, 9, 11), panel = Color3.fromRGB(11, 11, 13), group = Color3.fromRGB(14, 14, 17),
    card = Color3.fromRGB(20, 20, 24), cardHover = Color3.fromRGB(30, 30, 36), line = Color3.fromRGB(45, 45, 55),
    text = Color3.fromRGB(235, 235, 255), muted = Color3.fromRGB(145, 142, 165), dark = Color3.fromRGB(5, 5, 8),
    mem = Color3.fromRGB(140, 134, 168), fps = Color3.fromRGB(228, 225, 240),
}
local UI_FONT = Font.fromEnum(Enum.Font.Code)
local UI_BOLD = Font.fromEnum(Enum.Font.GothamBold)

local ICON_FALLBACK = {
    ["activity"] = "∿", ["sliders-horizontal"] = "≡", ["pin"] = "📌",
    ["rotate-ccw"] = "⟳", ["x"] = "✕", ["gamepad-2"] = "🎮", ["user"] = "👤",
    ["clock"] = "🕒", ["sparkles"] = "✦", ["panel-top"] = "▤",
}

local NebulaIcons, iconCache = nil, {}
local function loadIcons()
    if NebulaIcons ~= nil then return NebulaIcons or nil end
    local ok, lib = pcall(function()
        return loadstring(game:HttpGet("https://raw.nebulasoftworks.xyz/nebula-icon-library-loader"))()
    end)
    NebulaIcons = (ok and lib) or false
    return NebulaIcons or nil
end
local function iconId(name)
    if iconCache[name] ~= nil then return iconCache[name] or nil end
    local lib = loadIcons()
    if not lib then iconCache[name] = false; return nil end
    local ok, id = pcall(function() return lib:GetIcon(name, "Lucide") end)
    iconCache[name] = (ok and id) or false
    return iconCache[name] or nil
end

local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then
        o.FontFace = (props.Font == Enum.Font.GothamBold) and UI_BOLD or UI_FONT
    end
    if parent then o.Parent = parent end
    return o
end
local function corner(o, r) new("UICorner", { CornerRadius = UDim.new(0, r) }, o) end
local function stroke(o, c, t, tr)
    return new("UIStroke", { Color = c, Thickness = t or 1, Transparency = tr or 0.4 }, o)
end
local function tween(o, t, props, style)
    local tw = Tween:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quart, Enum.EasingDirection.Out), props)
    tw:Play(); return tw
end
local function setIconColor(o, c)
    if o:IsA("ImageLabel") then o.ImageColor3 = c else o.TextColor3 = c end
end
local function makeIcon(parent, name, size, color, pos, anchor)
    local id = iconId(name)
    if id then
        return new("ImageLabel", { BackgroundTransparency = 1, Image = "rbxassetid://" .. id, ImageColor3 = color, Size = UDim2.fromOffset(size, size), Position = pos, AnchorPoint = anchor or Vector2.zero }, parent)
    end
    return new("TextLabel", { BackgroundTransparency = 1, Text = ICON_FALLBACK[name] or "•", TextColor3 = color, Font = Enum.Font.GothamBold, TextSize = size, Size = UDim2.fromOffset(size, size), Position = pos, AnchorPoint = anchor or Vector2.zero }, parent)
end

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
                s.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), 2)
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
    local repaint = {}
    local function onAccent(fn) repaint[#repaint + 1] = fn end
    local function setAccent(c)
        accent = c
        cfg.GuiAccent = c
        for _, fn in ipairs(repaint) do fn() end
    end
    local function onClick(btn, fn) btn.Activated:Connect(fn) end
    local function setIconT(o, v)
        if o:IsA("ImageLabel") then o.ImageTransparency = v else o.TextTransparency = v end
    end

    local screen = new("ScreenGui", {
        Name = "VantaStatus", ResetOnSpawn = false, IgnoreGuiInset = true,
        DisplayOrder = 999, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    protect(screen)
    screen.Parent = guiParent()

    local ROOT_W, ROOT_H = 560, 360
    local root = new("Frame", {
        Name = "Root", BackgroundColor3 = COL.bg, BackgroundTransparency = 1 - cfg.GuiOpacity, BorderSizePixel = 0,
        Position = UDim2.fromOffset(24, 90), Size = UDim2.fromOffset(ROOT_W, ROOT_H), ClipsDescendants = true,
    }, screen)
    corner(root, 10); stroke(root, COL.line, 1, 0)
    local scaleObj = new("UIScale", { Scale = 1 }, root)

    --// Header
    local header = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48) }, root)
    new("Frame", { BackgroundColor3 = COL.line, BackgroundTransparency = 0.7, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1), ZIndex = 2 }, header)
    local logo = new("Frame", { BackgroundColor3 = accent, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(28, 24), Size = UDim2.fromOffset(26, 26) }, header)
    corner(logo, 7)
    makeIcon(logo, "activity", 14, COL.dark, UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
    onAccent(function() logo.BackgroundColor3 = accent end)
    new("TextLabel", { BackgroundTransparency = 1, Text = "Vanta", TextColor3 = COL.text, Font = Enum.Font.GothamBold, TextSize = 18, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(120, 26) }, header)

    local controls = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(3 * 28 + 2 * 6, 28) }, header)
    new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, controls)
    local function headerButton(order, iconName, hoverColor, restColor)
        local b = new("TextButton", { BackgroundColor3 = hoverColor or COL.cardHover, BackgroundTransparency = 1, Text = "", Size = UDim2.fromOffset(28, 28), LayoutOrder = order }, controls)
        corner(b, 5)
        local ic = makeIcon(b, iconName, 15, COL.muted, UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
        b.MouseEnter:Connect(function()
            tween(b, 0.15, { BackgroundTransparency = 0.85 }); setIconColor(ic, hoverColor or COL.text)
        end)
        b.MouseLeave:Connect(function()
            tween(b, 0.15, { BackgroundTransparency = 1 }); setIconColor(ic, restColor and restColor() or COL.muted)
        end)
        return b, ic
    end
    local pinBtn, pinIc = headerButton(1, "pin", nil, function() return guiLocked and accent or COL.muted end)
    local resetBtn = headerButton(2, "rotate-ccw")
    local closeBtn = headerButton(3, "x", Color3.fromRGB(255, 70, 70))

    --// Sidebar + corpo
    local sidebar = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 48), Size = UDim2.new(0, 56, 1, -48) }, root)
    new("UIListLayout", { Padding = UDim.new(0, 10), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, sidebar)
    new("UIPadding", { PaddingTop = UDim.new(0, 16) }, sidebar)
    new("Frame", { BackgroundColor3 = COL.line, BackgroundTransparency = 0.75, BorderSizePixel = 0, Position = UDim2.fromOffset(56, 48), Size = UDim2.new(0, 1, 1, -48) }, root)
    local body = new("Frame", { BackgroundColor3 = COL.panel, BackgroundTransparency = 1 - cfg.GuiOpacity, BorderSizePixel = 0, Position = UDim2.fromOffset(57, 48), Size = UDim2.new(1, -57, 1, -48), ClipsDescendants = true }, root)
    local function setOpacity(v)
        root.BackgroundTransparency = 1 - v
        body.BackgroundTransparency = 1 - v
    end

    --// Abas
    local tabs, currentPage, current, curTab = {}, nil, nil, nil

    local function selectTab(t)
        for _, o in ipairs(tabs) do
            local active = o == t
            o.Active = active
            o.Page.Visible = active
            tween(o.Btn, 0.15, { BackgroundTransparency = active and 0.92 or 1 })
            tween(o.Ind, 0.15, { BackgroundTransparency = active and 0 or 1, Size = UDim2.fromOffset(3, active and 30 or 0) })
            setIconT(o.Icon, active and 0 or 0.6)
        end
        t.Page.Position = UDim2.fromOffset(0, 8)
        tween(t.Page, 0.3, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Quint)
    end

    local function newTab(name, desc, icon)
        local t = { Active = false, Order = 0 }
        t.Btn = new("TextButton", { BackgroundColor3 = accent, BackgroundTransparency = 1, BorderSizePixel = 0, Text = "", Size = UDim2.new(1, -12, 0, 40), LayoutOrder = #tabs + 1 }, sidebar)
        corner(t.Btn, 6)
        t.Ind = new("Frame", { BackgroundColor3 = accent, BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(3, 0) }, t.Btn)
        corner(t.Ind, 2)
        t.Icon = makeIcon(t.Btn, icon, 20, accent, UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
        setIconT(t.Icon, 0.6)
        onAccent(function()
            t.Btn.BackgroundColor3 = accent; t.Ind.BackgroundColor3 = accent; setIconColor(t.Icon, accent)
        end)
        t.Page = new("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 2, ScrollBarImageColor3 = COL.line, Visible = false }, body)
        new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 14), PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12) }, t.Page)
        new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, t.Page)
        local hdr = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = -1 }, t.Page)
        new("TextLabel", { BackgroundTransparency = 1, Text = name, TextColor3 = COL.text, Font = Enum.Font.GothamBold, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 22) }, hdr)
        new("TextLabel", { BackgroundTransparency = 1, Text = desc, TextColor3 = COL.muted, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 0, 16) }, hdr)
        t.Btn.MouseEnter:Connect(function()
            if t.Active then return end
            tween(t.Btn, 0.15, { BackgroundTransparency = 0.96 }); setIconT(t.Icon, 0.25)
        end)
        t.Btn.MouseLeave:Connect(function()
            if t.Active then return end
            tween(t.Btn, 0.15, { BackgroundTransparency = 1 }); setIconT(t.Icon, 0.6)
        end)
        onClick(t.Btn, function() selectTab(t) end)
        tabs[#tabs + 1] = t
        currentPage, curTab = t.Page, t
        return t
    end

    --// Groupbox colapsável
    local function group(title, icon)
        curTab.Order += 1
        local box = new("Frame", { BackgroundColor3 = COL.group, BorderSizePixel = 0, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), ClipsDescendants = true, LayoutOrder = curTab.Order }, currentPage)
        corner(box, 10); stroke(box, COL.line, 1, 0)
        new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, box)
        local head = new("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 1 }, box)
        local gi = makeIcon(head, icon, 16, accent, UDim2.fromOffset(12, 9))
        onAccent(function() setIconColor(gi, accent) end)
        new("TextLabel", { BackgroundTransparency = 1, Text = title, TextColor3 = COL.text, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -60, 1, 0) }, head)
        local arrow = makeIcon(head, "chevron-down", 13, COL.muted, UDim2.new(1, -12, 0.5, 0), Vector2.new(1, 0.5))
        new("Frame", { BackgroundColor3 = COL.line, BackgroundTransparency = 0.4, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 1), LayoutOrder = 2 }, box)
        local content = new("Frame", { BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 3 }, box)
        new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, content)
        new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 9), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, content)
        local collapsed = false
        onClick(head, function()
            collapsed = not collapsed
            content.Visible = not collapsed
            tween(arrow, 0.18, { Rotation = collapsed and -90 or 0 })
        end)
        current = content
    end

    --// Switch (bolinha com Back)
    local function makeSwitch(parent, pos)
        local pill = new("Frame", { BackgroundColor3 = COL.card, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = pos, Size = UDim2.fromOffset(34, 18) }, parent)
        corner(pill, 9)
        local st = stroke(pill, COL.line, 1, 0)
        local ball = new("Frame", { BackgroundColor3 = COL.text, BorderSizePixel = 0, Size = UDim2.fromOffset(12, 12), Position = UDim2.fromOffset(3, 3) }, pill)
        corner(ball, 6)
        local function paint(on, instant)
            local info = TweenInfo.new(instant and 0 or 0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
            Tween:Create(pill, info, { BackgroundColor3 = on and accent or COL.card }):Play()
            Tween:Create(st, info, { Color = on and accent or COL.line }):Play()
            Tween:Create(ball, instant and info or TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                Position = on and UDim2.fromOffset(19, 3) or UDim2.fromOffset(3, 3),
            }):Play()
        end
        return pill, paint
    end

    --// Elementos
    local function toggle(label, key)
        local r = new("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.new(1, 0, 0, 22) }, current)
        local lbl = new("TextLabel", { BackgroundTransparency = 1, Text = label, TextColor3 = COL.text, TextTransparency = 0.4, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -44, 1, 0) }, r)
        local _, paintSwitch = makeSwitch(r, UDim2.new(1, 0, 0.5, 0))
        local function paint(instant)
            local on = cfg[key] == true
            paintSwitch(on, instant)
            tween(lbl, instant and 0 or 0.16, { TextTransparency = on and 0 or 0.4 })
        end
        paint(true)
        onAccent(function() paint(true) end)
        r.MouseEnter:Connect(function() if cfg[key] ~= true then tween(lbl, 0.12, { TextTransparency = 0.15 }) end end)
        r.MouseLeave:Connect(function() if cfg[key] ~= true then tween(lbl, 0.12, { TextTransparency = 0.4 }) end end)
        onClick(r, function()
            Vanta.Set(key, not cfg[key])
            paint(false)
        end)
    end

    local applyScale
    local function slider(label, key, min, max, fmt, opts)
        opts = opts or {}
        local page = currentPage
        local r = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40) }, current)
        new("TextLabel", { BackgroundTransparency = 1, Text = label, TextColor3 = COL.text, TextTransparency = 0.4, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 18) }, r)
        local bar = new("TextButton", { BackgroundColor3 = COL.card, BorderSizePixel = 0, Text = "", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 18) }, r)
        corner(bar, 5); stroke(bar, COL.line, 1, 0)
        local fill = new("Frame", { BackgroundColor3 = accent, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1) }, bar)
        corner(fill, 5)
        onAccent(function() fill.BackgroundColor3 = accent end)
        local val = new("TextLabel", { BackgroundTransparency = 1, TextColor3 = COL.text, TextSize = 12, Size = UDim2.fromScale(1, 1), ZIndex = 3 }, bar)
        new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Color = COL.dark, Thickness = 1 }, val)

        local function paint(v, instant)
            val.Text = fmt(v)
            tween(fill, instant and 0 or 0.1, { Size = UDim2.fromScale(math.clamp((v - min) / (max - min), 0, 1), 1) }, Enum.EasingStyle.Quad)
        end
        local function setFromX(x, finished)
            local t = math.clamp((x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
            local v = min + (max - min) * t
            if opts.int then v = math.floor(v + 0.5) end
            cfg[key] = v
            paint(v)
            if opts.live then opts.live(v) end
            if finished and not opts.gui then Vanta.Set(key, v) end
        end
        paint(math.clamp(tonumber(cfg[key]) or min, min, max), true)

        local dragging = false
        bar.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                dragging = true; page.ScrollingEnabled = false; setFromX(i.Position.X, false)
            end
        end)
        table.insert(guiDragConns, UIS.InputChanged:Connect(function(i)
            if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
                setFromX(i.Position.X, false)
            end
        end))
        table.insert(guiDragConns, UIS.InputEnded:Connect(function(i)
            if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
                dragging = false; page.ScrollingEnabled = true; setFromX(i.Position.X, true)
            end
        end))
    end

    local function dropdown(label, key, names, opts)
        opts = opts or {}
        local toCfg = opts.toCfg or function(n) return n end
        local fromCfg = opts.fromCfg or function(v) return tostring(v) end
        local r = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), ClipsDescendants = true }, current)
        new("TextLabel", { BackgroundTransparency = 1, Text = label, TextColor3 = COL.text, TextTransparency = 0.4, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -150, 0, 26) }, r)
        local btn = new("TextButton", { BackgroundColor3 = COL.card, BorderSizePixel = 0, Text = "", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 1), Size = UDim2.fromOffset(140, 24) }, r)
        corner(btn, 5)
        local btnStroke = stroke(btn, COL.line, 1, 0)
        local shown = new("TextLabel", { BackgroundTransparency = 1, Text = fromCfg(cfg[key]), TextColor3 = COL.text, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -30, 1, 0) }, btn)
        local chev = makeIcon(btn, "chevron-down", 14, COL.muted, UDim2.new(1, -6, 0.5, 0), Vector2.new(1, 0.5))
        local list = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, #names * 26) }, r)
        new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, list)

        local items, open = {}, false
        local function refresh()
            local sel = fromCfg(cfg[key])
            shown.Text = sel
            for n, o in pairs(items) do
                local on = n == sel
                tween(o.Btn, 0.12, { BackgroundTransparency = on and 0 or 1 })
                tween(o.Lbl, 0.12, { TextColor3 = on and accent or COL.muted })
            end
        end
        local function setOpen(state)
            open = state
            tween(r, 0.22, { Size = UDim2.new(1, 0, 0, open and (30 + #names * 26 + 4) or 26) }, Enum.EasingStyle.Quint)
            tween(chev, 0.2, { Rotation = open and 180 or 0 })
            tween(btnStroke, 0.15, { Color = open and accent or COL.line })
        end
        for i, n in ipairs(names) do
            local ob = new("TextButton", { BackgroundColor3 = COL.card, BackgroundTransparency = 1, BorderSizePixel = 0, Text = "", Size = UDim2.new(1, 0, 0, 24), LayoutOrder = i }, list)
            corner(ob, 5)
            local ol = new("TextLabel", { BackgroundTransparency = 1, Text = n, TextColor3 = COL.muted, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 1, 0) }, ob)
            items[n] = { Btn = ob, Lbl = ol }
            ob.MouseEnter:Connect(function()
                if fromCfg(cfg[key]) ~= n then tween(ol, 0.1, { Position = UDim2.fromOffset(12, 0), TextColor3 = COL.text }) end
            end)
            ob.MouseLeave:Connect(function()
                tween(ol, 0.1, { Position = UDim2.fromOffset(8, 0), TextColor3 = fromCfg(cfg[key]) == n and accent or COL.muted })
            end)
            onClick(ob, function()
                Vanta.Set(key, toCfg(n))
                refresh(); setOpen(false)
            end)
        end
        refresh()
        onAccent(refresh)
        onClick(btn, function() setOpen(not open) end)
    end

    local function buttonRow(list)
        local r = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26) }, current)
        new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalFlex = Enum.UIFlexAlignment.Fill, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, r)
        for i, item in ipairs(list) do
            local b = new("TextButton", { BackgroundColor3 = COL.card, BorderSizePixel = 0, Text = item[1], TextColor3 = COL.text, TextTransparency = 0.4, TextSize = 14, Size = UDim2.fromScale(1, 1), LayoutOrder = i }, r)
            corner(b, 5)
            local st = stroke(b, COL.line, 1, 0)
            local sc = new("UIScale", {}, b)
            b.MouseEnter:Connect(function()
                tween(b, 0.15, { TextTransparency = 0, BackgroundColor3 = COL.cardHover }); tween(st, 0.15, { Color = accent })
            end)
            local function release()
                tween(sc, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
            end
            b.MouseLeave:Connect(function()
                tween(b, 0.15, { TextTransparency = 0.4, BackgroundColor3 = COL.card }); tween(st, 0.15, { Color = COL.line }); release()
            end)
            b.MouseButton1Down:Connect(function() tween(sc, 0.08, { Scale = 0.95 }, Enum.EasingStyle.Quad) end)
            b.MouseButton1Up:Connect(release)
            onClick(b, item[2])
        end
    end

    local keyBtn
    local function keybindRow()
        local r = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26) }, current)
        new("TextLabel", { BackgroundTransparency = 1, Text = "Toggle key", TextColor3 = COL.text, TextTransparency = 0.4, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -150, 1, 0) }, r)
        keyBtn = new("TextButton", { BackgroundColor3 = COL.card, BorderSizePixel = 0, Text = cfg.GuiToggleKey.Name, TextColor3 = COL.text, TextSize = 13, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 1), Size = UDim2.fromOffset(140, 24) }, r)
        corner(keyBtn, 5); stroke(keyBtn, COL.line, 1, 0)
        onClick(keyBtn, function()
            guiRebind = true; keyBtn.Text = "press a key..."; keyBtn.TextColor3 = accent
        end)
    end

    local function swatchRow()
        local r = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24) }, current)
        new("TextLabel", { BackgroundTransparency = 1, Text = "Accent", TextColor3 = COL.text, TextTransparency = 0.4, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(0.3, 0, 1, 0) }, r)
        local list = { Color3.fromRGB(170, 140, 220), Color3.fromRGB(139, 92, 246), Color3.fromRGB(236, 72, 153), Color3.fromRGB(64, 156, 255), Color3.fromRGB(52, 211, 153), Color3.fromRGB(255, 176, 32) }
        local rings = {}
        local function mark() for c, ring in pairs(rings) do ring.Transparency = (accent == c) and 0 or 1 end end
        for i, c in ipairs(list) do
            local s = new("TextButton", { Text = "", BackgroundColor3 = c, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -(i - 1) * 24, 0.5, 0), Size = UDim2.fromOffset(18, 18) }, r)
            corner(s, 6)
            rings[c] = stroke(s, COL.text, 1.5, 1)
            onClick(s, function() setAccent(c); mark() end)
        end
        mark()
    end

    local function infoRow(label, icon)
        local r = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22) }, current)
        makeIcon(r, icon, 15, COL.muted, UDim2.fromOffset(0, 3))
        new("TextLabel", { BackgroundTransparency = 1, Text = label, TextColor3 = COL.text, TextTransparency = 0.4, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(24, 0), Size = UDim2.new(0.5, -24, 1, 0) }, r)
        return new("TextLabel", { BackgroundTransparency = 1, Text = "--", TextColor3 = COL.text, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0.5, 1) }, r)
    end

    --// Aba Status
    local tStatus = newTab("Status", "Live performance and session", "activity")
    group("Live", "gauge")
    local cardsRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 86) }, current)
    new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalFlex = Enum.UIFlexAlignment.Fill, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, cardsRow)
    local function card(label, color)
        local f = new("Frame", { BackgroundColor3 = COL.card, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, cardsRow)
        corner(f, 8); stroke(f, COL.line, 1, 0)
        new("TextLabel", { BackgroundTransparency = 1, Text = label, TextColor3 = COL.muted, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 14) }, f)
        local val = new("TextLabel", { BackgroundTransparency = 1, Text = "--", TextColor3 = COL.text, Font = Enum.Font.GothamBold, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(10, 20), Size = UDim2.new(1, -20, 0, 24) }, f)
        local sh = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 52), Size = UDim2.new(1, -20, 0, 26) }, f)
        return val, makeSpark(sh, color, 40)
    end
    local pingVal, pingSpark = card("Ping", accent)
    local memVal, memSpark = card("Memory", COL.mem)
    local fpsVal, fpsSpark = card("FPS", COL.fps)
    onAccent(function() pingSpark.SetColor(accent) end)

    group("Session", "clock")
    local rowVals = {
        Game = infoRow("Game", "gamepad-2"),
        Username = infoRow("Username", "user"),
        Session = infoRow("Session time", "clock"),
        Effects = infoRow("Effects", "sparkles"),
        Quality = infoRow("Quality", "gauge"),
    }

    --// Aba Performance
    newTab("Performance", "Rendering, world and quality", "zap")
    group("Rendering", "cpu")
    toggle("Remove shadows", "RemoveShadows")
    toggle("Remove textures", "RemoveTextures")
    toggle("Simplify materials", "SimplifyMaterials")
    toggle("Mesh detail", "MeshDetail")
    toggle("Disable post effects", "DisablePostEffects")
    dropdown("Material", "MaterialChoice", { "Plastic", "SmoothPlastic", "Concrete", "Metal", "Wood", "Fabric" })
    dropdown("Lighting", "LightingTechnology", { "Default", "Compatibility", "Voxel", "ShadowMap", "Future" }, {
        toCfg = function(n) return n ~= "Default" and n or false end,
        fromCfg = function(v) return v or "Default" end,
    })
    group("World", "globe")
    toggle("Disable particles", "DisableParticles")
    toggle("Remove atmosphere", "RemoveAtmosphere")
    toggle("Disable clouds", "DisableClouds")
    toggle("Terrain water", "TerrainWater")
    toggle("Remove grass", "RemoveGrass")
    toggle("Disable lights", "DisableLights")
    slider("Light range cap", "LightRangeCap", 0, 100, function(v) return v == 0 and "off" or tostring(v) end, { int = true })
    slider("Particle rate cap", "ParticleRateCap", 0, 50, function(v) return v == 0 and "off" or tostring(v) end, { int = true })
    group("Quality", "gauge")
    slider("Quality level", "QualityLevel", 1, 10, function(v) return tostring(v) end, { int = true })
    toggle("Adaptive quality", "AdaptiveQuality")
    slider("Target FPS", "TargetFPS", 30, 144, function(v) return tostring(v) end, { int = true })
    slider("FPS cap", "FpsCap", 0, 240, function(v) return v == 0 and "uncapped" or tostring(v) end, { int = true })
    group("Actions", "play")
    buttonRow({
        { "Rescan", function() Vanta.Rescan() end },
        { "Reapply", function() Vanta.Reapply() end },
        { "Restore", function() Vanta.Restore() end },
    })

    --// Aba Session
    newTab("Session", "Anti-AFK and keep awake", "shield")
    group("Anti-AFK", "shield")
    toggle("Anti AFK", "AntiAfk")
    toggle("AFK pulse", "AfkPulse")
    toggle("Move pulse", "MovePulse")
    toggle("Keep awake", "KeepAwake")
    slider("Keep awake interval", "KeepAwakeInterval", 10, 120, function(v) return v .. " s" end, { int = true })
    toggle("Anti kick", "AntiKick")
    group("Avatar", "user")
    toggle("Remove accessories", "RemoveAccessories")
    toggle("Remove clothing", "RemoveClothing")

    --// Aba Interface
    newTab("Interface", "Keybind and appearance", "palette")
    group("Keybind", "keyboard")
    keybindRow()
    group("Appearance", "paintbrush")
    swatchRow()
    slider("Opacity", "GuiOpacity", 0.6, 1, function(v) return string.format("%d%%", v * 100) end, { gui = true, live = setOpacity })
    slider("Scale", "GuiScale", 0.6, 1.4, function(v) return string.format("%.2fx", v) end, { gui = true, live = function() applyScale() end })
    slider("Update rate", "GuiUpdateHz", 5, 30, function(v) return v .. " Hz" end, { gui = true, int = true })

    selectTab(tStatus)

    --// Header actions
    onClick(pinBtn, function()
        guiLocked = not guiLocked
        setIconColor(pinIc, guiLocked and accent or COL.muted)
    end)
    onClick(resetBtn, function()
        pingSpark.Clear(); memSpark.Clear(); fpsSpark.Clear(); sessionStart = clock()
    end)
    onClick(closeBtn, function() root.Visible = false end)

    --// Drag (mouse + touch)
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

    --// Keybind + rebind
    guiKeyConn = UIS.InputBegan:Connect(function(i, processed)
        if guiRebind then
            if i.UserInputType == Enum.UserInputType.Keyboard and i.KeyCode ~= Enum.KeyCode.Unknown then
                cfg.GuiToggleKey = i.KeyCode; guiRebind = false
                keyBtn.Text = i.KeyCode.Name; keyBtn.TextColor3 = COL.text
            end
            return
        end
        if processed then return end
        if i.KeyCode == cfg.GuiToggleKey then root.Visible = not root.Visible end
    end)

    --// Botão flutuante (mobile) - arrastar não abre/fecha
    if cfg.GuiMobileButton and isTouch then
        local fab = new("TextButton", { Text = "", BackgroundColor3 = COL.panel, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16), Size = UDim2.fromOffset(48, 48), ZIndex = 50 }, screen)
        corner(fab, 24)
        local fabStroke = stroke(fab, accent, 1.5, 0.2)
        local fabIcon = makeIcon(fab, "activity", 20, accent, UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
        onAccent(function() fabStroke.Color = accent; setIconColor(fabIcon, accent) end)
        local fd, fs, fp, moved = false, nil, nil, false
        fab.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
                fd = true; moved = false; fs = i.Position; fp = fab.Position
                i.Changed:Connect(function()
                    if i.UserInputState == Enum.UserInputState.End then
                        fd = false
                        if not moved then root.Visible = not root.Visible end
                    end
                end)
            end
        end)
        table.insert(guiDragConns, UIS.InputChanged:Connect(function(i)
            if fd and (i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseMovement) then
                local d = i.Position - fs
                if d.Magnitude > 8 then moved = true end
                if moved then fab.Position = UDim2.new(fp.X.Scale, fp.X.Offset + d.X, fp.Y.Scale, fp.Y.Offset + d.Y) end
            end
        end))
    end

    --// Escala / encaixe na tela
    local baseScale = 1
    applyScale = function()
        local cam = Workspace.CurrentCamera
        local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
        baseScale = cfg.GuiScale * (isTouch and 0.85 or 1)
        if cfg.GuiAutoScale then
            baseScale = baseScale * math.clamp(math.min(vp.X * 0.94 / ROOT_W, vp.Y * 0.85 / ROOT_H), 0.5, 1)
        end
        scaleObj.Scale = baseScale
        local x = math.clamp(root.Position.X.Offset, 0, math.max(0, vp.X - ROOT_W * baseScale))
        local y = math.clamp(root.Position.Y.Offset, 0, math.max(0, vp.Y - ROOT_H * baseScale))
        root.Position = UDim2.fromOffset(x, y)
    end
    applyScale()
    scaleObj.Scale = baseScale * 0.9
    tween(scaleObj, 0.35, { Scale = baseScale }, Enum.EasingStyle.Back)
    local cam = Workspace.CurrentCamera
    if cam then
        table.insert(guiDragConns, cam:GetPropertyChangedSignal("ViewportSize"):Connect(function() applyScale() end))
    end

    --// Amostragem
    local acc = 0
    guiConn = RunService.RenderStepped:Connect(function(dt)
        acc += dt
        if acc < 1 / math.max(1, cfg.GuiUpdateHz) then return end
        acc = 0
        if not root.Visible then return end

        local fps = 1 / math.max(emaDt, 1e-4)
        local ping = 0
        pcall(function() ping = LocalPlayer:GetNetworkPing() * 1000 end)
        local mem = 0
        pcall(function() mem = Stats:GetTotalMemoryUsageMb() end)

        pingVal.Text = string.format("%dms", math.floor(ping + 0.5))
        memVal.Text = string.format("%dMB", math.floor(mem + 0.5))
        fpsVal.Text = tostring(math.floor(fps + 0.5))
        pingSpark.Push(ping); memSpark.Push(mem); fpsSpark.Push(fps)

        rowVals.Game.Text = "Place " .. tostring(game.PlaceId)
        rowVals.Username.Text = LocalPlayer.Name
        rowVals.Session.Text = fmtTime(clock() - sessionStart)
        rowVals.Effects.Text = tostring(#effects)
        rowVals.Quality.Text = tostring(qualityOverride or cfg.QualityLevel)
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

--// Chaves que são lidas ao vivo e não precisam de novo sweep
local liveOnly = {
    AfkPulse = true, AfkPulseInterval = true, MovePulse = true, MovePulseInterval = true,
    KeepAwake = true, KeepAwakeInterval = true, AntiKick = true, Watchdog = true,
    WatchdogInterval = true, Verbose = true, TargetFPS = true, QualityFloor = true, QualityCeiling = true,
}

--// Restaura tudo e reaplica com a config atual (desligar uma opção volta ao original)
local function reconcile()
    restoreAll()
    table.clear(pending); head = 1
    if setFpsCap then fpsChanged = pcall(setFpsCap, cfg.FpsCap) end
    applyGlobals()
    fill()
end

function Vanta.Set(key, value)
    if defaults[key] == nil and key ~= "LightingTechnology" then return false end
    cfg[key] = value
    if not running or key:find("^Gui") or key == "ShowGui" then return true end

    if key == "AntiKick" then
        setupHook()
    elseif key == "AntiAfk" then
        if connIdled then connIdled:Disconnect(); connIdled = nil end
        if value then
            connIdled = LocalPlayer.Idled:Connect(function() poke(); prevented += 1 end)
        end
    elseif key == "FpsCap" then
        if setFpsCap then fpsChanged = pcall(setFpsCap, value) end
    elseif key == "QualityLevel" then
        qualityOverride = nil
        applyGlobals()
    elseif liveOnly[key] then
        -- nothing
    else
        if key == "AdaptiveQuality" and not value then qualityOverride = nil end
        reconcile()
    end
    return true
end

function Vanta.Get(key) return cfg[key] end
function Vanta.Rescan() if running then fill() end end
function Vanta.Reapply() if running then applyGlobals(); reapplyEffects() end end
function Vanta.Restore() if running then restoreAll() end end
function Vanta.ToggleGui() if gui then local r = gui:FindFirstChild("Root"); if r then r.Visible = not r.Visible end end end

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
        AwakeMode = awakeMode or "unavailable",
    }
end

Vanta.Unload = Unload
return Vanta
