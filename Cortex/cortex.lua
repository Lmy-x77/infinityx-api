-- Cortex | ESP library
-- Create(name, options) -> Add/Update/SetOptions -> Refresh -> Destroy

local Library = { Version = "BETA - 1.1.0" }

local genv = (getgenv and getgenv()) or shared
if genv.Cortex and genv.Cortex.DestroyAll then pcall(genv.Cortex.DestroyAll, genv.Cortex) end

--============================ ENV ============================--

local function missing(t, f, fallback)
    if type(f) == t then return f end
    return fallback
end

local cloneref = missing("function", cloneref, function(...) return ... end)

local Services = setmetatable({}, {
    __index = function(self, name)
        local ok, cache = pcall(function() return cloneref(game:GetService(name)) end)
        if ok then
            rawset(self, name, cache)
            return cache
        end
        error("Invalid Service: " .. tostring(name))
    end
})

local Players     = Services.Players
local RunService  = Services.RunService
local CoreGui     = Services.CoreGui
local LocalPlayer = Players.LocalPlayer
local Workspace   = Services.Workspace

local DrawingAPI  = missing("table", Drawing, nil)
local canDraw     = DrawingAPI ~= nil and type(DrawingAPI.new) == "function"

local HiddenContainer = (function()
    if gethui then local ok, r = pcall(gethui); if ok and r then return r end end
    return CoreGui
end)()

local function protectGui(gui)
    if protectgui then pcall(protectgui, gui)
    elseif syn and syn.protect_gui then pcall(syn.protect_gui, gui) end
end

--============================ DEFAULTS ========================--

local DEFAULTS = {
    Enabled = true,
    Players = false,
    IncludeLocalPlayer = false,

    Color = Color3.fromRGB(170, 110, 255),
    BoxType = "Corners",
    BoxThickness = 1.5,
    BoxTransparency = 1,

    Tracer = false,
    TracerOrigin = "Bottom",
    TracerThickness = 1.25,
    TracerTransparency = 1,

    Highlight = false,
    FillColor = nil,
    OutlineColor = nil,
    FillTransparency = 0.82,
    OutlineTransparency = 0,
    DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,

    Title = true,
    TitleMode = "Drawing",
    TitleProperty = "DisplayName",
    TitleText = nil,
    TitlePrefix = "",
    TitleSuffix = "",
    TitleColor = Color3.fromRGB(232, 232, 238),
    TitleSize = 13,
    TitleOffset = 5,
    TitleOutline = true,
    TitleRichText = true,
    BillboardOffset = Vector3.new(0, 2.9, 0),

    ShowDistance = false,
    DistanceUnit = "studs",
    MaxDistance = math.huge,

    Skeleton = false,
    SkeletonThickness = 1.25,
    SkeletonTransparency = 1
}

--============================ CONSTANTS =======================--

local BOX_3D_EDGES = {
    {1, 2}, {2, 3}, {3, 4}, {4, 1},
    {5, 6}, {6, 7}, {7, 8}, {8, 5},
    {1, 5}, {2, 6}, {3, 7}, {4, 8}
}

local SKELETON_R15 = {
    {"Head", "UpperTorso"}, {"UpperTorso", "LowerTorso"},
    {"UpperTorso", "LeftUpperArm"}, {"LeftUpperArm", "LeftLowerArm"}, {"LeftLowerArm", "LeftHand"},
    {"UpperTorso", "RightUpperArm"}, {"RightUpperArm", "RightLowerArm"}, {"RightLowerArm", "RightHand"},
    {"LowerTorso", "LeftUpperLeg"}, {"LeftUpperLeg", "LeftLowerLeg"}, {"LeftLowerLeg", "LeftFoot"},
    {"LowerTorso", "RightUpperLeg"}, {"RightUpperLeg", "RightLowerLeg"}, {"RightLowerLeg", "RightFoot"}
}

local SKELETON_R6 = {
    {"Head", "Torso"}, {"Torso", "Left Arm"}, {"Torso", "Right Arm"},
    {"Torso", "Left Leg"}, {"Torso", "Right Leg"}
}

local EMPTY = {}

--============================ UTIL ============================--

local function copyTable(source)
    local result = {}
    for key, value in pairs(source) do result[key] = value end
    return result
end

local function mergeTable(base, update)
    local result = copyTable(base)
    if update then
        for key, value in pairs(update) do result[key] = value end
    end
    return result
end

