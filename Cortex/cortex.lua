-- Cortex | ESP library + settings/preview GUI
-- Create(name, options) -> Add/Update/SetOptions -> Refresh -> Destroy

local Library = { Version = "2.2.0" }

local genv = (getgenv and getgenv()) or shared
if genv.Cortex and genv.Cortex.DestroyAll then pcall(genv.Cortex.DestroyAll, genv.Cortex) end

--============================ ENV ============================--

local function missing(t, f, fallback) if type(f) == t then return f end return fallback end
local cloneref = missing("function", cloneref, function(...) return ... end)
local Services = setmetatable({}, {
  __index = function(self, name)
    local ok, cache = pcall(function() return cloneref(game:GetService(name)) end)
    if ok then rawset(self, name, cache); return cache end
    error("Invalid Service: " .. tostring(name))
  end
})

local Players = Services.Players
local RunService = Services.RunService
local CoreGui = Services.CoreGui
local UIS = Services.UserInputService
local Tween = Services.TweenService
local Workspace = Services.Workspace
local LocalPlayer = Players.LocalPlayer
local DrawingAPI = missing("table", Drawing, nil)
local canDraw = DrawingAPI ~= nil and type(DrawingAPI.new) == "function"
local isTouch = UIS.TouchEnabled and not UIS.KeyboardEnabled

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
  Enabled = true, Players = false, IncludeLocalPlayer = false,
  Color = Color3.fromRGB(178, 148, 255), Rainbow = false, TeamColor = false,
  BoxType = "Corners", BoxThickness = 1.5, BoxTransparency = 1,
  Tracer = false, TracerOrigin = "Bottom", TracerThickness = 1.25, TracerTransparency = 1,
  Highlight = false, FillColor = nil, OutlineColor = nil, FillTransparency = 0.82, OutlineTransparency = 0,
  DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
  HealthBar = false, HealthBarThickness = 2,
  Title = true, TitleMode = "Drawing", TitleProperty = "DisplayName", TitleText = nil,
  TitlePrefix = "", TitleSuffix = "", TitleColor = Color3.fromRGB(232, 232, 238),
  TitleSize = 13, TitleOffset = 5, TitleOutline = true, TitleRichText = true,
  BillboardOffset = Vector3.new(0, 2.9, 0),
  ShowDistance = false, DistanceUnit = "studs", MaxDistance = math.huge,
  Skeleton = false, SkeletonThickness = 1.25, SkeletonTransparency = 1,
}

local GUI_DEFAULTS = {
  ShowGui = true, GuiToggleKey = Enum.KeyCode.Insert, GuiAccent = Color3.fromRGB(170, 140, 220),
  GuiScale = 1, GuiAutoScale = true, GuiMobileButton = true,
}

--============================ CONSTANTS =======================--

local BOX_3D_EDGES = { {1,2},{2,3},{3,4},{4,1},{5,6},{6,7},{7,8},{8,5},{1,5},{2,6},{3,7},{4,8} }
local SKELETON_R15 = {
  {"Head","UpperTorso"},{"UpperTorso","LowerTorso"},
  {"UpperTorso","LeftUpperArm"},{"LeftUpperArm","LeftLowerArm"},{"LeftLowerArm","LeftHand"},
  {"UpperTorso","RightUpperArm"},{"RightUpperArm","RightLowerArm"},{"RightLowerArm","RightHand"},
  {"LowerTorso","LeftUpperLeg"},{"LeftUpperLeg","LeftLowerLeg"},{"LeftLowerLeg","LeftFoot"},
  {"LowerTorso","RightUpperLeg"},{"RightUpperLeg","RightLowerLeg"},{"RightLowerLeg","RightFoot"}
}
local SKELETON_R6 = { {"Head","Torso"},{"Torso","Left Arm"},{"Torso","Right Arm"},{"Torso","Left Leg"},{"Torso","Right Leg"} }
local EMPTY = {}

--============================ UTIL ============================--

local function copyTable(s) local r = {} for k, v in pairs(s) do r[k] = v end return r end
local function mergeTable(b, u) local r = copyTable(b) if u then for k, v in pairs(u) do r[k] = v end end return r end
local function safeSet(o, p, v) if o then pcall(function() o[p] = v end) end end

--============================ DRAWING =========================--

local function newDrawing(kind)
  if not canDraw then return nil end
  local ok, o = pcall(DrawingAPI.new, kind)
  return ok and o or nil
end
local function hideDrawing(o) if o then o.Visible = false end end
local function removeDrawing(o) if o then pcall(function() o:Remove() end) end end
local function makeLines(n)
  local l = table.create(n)
  for i = 1, n do
    local o = newDrawing("Line")
    if o then o.Visible = false; o.Thickness = 1; o.Transparency = 1 end
    l[i] = o
  end
  return l
end
local function hideLines(l) if l then for i = 1, #l do if l[i] then l[i].Visible = false end end end end
local function removeLines(l) if l then for i = 1, #l do removeDrawing(l[i]) end end end
local function drawLine(line, a, b, c, t, tr)
  if not line or not a or not b then return end
  line.From = a; line.To = b; line.Color = c; line.Thickness = t; line.Transparency = tr; line.Visible = true
end

--============================ GEOMETRY ========================--

local function collectParts(target)
  local parts = {}
  if target:IsA("BasePart") then parts[1] = target; return parts end
  for _, d in ipairs(target:GetDescendants()) do if d:IsA("BasePart") then parts[#parts + 1] = d end end
  return parts
end
local function buildPartMap(target, parts)
  local map = {}
  if target:IsA("BasePart") then map[target.Name] = target end
  for _, p in ipairs(parts) do if p.Parent then map[p.Name] = map[p.Name] or p end end
  return map
end
local function getRoot(target, parts)
  if target:IsA("BasePart") then return target end
  if target:IsA("Model") then
    if target.PrimaryPart then return target.PrimaryPart end
    local r = target:FindFirstChild("HumanoidRootPart") or target:FindFirstChildWhichIsA("BasePart", true)
    if r and r:IsA("BasePart") then return r end
  end
  for _, p in ipairs(parts) do if p.Parent then return p end end
  return nil
end
local function getBounds(target, parts)
  if target:IsA("BasePart") then return target.CFrame, target.Size end
  if target:IsA("Model") then
    local ok, f, s = pcall(function() return target:GetBoundingBox() end)
    if ok then return f, s end
  end
  local mnX, mnY, mnZ, mxX, mxY, mxZ = math.huge, math.huge, math.huge, -math.huge, -math.huge, -math.huge
  local found = false
  for _, p in ipairs(parts) do
    if p.Parent then
      local h, cf = p.Size * 0.5, p.CFrame
      for x = -1, 1, 2 do for y = -1, 1, 2 do for z = -1, 1, 2 do
        local pt = cf:PointToWorldSpace(Vector3.new(h.X * x, h.Y * y, h.Z * z))
        mnX = math.min(mnX, pt.X); mnY = math.min(mnY, pt.Y); mnZ = math.min(mnZ, pt.Z)
        mxX = math.max(mxX, pt.X); mxY = math.max(mxY, pt.Y); mxZ = math.max(mxZ, pt.Z)
        found = true
      end end end
    end
  end
  if not found then return nil end
  local size = Vector3.new(math.max(mxX - mnX, 0.05), math.max(mxY - mnY, 0.05), math.max(mxZ - mnZ, 0.05))
  return CFrame.new(Vector3.new((mnX + mxX) * 0.5, (mnY + mxY) * 0.5, (mnZ + mxZ) * 0.5)), size
end
local function getWorldCorners(f, s, out)
  local h = s * 0.5; local hx, hy, hz = h.X, h.Y, h.Z
  out[1] = f:PointToWorldSpace(Vector3.new(-hx, -hy, -hz)); out[2] = f:PointToWorldSpace(Vector3.new(hx, -hy, -hz))
  out[3] = f:PointToWorldSpace(Vector3.new(hx, hy, -hz)); out[4] = f:PointToWorldSpace(Vector3.new(-hx, hy, -hz))
  out[5] = f:PointToWorldSpace(Vector3.new(-hx, -hy, hz)); out[6] = f:PointToWorldSpace(Vector3.new(hx, -hy, hz))
  out[7] = f:PointToWorldSpace(Vector3.new(hx, hy, hz)); out[8] = f:PointToWorldSpace(Vector3.new(-hx, hy, hz))
  return out
end
local function projectCorners(cam, corners, out)
  local mnX, mnY, mxX, mxY = math.huge, math.huge, -math.huge, -math.huge
  for i = 1, 8 do
    local p = cam:WorldToViewportPoint(corners[i])
    if p.Z <= 0 then return nil end
    out[i] = Vector2.new(p.X, p.Y)
    mnX = math.min(mnX, p.X); mnY = math.min(mnY, p.Y); mxX = math.max(mxX, p.X); mxY = math.max(mxY, p.Y)
  end
  if mxX - mnX < 1 or mxY - mnY < 1 then return nil end
  return out, mnX, mnY, mxX, mxY
end
local function getFrameOrigin(cam)
  local ch = LocalPlayer and LocalPlayer.Character
  local r = ch and (ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChildWhichIsA("BasePart"))
  if r then return r.Position end
  return cam and cam.CFrame.Position or Vector3.zero
end

--============================ TITLE / HIGHLIGHT ===============--

local function makeTitleText(target, o)
  if o.TitleText ~= nil then return tostring(o.TitleText) end
  local res = target.Name
  local pl = Players:GetPlayerFromCharacter(target)
  if pl and o.TitleProperty == "DisplayName" then res = pl.DisplayName
  elseif pl and o.TitleProperty == "Name" then res = pl.Name end
  return tostring(o.TitlePrefix or "") .. res .. tostring(o.TitleSuffix or "")
end
local function createHighlight(adornee, o)
  local ok, h = pcall(function()
    local x = Instance.new("Highlight")
    x.Name = "Cortex_ESPHighlight"; x.Adornee = adornee
    x.DepthMode = o.DepthMode or Enum.HighlightDepthMode.AlwaysOnTop
    x.FillColor = o.FillColor or o.Color; x.OutlineColor = o.OutlineColor or o.Color
    x.FillTransparency = o.FillTransparency; x.OutlineTransparency = o.OutlineTransparency
    x.Parent = HiddenContainer
    return x
  end)
  if ok then protectGui(h); return h end
  return nil
end
local function createBillboard(state, o)
  if state.Billboard and state.Billboard.Parent then return state.Billboard end
  state.Billboard = nil
  local root = getRoot(state.Target, state.Parts)
  if not root then return nil end
  local ok, gui = pcall(function()
    local g = Instance.new("BillboardGui")
    g.Name = "Cortex_ESPTitle"; g.Adornee = root; g.AlwaysOnTop = true; g.ResetOnSpawn = false
    g.Active = false; g.ClipsDescendants = false; g.LightInfluence = 0
    g.Size = UDim2.fromOffset(240, 24); g.MaxDistance = math.huge
    local bg = Instance.new("Frame")
    bg.Name = "BG"; bg.AnchorPoint = Vector2.new(.5, .5); bg.Position = UDim2.fromScale(.5, .5)
    bg.Size = UDim2.fromOffset(0, 0); bg.AutomaticSize = Enum.AutomaticSize.XY
    bg.BackgroundColor3 = Color3.fromRGB(16, 14, 22); bg.BackgroundTransparency = 0.22; bg.BorderSizePixel = 0; bg.Parent = g
    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 7); pad.PaddingRight = UDim.new(0, 7); pad.PaddingTop = UDim.new(0, 2); pad.PaddingBottom = UDim.new(0, 2); pad.Parent = bg
    Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 6)
    local st = Instance.new("UIStroke"); st.Name = "Stroke"; st.Thickness = 1; st.Transparency = 0.35; st.Color = o.Color; st.Parent = bg
    local lb = Instance.new("TextLabel")
    lb.Name = "Tag"; lb.BackgroundTransparency = 1; lb.Size = UDim2.fromOffset(0, 13); lb.AutomaticSize = Enum.AutomaticSize.X
    lb.Font = Enum.Font.GothamMedium; lb.TextSize = o.TitleSize; lb.RichText = o.TitleRichText ~= false
    lb.TextColor3 = o.TitleColor; lb.TextStrokeTransparency = o.TitleOutline and 0 or 1; lb.TextStrokeColor3 = Color3.new(0, 0, 0)
    lb.TextXAlignment = Enum.TextXAlignment.Center; lb.TextYAlignment = Enum.TextYAlignment.Center; lb.Parent = bg
    g.Parent = HiddenContainer
    return g
  end)
  if ok then protectGui(gui); state.Billboard = gui; return gui end
  return nil
