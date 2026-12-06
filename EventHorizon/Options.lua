-- Options.lua: in-game settings window for EventHorizon.
--   /eh          open or close this window
--   /eh toggle   turn EventHorizon on or off (the old /eh)
-- Also listed under Options > AddOns > EventHorizon.
--
-- Settings are saved per character in EventHorizonDB.ui and override the
-- values from config.lua. Changes apply immediately.
local _, ns = ...
local F = ns.forever

local KEYS = { 'width', 'height', 'spacing', 'scale', 'past', 'future', 'staticheight', 'hideIcons', 'backdrop', 'bgalpha' }
local defaults

local function db()
  EventHorizonDB.ui = EventHorizonDB.ui or {}
  return EventHorizonDB.ui
end

local function captureDefaults()
  if defaults then return end
  local c = ns.config
  defaults = {
    width = c.width or 150,
    height = c.height or 18,
    spacing = c.spacing or 0,
    scale = c.scale or 1,
    past = math.abs(c.past or -3),
    future = math.abs(c.future or 9),
    staticheight = c.staticheight or 0,
    staticframes = c.staticframes,
    hideIcons = c.hideIcons and true or false,
    backdrop = c.backdrop and true or false,
    bgalpha = (ns.colors and ns.colors.bgcolor and ns.colors.bgcolor[4]) or 0.6,
    idleBars = 'hide',   -- 'show', 'fade' (keep its place) or 'hide' (fade, then close the gap)
    fadeDelay = 3,       -- seconds with nothing going on before a bar fades
    fadeFrame = true,    -- fade the whole frame when every bar is idle
    idleAlpha = 0,       -- opacity of the whole frame when idle
    snap = true,         -- snap to the screen centre and other frames while dragging
    exactCooldowns = true, -- draw cooldowns exactly in combat (Exact.lua)
    refreshZone = true,    -- highlight the end of DoTs/HoTs/buffs (Refresh.lua)
    cooldownPulse = true,  -- the icon pulses when a cooldown is ready (Pulse.lua)
    hideObjectives = false, -- hide Blizzard's "All Objectives" tracker (Objectives.lua)
    cdmMirror = false,     -- exact DoTs/buffs in combat from Blizzard's Cooldown Manager (Mirror.lua)
    lagZone = 'ping',    -- shaded zone before the end of casts and the GCD: 'off', 'ping' or 'queue'
  }
end

-- Current value of a setting (saved override, else config.lua).
local function get(key)
  captureDefaults()
  local v = db()[key]
  if v == nil then v = defaults[key] end
  return v
end

-- Copy the saved overrides into ns.config (and the colour table).
function ns:ApplyUISettings()
  captureDefaults()
  local c = ns.config
  c.width = get('width')
  c.height = get('height')
  c.spacing = get('spacing')
  c.scale = get('scale')
  c.past = -math.abs(get('past'))
  c.future = math.abs(get('future'))
  local sh = get('staticheight')
  if sh and sh > 0 then
    c.staticheight = sh
    c.staticframes = (db().staticheight and 1) or defaults.staticframes
  else
    c.staticheight = nil
  end
  c.hideIcons = get('hideIcons')
  c.backdrop = get('backdrop')
  if ns.colors and type(ns.colors.bgcolor) == 'table' then
    ns.colors.bgcolor[4] = get('bgalpha')
  end
end

-- Apply the overrides before EventHorizon reads its config at login.
local origApplyConfig = ns.ApplyConfig
function ns:ApplyConfig(...)
  if EventHorizonDB then F.Try(ns.ApplyUISettings, ns) end
  return origApplyConfig(self, ...)
end

-- Re-layout the running frame after a change.
function ns:ApplyLayout()
  if not ns.isReady then return end
  local c, vars, mf = ns.config, ns.vars, ns.mainframe
  vars.past = -math.abs(c.past or -3)
  vars.future = math.abs(c.future or 9)
  if vars.future - vars.past < 1 then vars.future = vars.past + 1 end
  vars.barheight = c.height or 18
  vars.barwidth = c.width or 150
  vars.barspacing = c.spacing or 0
  vars.scale = 1 / (vars.future - vars.past)

  if ns.KeepPosition then
    ns.KeepPosition(function() mf:SetScale(c.scale or 1) end)
  else
    mf:SetScale(c.scale or 1)
  end
  local es = mf:GetEffectiveScale()
  if es and es > 0 then vars.onepixelwide = 1 / es end
  mf:SetWidth(vars.barwidth + (c.hideIcons and 0 or c.height))
  ns:SetupStyleFrame()
  if c.backdrop and ns.styleframe then ns.styleframe:Show() end
  local sor = c.stackOnRight
  for _, sf in pairs(ns.frames.frames) do
    if sf.icon then sf.icon:SetShown(not c.hideIcons) end
    if sf.stacks then
      local sfi = c.hideIcons
      sf.stacks:ClearAllPoints()
      sf.stacks:SetPoint((sfi and not sor) and 'BOTTOMLEFT' or 'BOTTOMRIGHT', (sfi or sor) and sf or sf.icon,
        (sfi and not sor) and 'BOTTOMLEFT' or 'BOTTOMRIGHT')
    end
  end
  if #ns.frames.shown > 0 then
    ns:SetFrameDimensions()
  else
    vars.nowleft = -vars.past / (vars.future - vars.past) * vars.barwidth - 0.5 + (c.hideIcons and 0 or c.height)
  end
  if ns.frames.nowIndicator then
    ns.frames.nowIndicator:SetPoint('TOPLEFT', mf, 'TOPLEFT', vars.nowleft, 0)
    ns.frames.nowIndicator:SetWidth(vars.onepixelwide)
  end
  if ns.frames.gcd then
    if c.gcdStyle == 'line' then
      ns.frames.gcd:SetWidth(vars.onepixelwide)
    else
      ns.frames.gcd:SetPoint('LEFT', mf, 'LEFT', vars.nowleft, 0)
    end
  end
  if ns.UpdateMover then ns.UpdateMover() end
