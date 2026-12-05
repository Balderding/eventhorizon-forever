-- Mirror.lua: exact DoT and buff timers in combat, from Blizzard's Cooldown
-- Manager. Off by default (/eh: "Exact DoTs from the Cooldown Manager").
--
-- In combat the client hides aura times from addons, and an addon may not
-- build a timer from hidden numbers. Blizzard's Cooldown Manager gets the
-- real times: each item of its "Tracked Bars" viewer sets its status bar to
-- the remaining seconds every frame (hidden numbers in combat). An addon may
-- pass hidden numbers on to its own status bar (SetValue), so EventHorizon
-- watches those bars and draws the same remaining time on its timeline: a
-- bar from the "now" line, as wide as the future window, with the range
-- 0..future seconds, so it fills exactly up to the moment the aura ends.
--
-- What the player sets up: Options > Gameplay > Cooldown Manager on, and the
-- DoTs/buffs added to "Tracked Bars" (that viewer must not be set to Hidden;
-- it can be made small or see-through instead). EventHorizon only watches
-- (hooksecurefunc); it never changes Blizzard's frames.
local _, ns = ...
local F = ns.forever

local M = {}
ns.mirror = M
F.mirrorActive = {} -- aura name -> true while drawn from the Cooldown Manager (in combat)

local function enabled()
  local ui = EventHorizonDB and EventHorizonDB.ui
  return ui and ui.cdmMirror == true
end
M.enabled = enabled

local function readable(v) return v ~= nil and not issecretvalue(v) end

local function spellName(id)
  if type(id) ~= 'number' or issecretvalue(id) then return nil end
  local ok, n = pcall(C_Spell.GetSpellName, id)
  if ok and readable(n) then return n end
end

------------------------------------------------------------------------
-- Which spell each Tracked Bars item shows (read out of combat, kept)
------------------------------------------------------------------------
local itemNames = setmetatable({}, { __mode = 'k' }) -- item frame -> { name = true }
local hooked = setmetatable({}, { __mode = 'k' })
local feedItem -- forward

local function namesOf(item)
  local out = {}
  local info = item.cooldownInfo
  if not (type(info) == 'table' and not issecretvalue(info)) and item.cooldownID and C_CooldownViewer then
    local id = item.cooldownID
    if readable(id) then
      local ok, i = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, id)
      if ok and type(i) == 'table' then info = i end
    end
  end
  if type(info) == 'table' then
    local n = spellName(info.spellID); if n then out[n] = true end
    n = spellName(info.overrideSpellID); if n then out[n] = true end
    if type(info.linkedSpellIDs) == 'table' and not issecretvalue(info.linkedSpellIDs) then
      for _, id in ipairs(info.linkedSpellIDs) do
        local ln = spellName(id); if ln then out[ln] = true end
      end
    end
  end
  if item.GetBaseSpellID then
    local ok, id = pcall(item.GetBaseSpellID, item)
    local n = ok and spellName(id); if n then out[n] = true end
  end
  return out
end

local idNames = {} -- cooldownID -> { name = true }, read out of combat (items are reused)

-- Names for an item: read now out of combat, else from the cooldownID cache.
local function refreshNames(item)
  local id = item.cooldownID
  if not InCombatLockdown() then
    local names = namesOf(item)
    itemNames[item] = names
    if readable(id) and next(names) then idNames[id] = names end
  else
    itemNames[item] = readable(id) and idNames[id] or nil
  end
end

local stopLayer -- forward

local function forget(item)
  local m = item and M.byItem and M.byItem[item]
  if m and m.item == item then stopLayer(m) end
end

local function hookItem(item)
  if hooked[item] or not item.Bar then return end
  hooked[item] = true
  hooksecurefunc(item.Bar, 'SetValue', function(_, v) feedItem(item, v) end)
  for _, method in ipairs({ 'ClearAuraInstanceInfo', 'OnAuraInstanceInfoCleared', 'OnNewTarget', 'ResetCooldownData' }) do
    if type(item[method]) == 'function' then hooksecurefunc(item, method, function() forget(item) end) end
  end
  for _, method in ipairs({ 'OnCooldownIDSet', 'OnCooldownIDCleared' }) do
    if type(item[method]) == 'function' then
      hooksecurefunc(item, method, function()
        forget(item)
        refreshNames(item)
      end)
    end
  end
  if item.HookScript then item:HookScript('OnHide', function() forget(item) end) end
end

local function scan()
  local v = BuffBarCooldownViewer
  if not (v and v.itemFramePool) then return 0 end
  local n = 0
  for item in v.itemFramePool:EnumerateActive() do
    hookItem(item)
    refreshNames(item)
    n = n + 1
  end
  return n