end
local function destroyHighlight(state)
  if state.Highlights then for _, h in ipairs(state.Highlights) do pcall(function() h:Destroy() end) end end
  state.Highlights = nil
end
local function ensureHighlights(state, o)
  if not o.Highlight then destroyHighlight(state); return end
  if state.Highlights then return end
  state.Highlights = {}
  local targets = {}
  if state.Target:IsA("Model") or state.Target:IsA("BasePart") then targets[1] = state.Target
  else for _, p in ipairs(state.Parts) do if p.Parent then targets[#targets + 1] = p end end end
  for _, a in ipairs(targets) do
    local h = createHighlight(a, o)
    if h then state.Highlights[#state.Highlights + 1] = h end
  end
end
local function updateHighlights(state, o)
  ensureHighlights(state, o)
  for _, h in ipairs(state.Highlights or EMPTY) do
    h.Enabled = true; h.FillColor = o.FillColor or o.Color; h.OutlineColor = o.OutlineColor or o.Color
    h.FillTransparency = o.FillTransparency; h.OutlineTransparency = o.OutlineTransparency; h.DepthMode = o.DepthMode
  end
end

--============================ STATE RENDER ====================--

local function getSkeletonEdges(state) return state.PartMap.UpperTorso and SKELETON_R15 or SKELETON_R6 end
local function hideState(state)
  hideLines(state.Box2DLines); hideLines(state.CornerLines); hideLines(state.Box3DLines)
  hideLines(state.SkeletonLines); hideLines(state.HealthLines)
  hideDrawing(state.TracerLine); hideDrawing(state.TitleDrawing)
  for _, h in ipairs(state.Highlights or EMPTY) do h.Enabled = false end
  if state.Billboard then safeSet(state.Billboard, "Enabled", false) end
end
local function ensureLines(state, key, n) if state[key] then return state[key] end state[key] = makeLines(n) return state[key] end
local function ensureDrawingText(state)
  if state.TitleDrawing then return state.TitleDrawing end
  local t = newDrawing("Text")
  if t then t.Visible = false; t.Center = true; t.Outline = true; t.Size = 13; t.Font = 2 end
  state.TitleDrawing = t
  return t
end
local function updateBox(state, o, proj, mnX, mnY, mxX, mxY)
  hideLines(state.Box2DLines); hideLines(state.CornerLines); hideLines(state.Box3DLines)
  local bt = string.lower(tostring(o.BoxType or "None"))
  local c, t, tr = o.Color, o.BoxThickness, o.BoxTransparency
  if bt == "2d" then
    local l = ensureLines(state, "Box2DLines", 4)
    local a, b, cc, d = Vector2.new(mnX, mnY), Vector2.new(mxX, mnY), Vector2.new(mxX, mxY), Vector2.new(mnX, mxY)
    drawLine(l[1], a, b, c, t, tr); drawLine(l[2], b, cc, c, t, tr); drawLine(l[3], cc, d, c, t, tr); drawLine(l[4], d, a, c, t, tr)
  elseif bt == "corners" or bt == "corner" then
    local l = ensureLines(state, "CornerLines", 8)
    local hz, vt = (mxX - mnX) * 0.27, (mxY - mnY) * 0.27
    drawLine(l[1], Vector2.new(mnX, mnY), Vector2.new(mnX + hz, mnY), c, t, tr)
    drawLine(l[2], Vector2.new(mnX, mnY), Vector2.new(mnX, mnY + vt), c, t, tr)
    drawLine(l[3], Vector2.new(mxX - hz, mnY), Vector2.new(mxX, mnY), c, t, tr)
    drawLine(l[4], Vector2.new(mxX, mnY), Vector2.new(mxX, mnY + vt), c, t, tr)
    drawLine(l[5], Vector2.new(mnX, mxY - vt), Vector2.new(mnX, mxY), c, t, tr)
    drawLine(l[6], Vector2.new(mnX, mxY), Vector2.new(mnX + hz, mxY), c, t, tr)
    drawLine(l[7], Vector2.new(mxX, mxY - vt), Vector2.new(mxX, mxY), c, t, tr)
    drawLine(l[8], Vector2.new(mxX - hz, mxY), Vector2.new(mxX, mxY), c, t, tr)
  elseif bt == "3d" then
    local l = ensureLines(state, "Box3DLines", 12)
    for i, e in ipairs(BOX_3D_EDGES) do drawLine(l[i], proj[e[1]], proj[e[2]], c, t, tr) end
  end
end
local function updateHealth(state, o, mnX, mnY, mxY)
  if not o.HealthBar then hideLines(state.HealthLines); return end
  local hum = state.Target:FindFirstChildOfClass("Humanoid")
  if not hum then hideLines(state.HealthLines); return end
  local l = ensureLines(state, "HealthLines", 2)
  local frac = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
  local x = mnX - 5
  drawLine(l[1], Vector2.new(x, mnY), Vector2.new(x, mxY), Color3.fromRGB(20, 20, 24), o.HealthBarThickness + 1, 1)
  drawLine(l[2], Vector2.new(x, mxY - (mxY - mnY) * frac), Vector2.new(x, mxY), Color3.fromRGB(120, 255, 140), o.HealthBarThickness, 1)
end
local function updateTracer(state, o, cam, cx, cy)
  if not o.Tracer then hideDrawing(state.TracerLine); return end
  if not state.TracerLine then state.TracerLine = newDrawing("Line") end
  if not state.TracerLine then return end
  local vp = cam.ViewportSize
  local from = o.TracerOrigin == "Top" and Vector2.new(vp.X * .5, 0)
    or o.TracerOrigin == "Center" and Vector2.new(vp.X * .5, vp.Y * .5)
    or Vector2.new(vp.X * .5, vp.Y)
  drawLine(state.TracerLine, from, Vector2.new(cx, cy), o.Color, o.TracerThickness, o.TracerTransparency)
end
local function updateSkeleton(state, o, cam)
  if not o.Skeleton then hideLines(state.SkeletonLines); return end
  local edges = getSkeletonEdges(state)
  local l = ensureLines(state, "SkeletonLines", #SKELETON_R15)
  for i, e in ipairs(edges) do
    local a, b = state.PartMap[e[1]], state.PartMap[e[2]]
    if a and b and a.Parent and b.Parent then
      local pa, pb = cam:WorldToViewportPoint(a.Position), cam:WorldToViewportPoint(b.Position)
      if pa.Z > 0 and pb.Z > 0 then
        drawLine(l[i], Vector2.new(pa.X, pa.Y), Vector2.new(pb.X, pb.Y), o.Color, o.SkeletonThickness, o.SkeletonTransparency)
      else hideDrawing(l[i]) end
    else hideDrawing(l[i]) end
  end
  for i = #edges + 1, #l do hideDrawing(l[i]) end
end
local function updateTitle(state, o, mnY, cx, dist)
  if not o.Title then
    hideDrawing(state.TitleDrawing)
    if state.Billboard then safeSet(state.Billboard, "Enabled", false) end
    return
  end
  local title = makeTitleText(state.Target, o)
  if o.ShowDistance then title = string.format("%s  [%d %s]", title, math.floor(dist + .5), o.DistanceUnit or "studs") end
  if string.lower(tostring(o.TitleMode or "Drawing")) == "billboard" then
    hideDrawing(state.TitleDrawing)
    local bb = createBillboard(state, o)
    if not bb then return end
    local root = getRoot(state.Target, state.Parts)
    if not root then safeSet(bb, "Enabled", false); return end
    safeSet(bb, "Adornee", root); safeSet(bb, "StudsOffsetWorldSpace", o.BillboardOffset or Vector3.new(0, 2.9, 0)); safeSet(bb, "Enabled", true)
    local bg = bb:FindFirstChild("BG")
    local lb = bg and bg:FindFirstChild("Tag")
    local st = bg and bg:FindFirstChild("Stroke")
    if lb then
      lb.Text = title; lb.RichText = o.TitleRichText ~= false; lb.TextColor3 = o.TitleColor; lb.TextSize = o.TitleSize
      lb.TextStrokeTransparency = o.TitleOutline and 0 or 1
    end
    if st then st.Color = o.Color end
    return
  end
  if state.Billboard then safeSet(state.Billboard, "Enabled", false) end
  local t = ensureDrawingText(state)
  if t then
    t.Text = title; t.Position = Vector2.new(cx, mnY - o.TitleOffset - o.TitleSize)
    t.Color = o.TitleColor; t.Size = o.TitleSize; t.Outline = o.TitleOutline; t.Center = true; t.Visible = true
  end
end
local function destroyState(state)
  hideState(state)
  removeLines(state.Box2DLines); removeLines(state.CornerLines); removeLines(state.Box3DLines)
  removeLines(state.SkeletonLines); removeLines(state.HealthLines)
  removeDrawing(state.TracerLine); removeDrawing(state.TitleDrawing)
  destroyHighlight(state)
  if state.Billboard then pcall(function() state.Billboard:Destroy() end) end
end

--============================ OBJECT ==========================--

local ESPObject = {}
ESPObject.__index = ESPObject
local function invalidateAll(self) for _, s in pairs(self.Targets) do s.Dirty = true end end

function ESPObject:_renderFrame()
  local cam = Workspace.CurrentCamera
  if not cam then for _, s in pairs(self.Targets) do hideState(s) end return end
  local origin = getFrameOrigin(cam)
  local invalid = {}
  local hue = (os.clock() * 0.12) % 1
  for target, state in pairs(self.Targets) do
    if not target.Parent then invalid[#invalid + 1] = target; continue end
    if state.NeedParts then
      state.Parts = collectParts(target); state.PartMap = buildPartMap(target, state.Parts); state.NeedParts = false
    end
    if state.Dirty then
      state.Merged = mergeTable(self.Config, state.Options)
      state.Live = copyTable(state.Merged)
      state.Dirty = false
    end
    local o = state.Live
    for k, v in pairs(state.Merged) do o[k] = v end
    if o.TeamColor then
      local pl = Players:GetPlayerFromCharacter(target)
      if pl and pl.TeamColor then o.Color = pl.TeamColor.Color end
    end
    if o.Rainbow then o.Color = Color3.fromHSV(hue, 0.65, 1) end
    if not self.Enabled or not o.Enabled then hideState(state); continue end
    local f, s = getBounds(target, state.Parts)
    if not f or not s then hideState(state); continue end
    local dist = (origin - f.Position).Magnitude
    if dist > o.MaxDistance then hideState(state); continue end
    local proj, mnX, mnY, mxX, mxY = projectCorners(cam, getWorldCorners(f, s, state._world), state._proj)
    if not proj then hideState(state); continue end
    local cx, cy = (mnX + mxX) * .5, (mnY + mxY) * .5
    updateBox(state, o, proj, mnX, mnY, mxX, mxY)
    updateHealth(state, o, mnX, mnY, mxY)
    updateTracer(state, o, cam, cx, cy)
    updateSkeleton(state, o, cam)
    updateTitle(state, o, mnY, cx, dist)
    updateHighlights(state, o)
  end
  for _, t in ipairs(invalid) do self:Remove(t) end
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
    Target = target, Parts = parts, PartMap = buildPartMap(target, parts),
    Options = options and copyTable(options) or {}, Dirty = true,
    _world = table.create(8), _proj = table.create(8),
  }
  self.Targets[target] = state
  return state
end
function ESPObject:AddMany(targets)
  local n = 0
  for _, t in ipairs(targets) do if self:Add(t) then n += 1 end end
  return n
end
function ESPObject:WatchFolder(folder, options)
  if typeof(folder) ~= "Instance" then return nil end
  local function consider(child)
    if child:IsA("Model") or child:IsA("BasePart") then self:Add(child, options) end
  end
  for _, c in ipairs(folder:GetChildren()) do consider(c) end
  local conns = {
    folder.ChildAdded:Connect(function(c) task.defer(consider, c) end),
    folder.ChildRemoved:Connect(function(c) self:Remove(c) end),
  }
  self._folderConns = self._folderConns or {}
  self._folderConns[folder] = conns
  return conns
end
function ESPObject:Remove(target)
  local state = self.Targets[target]
  if not state then return false end
  destroyState(state)
  self.Targets[target] = nil
  for pl, ch in pairs(self.PlayerTargets) do if ch == target then self.PlayerTargets[pl] = nil end end
  return true
end
function ESPObject:Update(target, options)
  if typeof(target) == "Instance" then
    local state = self.Targets[target]
    if not state then return self:Add(target, options) end
    state.Options = mergeTable(state.Options, options); state.Dirty = true
    return state
  end
  local settings = target or options
  if type(settings) == "table" then return self:SetOptions(settings) end
  return self
end
function ESPObject:SetOptions(options)
  if type(options) ~= "table" then return self end
  local prev = self.Config.Players
  self.Config = mergeTable(self.Config, options)
  invalidateAll(self)
  if options.Enabled ~= nil then self.Enabled = options.Enabled == true end
  if options.Players ~= nil and options.Players ~= prev then self:SetPlayersEnabled(options.Players) end
  return self
end
function ESPObject:SetColor(color)
  if typeof(color) ~= "Color3" then return self end
  self.Config.Color = color; invalidateAll(self); return self
end
function ESPObject:SetTargetColor(target, color)
  return self:Update(target, { Color = color, TeamColor = false, Rainbow = false })
end
function ESPObject:SetEnabled(value)
  self.Enabled = value == true; self.Config.Enabled = self.Enabled; invalidateAll(self)
  if not self.Enabled then for _, s in pairs(self.Targets) do hideState(s) end end
  return self
end
function ESPObject:SetPlayersEnabled(value)
  value = value == true
  if value == self._PlayersEnabled then return self end
  self._PlayersEnabled = value
  if value then
    local function addPlayer(player)
      if player == LocalPlayer and not self.Config.IncludeLocalPlayer then return end
      local charConn
      local function addCharacter(character)
        if not character then return end
        self.PlayerTargets[player] = character
        if charConn then charConn:Disconnect() end
        charConn = character.DescendantAdded:Connect(function()
          local st = self.Targets[character]
          if st then st.NeedParts = true end
        end)
        self._charConns = self._charConns or {}
        self._charConns[player] = charConn
        task.spawn(function()
          local tries = 0
          while character.Parent and tries < 60 do
            if self:Add(character) then break end
            tries += 1; task.wait(0.1)
          end
        end)
      end
      if player.Character then addCharacter(player.Character) end
      local a = player.CharacterAdded:Connect(addCharacter)
      local r = player.CharacterRemoving:Connect(function(ch) self:Remove(ch) end)
      self.PlayerConnections[player] = { a, r }
    end
    for _, pl in ipairs(Players:GetPlayers()) do addPlayer(pl) end
    self.PlayerAddedConnection = Players.PlayerAdded:Connect(addPlayer)
    self.PlayerRemovingConnection = Players.PlayerRemoving:Connect(function(player)
      local ch = self.PlayerTargets[player]
      if ch then self:Remove(ch) end
      local cc = self._charConns and self._charConns[player]
      if cc then cc:Disconnect(); self._charConns[player] = nil end
      local conns = self.PlayerConnections[player]
      if conns then for _, c in ipairs(conns) do c:Disconnect() end end
      self.PlayerConnections[player] = nil; self.PlayerTargets[player] = nil
    end)
  else
    if self.PlayerAddedConnection then self.PlayerAddedConnection:Disconnect(); self.PlayerAddedConnection = nil end
    if self.PlayerRemovingConnection then self.PlayerRemovingConnection:Disconnect(); self.PlayerRemovingConnection = nil end
    for pl, conns in pairs(self.PlayerConnections) do
      for _, c in ipairs(conns) do c:Disconnect() end
      self.PlayerConnections[pl] = nil
    end
    if self._charConns then for _, c in pairs(self._charConns) do c:Disconnect() end; self._charConns = {} end
    local list = {}
    for _, ch in pairs(self.PlayerTargets) do list[#list + 1] = ch end
    for _, ch in ipairs(list) do self:Remove(ch) end
    self.PlayerTargets = {}
  end
  return self
end
function ESPObject:Refresh()
  local invalid = {}
  for target, state in pairs(self.Targets) do
    if not target.Parent then invalid[#invalid + 1] = target
    else state.Parts = collectParts(target); state.PartMap = buildPartMap(target, state.Parts); state.Dirty = true end
  end
  for _, t in ipairs(invalid) do self:Remove(t) end
  return self
end
function ESPObject:GetTargets()
  local r = {}
  for t in pairs(self.Targets) do r[#r + 1] = t end
  return r
end
function ESPObject:Destroy()
  if self.Connection then self.Connection:Disconnect(); self.Connection = nil end
  self:SetPlayersEnabled(false)
  if self._folderConns then for _, conns in pairs(self._folderConns) do for _, c in ipairs(conns) do c:Disconnect() end end end
  for _, t in ipairs(self:GetTargets()) do self:Remove(t) end
  self.Destroyed = true
  Library._instances[self] = nil
  return true
end

--============================ LIBRARY =========================--

Library._instances = setmetatable({}, { __mode = "k" })
function Library:Create(name, options)
  local settings = mergeTable(DEFAULTS, options)
  local object = setmetatable({
    Name = name or "ESP", Config = settings, Enabled = settings.Enabled,
    Targets = {}, PlayerTargets = {}, PlayerConnections = {}, _charConns = {},
    _PlayersEnabled = false, Destroyed = false,
  }, ESPObject)
  object.Connection = RunService.RenderStepped:Connect(function()
    if object.Destroyed then return end
    pcall(object._renderFrame, object)
  end)
  if settings.Players then object:SetPlayersEnabled(true) end
  Library._instances[object] = true
  return object
end
function Library.new(name, options) return Library:Create(name, options) end
function Library:DestroyAll()
  for o in pairs(self._instances) do pcall(function() o:Destroy() end) end
  self._instances = setmetatable({}, { __mode = "k" })
  if self._gui then pcall(function() self._gui:Destroy() end); self._gui = nil end
  if self._guiConns then for _, c in ipairs(self._guiConns) do c:Disconnect() end; self._guiConns = nil end
end

--============================ THEME / ICONS ===================--

local COL = {
  bg = Color3.fromRGB(9, 9, 11), panel = Color3.fromRGB(11, 11, 13), group = Color3.fromRGB(14, 14, 17),
  card = Color3.fromRGB(20, 20, 24), cardHover = Color3.fromRGB(30, 30, 36), line = Color3.fromRGB(45, 45, 55),
  text = Color3.fromRGB(235, 235, 255), muted = Color3.fromRGB(145, 142, 165), dark = Color3.fromRGB(5, 5, 8),
}
local UI_FONT = Font.fromEnum(Enum.Font.Code)
local UI_BOLD = Font.fromEnum(Enum.Font.GothamBold)
local FALLBACK = { ["eye"] = "◉", ["x"] = "✕", ["rotate-ccw"] = "⟳", ["chevron-down"] = "▾" }
local Nebula, iconCache = nil, {}
local function loadIcons()
  if Nebula ~= nil then return Nebula or nil end
  local ok, lib = pcall(function() return loadstring(game:HttpGet("https://raw.nebulasoftworks.xyz/nebula-icon-library-loader"))() end)
  Nebula = (ok and lib) or false
  return Nebula or nil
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
local function tween(o, t, p, style)
  local tw = Tween:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quart, Enum.EasingDirection.Out), p)
  tw:Play(); return tw
end
local function makeIcon(parent, name, size, color, pos, anchor)
  local id = iconId(name)
  if id then return new("ImageLabel", { BackgroundTransparency = 1, Image = "rbxassetid://" .. id, ImageColor3 = color, Size = UDim2.fromOffset(size, size), Position = pos, AnchorPoint = anchor or Vector2.zero }, parent) end
  return new("TextLabel", { BackgroundTransparency = 1, Text = FALLBACK[name] or "•", TextColor3 = color, Font = Enum.Font.GothamBold, TextSize = size, Size = UDim2.fromOffset(size, size), Position = pos, AnchorPoint = anchor or Vector2.zero }, parent)
end
local function setIconColor(o, c) if o:IsA("ImageLabel") then o.ImageColor3 = c else o.TextColor3 = c end end
local function hoverable(f)
  f.MouseEnter:Connect(function() tween(f, 0.12, { BackgroundColor3 = COL.cardHover }) end)
  f.MouseLeave:Connect(function() tween(f, 0.12, { BackgroundColor3 = COL.card }) end)
end
local function onClick(btn, fn)
  btn.AutoButtonColor = false
  btn.Activated:Connect(fn)
end

--============================ GUI LINE POOL ===================--

local function guiLinePool(parent, n, color)
  local segs = {}
  for i = 1, n do
    segs[i] = new("Frame", { BorderSizePixel = 0, BackgroundColor3 = color, BackgroundTransparency = 0, AnchorPoint = Vector2.new(.5, .5), Visible = false, ZIndex = 6 }, parent)
    corner(segs[i], 1)
  end
  local used = 0
  return {
    Begin = function() used = 0 end,
    Draw = function(a, b, c, t, tr)
      used += 1
      local s = segs[used]
      if not s then return end
      local dx, dy = b.X - a.X, b.Y - a.Y
      s.BackgroundColor3 = c
      s.BackgroundTransparency = 1 - math.clamp(tr == nil and 1 or tr, 0, 1)
      s.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), t)
      s.Position = UDim2.fromOffset((a.X + b.X) * .5, (a.Y + b.Y) * .5)
      s.Rotation = math.deg(math.atan2(dy, dx))
      s.Visible = true
    end,
    Finish = function() for i = used + 1, n do segs[i].Visible = false end end,
    SetColor = function(c) for _, s in ipairs(segs) do s.BackgroundColor3 = c end end,
  }
end

--============================ PREVIEW =========================--

local function previewProject(cam, pos, W, H)
  local rel = cam.CFrame:PointToObjectSpace(pos)
  local depth = -rel.Z
  if depth <= 0.05 then return nil end
  local scale = (H * 0.5) / math.tan(math.rad(cam.FieldOfView) * 0.5)
  return Vector2.new(W * 0.5 + rel.X * scale / depth, H * 0.5 - rel.Y * scale / depth)
end

local function buildPreview(parent, getOptions, accent, conns, previewSettings)
  previewSettings = previewSettings or {}
  local BACKGROUNDS = {
    Studio = Color3.fromRGB(18, 20, 27), Dark = Color3.fromRGB(8, 10, 15),
    Slate = Color3.fromRGB(31, 34, 42), Violet = Color3.fromRGB(25, 19, 37),
  }
  local LIGHTING = {
    Studio = { Ambient = Color3.fromRGB(115, 115, 135), LightColor = Color3.fromRGB(255, 255, 255), Direction = Vector3.new(-0.5, -1, -0.7) },
    Soft = { Ambient = Color3.fromRGB(175, 175, 190), LightColor = Color3.fromRGB(230, 230, 255), Direction = Vector3.new(-0.2, -1, -0.4) },
    Contrast = { Ambient = Color3.fromRGB(65, 65, 85), LightColor = Color3.fromRGB(255, 255, 255), Direction = Vector3.new(-0.8, -0.7, -0.4) },
  }
  local holder = new("Frame", { BackgroundColor3 = COL.group, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ClipsDescendants = true }, parent)
  corner(holder, 10); stroke(holder, COL.line, 1, 0)
  local top = new("Frame", { BackgroundColor3 = COL.card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 36), ZIndex = 4 }, holder)
  new("TextLabel", { BackgroundTransparency = 1, Text = "CHARACTER PREVIEW", TextColor3 = COL.text, Font = Enum.Font.GothamBold, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(0.65, 0, 1, 0), ZIndex = 5 }, top)
  local liveBadge = new("Frame", { BackgroundColor3 = Color3.fromRGB(25, 48, 37), BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(48, 19), ZIndex = 5 }, top)
  corner(liveBadge, 5)
  new("Frame", { BackgroundColor3 = Color3.fromRGB(83, 217, 143), BorderSizePixel = 0, Position = UDim2.fromOffset(8, 7), Size = UDim2.fromOffset(5, 5), ZIndex = 6 }, liveBadge)
  new("TextLabel", { BackgroundTransparency = 1, Text = "LIVE", TextColor3 = Color3.fromRGB(151, 231, 181), Font = Enum.Font.GothamBold, TextSize = 9, Position = UDim2.fromOffset(17, 0), Size = UDim2.fromOffset(25, 19), ZIndex = 6 }, liveBadge)

  local vf = new("ViewportFrame", {
    BackgroundColor3 = BACKGROUNDS[previewSettings.Background or "Studio"], BackgroundTransparency = 0,
    BorderSizePixel = 0, Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 1, -64),
    Ambient = Color3.fromRGB(115, 115, 135), LightColor = Color3.fromRGB(255, 255, 255), LightDirection = Vector3.new(-0.5, -1, -0.7)
  }, holder)
  local world = new("WorldModel", {}, vf)
  local cam = new("Camera", { FieldOfView = 40 }, vf)
  vf.CurrentCamera = cam

  local rig
  local okRig, model = pcall(function() return Players:CreateHumanoidModelFromUserId(LocalPlayer.UserId) end)
  if okRig and model then
    rig = model
  else
    rig = new("Model", {}, nil)
    local function part(name, size, pos)
      return new("Part", { Name = name, Size = size, Position = pos, Anchored = true, CanCollide = false, Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(120, 120, 135) }, rig)
    end
    part("Head", Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 4.6, 0))
    part("Torso", Vector3.new(2, 2, 1), Vector3.new(0, 3, 0))
    part("Left Arm", Vector3.new(1, 2, 1), Vector3.new(-1.5, 3, 0))
    part("Right Arm", Vector3.new(1, 2, 1), Vector3.new(1.5, 3, 0))
    part("Left Leg", Vector3.new(1, 2, 1), Vector3.new(-0.5, 1, 0))
    part("Right Leg", Vector3.new(1, 2, 1), Vector3.new(0.5, 1, 0))
  end
  rig.Parent = world
  pcall(function() rig:PivotTo(CFrame.new(0, 0, 0)) end)
  local rigParts = collectParts(rig)
  for _, p in ipairs(rigParts) do p.CanCollide = false; p.CastShadow = true end
  local partMap = buildPartMap(rig, rigParts)
  local skEdges = partMap.UpperTorso and SKELETON_R15 or SKELETON_R6
  local center = Vector3.new(0, 2.5, 0)
  local baseRadius = 7
  local boundsFrame, boundsSize = getBounds(rig, rigParts)
  if boundsFrame and boundsSize then
    center = boundsFrame.Position
    baseRadius = math.max(boundsSize.Y * 1.85, 6.5)
  end
  local floorY = boundsFrame and (boundsFrame.Position.Y - boundsSize.Y * 0.5 - 0.08) or -0.08
  local platform = new("Part", {
    Name = "CortexPreviewPlatform", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 8, 8),
    CFrame = CFrame.new(0, floorY, 0) * CFrame.Angles(0, 0, math.rad(90)), Anchored = true,
    CanCollide = false, CastShadow = false, Material = Enum.Material.SmoothPlastic,
    Color = Color3.fromRGB(29, 31, 40), Transparency = 0
  }, world)
  local platformRing = new("Part", {
    Name = "CortexPreviewPlatformRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.14, 8.2, 8.2),
    CFrame = CFrame.new(0, floorY - 0.06, 0) * CFrame.Angles(0, 0, math.rad(90)), Anchored = true,
    CanCollide = false, CastShadow = false, Material = Enum.Material.SmoothPlastic,
    Color = accent, Transparency = 0.65
  }, world)

  local baseColors = {}
  for _, p in ipairs(rigParts) do baseColors[p] = p.Color end

  local overlay = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 1, -64), ZIndex = 5 }, holder)
  local pool = guiLinePool(overlay, 80, accent)
  local title = new("TextLabel", { BackgroundColor3 = COL.dark, BackgroundTransparency = 0.25, BorderSizePixel = 0, Text = "Preview", TextColor3 = COL.text, TextSize = 13, AutomaticSize = Enum.AutomaticSize.X, AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(0, 20), Position = UDim2.fromOffset(0, 8), ZIndex = 7 }, overlay)
  corner(title, 6); new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, title)
  local bottom = new("Frame", { BackgroundColor3 = COL.card, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 28), ZIndex = 10 }, holder)
  new("TextLabel", { BackgroundTransparency = 1, Text = isTouch and "DRAG TO ORBIT  ·  PINCH / ZOOM" or "DRAG TO ORBIT  ·  SCROLL TO ZOOM", TextColor3 = COL.muted, Font = Enum.Font.GothamMedium, TextSize = 9, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 1, 0), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 11 }, bottom)
  local surface = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 1, -64), Active = true, ZIndex = 8 }, holder)
  local resetBtn = new("TextButton", { BackgroundColor3 = COL.card, BackgroundTransparency = 0.1, BorderSizePixel = 0, Text = "", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -7, 0, 42), Size = UDim2.fromOffset(25, 25), ZIndex = 12 }, holder)
  corner(resetBtn, 7); makeIcon(resetBtn, "rotate-ccw", 13, COL.muted, UDim2.fromOffset(6, 6))
  local zoomIn = new("TextButton", { BackgroundColor3 = COL.card, BackgroundTransparency = 0.1, BorderSizePixel = 0, Text = "+", TextColor3 = COL.text, Font = Enum.Font.GothamBold, TextSize = 16, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -39, 0, 42), Size = UDim2.fromOffset(25, 25), ZIndex = 12 }, holder)
  corner(zoomIn, 7)
  local zoomOut = new("TextButton", { BackgroundColor3 = COL.card, BackgroundTransparency = 0.1, BorderSizePixel = 0, Text = "−", TextColor3 = COL.text, Font = Enum.Font.GothamBold, TextSize = 16, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -71, 0, 42), Size = UDim2.fromOffset(25, 25), ZIndex = 12 }, holder)
  corner(zoomOut, 7)

  local angle, targetAngle = 0, 0
  local pitch, targetPitch = 0.04, 0.04
  local rotating, lastX, lastY = false, 0, 0
  local function changeZoom(value) previewSettings.Zoom = math.clamp((previewSettings.Zoom or 1) + value, 0.65, 1.6) end
  surface.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
      rotating = true; lastX = i.Position.X; lastY = i.Position.Y
    end
  end)
  table.insert(conns, UIS.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then rotating = false end
  end))
  table.insert(conns, UIS.InputChanged:Connect(function(i)
    if rotating and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
      local x, y = i.Position.X, i.Position.Y
      targetAngle += (x - lastX) * 0.012
      targetPitch = math.clamp(targetPitch + (lastY - y) * 0.008, -0.5, 0.5)
      lastX = x; lastY = y
    end
    if i.UserInputType == Enum.UserInputType.MouseWheel then
      local mouse, pos, size = UIS:GetMouseLocation(), holder.AbsolutePosition, holder.AbsoluteSize
      local inside = mouse.X >= pos.X and mouse.X <= pos.X + size.X and mouse.Y >= pos.Y and mouse.Y <= pos.Y + size.Y
      if inside then changeZoom(-i.Position.Z * 0.08) end
    end
  end))
  onClick(resetBtn, function() targetAngle = 0; targetPitch = 0.04; previewSettings.Zoom = 1 end)
  onClick(zoomIn, function() changeZoom(-0.08) end)
  onClick(zoomOut, function() changeZoom(0.08) end)

  local initialLighting = LIGHTING[previewSettings.Lighting or "Studio"]
  vf.Ambient = initialLighting.Ambient; vf.LightColor = initialLighting.LightColor; vf.LightDirection = initialLighting.Direction
  pool.SetPreviewOption = function(key, value)
    previewSettings[key] = value
    if key == "Background" then
      vf.BackgroundColor3 = BACKGROUNDS[value] or BACKGROUNDS.Studio
    elseif key == "Lighting" then
      local lighting = LIGHTING[value] or LIGHTING.Studio
      vf.Ambient = lighting.Ambient; vf.LightColor = lighting.LightColor; vf.LightDirection = lighting.Direction
    elseif key == "ShowPlatform" then
      platform.Transparency = value and 0 or 1
      platformRing.Transparency = value and 0.65 or 1
    end
  end

  local conn = RunService.RenderStepped:Connect(function(dt)
    if previewSettings.AutoRotate and not rotating then targetAngle += dt * (previewSettings.RotationSpeed or 0.35) end
    angle += (targetAngle - angle) * math.clamp(dt * 10, 0, 1)
    pitch += (targetPitch - pitch) * math.clamp(dt * 10, 0, 1)
    local radius = baseRadius * (previewSettings.Zoom or 1)
    local horizontal = math.cos(pitch)
    local camPos = center + Vector3.new(math.sin(angle) * horizontal * radius, math.sin(pitch) * radius + 0.35, -math.cos(angle) * horizontal * radius)
    cam.CFrame = CFrame.lookAt(camPos, center); cam.Focus = CFrame.new(center)
    local W, H = overlay.AbsoluteSize.X, overlay.AbsoluteSize.Y
    if W < 8 or H < 8 then return end
    local o = getOptions()
    local color = o.Color
    if o.Rainbow then color = Color3.fromHSV((os.clock() * 0.12) % 1, 0.65, 1) end
    local fillMix = (1 - math.clamp(o.FillTransparency or 0.82, 0, 1)) * 0.9
    local fillColor = o.FillColor or color
    for p, base in pairs(baseColors) do
      local goal = o.Highlight == true and base:Lerp(fillColor, fillMix) or base
      if p.Color ~= goal then p.Color = goal end
    end
    local f, s = getBounds(rig, rigParts)
    pool.Begin()
    if f and s then
      local corners = getWorldCorners(f, s, table.create(8))
      local proj = table.create(8)
      local ok = true
      local mnX, mnY, mxX, mxY = math.huge, math.huge, -math.huge, -math.huge
      for i = 1, 8 do
        local p = previewProject(cam, corners[i], W, H)
        if not p then ok = false; break end
        proj[i] = p
        mnX = math.min(mnX, p.X); mnY = math.min(mnY, p.Y); mxX = math.max(mxX, p.X); mxY = math.max(mxY, p.Y)
      end
      if ok then
        local c, boxThickness = color, math.max(1, o.BoxThickness or 1.5)
        local bt = string.lower(tostring(o.BoxType or "Corners"))
        if bt == "2d" then
          local a, b, cc, d = Vector2.new(mnX, mnY), Vector2.new(mxX, mnY), Vector2.new(mxX, mxY), Vector2.new(mnX, mxY)
          pool.Draw(a, b, c, boxThickness, o.BoxTransparency); pool.Draw(b, cc, c, boxThickness, o.BoxTransparency)
          pool.Draw(cc, d, c, boxThickness, o.BoxTransparency); pool.Draw(d, a, c, boxThickness, o.BoxTransparency)
        elseif bt == "corners" or bt == "corner" then
          local hz, vt = (mxX - mnX) * 0.27, (mxY - mnY) * 0.27
          pool.Draw(Vector2.new(mnX, mnY), Vector2.new(mnX + hz, mnY), c, boxThickness, o.BoxTransparency)
          pool.Draw(Vector2.new(mnX, mnY), Vector2.new(mnX, mnY + vt), c, boxThickness, o.BoxTransparency)
          pool.Draw(Vector2.new(mxX - hz, mnY), Vector2.new(mxX, mnY), c, boxThickness, o.BoxTransparency)
          pool.Draw(Vector2.new(mxX, mnY), Vector2.new(mxX, mnY + vt), c, boxThickness, o.BoxTransparency)
          pool.Draw(Vector2.new(mnX, mxY - vt), Vector2.new(mnX, mxY), c, boxThickness, o.BoxTransparency)
          pool.Draw(Vector2.new(mnX, mxY), Vector2.new(mnX + hz, mxY), c, boxThickness, o.BoxTransparency)
          pool.Draw(Vector2.new(mxX, mxY - vt), Vector2.new(mxX, mxY), c, boxThickness, o.BoxTransparency)
          pool.Draw(Vector2.new(mxX - hz, mxY), Vector2.new(mxX, mxY), c, boxThickness, o.BoxTransparency)
        elseif bt == "3d" then
          for _, e in ipairs(BOX_3D_EDGES) do pool.Draw(proj[e[1]], proj[e[2]], c, boxThickness, o.BoxTransparency) end
        end
        if o.Skeleton then
          for _, e in ipairs(skEdges) do
            local a, b = partMap[e[1]], partMap[e[2]]
            if a and b then
              local pa, pb = previewProject(cam, a.Position, W, H), previewProject(cam, b.Position, W, H)
              if pa and pb then pool.Draw(pa, pb, c, math.max(1, o.SkeletonThickness or 1.25), o.SkeletonTransparency) end
            end
          end
        end
        if o.Tracer then
          local from = o.TracerOrigin == "Top" and Vector2.new(W * 0.5, 0)
            or o.TracerOrigin == "Center" and Vector2.new(W * 0.5, H * 0.5)
            or Vector2.new(W * 0.5, H)
          pool.Draw(from, Vector2.new((mnX + mxX) * 0.5, (mnY + mxY) * 0.5), c, math.max(1, o.TracerThickness or 1.25), o.TracerTransparency)
        end
        if o.HealthBar then
          local x = mnX - 5
          local hp = 0.65 + 0.3 * math.sin(os.clock() * 0.9)
          local hpColor = Color3.fromRGB(255, 80, 80):Lerp(Color3.fromRGB(120, 255, 140), hp)
          local hbt = math.max(1, o.HealthBarThickness or 2)
          pool.Draw(Vector2.new(x, mnY), Vector2.new(x, mxY), Color3.fromRGB(20, 20, 24), hbt + 1, 1)
          pool.Draw(Vector2.new(x, mxY - (mxY - mnY) * hp), Vector2.new(x, mxY), hpColor, hbt, 1)
        end
        title.Visible = o.Title == true
        title.TextColor3 = o.TitleColor or COL.text
        title.TextSize = o.TitleSize or 13
        local txt = o.TitleText
        if txt == nil then txt = o.TitleProperty == "Name" and LocalPlayer.Name or LocalPlayer.DisplayName end
        txt = tostring(o.TitlePrefix or "") .. tostring(txt) .. tostring(o.TitleSuffix or "")
        if o.ShowDistance then txt = txt .. "  [42 " .. (o.DistanceUnit or "studs") .. "]" end
        title.Text = txt
        title.Position = UDim2.fromOffset((mnX + mxX) * 0.5, math.max(2, mnY - (o.TitleOffset or 5) - 22))
      else
        title.Visible = false
      end
    end
    pool.Finish()
  end)
  table.insert(conns, conn)
  return holder, pool