end

------------------------------------------------------------------------
-- Moving: hold Alt and drag the frame with the left mouse button.
-- The frame only takes the mouse while Alt is held, so it never blocks
-- clicks otherwise. "Lock position" turns this off.
------------------------------------------------------------------------
local altWatch, glow

local function savePoint()
  local h = EventHorizonHandle
  if not h then return end
  local a, b, c, d, e = h:GetPoint(1)
  if type(b) == 'table' then b = b.GetName and b:GetName() or 'UIParent' end
  EventHorizonDB.point = { a, b or 'UIParent', c, d, e }
end

local function canMove()
  return EventHorizonHandle and not EventHorizonDB.isLocked
end

-- Rectangle of a frame in UIParent units: left, right, bottom, top.
local function rectOf(f)
  local ok, l, b, w, h = pcall(f.GetRect, f)
  if not ok or not l or not w then return end
  local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
  return l * k, (l + w) * k, b * k, (b + h) * k
end

-- Frames to snap to: Blizzard's Edit Mode frames plus the usual UI frames.
local SNAP_NAMES = { 'PlayerFrame', 'TargetFrame', 'FocusFrame', 'PetFrame', 'MainMenuBar', 'MainActionBar',
  'MultiBarBottomLeft', 'MultiBarBottomRight', 'MultiBarRight', 'MultiBarLeft', 'MultiBar5', 'MultiBar6', 'MultiBar7',
  'StanceBar', 'PetActionBar', 'PossessActionBar', 'PlayerCastingBarFrame', 'CastingBarFrame', 'MinimapCluster',
  'ChatFrame1', 'ObjectiveTrackerFrame', 'BuffFrame', 'DebuffFrame', 'PartyFrame', 'CompactRaidFrameContainer',
  'MicroMenuContainer', 'BagsBar', 'MainStatusTrackingBarContainer', 'EncounterBar', 'ExtraAbilityContainer' }

local function isOurs(f)
  local mf = ns.mainframe
  while f do
    if f == mf then return true end
    local ok, p = pcall(f.GetParent, f)
    if not ok then return false end
    f = p
  end
  return false
end