local function safeSet(object, property, value)
    if not object then return end
    pcall(function() object[property] = value end)
end

--============================ DRAWING =========================--

local function newDrawing(kind)
    if not canDraw then return nil end
    local ok, object = pcall(DrawingAPI.new, kind)
    if ok then return object end
    return nil
end

local function hideDrawing(object)
    if object then object.Visible = false end
end

local function removeDrawing(object)
    if object then pcall(function() object:Remove() end) end
end

local function makeLines(count)
    local lines = table.create(count)
    for index = 1, count do
        local line = newDrawing("Line")
        if line then
            line.Visible = false
            line.Thickness = 1
            line.Transparency = 1
        end
        lines[index] = line
    end
    return lines
end

local function hideLines(lines)
    if not lines then return end
    for index = 1, #lines do
        local line = lines[index]
        if line then line.Visible = false end
    end
end

local function removeLines(lines)
    if not lines then return end
    for index = 1, #lines do removeDrawing(lines[index]) end
end

local function drawLine(line, from, to, color, thickness, transparency)
    if not line or not from or not to then return end
    line.From = from
    line.To = to
    line.Color = color
    line.Thickness = thickness
    line.Transparency = transparency
    line.Visible = true
end

--============================ GEOMETRY ========================--

local function collectParts(target)
    local parts = {}
    if target:IsA("BasePart") then
        parts[1] = target
        return parts
    end
    for _, descendant in ipairs(target:GetDescendants()) do
        if descendant:IsA("BasePart") then
            parts[#parts + 1] = descendant
        end
    end
    return parts
end

local function buildPartMap(target, parts)
    local map = {}
    if target:IsA("BasePart") then map[target.Name] = target end
    for _, part in ipairs(parts) do
        if part.Parent then map[part.Name] = map[part.Name] or part end
    end
    return map
end

local function getRoot(target, parts)
    if target:IsA("BasePart") then return target end
    if target:IsA("Model") then
        if target.PrimaryPart then return target.PrimaryPart end
        local root = target:FindFirstChild("HumanoidRootPart") or target:FindFirstChildWhichIsA("BasePart", true)
        if root and root:IsA("BasePart") then return root end
    end
    for _, part in ipairs(parts) do
        if part.Parent then return part end
    end
    return nil
end

local function getBounds(target, parts)
    if target:IsA("BasePart") then
        return target.CFrame, target.Size
    end
    if target:IsA("Model") then
        local ok, frame, size = pcall(function() return target:GetBoundingBox() end)
        if ok then return frame, size end
    end

    local minX, minY, minZ = math.huge, math.huge, math.huge
    local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
    local found = false

    for _, part in ipairs(parts) do
        if part.Parent then
            local half = part.Size * 0.5
            local cf = part.CFrame
            for x = -1, 1, 2 do
                for y = -1, 1, 2 do
                    for z = -1, 1, 2 do
                        local point = cf:PointToWorldSpace(Vector3.new(half.X * x, half.Y * y, half.Z * z))
                        minX = math.min(minX, point.X); minY = math.min(minY, point.Y); minZ = math.min(minZ, point.Z)
                        maxX = math.max(maxX, point.X); maxY = math.max(maxY, point.Y); maxZ = math.max(maxZ, point.Z)
                        found = true
                    end
                end
            end
        end
    end

    if not found then return nil end
    local size = Vector3.new(math.max(maxX - minX, 0.05), math.max(maxY - minY, 0.05), math.max(maxZ - minZ, 0.05))
    return CFrame.new(Vector3.new((minX + maxX) * 0.5, (minY + maxY) * 0.5, (minZ + maxZ) * 0.5)), size
end

local function getWorldCorners(frame, size, out)
    local half = size * 0.5
    local hx, hy, hz = half.X, half.Y, half.Z
    out[1] = frame:PointToWorldSpace(Vector3.new(-hx, -hy, -hz))
    out[2] = frame:PointToWorldSpace(Vector3.new( hx, -hy, -hz))
    out[3] = frame:PointToWorldSpace(Vector3.new( hx,  hy, -hz))
    out[4] = frame:PointToWorldSpace(Vector3.new(-hx,  hy, -hz))
    out[5] = frame:PointToWorldSpace(Vector3.new(-hx, -hy,  hz))
    out[6] = frame:PointToWorldSpace(Vector3.new( hx, -hy,  hz))
    out[7] = frame:PointToWorldSpace(Vector3.new( hx,  hy,  hz))
    out[8] = frame:PointToWorldSpace(Vector3.new(-hx,  hy,  hz))
    return out
end

local function projectCorners(camera, corners, out)
    local minX, minY = math.huge, math.huge
    local maxX, maxY = -math.huge, -math.huge
    for index = 1, 8 do
        local point = camera:WorldToViewportPoint(corners[index])
        if point.Z <= 0 then return nil end
        out[index] = Vector2.new(point.X, point.Y)
        minX = math.min(minX, point.X); minY = math.min(minY, point.Y)
        maxX = math.max(maxX, point.X); maxY = math.max(maxY, point.Y)
    end
    if maxX - minX < 1 or maxY - minY < 1 then return nil end
    return out, minX, minY, maxX, maxY
end

local function getDistance(targetPosition, origin)
    return (origin - targetPosition).Magnitude
end

local function getFrameOrigin(camera)
    local character = LocalPlayer and LocalPlayer.Character
    local localRoot = character and (character:FindFirstChild("HumanoidRootPart") or character:FindFirstChildWhichIsA("BasePart"))
    if localRoot then return localRoot.Position end
    return camera and camera.CFrame.Position or Vector3.zero
end

--============================ TITLE / HIGHLIGHT ===============--

local function getPlayerForCharacter(character)
    return Players:GetPlayerFromCharacter(character)
end

local function makeTitleText(target, options)
    if options.TitleText ~= nil then return tostring(options.TitleText) end
    local result = target.Name
    local player = getPlayerForCharacter(target)
    if player and options.TitleProperty == "DisplayName" then
        result = player.DisplayName
    elseif player and options.TitleProperty == "Name" then
        result = player.Name
    end
    return tostring(options.TitlePrefix or "") .. result .. tostring(options.TitleSuffix or "")
end

local function createHighlight(adornee, options)
    local ok, highlight = pcall(function()
        local object = Instance.new("Highlight")
        object.Name = "Cortex_ESPHighlight"
        object.Adornee = adornee
        object.DepthMode = options.DepthMode or Enum.HighlightDepthMode.AlwaysOnTop
        object.FillColor = options.FillColor or options.Color
        object.OutlineColor = options.OutlineColor or options.Color
        object.FillTransparency = options.FillTransparency
        object.OutlineTransparency = options.OutlineTransparency
        object.Parent = HiddenContainer
        return object
    end)
    if ok then protectGui(highlight); return highlight end
    return nil
end

local function createBillboard(state, options)
    if state.Billboard and state.Billboard.Parent then return state.Billboard end
    state.Billboard = nil

    local root = getRoot(state.Target, state.Parts)
    if not root then return nil end

    local ok, billboard = pcall(function()
        local gui = Instance.new("BillboardGui")
        gui.Name = "Cortex_ESPTitle"
        gui.Adornee = root
        gui.AlwaysOnTop = true
        gui.ResetOnSpawn = false
        gui.Active = false
        gui.ClipsDescendants = false
        gui.LightInfluence = 0
        gui.Size = UDim2.fromOffset(240, 24)
        gui.MaxDistance = math.huge

        local background = Instance.new("Frame")
        background.Name = "BG"
        background.AnchorPoint = Vector2.new(0.5, 0.5)
        background.Position = UDim2.fromScale(0.5, 0.5)
        background.Size = UDim2.fromOffset(0, 0)
        background.AutomaticSize = Enum.AutomaticSize.XY
        background.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
        background.BackgroundTransparency = 0.22
        background.BorderSizePixel = 0
        background.Parent = gui

        local padding = Instance.new("UIPadding")
        padding.PaddingLeft = UDim.new(0, 7)
        padding.PaddingRight = UDim.new(0, 7)
        padding.PaddingTop = UDim.new(0, 2)
        padding.PaddingBottom = UDim.new(0, 2)
        padding.Parent = background

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 4)
        corner.Parent = background

        local stroke = Instance.new("UIStroke")
        stroke.Name = "Stroke"
        stroke.Thickness = 1
        stroke.Transparency = 0.35
        stroke.Color = options.Color
        stroke.Parent = background

        local label = Instance.new("TextLabel")
        label.Name = "Tag"
        label.BackgroundTransparency = 1
        label.Size = UDim2.fromOffset(0, 13)
        label.AutomaticSize = Enum.AutomaticSize.X
        label.Font = Enum.Font.Code
        label.TextSize = options.TitleSize
        label.RichText = options.TitleRichText ~= false
        label.TextColor3 = options.TitleColor
        label.TextStrokeTransparency = options.TitleOutline and 0 or 1
        label.TextStrokeColor3 = Color3.new(0, 0, 0)
        label.TextXAlignment = Enum.TextXAlignment.Center
        label.TextYAlignment = Enum.TextYAlignment.Center
        label.Parent = background

        gui.Parent = HiddenContainer
        return gui
    end)

    if ok then
        protectGui(billboard)
        state.Billboard = billboard
        return billboard
    end
    return nil