end
M.scan = scan

------------------------------------------------------------------------
-- EventHorizon bars that show a given aura name
------------------------------------------------------------------------
local barsByAura, barsAt = {}, 0
local function barsFor(name, now)
  if now - barsAt > 1 then
    barsAt = now
    wipe(barsByAura)
    for _, sf in ipairs(ns.frames.active or {}) do
      local an = sf.auraname
      if type(an) == 'table' then
        for _, x in ipairs(an) do barsByAura[x] = sf end
      elseif an then
        barsByAura[an] = sf
      end
    end
  end
  return barsByAura[name]
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------
M.byItem = setmetatable({}, { __mode = 'k' })
local layers = {} -- spellframe -> layer
local WHITE = 'Interface\\Buttons\\WHITE8X8'

local function layer(sf)
  local m = layers[sf]
  if m then return m end
  local mf = ns.mainframe
  m = { sf = sf }
  m.bar = CreateFrame('StatusBar', nil, mf)
  m.bar:SetFrameLevel(math.max(mf:GetFrameLevel() + 1, sf:GetFrameLevel() - 1))
  m.bar:SetOrientation('HORIZONTAL')
  m.bar:SetMinMaxValues(0, 1)
  m.bar:SetValue(0)
  m.bar:Hide()
  m.past = mf:CreateTexture(nil, 'ARTWORK', nil, -6)
  m.past:Hide()
  layers[sf] = m
  return m
end

local function style(sf, m)
  local typeid = sf.isType or 'debuff'
  local c = ns:getColor(sf, typeid) or ns.colors.default or { 1, 1, 1, 0.5 }
  local vars = ns.vars
  local tex = vars.texturedbars and (sf.bartexture or vars.bartexture) or WHITE
  m.bar:SetStatusBarTexture(tex)
  m.bar:SetStatusBarColor(c[1], c[2], c[3], c[4] or 1)
  m.past:SetTexture(tex)
  m.past:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
  m.typeid = typeid
end

local dirty = false -- mirrorActive changed: EventHorizon redraws its auras once

local function unmark(m)
  if m.name then
    F.mirrorActive[m.name] = nil
    m.name = nil
    dirty = true
  end
end

-- The aura ended or its source went away: keep the trail, stop the bar.
function stopLayer(m)
  if m.start and not m.stop then m.stop = GetTime() end
  m.live, m.item = nil, nil
  unmark(m)
end

-- A Tracked Bars item set its bar: pass the remaining time on.
function feedItem(item, v)
  if not (enabled() and ns.isReady and F.AurasSecret()) then return end
  local names = itemNames[item]
  if not names then
    refreshNames(item)
    names = itemNames[item]
    if not names then return end
  end
  local now = GetTime()
  for name in pairs(names) do
    local sf = barsFor(name, now)
    if sf and sf:IsShown() then
      local m = layer(sf)
      -- one item per bar at a time: a second item for the same bar waits
      if m.live and m.item ~= item then return end
      M.byItem[item] = m
      if readable(v) and v <= 0 then
        -- ended (Blizzard sets 0 when the aura is gone)
        stopLayer(m)
      else
        if not m.live then
          style(sf, m)
          if not m.start or m.stop then m.start, m.stop = now, nil end
          m.item = item
          if m.name ~= name then
            unmark(m)
            m.name = name
            F.mirrorActive[name] = true
            dirty = true
          end
        end
        m.live, m.seen = true, now
        m.bar:SetValue(v)
      end
      return
    end
  end
end

function M.isLive(sf)
  local m = layers[sf]
  return m and (m.live or m.start) and true or false
end

local function release(m)
  m.bar:Hide(); m.past:Hide()
  m.live, m.start, m.stop, m.seen, m.item = nil, nil, nil, nil, nil
  unmark(m)
end