end

--============================ SETTINGS GUI ====================--

function Library:CreateGui(espObject)
  if self._gui then pcall(function() self._gui:Destroy() end) end
  if self._guiConns then for _, c in ipairs(self._guiConns) do c:Disconnect() end end
  self._guiConns = {}
  local conns = self._guiConns
  local accent = GUI_DEFAULTS.GuiAccent
  local live = mergeTable(DEFAULTS, espObject and espObject.Config or {})
  live.Players = true
  local previewSettings = { AutoRotate = true, RotationSpeed = 0.35, Zoom = 1, Background = "Studio", Lighting = "Studio", ShowPlatform = true }

  local screen = new("ScreenGui", { Name = "CortexSettings", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 999, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
  protectGui(screen)
  screen.Parent = HiddenContainer
  self._gui = screen

  local root = new("Frame", { BackgroundColor3 = COL.bg, BorderSizePixel = 0, Position = UDim2.fromOffset(24, 60), Size = UDim2.fromOffset(720, 520), ClipsDescendants = true }, screen)
  corner(root, 10); stroke(root, COL.line, 1, 0)
  local scaleObj = new("UIScale", { Scale = 0.9 }, root)

  local function setIconTransparency(o, v) if o:IsA("ImageLabel") then o.ImageTransparency = v else o.TextTransparency = v end end

  --// Switch no estilo da library (bolinha com Back)
  local function makeSwitch(parent, pos)
    local pill = new("Frame", { BackgroundColor3 = COL.card, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = pos, Size = UDim2.fromOffset(34, 18), ZIndex = 3 }, parent)
    corner(pill, 9)
    local st = stroke(pill, COL.line, 1, 0)
    local ball = new("Frame", { BackgroundColor3 = COL.text, BorderSizePixel = 0, Size = UDim2.fromOffset(12, 12), Position = UDim2.fromOffset(3, 3), ZIndex = 4 }, pill)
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

  --// Header
  local header = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48) }, root)
  new("Frame", { BackgroundColor3 = COL.line, BackgroundTransparency = 0.7, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1), ZIndex = 2 }, header)
  local dragBar = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, 0), Active = true, ZIndex = 1 }, header)
  local logo = new("Frame", { BackgroundColor3 = accent, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(28, 24), Size = UDim2.fromOffset(26, 26), ZIndex = 2 }, header)
  corner(logo, 7)
  makeIcon(logo, "eye", 14, COL.dark, UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5)).ZIndex = 3
  new("TextLabel", { BackgroundTransparency = 1, Text = "Cortex", TextColor3 = COL.text, Font = Enum.Font.GothamBold, TextSize = 18, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(120, 26), ZIndex = 2 }, header)

  local enabledPill, paintEnabledSwitch = makeSwitch(header, UDim2.new(1, -52, 0.5, 0))
  local enabledHit = new("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 5 }, enabledPill)

  local closeBtn = new("TextButton", { BackgroundColor3 = Color3.fromRGB(255, 70, 70), BackgroundTransparency = 1, Text = "", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(28, 28), ZIndex = 3 }, header)
  corner(closeBtn, 5)
  local closeIc = makeIcon(closeBtn, "x", 15, COL.muted, UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
  closeIc.ZIndex = 4
  closeBtn.MouseEnter:Connect(function() tween(closeBtn, 0.15, { BackgroundTransparency = 0.85 }); setIconColor(closeIc, Color3.fromRGB(255, 70, 70)) end)
  closeBtn.MouseLeave:Connect(function() tween(closeBtn, 0.15, { BackgroundTransparency = 1 }); setIconColor(closeIc, COL.muted) end)

  --// Sidebar + corpo
  local sidebar = new("Frame", { BackgroundColor3 = COL.bg, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 48), Size = UDim2.new(0, 56, 1, -48) }, root)
  new("UIListLayout", { Padding = UDim.new(0, 10), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, sidebar)
  new("UIPadding", { PaddingTop = UDim.new(0, 16) }, sidebar)
  new("Frame", { BackgroundColor3 = COL.line, BackgroundTransparency = 0.75, BorderSizePixel = 0, Position = UDim2.fromOffset(56, 48), Size = UDim2.new(0, 1, 1, -48) }, root)
  local body = new("Frame", { BackgroundColor3 = COL.panel, BorderSizePixel = 0, Position = UDim2.fromOffset(57, 48), Size = UDim2.new(1, -57, 1, -48) }, root)
  local left = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 12), Size = UDim2.new(0, 276, 1, -24) }, body)
  local pages = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(300, 0), Size = UDim2.new(1, -300, 1, 0), ClipsDescendants = true }, body)

  local applyFns = {}
  local function apply()
    if espObject then espObject:SetOptions(live) end
    for _, fn in ipairs(applyFns) do fn() end
  end
  local function set(key, value) live[key] = value; apply() end
  local _, previewPool = buildPreview(left, function() return live end, accent, conns, previewSettings)
  table.insert(applyFns, function() previewPool.SetColor(live.Color) end)

  --// Abas
  local tabList, currentPage, current = {}, nil, nil

  local function selectTab(t)
    for _, o in ipairs(tabList) do
      local active = o == t
      o.Active = active
      o.Page.Visible = active
      tween(o.Btn, 0.15, { BackgroundTransparency = active and 0.92 or 1 })
      tween(o.Ind, 0.15, { BackgroundTransparency = active and 0 or 1, Size = UDim2.fromOffset(3, active and 30 or 0) })
      setIconTransparency(o.Icon, active and 0 or 0.6)
    end
    t.Page.Position = UDim2.fromOffset(0, 8)
    tween(t.Page, 0.3, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Quint)
  end

  local function newTab(name, desc, icon)
    local t = { Active = false }
    t.Btn = new("TextButton", { BackgroundColor3 = accent, BackgroundTransparency = 1, BorderSizePixel = 0, Text = "", Size = UDim2.new(1, -12, 0, 40) }, sidebar)
    corner(t.Btn, 6)
    t.Ind = new("Frame", { BackgroundColor3 = accent, BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(3, 0) }, t.Btn)
    corner(t.Ind, 2)
    t.Icon = makeIcon(t.Btn, icon, 20, accent, UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
    setIconTransparency(t.Icon, 0.6)
    t.Page = new("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 2, ScrollBarImageColor3 = COL.line, Visible = false }, pages)
    new("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12) }, t.Page)
    new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, t.Page)
    local hdr = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = -1 }, t.Page)
    new("TextLabel", { BackgroundTransparency = 1, Text = name, TextColor3 = COL.text, Font = Enum.Font.GothamBold, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 22) }, hdr)
    new("TextLabel", { BackgroundTransparency = 1, Text = desc, TextColor3 = COL.muted, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 0, 16) }, hdr)
    t.Btn.MouseEnter:Connect(function()
      if t.Active then return end
      tween(t.Btn, 0.15, { BackgroundTransparency = 0.96 }); setIconTransparency(t.Icon, 0.25)
    end)
    t.Btn.MouseLeave:Connect(function()
      if t.Active then return end
      tween(t.Btn, 0.15, { BackgroundTransparency = 1 }); setIconTransparency(t.Icon, 0.6)
    end)
    onClick(t.Btn, function() selectTab(t) end)
    table.insert(tabList, t)
    currentPage = t.Page
    return t
  end

  --// Groupbox colapsável
  local function group(title, icon)
    local box = new("Frame", { BackgroundColor3 = COL.group, BorderSizePixel = 0, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), ClipsDescendants = true }, currentPage)
    corner(box, 10); stroke(box, COL.line, 1, 0)
    new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, box)
    local head = new("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 1 }, box)
    makeIcon(head, icon, 16, accent, UDim2.fromOffset(12, 9))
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

  --// Elementos
  local function toggle(label, key, isPreview)
    local source = isPreview and previewSettings or live
    local r = new("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.new(1, 0, 0, 22) }, current)
    local lbl = new("TextLabel", { BackgroundTransparency = 1, Text = label, TextColor3 = COL.text, TextTransparency = 0.4, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -44, 1, 0) }, r)
    local _, paintSwitch = makeSwitch(r, UDim2.new(1, 0, 0.5, 0))
    local function paint(instant)
      local on = source[key] == true
      paintSwitch(on, instant)
      tween(lbl, 0.16, { TextTransparency = on and 0 or 0.4 })
    end
    paint(true)
    r.MouseEnter:Connect(function() if source[key] ~= true then tween(lbl, 0.12, { TextTransparency = 0.15 }) end end)
    r.MouseLeave:Connect(function() if source[key] ~= true then tween(lbl, 0.12, { TextTransparency = 0.4 }) end end)
    onClick(r, function()
      source[key] = not source[key]
      if isPreview then previewPool.SetPreviewOption(key, source[key]) else apply() end
      paint()
    end)
  end

  local function slider(label, key, min, max, fmt, isPreview)
    local source = isPreview and previewSettings or live
    local page = currentPage
    local r = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40) }, current)
    new("TextLabel", { BackgroundTransparency = 1, Text = label, TextColor3 = COL.text, TextTransparency = 0.4, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 18) }, r)
    local bar = new("TextButton", { BackgroundColor3 = COL.card, BorderSizePixel = 0, Text = "", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 18) }, r)
    corner(bar, 5); stroke(bar, COL.line, 1, 0)
    local fill = new("Frame", { BackgroundColor3 = accent, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1) }, bar)
    corner(fill, 5)
    local val = new("TextLabel", { BackgroundTransparency = 1, TextColor3 = COL.text, TextSize = 12, Size = UDim2.fromScale(1, 1), ZIndex = 3 }, bar)
    new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Color = COL.dark, Thickness = 1 }, val)
    local function paint(value)
      val.Text = fmt(value)
      tween(fill, 0.1, { Size = UDim2.fromScale(math.clamp((value - min) / (max - min), 0, 1), 1) }, Enum.EasingStyle.Quad)
    end
    local function update(value)
      source[key] = value
      paint(value)
      if isPreview then previewPool.SetPreviewOption(key, value) else apply() end
    end
    local function setX(x)
      local t = math.clamp((x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
      local v = min + (max - min) * t
      if key == "MaxDistance" or key == "TitleSize" or key == "TitleOffset" then v = math.floor(v + 0.5) end
      update(v)
    end
    paint(math.clamp(tonumber(source[key]) or max, min, max))
    local drag = false
    bar.InputBegan:Connect(function(i)
      if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        drag = true; page.ScrollingEnabled = false; setX(i.Position.X)
      end
    end)
    table.insert(conns, UIS.InputChanged:Connect(function(i)
      if drag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then setX(i.Position.X) end
    end))
    table.insert(conns, UIS.InputEnded:Connect(function(i)
      if drag and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
        drag = false; page.ScrollingEnabled = true
      end
    end))
  end

  local function dropdown(label, key, values, isPreview)
    local source = isPreview and previewSettings or live
    local function nameOf(v) return typeof(v) == "EnumItem" and v.Name or tostring(v) end
    local r = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), ClipsDescendants = true }, current)
    new("TextLabel", { BackgroundTransparency = 1, Text = label, TextColor3 = COL.text, TextTransparency = 0.4, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -150, 0, 26) }, r)
    local btn = new("TextButton", { BackgroundColor3 = COL.card, BorderSizePixel = 0, Text = "", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 1), Size = UDim2.fromOffset(140, 24) }, r)
    corner(btn, 5)
    local btnStroke = stroke(btn, COL.line, 1, 0)
    local shown = new("TextLabel", { BackgroundTransparency = 1, Text = nameOf(source[key]), TextColor3 = COL.text, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -30, 1, 0) }, btn)
    local chev = makeIcon(btn, "chevron-down", 14, COL.muted, UDim2.new(1, -6, 0.5, 0), Vector2.new(1, 0.5))
    local list = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, #values * 26) }, r)
    new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, list)
    local opts, open = {}, false
    local function refresh()
      for v, o in pairs(opts) do
        local sel = source[key] == v
        tween(o.Btn, 0.12, { BackgroundTransparency = sel and 0 or 1 })
        tween(o.Lbl, 0.12, { TextColor3 = sel and accent or COL.muted })
      end
    end
    local function setOpen(state)
      open = state
      tween(r, 0.22, { Size = UDim2.new(1, 0, 0, open and (30 + #values * 26 + 4) or 26) }, Enum.EasingStyle.Quint)
      tween(chev, 0.2, { Rotation = open and 180 or 0 })
      tween(btnStroke, 0.15, { Color = open and accent or COL.line })
    end
    for _, v in ipairs(values) do
      local ob = new("TextButton", { BackgroundColor3 = COL.card, BackgroundTransparency = 1, BorderSizePixel = 0, Text = "", Size = UDim2.new(1, 0, 0, 24) }, list)
      corner(ob, 5)
      local ol = new("TextLabel", { BackgroundTransparency = 1, Text = nameOf(v), TextColor3 = COL.muted, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 1, 0) }, ob)
      opts[v] = { Btn = ob, Lbl = ol }
      ob.MouseEnter:Connect(function()
        if source[key] ~= v then tween(ol, 0.1, { Position = UDim2.fromOffset(12, 0), TextColor3 = COL.text }) end
      end)
      ob.MouseLeave:Connect(function()
        tween(ol, 0.1, { Position = UDim2.fromOffset(8, 0), TextColor3 = source[key] == v and accent or COL.muted })
      end)
      onClick(ob, function()
        source[key] = v
        if isPreview then previewPool.SetPreviewOption(key, v) else apply() end
        shown.Text = nameOf(v)
        refresh(); setOpen(false)
      end)
    end
    refresh()
    onClick(btn, function() setOpen(not open) end)
  end

  local function colorRow()
    local r = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24) }, current)
    new("TextLabel", { BackgroundTransparency = 1, Text = "Color", TextColor3 = COL.text, TextTransparency = 0.4, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(0.3, 0, 1, 0) }, r)
    local sw = { accent, Color3.fromRGB(139, 92, 246), Color3.fromRGB(236, 72, 153), Color3.fromRGB(64, 156, 255), Color3.fromRGB(52, 211, 153), Color3.fromRGB(255, 176, 32) }
    local rings = {}
    local function mark() for c, ring in pairs(rings) do ring.Transparency = (live.Color == c) and 0 or 1 end end
    for i, c in ipairs(sw) do
      local s = new("TextButton", { Text = "", BackgroundColor3 = c, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -(i - 1) * 24, 0.5, 0), Size = UDim2.fromOffset(18, 18) }, r)
      corner(s, 6)
      rings[c] = stroke(s, COL.text, 1.5, 1)
      onClick(s, function() set("Color", c); mark() end)
    end
    mark()
  end

  --// Aba ESP
  local tabEsp = newTab("ESP", "Players, boxes, tracers and bones", "eye")
  group("General", "user")
  toggle("Players (all)", "Players")
  toggle("Include local", "IncludeLocalPlayer")
  toggle("Team color", "TeamColor")
  toggle("Rainbow", "Rainbow")
  colorRow()
  group("Box", "box")
  dropdown("Box type", "BoxType", { "Corners", "2D", "3D", "None" })
  slider("Thickness", "BoxThickness", 1, 5, function(v) return string.format("%.1f", v) end)
  slider("Transparency", "BoxTransparency", 0, 1, function(v) return string.format("%.2f", v) end)
  group("Tracer", "crosshair")
  toggle("Tracer", "Tracer")
  dropdown("Origin", "TracerOrigin", { "Bottom", "Center", "Top" })
  slider("Thickness", "TracerThickness", 1, 5, function(v) return string.format("%.1f", v) end)
  slider("Transparency", "TracerTransparency", 0, 1, function(v) return string.format("%.2f", v) end)
  group("Skeleton / Health", "activity")
  toggle("Skeleton", "Skeleton")
  slider("Skeleton thickness", "SkeletonThickness", 1, 5, function(v) return string.format("%.1f", v) end)
  slider("Skeleton transparency", "SkeletonTransparency", 0, 1, function(v) return string.format("%.2f", v) end)
  toggle("Health bar", "HealthBar")
  slider("Health thickness", "HealthBarThickness", 1, 5, function(v) return string.format("%.1f", v) end)

  --// Aba Visuals
  newTab("Visuals", "Highlight and title tags", "sparkles")
  group("Highlight", "sparkles")
  toggle("Highlight", "Highlight")
  slider("Fill transparency", "FillTransparency", 0, 1, function(v) return string.format("%.2f", v) end)
  slider("Outline transparency", "OutlineTransparency", 0, 1, function(v) return string.format("%.2f", v) end)
  dropdown("Depth", "DepthMode", { Enum.HighlightDepthMode.AlwaysOnTop, Enum.HighlightDepthMode.Occluded })
  group("Title", "type")
  toggle("Title", "Title")
  dropdown("Mode", "TitleMode", { "Drawing", "Billboard" })
  dropdown("Property", "TitleProperty", { "DisplayName", "Name" })
  slider("Size", "TitleSize", 10, 22, function(v) return tostring(v) end)
  slider("Title offset", "TitleOffset", 0, 20, function(v) return tostring(v) end)
  toggle("Text outline", "TitleOutline")
  toggle("Rich text", "TitleRichText")
  toggle("Distance", "ShowDistance")
  slider("Max distance", "MaxDistance", 50, 2000, function(v) return tostring(v) end)

  --// Aba Preview
  newTab("Preview", "Live character preview options", "sliders-horizontal")
  group("Preview", "monitor")
  toggle("Auto rotation", "AutoRotate", true)
  slider("Rotation speed", "RotationSpeed", 0, 1.5, function(v) return string.format("%.2f", v) end, true)
  slider("Camera distance", "Zoom", 0.65, 1.6, function(v) return string.format("%.2fx", v) end, true)
  dropdown("Background", "Background", { "Studio", "Dark", "Slate", "Violet" }, true)
  dropdown("Lighting", "Lighting", { "Studio", "Soft", "Contrast" }, true)
  toggle("Show platform", "ShowPlatform", true)

  selectTab(tabEsp)

  paintEnabledSwitch(live.Enabled == true, true)
  onClick(enabledHit, function()
    live.Enabled = not live.Enabled
    if espObject then espObject:SetEnabled(live.Enabled) end
    paintEnabledSwitch(live.Enabled == true)
  end)
  onClick(closeBtn, function() root.Visible = false end)

  local drag, ds, sp = false, nil, nil
  dragBar.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
      drag = true; ds = i.Position; sp = root.Position
    end
  end)
  table.insert(conns, UIS.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then drag = false end
  end))
  table.insert(conns, UIS.InputChanged:Connect(function(i)
    if drag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
      local d = i.Position - ds
      root.Position = UDim2.fromOffset(sp.X.Offset + d.X, sp.Y.Offset + d.Y)
    end
  end))
  table.insert(conns, UIS.InputBegan:Connect(function(i, gp)
    if gp then return end
    if i.KeyCode == GUI_DEFAULTS.GuiToggleKey then root.Visible = not root.Visible end
  end))
  if GUI_DEFAULTS.GuiMobileButton and isTouch then
    local fab = new("TextButton", { Text = "", BackgroundColor3 = COL.panel, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16), Size = UDim2.fromOffset(50, 50), ZIndex = 50 }, screen)
    corner(fab, 25); stroke(fab, accent, 1.5, 0.2)
    makeIcon(fab, "eye", 20, accent, UDim2.fromOffset(15, 15))
    onClick(fab, function() root.Visible = not root.Visible end)
  end

  local baseScale = 1
  local function applyScale()
    local cam = Workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    baseScale = GUI_DEFAULTS.GuiScale * (isTouch and 0.8 or 1)
    if GUI_DEFAULTS.GuiAutoScale then baseScale = baseScale * math.clamp(math.min(vp.X * 0.94 / 720, vp.Y * 0.85 / 520), 0.5, 1) end
    scaleObj.Scale = baseScale
  end
  applyScale()
  scaleObj.Scale = baseScale * 0.9
  tween(scaleObj, 0.35, { Scale = baseScale }, Enum.EasingStyle.Back)
  local cam = Workspace.CurrentCamera
  if cam then table.insert(conns, cam:GetPropertyChangedSignal("ViewportSize"):Connect(applyScale)) end
  apply()
  return screen
end

genv.Cortex = Library
return Library