end

local function destroyHighlight(state)
    if state.Highlights then
        for _, highlight in ipairs(state.Highlights) do
            pcall(function() highlight:Destroy() end)
        end
    end
    state.Highlights = nil
end

local function ensureHighlights(state, options)
    if not options.Highlight then
        destroyHighlight(state)
        return
    end
    if state.Highlights then return end

    state.Highlights = {}
    local targets = {}
    if state.Target:IsA("Model") or state.Target:IsA("BasePart") then
        targets[1] = state.Target
    else
        for _, part in ipairs(state.Parts) do
            if part.Parent then targets[#targets + 1] = part end
        end
    end
    for _, adornee in ipairs(targets) do
        local highlight = createHighlight(adornee, options)
        if highlight then state.Highlights[#state.Highlights + 1] = highlight end
    end
end

local function updateHighlights(state, options)
    ensureHighlights(state, options)
    for _, highlight in ipairs(state.Highlights or EMPTY) do
        highlight.Enabled = true
        highlight.FillColor = options.FillColor or options.Color
        highlight.OutlineColor = options.OutlineColor or options.Color
        highlight.FillTransparency = options.FillTransparency
        highlight.OutlineTransparency = options.OutlineTransparency
        highlight.DepthMode = options.DepthMode
    end
end

--============================ STATE RENDER ====================--

local function getSkeletonEdges(state)
    if state.PartMap.UpperTorso then return SKELETON_R15 end
    return SKELETON_R6
end

local function hideState(state)
    hideLines(state.Box2DLines)
    hideLines(state.CornerLines)
    hideLines(state.Box3DLines)
    hideLines(state.SkeletonLines)
    hideDrawing(state.TracerLine)
    hideDrawing(state.TitleDrawing)
    for _, highlight in ipairs(state.Highlights or EMPTY) do
        highlight.Enabled = false
    end
    if state.Billboard then safeSet(state.Billboard, "Enabled", false) end
end

local function ensureLines(state, key, count)
    if state[key] then return state[key] end
    state[key] = makeLines(count)
    return state[key]
end

local function ensureDrawingText(state)
    if state.TitleDrawing then return state.TitleDrawing end
    local text = newDrawing("Text")
    if text then
        text.Visible = false
        text.Center = true
        text.Outline = true
        text.Size = 13
        text.Font = 2
    end
    state.TitleDrawing = text
    return text
end

local function updateBox(state, options, projected, minX, minY, maxX, maxY)
    hideLines(state.Box2DLines)
    hideLines(state.CornerLines)
    hideLines(state.Box3DLines)

    local boxType = string.lower(tostring(options.BoxType or "None"))
    local color = options.Color
    local thickness = options.BoxThickness
    local transparency = options.BoxTransparency

    if boxType == "2d" then
        local lines = ensureLines(state, "Box2DLines", 4)
        local a = Vector2.new(minX, minY)
        local b = Vector2.new(maxX, minY)
        local c = Vector2.new(maxX, maxY)
        local d = Vector2.new(minX, maxY)
        drawLine(lines[1], a, b, color, thickness, transparency)
        drawLine(lines[2], b, c, color, thickness, transparency)
        drawLine(lines[3], c, d, color, thickness, transparency)
        drawLine(lines[4], d, a, color, thickness, transparency)
    elseif boxType == "corners" or boxType == "corner" then
        local lines = ensureLines(state, "CornerLines", 8)
        local horizontal = (maxX - minX) * 0.27
        local vertical = (maxY - minY) * 0.27
        drawLine(lines[1], Vector2.new(minX, minY), Vector2.new(minX + horizontal, minY), color, thickness, transparency)
        drawLine(lines[2], Vector2.new(minX, minY), Vector2.new(minX, minY + vertical), color, thickness, transparency)
        drawLine(lines[3], Vector2.new(maxX - horizontal, minY), Vector2.new(maxX, minY), color, thickness, transparency)
        drawLine(lines[4], Vector2.new(maxX, minY), Vector2.new(maxX, minY + vertical), color, thickness, transparency)
        drawLine(lines[5], Vector2.new(minX, maxY - vertical), Vector2.new(minX, maxY), color, thickness, transparency)
        drawLine(lines[6], Vector2.new(minX, maxY), Vector2.new(minX + horizontal, maxY), color, thickness, transparency)
        drawLine(lines[7], Vector2.new(maxX, maxY - vertical), Vector2.new(maxX, maxY), color, thickness, transparency)
        drawLine(lines[8], Vector2.new(maxX - horizontal, maxY), Vector2.new(maxX, maxY), color, thickness, transparency)
    elseif boxType == "3d" then
        local lines = ensureLines(state, "Box3DLines", 12)
        for index, edge in ipairs(BOX_3D_EDGES) do
            drawLine(lines[index], projected[edge[1]], projected[edge[2]], color, thickness, transparency)
        end
    end
end

local function updateTracer(state, options, camera, centerX, centerY)
    if not options.Tracer then
        hideDrawing(state.TracerLine)
        return
    end
    if not state.TracerLine then state.TracerLine = newDrawing("Line") end
    if not state.TracerLine then return end

    local viewport = camera.ViewportSize
    local origin = options.TracerOrigin
    local from
    if origin == "Top" then
        from = Vector2.new(viewport.X * 0.5, 0)
    elseif origin == "Center" then
        from = Vector2.new(viewport.X * 0.5, viewport.Y * 0.5)
    else
        from = Vector2.new(viewport.X * 0.5, viewport.Y)
    end
    drawLine(state.TracerLine, from, Vector2.new(centerX, centerY), options.Color, options.TracerThickness, options.TracerTransparency)
end

local function updateSkeleton(state, options, camera)
    if not options.Skeleton then
        hideLines(state.SkeletonLines)
        return
    end

    local edges = getSkeletonEdges(state)
    local lines = ensureLines(state, "SkeletonLines", #SKELETON_R15)

    for index, edge in ipairs(edges) do
        local partA = state.PartMap[edge[1]]
        local partB = state.PartMap[edge[2]]
        if partA and partB and partA.Parent and partB.Parent then
            local pointA = camera:WorldToViewportPoint(partA.Position)
            local pointB = camera:WorldToViewportPoint(partB.Position)
            if pointA.Z > 0 and pointB.Z > 0 then
                drawLine(lines[index], Vector2.new(pointA.X, pointA.Y), Vector2.new(pointB.X, pointB.Y), options.Color, options.SkeletonThickness, options.SkeletonTransparency)
            else
                hideDrawing(lines[index])
            end
        else
            hideDrawing(lines[index])
        end
    end
    for index = #edges + 1, #lines do hideDrawing(lines[index]) end
end

local function updateTitle(state, options, minX, centerX, distance)
    if not options.Title then
        hideDrawing(state.TitleDrawing)
        if state.Billboard then safeSet(state.Billboard, "Enabled", false) end
        return
    end

    local title = makeTitleText(state.Target, options)
    if options.ShowDistance then
        title = string.format("%s  [%d %s]", title, math.floor(distance + 0.5), options.DistanceUnit or "studs")
    end

    local titleMode = string.lower(tostring(options.TitleMode or "Drawing"))

    if titleMode == "billboard" then
        hideDrawing(state.TitleDrawing)
        local billboard = createBillboard(state, options)
        if not billboard then return end
        local root = getRoot(state.Target, state.Parts)
        if not root then safeSet(billboard, "Enabled", false); return end

        safeSet(billboard, "Adornee", root)
        safeSet(billboard, "StudsOffsetWorldSpace", options.BillboardOffset or Vector3.new(0, 2.9, 0))
        safeSet(billboard, "Enabled", true)

        local background = billboard:FindFirstChild("BG")
        local label = background and background:FindFirstChild("Tag")
        local stroke = background and background:FindFirstChild("Stroke")

        if background then
            background.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
            background.BackgroundTransparency = 0.22
        end
        if label then
            label.Text = title
            label.RichText = options.TitleRichText ~= false
            label.TextColor3 = options.TitleColor
            label.TextSize = options.TitleSize
            label.TextStrokeColor3 = Color3.new(0, 0, 0)
            label.TextStrokeTransparency = options.TitleOutline and 0 or 1
            label.TextXAlignment = Enum.TextXAlignment.Center
            label.TextYAlignment = Enum.TextYAlignment.Center
        end
        if stroke then
            stroke.Thickness = 1
            stroke.Transparency = 0.35
            stroke.Color = options.Color
        end
        return
    end

    if state.Billboard then safeSet(state.Billboard, "Enabled", false) end
    local text = ensureDrawingText(state)
    if text then
        text.Text = title
        text.Position = Vector2.new(centerX, minY - options.TitleOffset - options.TitleSize)
        text.Color = options.TitleColor
        text.Size = options.TitleSize
        text.Outline = options.TitleOutline
        text.Center = true
        text.Visible = true
    end
end

local function destroyState(state)
    hideState(state)
    removeLines(state.Box2DLines)
    removeLines(state.CornerLines)
    removeLines(state.Box3DLines)
    removeLines(state.SkeletonLines)
    removeDrawing(state.TracerLine)
    removeDrawing(state.TitleDrawing)
    destroyHighlight(state)
    if state.Billboard then pcall(function() state.Billboard:Destroy() end) end
end

--============================ OBJECT ==========================--

local ESPObject = {}
ESPObject.__index = ESPObject

local function invalidateAll(self)
    for _, state in pairs(self.Targets) do state.Dirty = true end
end

function ESPObject:_renderFrame()
    local camera = Workspace.CurrentCamera
    if not camera then
        for _, state in pairs(self.Targets) do hideState(state) end
        return
    end

    local origin = getFrameOrigin(camera)
    local invalid = {}

    for target, state in pairs(self.Targets) do
        if not target.Parent then
            invalid[#invalid + 1] = target
            continue
        end

        if state.Dirty then
            state.Merged = mergeTable(self.Config, state.Options)
            state.Dirty = false
        end
        local options = state.Merged

        if not self.Enabled or not options.Enabled then
            hideState(state)
            continue
        end

        local frame, size = getBounds(target, state.Parts)
        if not frame or not size then hideState(state); continue end

        local distance = getDistance(frame.Position, origin)
        if distance > options.MaxDistance then hideState(state); continue end

        local projected, minX, minY, maxX, maxY = projectCorners(camera, getWorldCorners(frame, size, state._world), state._proj)
        if not projected then hideState(state); continue end

        local centerX = (minX + maxX) * 0.5
        local centerY = (minY + maxY) * 0.5

        updateBox(state, options, projected, minX, minY, maxX, maxY)
        updateTracer(state, options, camera, centerX, centerY)
        updateSkeleton(state, options, camera)
        updateTitle(state, options, minX, centerX, distance)
        updateHighlights(state, options)
    end

    for _, target in ipairs(invalid) do self:Remove(target) end
end

function ESPObject:Add(target, options)
    if typeof(target) ~= "Instance" or not target.Parent then return nil end

    if self.Targets[target] then
        if options then self:Update(target, options) end
        return self.Targets[target]
    end

    local parts = collectParts(target)
    if #parts == 0 then return nil end

    local state = {
        Target = target,
        Parts = parts,
        PartMap = buildPartMap(target, parts),
        Options = options and copyTable(options) or {},
        Dirty = true,
        _world = table.create(8),
        _proj = table.create(8)
    }

    self.Targets[target] = state
    return state
end

function ESPObject:AddMany(targets)
    local added = 0
    for _, target in ipairs(targets) do
        if self:Add(target) then added += 1 end
    end
    return added
end

function ESPObject:Remove(target)
    local state = self.Targets[target]
    if not state then return false end

    destroyState(state)
    self.Targets[target] = nil

    for player, character in pairs(self.PlayerTargets) do
        if character == target then self.PlayerTargets[player] = nil end
    end
    return true
end

function ESPObject:Update(target, options)
    if typeof(target) == "Instance" then
        local state = self.Targets[target]
        if not state then return self:Add(target, options) end
        state.Options = mergeTable(state.Options, options)
        state.Dirty = true
        return state
    end

    local settings = target or options
    if type(settings) == "table" then return self:SetOptions(settings) end
    return self
end

function ESPObject:SetOptions(options)
    if type(options) ~= "table" then return self end

    local previousPlayers = self.Config.Players
    self.Config = mergeTable(self.Config, options)
    invalidateAll(self)

    if options.Enabled ~= nil then self.Enabled = options.Enabled == true end
    if options.Players ~= nil and options.Players ~= previousPlayers then
        self:SetPlayersEnabled(options.Players)
    end
    return self
end

function ESPObject:SetColor(color)
    if typeof(color) ~= "Color3" then return self end
    self.Config.Color = color
    invalidateAll(self)
    return self
end

function ESPObject:SetEnabled(value)
    self.Enabled = value == true
    self.Config.Enabled = self.Enabled
    invalidateAll(self)
    if not self.Enabled then
        for _, state in pairs(self.Targets) do hideState(state) end
    end
    return self
end

function ESPObject:SetPlayersEnabled(value)
    value = value == true
    if value == self._PlayersEnabled then return self end
    self._PlayersEnabled = value

    if value then
        local function addPlayer(player)
            if player == LocalPlayer and not self.Config.IncludeLocalPlayer then return end

            local function addCharacter(character)
                if character and character.Parent then
                    self.PlayerTargets[player] = character
                    self:Add(character)
                end
            end

            if player.Character then addCharacter(player.Character) end

            local addedConnection = player.CharacterAdded:Connect(addCharacter)
            local removingConnection = player.CharacterRemoving:Connect(function(character)
                self:Remove(character)
            end)
            self.PlayerConnections[player] = {addedConnection, removingConnection}
        end

        for _, player in ipairs(Players:GetPlayers()) do addPlayer(player) end

        self.PlayerAddedConnection = Players.PlayerAdded:Connect(addPlayer)
        self.PlayerRemovingConnection = Players.PlayerRemoving:Connect(function(player)
            local character = self.PlayerTargets[player]
            if character then self:Remove(character) end
            local connections = self.PlayerConnections[player]
            if connections then
                for _, connection in ipairs(connections) do connection:Disconnect() end
            end
            self.PlayerConnections[player] = nil
            self.PlayerTargets[player] = nil
        end)
    else
        if self.PlayerAddedConnection then self.PlayerAddedConnection:Disconnect(); self.PlayerAddedConnection = nil end
        if self.PlayerRemovingConnection then self.PlayerRemovingConnection:Disconnect(); self.PlayerRemovingConnection = nil end

        for player, connections in pairs(self.PlayerConnections) do
            for _, connection in ipairs(connections) do connection:Disconnect() end
            self.PlayerConnections[player] = nil
        end

        local playerTargets = {}
        for _, character in pairs(self.PlayerTargets) do playerTargets[#playerTargets + 1] = character end
        for _, character in ipairs(playerTargets) do self:Remove(character) end
        self.PlayerTargets = {}
    end
    return self
end

function ESPObject:Refresh()
    local invalid = {}
    for target, state in pairs(self.Targets) do
        if not target.Parent then
            invalid[#invalid + 1] = target
        else
            state.Parts = collectParts(target)
            state.PartMap = buildPartMap(target, state.Parts)
            state.Dirty = true
        end
    end
    for _, target in ipairs(invalid) do self:Remove(target) end
    return self
end

function ESPObject:GetTargets()
    local result = {}
    for target in pairs(self.Targets) do result[#result + 1] = target end
    return result
end

function ESPObject:Destroy()
    if self.Connection then self.Connection:Disconnect(); self.Connection = nil end
    self:SetPlayersEnabled(false)
    for _, target in ipairs(self:GetTargets()) do self:Remove(target) end
    self.Destroyed = true
    Library._instances[self] = nil
    return true
end

--============================ LIBRARY =========================--

Library._instances = setmetatable({}, { __mode = "k" })

function Library:Create(name, options)
    local settings = mergeTable(DEFAULTS, options)
    local object = setmetatable({
        Name = name or "ESP",
        Config = settings,
        Enabled = settings.Enabled,
        Targets = {},
        PlayerTargets = {},
        PlayerConnections = {},
        _PlayersEnabled = false,
        Destroyed = false
    }, ESPObject)

    object.Connection = RunService.RenderStepped:Connect(function()
        if object.Destroyed then return end
        pcall(object._renderFrame, object)
    end)

    if settings.Players then object:SetPlayersEnabled(true) end

    Library._instances[object] = true
    return object
end

function Library.new(name, options)
    return Library:Create(name, options)
end

function Library:DestroyAll()
    for object in pairs(self._instances) do
        pcall(function() object:Destroy() end)
    end
    self._instances = setmetatable({}, { __mode = "k" })
end

genv.Cortex = Library

return Library