local function snapTargets()
  local W, H = UIParent:GetWidth(), UIParent:GetHeight()
  local xs = { { W / 2, true }, { 0 }, { W } } -- { position, is the screen centre }
  local ys = { { H / 2, true }, { 0 }, { H } }
  local seen, frames = {}, {}
  local em = EditModeManagerFrame
  if em and type(em.registeredSystemFrames) == 'table' then
    for _, f in pairs(em.registeredSystemFrames) do frames[#frames + 1] = f end
  end
  for _, n in ipairs(SNAP_NAMES) do
    if _G[n] then frames[#frames + 1] = _G[n] end
  end
  for _, f in ipairs(frames) do
    if type(f) == 'table' and not seen[f] then
      seen[f] = true
      local ok, vis = pcall(function() return f:IsVisible() and not (f.IsForbidden and f:IsForbidden()) end)
      if ok and vis and not isOurs(f) then
        local l, r, b, t = rectOf(f)
        if l and r - l > 4 and t - b > 4 and r - l < W * 0.9 then
          xs[#xs + 1] = { l }; xs[#xs + 1] = { r }; xs[#xs + 1] = { (l + r) / 2 }
          ys[#ys + 1] = { b }; ys[#ys + 1] = { t }; ys[#ys + 1] = { (b + t) / 2 }
        end
      end
    end
  end
  return xs, ys
end

-- Closest snap within reach: returns the shift and the target line, or 0.
local SNAP = 10
local function bestSnap(mine, targets)
  local best, line, centre = SNAP + 1, nil, nil
  for _, m in ipairs(mine) do
    for _, t in ipairs(targets) do
      local d = t[1] - m
      if math.abs(d) < math.abs(best) then best, line, centre = d, t[1], t[2] end
    end
  end
  if line then return best, line, centre end
  return 0
end

-- Guides: centre lines while dragging, bright lines where it snaps, and a readout.
local guides
local function makeGuides()
  guides = CreateFrame('Frame', nil, UIParent)
  guides:SetAllPoints(UIParent)
  guides:SetFrameStrata('FULLSCREEN_DIALOG')
  local function line(r, g, b, a)
    local t = guides:CreateTexture(nil, 'OVERLAY')
    t:SetColorTexture(r, g, b, a)
    return t
  end
  guides.cv = line(1, 1, 1, 0.35)
  guides.cv:SetPoint('TOP'); guides.cv:SetPoint('BOTTOM'); guides.cv:SetWidth(1)
  guides.ch = line(1, 1, 1, 0.35)
  guides.ch:SetPoint('LEFT'); guides.ch:SetPoint('RIGHT'); guides.ch:SetHeight(1)
  guides.sv = line(1, 0.82, 0, 0.9); guides.sv:SetWidth(2)
  guides.sh = line(1, 0.82, 0, 0.9); guides.sh:SetHeight(2)
  guides.text = guides:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightLarge')
  guides.text:SetPoint('TOP', 0, -120)
  guides:Hide()
end

local function placeHandle(l, b, drag)
  local h = EventHorizonHandle
  local k = h:GetEffectiveScale() / UIParent:GetEffectiveScale()
  h:ClearAllPoints()
  h:SetPoint('BOTTOMLEFT', UIParent, 'BOTTOMLEFT', (l + drag.dx) / k, (b + drag.dy) / k)
end

local drag
local function dragUpdate()
  local mf = ns.mainframe
  local u = UIParent:GetEffectiveScale()
  local cx, cy = GetCursorPosition()
  cx, cy = cx / u, cy / u
  local W, H = UIParent:GetWidth(), UIParent:GetHeight()
  local w, h = drag.w, drag.h
  local l, b = cx + drag.gx, cy + drag.gy
  guides.sv:Hide(); guides.sh:Hide()
  if get('snap') and not IsShiftKeyDown() then
    local sx, lx = bestSnap({ l, l + w, l + w / 2 }, drag.xs)
    local sy, ly = bestSnap({ b, b + h, b + h / 2 }, drag.ys)
    l, b = l + sx, b + sy
    if lx then
      guides.sv:ClearAllPoints()
      guides.sv:SetPoint('TOP', UIParent, 'TOPLEFT', lx, 0)
      guides.sv:SetPoint('BOTTOM', UIParent, 'BOTTOMLEFT', lx, 0)
      guides.sv:Show()
    end
    if ly then
      guides.sh:ClearAllPoints()
      guides.sh:SetPoint('LEFT', UIParent, 'BOTTOMLEFT', 0, ly)
      guides.sh:SetPoint('RIGHT', UIParent, 'BOTTOMRIGHT', 0, ly)
      guides.sh:Show()
    end
  end
  l = math.max(0, math.min(W - w, l))
  b = math.max(0, math.min(H - h, b))
  placeHandle(l, b, drag)
  guides.text:SetFormattedText('X %+d   Y %+d  (from the screen centre)\nShift: no snapping',
    math.floor(l + w / 2 - W / 2 + 0.5), math.floor(b + h / 2 - H / 2 + 0.5))
end

local function startMoving()
  local mf, h = ns.mainframe, EventHorizonHandle
  local l, r, b, t = rectOf(mf)
  local hl, _, hb = rectOf(h)
  if not (l and hl) then
    -- No layout yet: plain drag.
    h:StartMoving()
    mf.ehMoving = 'plain'
    return
  end
  if not guides then makeGuides() end
  local u = UIParent:GetEffectiveScale()
  local cx, cy = GetCursorPosition()
  cx, cy = cx / u, cy / u
  local xs, ys = snapTargets()
  drag = { dx = hl - l, dy = hb - b, gx = l - cx, gy = b - cy, w = r - l, h = t - b, xs = xs, ys = ys }
  mf.ehMoving = true
  guides:SetScript('OnUpdate', function() F.Try(dragUpdate) end)
  guides:Show()
  dragUpdate()
end

local function stopMoving()
  local mf = ns.mainframe
  if not (mf and mf.ehMoving) then return end
  if mf.ehMoving == 'plain' then EventHorizonHandle:StopMovingOrSizing() end
  mf.ehMoving = nil
  if guides then
    guides:SetScript('OnUpdate', nil)
    guides:Hide()
  end
  savePoint()
end

-- Run fn (which changes the frame's scale) and keep the top-left corner where it was.
function ns.KeepPosition(fn)
  local mf, h = ns.mainframe, EventHorizonHandle
  if not (mf and h) then fn() return end
  local l, _, _, t = rectOf(mf)
  fn()
  if not l then return end
  local l2, _, b2, t2 = rectOf(mf)
  local hl, _, hb = rectOf(h)
  if not (l2 and hl) then return end
  placeHandle(l, t - (t2 - b2), { dx = hl - l2, dy = hb - b2 })
  savePoint()
end

-- Centre the frame on the screen: axis 'x' (left-right) or 'y' (up-down).
function ns:CenterFrame(axis)
  local mf, h = ns.mainframe, EventHorizonHandle
  if not (mf and h) then return end
  local l, r, b, t = rectOf(mf)
  local hl, _, hb = rectOf(h)
  if not (l and hl) then return end
  local d = { dx = hl - l, dy = hb - b }
  if axis == 'x' then
    l = UIParent:GetWidth() / 2 - (r - l) / 2
  else
    b = UIParent:GetHeight() / 2 - (t - b) / 2
  end
  placeHandle(l, b, d)
  savePoint()
end

local function updateMouse()
  local mf = ns.mainframe
  if not mf then return end
  local on = canMove() and IsAltKeyDown() and true or false
  if not on then stopMoving() end
  mf:EnableMouse(on)
  if glow then glow:SetShown(on and mf:IsMouseOver()) end
end

function ns.UpdateMover() updateMouse() end

local function setupAltDrag()
  local mf = ns.mainframe
  if altWatch or not mf then return end
  glow = mf:CreateTexture(nil, 'OVERLAY')
  glow:SetAllPoints()
  glow:SetColorTexture(0.3, 0.6, 1, 0.25)
  glow:Hide()
  mf:SetScript('OnMouseDown', function(self, button)
    if button == 'LeftButton' and canMove() and IsAltKeyDown() then
      F.Try(startMoving)
    end
  end)
  mf:SetScript('OnMouseUp', function() stopMoving() end)
  mf:SetScript('OnEnter', function(self)
    if glow then glow:SetShown(canMove() and IsAltKeyDown()) end
    if canMove() and GameTooltip then
      GameTooltip:SetOwner(self, 'ANCHOR_TOP')
      GameTooltip:SetText('EventHorizon: Alt + drag to move')
      GameTooltip:Show()
    end
  end)
  mf:SetScript('OnLeave', function()
    if glow then glow:Hide() end
    if GameTooltip then GameTooltip:Hide() end
  end)
  mf:EnableMouse(false)
  altWatch = CreateFrame('Frame')
  altWatch:RegisterEvent('MODIFIER_STATE_CHANGED')
  altWatch:SetScript('OnEvent', function() F.Try(updateMouse) end)
  -- The old tiny drag handle is replaced by Alt + drag; it stays as the
  -- invisible anchor of the frame.
  if EventHorizonHandle then
    EventHorizonHandle:Show()
    EventHorizonHandle:SetAlpha(0)
    EventHorizonHandle:EnableMouse(false)
  end
end

function ns:SetLocked(locked)
  if not EventHorizonHandle then
    print('EventHorizon: the frame is anchored by config.anchor and cannot be dragged.')
    return
  end
  EventHorizonDB.isLocked = locked and true or nil
  updateMouse()
end

function ns:ResetPosition()
  if not EventHorizonHandle then return end
  EventHorizonHandle:ClearAllPoints()
  EventHorizonHandle:SetPoint('CENTER', UIParent, 'CENTER', 0, 0)
  EventHorizonDB.point = { 'CENTER', 'UIParent', 'CENTER', 0, 0 }
end

------------------------------------------------------------------------
-- Widgets
------------------------------------------------------------------------
local function round(v, step)
  return math.floor(v / step + 0.5) * step
end

local function fmtNum(step)
  if step >= 1 then return function(v) return string.format('%d', v) end end
  if step >= 0.1 then return function(v) return string.format('%.1f', v) end end
  return function(v) return string.format('%.2f', v) end
end

local widgets = {}

local function Slider(parent, label, key, min, max, step, onSet)
  local fmt = fmtNum(step)
  local f = CreateFrame('Frame', nil, parent)
  f:SetSize(330, 42)
  f.label = f:CreateFontString(nil, 'ARTWORK', 'GameFontNormal')
  f.label:SetPoint('TOPLEFT', 0, 0)
  f.label:SetText(label)

  local s = CreateFrame('Slider', nil, f, 'BackdropTemplate')
  s:SetOrientation('HORIZONTAL')
  s:SetSize(230, 16)
  s:SetPoint('TOPLEFT', 0, -18)
  s:SetBackdrop({ bgFile = 'Interface\\Buttons\\UI-SliderBar-Background', edgeFile = 'Interface\\Buttons\\UI-SliderBar-Border',
    tile = true, tileSize = 8, edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 } })
  s:SetThumbTexture('Interface\\Buttons\\UI-SliderBar-Button-Horizontal')
  s:SetMinMaxValues(min, max)
  s:SetValueStep(step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouseWheel(true)

  local eb = CreateFrame('EditBox', nil, f, 'InputBoxTemplate')
  eb:SetSize(56, 20)
  eb:SetPoint('LEFT', s, 'RIGHT', 14, 0)
  eb:SetAutoFocus(false)
  eb:SetJustifyH('CENTER')

  local function commit(v)
    v = math.max(min, math.min(max, round(v, step)))
    db()[key] = v
    if onSet then onSet(v) end
    F.Try(ns.ApplyUISettings, ns)
    F.Try(ns.ApplyLayout, ns)
    return v
  end

  s:SetScript('OnValueChanged', function(_, v)
    if f.updating then return end
    v = commit(v)
    eb:SetText(fmt(v))
  end)
  s:SetScript('OnMouseWheel', function(self, delta)
    self:SetValue(self:GetValue() + delta * step)
  end)
  eb:SetScript('OnEnterPressed', function(self)
    local v = tonumber(self:GetText())
    if v then
      v = commit(v)
      f.updating = true; s:SetValue(v); f.updating = false
    end
    self:SetText(fmt(get(key)))
    self:ClearFocus()
  end)
  eb:SetScript('OnEscapePressed', function(self) self:SetText(fmt(get(key))); self:ClearFocus() end)

  f.Refresh = function()
    f.updating = true
    s:SetValue(get(key))
    eb:SetText(fmt(get(key)))
    f.updating = false
  end
  widgets[#widgets + 1] = f
  return f
end

local function Check(parent, label, getter, setter)
  local cb = CreateFrame('CheckButton', nil, parent, 'UICheckButtonTemplate')
  cb:SetSize(26, 26)
  cb.label = cb:CreateFontString(nil, 'ARTWORK', 'GameFontHighlight')
  cb.label:SetPoint('LEFT', cb, 'RIGHT', 2, 1)
  cb.label:SetText(label)
  cb:SetScript('OnClick', function(self)
    setter(self:GetChecked() and true or false)
  end)
  cb.Refresh = function() cb:SetChecked(getter() and true or false) end
  widgets[#widgets + 1] = cb
  return cb
end

local function Button(parent, label, width, onClick)
  local b = CreateFrame('Button', nil, parent, 'UIPanelButtonTemplate')
  b:SetSize(width, 24)
  b:SetText(label)
  b:SetScript('OnClick', onClick)
  return b
end

------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------
local win, barwin

local function setKey(key)
  return function(v)
    db()[key] = v
    F.Try(ns.ApplyUISettings, ns)
    F.Try(ns.ApplyLayout, ns)
  end
end

local function createWindow()
  win = CreateFrame('Frame', 'EventHorizonOptions', UIParent, 'BackdropTemplate')
  win:SetSize(740, 698)
  win:SetPoint('CENTER')
  win:SetFrameStrata('DIALOG')
  win:SetToplevel(true)
  win:SetClampedToScreen(true)
  win:SetBackdrop({ bgFile = 'Interface\\DialogFrame\\UI-DialogBox-Background', edgeFile = 'Interface\\DialogFrame\\UI-DialogBox-Border',
    tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
  win:EnableMouse(true)
  win:SetMovable(true)
  win:RegisterForDrag('LeftButton')
  win:SetScript('OnDragStart', win.StartMoving)
  win:SetScript('OnDragStop', win.StopMovingOrSizing)
  tinsert(UISpecialFrames, 'EventHorizonOptions') -- Esc closes it

  local title = win:CreateFontString(nil, 'ARTWORK', 'GameFontNormalLarge')
  title:SetPoint('TOP', 0, -18)
  title:SetText('EventHorizon')

  local close = CreateFrame('Button', nil, win, 'UIPanelCloseButton')
  close:SetPoint('TOPRIGHT', -6, -6)

  local x, y = 24, -48

  -- Position
  local moveHint = win:CreateFontString(nil, 'ARTWORK', 'GameFontHighlight')
  moveHint:SetPoint('TOPLEFT', x, y)
  moveHint:SetText('Move: hold Alt and drag EventHorizon')
  y = y - 22
  local lockcb = Check(win, 'Lock position', function() return EventHorizonDB.isLocked end,
    function(v) ns:SetLocked(v) end)
  lockcb:SetPoint('TOPLEFT', x - 4, y)
  local reset = Button(win, 'Reset position', 130, function() ns:ResetPosition() end)
  reset:SetPoint('TOPLEFT', x + 200, y)
  y = y - 34

  local center1 = Button(win, 'Centre left-right', 150, function() ns:CenterFrame('x') end)
  center1:SetPoint('TOPLEFT', x + 360, -70)
  local center2 = Button(win, 'Centre up-down', 150, function() ns:CenterFrame('y') end)
  center2:SetPoint('LEFT', center1, 'RIGHT', 10, 0)
  local snapcb = Check(win, 'Snap to the screen centre and other frames (Shift while dragging: off)',
    function() return get('snap') end, setKey('snap'))
  snapcb:SetPoint('TOPLEFT', x + 356, -100)
  snapcb.label:SetWidth(300)
  snapcb.label:SetJustifyH('LEFT')

  -- Idle (right column)
  local rx, ry = x + 360, -150
  local idleTitle = win:CreateFontString(nil, 'ARTWORK', 'GameFontNormal')
  idleTitle:SetPoint('TOPLEFT', rx, ry)
  idleTitle:SetText('When a spell has nothing going on')
  ry = ry - 24
  local modes = { show = 'Always show the bar', fade = 'Fade the bar out (keeps its place)', hide = 'Fade the bar out and close the gap' }
  local order = { 'show', 'fade', 'hide' }
  for _, m in ipairs(order) do
    local cb = Check(win, modes[m], function() return get('idleBars') == m end, function()
      db().idleBars = m
      ns:RefreshOptions()
    end)
    cb:SetPoint('TOPLEFT', rx - 4, ry)
    ry = ry - 26
  end
  ry = ry - 6
  local fd = Slider(win, 'Fade after (seconds)', 'fadeDelay', 0.5, 15, 0.5)
  fd:SetPoint('TOPLEFT', rx, ry); ry = ry - 52
  local ff = Check(win, 'Fade the whole frame when every bar is idle', function() return get('fadeFrame') end, setKey('fadeFrame'))
  ff:SetPoint('TOPLEFT', rx - 4, ry); ry = ry - 32
  local ia = Slider(win, 'Whole frame opacity when idle', 'idleAlpha', 0, 1, 0.05)
  ia:SetPoint('TOPLEFT', rx, ry); ry = ry - 52
  ry = ry - 4
  local exactcb = Check(win, 'Exact cooldowns in combat', function() return get('exactCooldowns') end,
    function(v) db().exactCooldowns = v end)
  exactcb:SetPoint('TOPLEFT', rx - 4, ry); ry = ry - 26
  local refreshcb = Check(win, 'Refresh zone at the end of DoTs, HoTs and buffs', function() return get('refreshZone') end,
    function(v) db().refreshZone = v end)
  refreshcb:SetPoint('TOPLEFT', rx - 4, ry); ry = ry - 26
  local pulsecb = Check(win, 'Pulse the icon when a cooldown is ready', function() return get('cooldownPulse') end,
    function(v) db().cooldownPulse = v end)
  pulsecb:SetPoint('TOPLEFT', rx - 4, ry); ry = ry - 26
  local cdmcb = Check(win, 'Exact DoTs and buffs from the Cooldown Manager', function() return get('cdmMirror') end,
    function(v)
      db().cdmMirror = v
      if v and ns.mirror then F.Try(ns.mirror.Report) end
    end)
  cdmcb:SetPoint('TOPLEFT', rx - 4, ry); ry = ry - 26
  local objcb = Check(win, 'Hide the "All Objectives" tracker', function() return get('hideObjectives') end,
    function(v)
      db().hideObjectives = v
      if ns.objectives then F.Try(ns.objectives.Apply) end
    end)
  objcb:SetPoint('TOPLEFT', rx - 4, ry); ry = ry - 30
  local lagTitle = win:CreateFontString(nil, 'ARTWORK', 'GameFontNormal')
  lagTitle:SetPoint('TOPLEFT', rx, ry)
  lagTitle:SetText('Lag zone (end of cast and GCD)')
  ry = ry - 24
  local lagModes = { off = 'Off', ping = 'As wide as your ping', queue = 'As wide as the spell queue window' }
  for _, m in ipairs({ 'off', 'ping', 'queue' }) do
    local cb = Check(win, lagModes[m], function() return get('lagZone') == m end, function()
      db().lagZone = m
      ns:RefreshOptions()
    end)
    cb:SetPoint('TOPLEFT', rx - 4, ry)
    ry = ry - 26
  end
  ry = ry - 8
  local altHint = win:CreateFontString(nil, 'ARTWORK', 'GameFontDisableSmall')
  altHint:SetPoint('TOPLEFT', rx, ry)
  altHint:SetText('Hold Alt to see everything while it is faded.')

  -- Size
  local sliders = {
    { 'Bar width', 'width', 100, 1000, 5 },
    { 'Bar height', 'height', 8, 60, 1 },
    { 'Space between bars', 'spacing', 0, 20, 1 },
    { 'Scale', 'scale', 0.5, 2, 0.05 },
    { 'Seconds shown in the past', 'past', 0, 10, 0.5 },
    { 'Seconds shown in the future', 'future', 3, 40, 1 },
    { 'Fixed total height (0 = grows with the bars)', 'staticheight', 0, 600, 5 },
    { 'Background opacity', 'bgalpha', 0, 1, 0.05 },
  }
  for _, d in ipairs(sliders) do
    local s = Slider(win, d[1], d[2], d[3], d[4], d[5])
    s:SetPoint('TOPLEFT', x, y)
    y = y - 46
  end

  -- Switches
  local cb1 = Check(win, 'Show background and border', function() return get('backdrop') end, setKey('backdrop'))
  cb1:SetPoint('TOPLEFT', x - 4, y); y = y - 28
  local cb2 = Check(win, 'Show spell icons', function() return not get('hideIcons') end,
    function(v) setKey('hideIcons')(not v) end)
  cb2:SetPoint('TOPLEFT', x - 4, y); y = y - 28
  local cb3 = Check(win, 'Hide when out of combat and no target',
    function() return EventHorizonDB.redshift and EventHorizonDB.redshift.isActive == true end,
    function(v)
      if not (ns.modules and ns.modules.redshift and EventHorizonDB.redshift) then return end
      if v then ns:ActivateModule('redshift') else ns:DeactivateModule('redshift') end
      if not v and ns.isActive and ns.mainframe and #ns.frames.shown > 0 then ns.mainframe:Show() end
    end)
  cb3:SetPoint('TOPLEFT', x - 4, y); y = y - 28
  local cb4 = Check(win, 'EventHorizon on', function() return ns.isActive end, function(v)
    if v then
      ns:Activate()
      ns:CheckTalents()
    else
      ns:Deactivate()
    end
    EventHorizonDB.isActive = ns.isActive
  end)
  cb4:SetPoint('TOPLEFT', x - 4, y); y = y - 36

  local chooseBars = Button(win, 'Choose bars...', 150, function() ns:ToggleBarList() end)
  chooseBars:SetPoint('TOPLEFT', x, y)
  y = y - 32

  local resetAll = Button(win, 'Reset all to defaults', 180, function()
    local hiddenBars = db().hiddenBars
    EventHorizonDB.ui = { hiddenBars = hiddenBars } -- bar choices are kept
    F.Try(ns.ApplyUISettings, ns)
    F.Try(ns.ApplyLayout, ns)
    ns:RefreshOptions()
  end)
  resetAll:SetPoint('TOPLEFT', x, y)

  local hint = win:CreateFontString(nil, 'ARTWORK', 'GameFontDisableSmall')
  hint:SetPoint('BOTTOM', 0, 18)
  hint:SetText('/eh opens this window, /eh off and /eh on turn EventHorizon off and on')

  win:SetScript('OnShow', function() ns:RefreshOptions() end)
  win:Hide()
end

function ns:RefreshOptions()
  for _, w in ipairs(widgets) do F.Try(w.Refresh) end
end

function ns:ToggleOptions(show)
  if not ns.isReady then
    print('EventHorizon is not loaded for this character yet.')
    return
  end
  if not win then createWindow() end
  if show == nil then show = not win:IsShown() end
  win:SetShown(show)
end

------------------------------------------------------------------------
-- Choose bars: tick the bars to show
------------------------------------------------------------------------
local function barKey(sf)
  return sf.spellname or (sf.slotName) or '?'
end

function ns:IsBarHidden(sf)
  local h = EventHorizonDB and EventHorizonDB.ui and EventHorizonDB.ui.hiddenBars
  return h and h[barKey(sf)] and true or false
end

local function recheck()
  if ns.checkTalentsSafe then
    ns.checkTalentsSafe()
    if InCombatLockdown and InCombatLockdown() then
      print('EventHorizon: bar changes apply when combat ends.')
    end
  else
    ns:CheckTalents()
  end
end

local rows = {}

local function createBarWindow()
  barwin = CreateFrame('Frame', 'EventHorizonBarList', UIParent, 'BackdropTemplate')
  barwin:SetWidth(300)
  barwin:SetFrameStrata('DIALOG')
  barwin:SetToplevel(true)
  barwin:SetClampedToScreen(true)
  barwin:SetBackdrop({ bgFile = 'Interface\\DialogFrame\\UI-DialogBox-Background', edgeFile = 'Interface\\DialogFrame\\UI-DialogBox-Border',
    tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
  barwin:EnableMouse(true)
  barwin:SetMovable(true)
  barwin:RegisterForDrag('LeftButton')
  barwin:SetScript('OnDragStart', barwin.StartMoving)
  barwin:SetScript('OnDragStop', barwin.StopMovingOrSizing)
  if win then
    barwin:SetPoint('TOPLEFT', win, 'TOPRIGHT', 4, 0)
  else
    barwin:SetPoint('CENTER')
  end
  tinsert(UISpecialFrames, 'EventHorizonBarList')
  local title = barwin:CreateFontString(nil, 'ARTWORK', 'GameFontNormalLarge')
  title:SetPoint('TOP', 0, -18)
  title:SetText('Bars to show')
  local close = CreateFrame('Button', nil, barwin, 'UIPanelCloseButton')
  close:SetPoint('TOPRIGHT', -6, -6)
  barwin.empty = barwin:CreateFontString(nil, 'ARTWORK', 'GameFontHighlight')
  barwin.empty:SetPoint('TOP', 0, -50)
  barwin.empty:SetWidth(250)
  barwin.empty:SetText('No bars yet: bars appear once your character knows the spell.')
  barwin.note = barwin:CreateFontString(nil, 'ARTWORK', 'GameFontDisableSmall')
  barwin.note:SetPoint('BOTTOM', 0, 18)
  barwin.note:SetText('More bars appear as you learn spells.')
  barwin:SetScript('OnShow', function() ns.RefreshBarList() end)
  barwin:Hide()
end

local function row(i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame('CheckButton', nil, barwin, 'UICheckButtonTemplate')
  r:SetSize(26, 26)
  r:SetPoint('TOPLEFT', 22, -44 - (i - 1) * 28)
  r.icon = r:CreateTexture(nil, 'ARTWORK')
  r.icon:SetSize(22, 22)
  r.icon:SetPoint('LEFT', r, 'RIGHT', 2, 0)
  r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  r.label = r:CreateFontString(nil, 'ARTWORK', 'GameFontHighlight')
  r.label:SetPoint('LEFT', r.icon, 'RIGHT', 6, 0)
  r.label:SetWidth(200)
  r.label:SetJustifyH('LEFT')
  r:SetScript('OnClick', function(self)
    local h = db()
    h.hiddenBars = h.hiddenBars or {}
    h.hiddenBars[self.key] = (not self:GetChecked()) or nil
    recheck()
  end)
  rows[i] = r
  return r
end

function ns.RefreshBarList()
  if not (barwin and barwin:IsShown()) then return end
  local list, seen = {}, {}
  for _, sf in ipairs(ns.frames.available or {}) do
    local k = barKey(sf)
    if not seen[k] then
      seen[k] = true
      list[#list + 1] = sf
    end
  end
  for i, sf in ipairs(list) do
    local r = row(i)
    r.key = barKey(sf)
    r.label:SetText(r.key)
    local tex = sf.icon and sf.icon.GetTexture and sf.icon:GetTexture()
    r.icon:SetTexture(tex or 'Interface\\Icons\\INV_Misc_QuestionMark')
    r:SetChecked(not ns:IsBarHidden(sf))
    r:Show()
  end
  for i = #list + 1, #rows do rows[i]:Hide() end
  -- Bars not shown for this character, and why.
  local hidden = ns.frames.unavailable or {}
  local y0 = -44 - #list * 28 - 8
  if not barwin.hiddenTitle then
    barwin.hiddenTitle = barwin:CreateFontString(nil, 'ARTWORK', 'GameFontNormal')
    barwin.hiddenTitle:SetText('Not available yet')
  end
  barwin.hiddenTitle:ClearAllPoints()
  barwin.hiddenTitle:SetPoint('TOPLEFT', 26, y0)
  barwin.hiddenTitle:SetShown(#hidden > 0)
  barwin.grey = barwin.grey or {}
  for i, h in ipairs(hidden) do
    local g = barwin.grey[i]
    if not g then
      g = CreateFrame('Frame', nil, barwin)
      g:SetSize(260, 22)
      g.icon = g:CreateTexture(nil, 'ARTWORK')
      g.icon:SetSize(18, 18)
      g.icon:SetPoint('LEFT', 0, 0)
      g.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      g.icon:SetDesaturated(true)
      g.label = g:CreateFontString(nil, 'ARTWORK', 'GameFontDisable')
      g.label:SetPoint('LEFT', g.icon, 'RIGHT', 6, 0)
      g.label:SetWidth(230)
      g.label:SetJustifyH('LEFT')
      barwin.grey[i] = g
    end
    g:ClearAllPoints()
    g:SetPoint('TOPLEFT', 28, y0 - 20 - (i - 1) * 22)
    g.icon:SetTexture(h.icon or 'Interface\\Icons\\INV_Misc_QuestionMark')
    g.label:SetText(h.name .. ' - ' .. h.why)
    g:Show()
  end
  for i = #hidden + 1, #barwin.grey do barwin.grey[i]:Hide() end
  barwin.empty:SetShown(#list == 0 and #hidden == 0)
  local extra = #hidden > 0 and (28 + #hidden * 22) or 0
  barwin:SetHeight(math.max(140, 44 + #list * 28 + extra + 40))
end

function ns:ToggleBarList(show)
  if not barwin then createBarWindow() end
  if show == nil then show = not barwin:IsShown() end
  barwin:SetShown(show)
end

------------------------------------------------------------------------
-- Idle: a bar with nothing on it (no aura, cooldown or cast) fades out after
-- a few seconds; with 'hide' the bars below move up to close the gap. When
-- every bar is idle the whole frame fades too. Holding Alt shows everything.
------------------------------------------------------------------------
local layoutSig

local origSetFrameDimensions = ns.SetFrameDimensions
function ns:SetFrameDimensions(...)
  layoutSig = nil
  return origSetFrameDimensions(self, ...)
end

local function approach(a, target, step)
  if a < target then return math.min(target, a + step) end
  return math.max(target, a - step)
end

local lastVisible, lastShownCount = {}, -1
local function collapse(shown, visible)
  local same = layoutSig and #visible == #lastVisible and #shown == lastShownCount
  if same then
    for i = 1, #visible do
      if visible[i] ~= lastVisible[i] then same = false break end
    end
  end
  if same then return end
  layoutSig = true
  wipe(lastVisible)
  for i = 1, #visible do lastVisible[i] = visible[i] end
  lastShownCount = #shown
  local mf, vars, c = ns.mainframe, ns.vars, ns.config
  local iconw = c.hideIcons and 0 or c.height
  local inList = {}
  for i, sf in ipairs(visible) do
    inList[sf] = true
    sf:ClearAllPoints()
    sf:SetPoint('RIGHT', mf, 'RIGHT')
    if i == 1 then
      sf:SetPoint('TOPLEFT', mf, 'TOPLEFT', iconw, 0)
    else
      sf:SetPoint('TOPLEFT', visible[i - 1], 'BOTTOMLEFT', 0, -vars.barspacing)
    end
  end
  for _, sf in ipairs(shown) do
    if not inList[sf] then
      sf:ClearAllPoints()
      sf:SetPoint('RIGHT', mf, 'RIGHT')
      sf:SetPoint('TOPLEFT', mf, 'TOPLEFT', iconw, 0)
    end
  end
  local n = #visible
  mf:SetHeight(math.max(1, n * (vars.barheight + vars.barspacing) - vars.barspacing))
end

local fadeVisible = {}
local function fadeStep(dt)
  local mf = ns.mainframe
  if not (ns.isReady and mf and ns.frames and ns.frames.shown) then return end
  local now = GetTime()
  local mode, delay = get('idleBars'), get('fadeDelay')
  local wantMouse = (canMove() and IsAltKeyDown()) and true or false
  if mf:IsMouseEnabled() ~= wantMouse and not mf.ehMoving then updateMouse() end
  local force = IsAltKeyDown() or mf.ehMoving or (win and win:IsShown()) or (barwin and barwin:IsShown())
  local step = dt / 0.4 -- a full fade takes 0.4 s
  local shown, visible, anyRecent = ns.frames.shown, fadeVisible, false
  wipe(visible)
  for _, sf in ipairs(shown) do
    if (sf.indicators and #sf.indicators > 0) or (sf.exact and sf.exact.start)
        or (ns.mirror and ns.mirror.isLive(sf)) then
      sf.ehLast = now
    end
    sf.ehLast = sf.ehLast or now
    local recent = now - sf.ehLast < delay
    if recent then anyRecent = true end
    local live = force or mode == 'show' or recent
    local a = approach(sf:GetAlpha(), live and 1 or 0, step)
    sf:SetAlpha(a)
    if live or a > 0.01 then visible[#visible + 1] = sf end
  end
  if mode == 'hide' and not force then
    collapse(shown, visible)
  elseif layoutSig then
    ns:SetFrameDimensions() -- put every bar back in its place
  end
  local target = 1
  if get('fadeFrame') and not force and not anyRecent then target = get('idleAlpha') end
  mf:SetAlpha(approach(mf:GetAlpha(), target, step))
end

------------------------------------------------------------------------
-- Lag zone: a shaded strip just before the end of your cast and of the GCD,
-- as wide as your ping (or the spell queue window). Pressing the next spell
-- inside it is safe: it goes out in time and is not lost.
------------------------------------------------------------------------
local zones
local function zoneTexture()
  local t = ns.mainframe:CreateTexture(nil, 'OVERLAY', nil, 6)
  t:SetColorTexture(1, 0.82, 0, 0.28)
  t:Hide()
  return t
end

local function placeZone(tex, finish, width, now, mf)
  if not finish or finish <= now then tex:Hide() return end
  local vars, c = ns.vars, ns.config
  local span = vars.future - vars.past
  local iconw = c.hideIcons and 0 or c.height
  local left = iconw
  local right = iconw + vars.barwidth
  local function x(t) return vars.nowleft + (t - now) / span * vars.barwidth end
  local x1 = math.max(left, x(math.max(now, finish - width)))
  local x2 = math.min(right, x(finish))
  if x2 - x1 < 1 then tex:Hide() return end
  tex:ClearAllPoints()
  tex:SetPoint('TOPLEFT', mf, 'TOPLEFT', x1, 0)
  tex:SetPoint('BOTTOMLEFT', mf, 'BOTTOMLEFT', x1, 0)
  tex:SetWidth(x2 - x1)
  tex:Show()
end

local function lagStep()
  local mf = ns.mainframe
  if not (ns.isReady and mf and ns.vars and ns.vars.barwidth) then return end
  local mode = get('lagZone')
  if not zones then zones = { cast = zoneTexture(), gcd = zoneTexture() } end
  if mode == 'off' or not mf:IsShown() then
    zones.cast:Hide(); zones.gcd:Hide()
    return
  end
  local width = mode == 'queue' and F.QueueWindow() or F.Latency()
  if width <= 0 then width = 0.1 end
  local now = GetTime()
  placeZone(zones.cast, F.castEnd, width, now, mf)
  local gs, gd
  if ns.config.gcdSpellID then gs, gd = F.GCD(ns.config.gcdSpellID) end
  local gend = (gs and gd and gd > 0) and gs + gd or nil
  -- No separate GCD zone when the cast ends at the same moment.
  if gend and F.castEnd and math.abs(gend - F.castEnd) < 0.05 then gend = nil end
  placeZone(zones.gcd, gend, width, now, mf)
end

local lagFrame = CreateFrame('Frame')
lagFrame:SetScript('OnUpdate', function() F.Try(lagStep) end)

local fader = CreateFrame('Frame')
local acc = 0
fader:SetScript('OnUpdate', function(_, elapsed)
  acc = acc + elapsed
  if acc < 0.05 then return end
  local dt = acc
  acc = 0
  F.Try(fadeStep, dt)
end)

-- Set up Alt + drag once the frame exists.
local readyWatch = CreateFrame('Frame')
readyWatch:RegisterEvent('PLAYER_ENTERING_WORLD')
readyWatch:SetScript('OnEvent', function(self)
  if ns.isReady then
    F.Try(setupAltDrag)
    self:UnregisterAllEvents()
  end
end)

-- Options > AddOns > EventHorizon: a button that opens the window.
local function registerSettingsPanel()
  if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
  local p = CreateFrame('Frame')
  p.name = 'EventHorizon'
  local t = p:CreateFontString(nil, 'ARTWORK', 'GameFontNormalLarge')
  t:SetPoint('TOPLEFT', 16, -16)
  t:SetText('EventHorizon')
  local b = CreateFrame('Button', nil, p, 'UIPanelButtonTemplate')
  b:SetSize(220, 26)
  b:SetPoint('TOPLEFT', 16, -50)
  b:SetText('Open EventHorizon settings')
  b:SetScript('OnClick', function()
    if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
    ns:ToggleOptions(true)
  end)
  local cat = Settings.RegisterCanvasLayoutCategory(p, 'EventHorizon')
  Settings.RegisterAddOnCategory(cat)
end
F.Try(registerSettingsPanel)