local function place(sf, m, now)
  local vars, c = ns.vars, ns.config
  -- no update for a moment: the viewer stopped (hidden, target lost)
  if m.live and now - (m.seen or 0) > 0.5 then
    local seen = m.seen
    stopLayer(m)
    if m.start then m.stop = seen end
  end
  if not sf:IsShown() then m.bar:Hide(); m.past:Hide(); return end
  local span = vars.future - vars.past
  local layout = ns.layouts[m.typeid] or ns.layouts.default
  local h = vars.barheight
  local top, bottom = -(layout.top or 0) * h, -(layout.bottom or 1) * h
  local iconw = c.hideIcons and 0 or c.height
  local left = vars.nowleft - iconw
  local futureW = vars.future / span * vars.barwidth
  if m.k1 ~= left or m.k2 ~= top or m.k3 ~= bottom or m.k4 ~= futureW then
    m.k1, m.k2, m.k3, m.k4 = left, top, bottom, futureW
    m.bar:ClearAllPoints()
    m.bar:SetPoint('TOPLEFT', sf, 'TOPLEFT', left, top)
    m.bar:SetPoint('BOTTOMLEFT', sf, 'TOPLEFT', left, bottom)
    m.bar:SetWidth(futureW)
  end
  if m.maxv ~= vars.future then
    m.maxv = vars.future
    m.bar:SetMinMaxValues(0, vars.future)
  end
  m.bar:SetShown(m.live and true or false)
  local a = sf:GetAlpha()
  m.bar:SetAlpha(a); m.past:SetAlpha(a)
  if not m.start then m.past:Hide() return end
  local from = math.max(m.start, now + vars.past)
  local to = math.min(m.stop or now, now)
  local x1 = left + (from - now) / span * vars.barwidth
  local x2 = left + (to - now) / span * vars.barwidth
  if x2 - x1 >= 1 then
    m.past:ClearAllPoints()
    m.past:SetPoint('TOPLEFT', sf, 'TOPLEFT', x1, top)
    m.past:SetPoint('BOTTOMLEFT', sf, 'TOPLEFT', x1, bottom)
    m.past:SetWidth(x2 - x1)
    m.past:Show()
  else
    m.past:Hide()
    if m.stop then m.start, m.stop = nil, nil end
  end
end

local driver = CreateFrame('Frame')
driver:SetScript('OnUpdate', function()
  if not ns.isReady then return end
  local on = enabled() and F.AurasSecret()
  local now = GetTime()
  for sf, m in pairs(layers) do
    if on then F.Try(place, sf, m, now) else release(m) end
  end
  -- outside Blizzard's hooks: EventHorizon redraws the auras it owns again
  -- (or no longer draws), so nothing is missing or drawn twice
  if dirty then
    dirty = false
    F.Try(function()
      ns.mainframe:UNIT_AURA('player')
      if F.UnitExists('target') then ns.mainframe:UNIT_AURA('target') end
    end)
  end
end)

------------------------------------------------------------------------
-- Setup (out of combat only)
------------------------------------------------------------------------
local function setup()
  if not enabled() or InCombatLockdown() then return end
  if C_AddOns and C_AddOns.IsAddOnLoaded and not C_AddOns.IsAddOnLoaded('Blizzard_CooldownViewer') then
    pcall(C_AddOns.LoadAddOn, 'Blizzard_CooldownViewer')
  end
  local v = BuffBarCooldownViewer
  if v and not M.poolHooked and type(v.OnAcquireItemFrame) == 'function' then
    M.poolHooked = true
    hooksecurefunc(v, 'OnAcquireItemFrame', function(_, item)
      if item then
        hookItem(item)
        refreshNames(item)
      end
    end)
  end
  return scan()
end
M.setup = setup

-- /eh: what the Cooldown Manager is tracking for EventHorizon.
function M.Report()
  local n = setup() or 0
  local cvar = C_CVar and C_CVar.GetCVar and C_CVar.GetCVar('cooldownViewerEnabled')
  print('|cffffd200EventHorizon|r Cooldown Manager: ' .. ((cvar == '1') and 'on' or 'OFF (Options > Gameplay > Cooldown Manager)')
    .. ', ' .. n .. ' tracked bar(s).')
  local v = BuffBarCooldownViewer
  if v and v.itemFramePool then
    for item in v.itemFramePool:EnumerateActive() do
      local names = itemNames[item] or {}
      local list, used = {}, false
      for name in pairs(names) do
        list[#list + 1] = name
        if barsFor(name, GetTime()) then used = true end
      end
      print('  ' .. (#list > 0 and table.concat(list, ', ') or '?') .. (used and '  -> EventHorizon bar' or '  (no EventHorizon bar)'))
    end
  end
  if v and not v:IsShown() then
    print('  The Tracked Bars viewer is hidden, so it does not update: set its visibility to Always (it can be made see-through).')
  end
end

local ev = CreateFrame('Frame')
ev:RegisterEvent('PLAYER_ENTERING_WORLD')
ev:RegisterEvent('PLAYER_REGEN_ENABLED')
ev:SetScript('OnEvent', function()
  if ns.isReady then F.Try(setup) end
end)
if EventRegistry and EventRegistry.RegisterCallback then
  pcall(EventRegistry.RegisterCallback, EventRegistry, 'CooldownViewerSettings.OnDataChanged', function()
    if not InCombatLockdown() then F.Try(setup) end
  end, M)
end
