-- Options.lua: in-game settings window for EventHorizon.
--   /ehz          open or close this window
--   /ehz toggle   turn EventHorizon on or off (the old /ehz)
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

  mf:SetScale(c.scale or 1)
  local es = mf:GetEffectiveScale()
  if es and es > 0 then vars.onepixelwide = 1 / es end
  mf:SetWidth(vars.barwidth + (c.hideIcons and 0 or c.height))
  ns:SetupStyleFrame()
  if c.backdrop and ns.styleframe then ns.styleframe:Show() end
  for _, sf in pairs(ns.frames.frames) do
    if sf.icon then sf.icon:SetShown(not c.hideIcons) end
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
  updateMouse()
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

local function stopMoving()
  local mf = ns.mainframe
  if mf and mf.ehMoving then
    mf.ehMoving = nil
    EventHorizonHandle:StopMovingOrSizing()
    savePoint()
  end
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
      self.ehMoving = true
      EventHorizonHandle:StartMoving()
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
  -- The old tiny drag handle is replaced by Alt + drag.
  if EventHorizonHandle then EventHorizonHandle:Hide() end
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
local win

local function setKey(key)
  return function(v)
    db()[key] = v
    F.Try(ns.ApplyUISettings, ns)
    F.Try(ns.ApplyLayout, ns)
  end
end

local function createWindow()
  win = CreateFrame('Frame', 'EventHorizonOptions', UIParent, 'BackdropTemplate')
  win:SetSize(380, 640)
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

  local resetAll = Button(win, 'Reset all to defaults', 180, function()
    EventHorizonDB.ui = {}
    F.Try(ns.ApplyUISettings, ns)
    F.Try(ns.ApplyLayout, ns)
    ns:RefreshOptions()
  end)
  resetAll:SetPoint('TOPLEFT', x, y)

  local hint = win:CreateFontString(nil, 'ARTWORK', 'GameFontDisableSmall')
  hint:SetPoint('BOTTOM', 0, 18)
  hint:SetText('/ehz opens this window, /ehz toggle turns EventHorizon on/off')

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
