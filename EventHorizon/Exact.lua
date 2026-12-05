-- Exact.lua: exact cooldowns in combat.
--
-- In combat the client hides cooldown numbers from addons. It still lets an
-- addon hand the hidden timer to the game itself: C_Spell.GetSpellCooldownDuration
-- returns a duration object, and StatusBar:SetTimerDuration draws it. The bar
-- below starts at the "now" line and is as wide as the future part of the
-- timeline, with a range of 0..future seconds, so the game fills exactly the
-- part from now to the moment the spell is ready. Lua never sees the numbers.
-- A timer that has run out fills nothing, so the bar is simply empty then.
--
-- The part behind "now" (the trail) starts at the player's own cast, which is
-- readable. It ends when a hidden Cooldown frame fed the same timer says it is
-- done, when the timer is readably zero, or after a safe limit.
--
-- Out of combat everything is readable and EventHorizon draws cooldowns as
-- before; these bars are hidden then.
local _, ns = ...
local F = ns.forever

local E = {}
ns.exact = E
F.exactSpells = {} -- spell name -> true while this bar's cooldown is drawn here

local function available()
  return C_Spell and C_Spell.GetSpellCooldownDuration and Enum and Enum.StatusBarInterpolation
    and Enum.StatusBarTimerDirection and true or false
end
E.available = available

local function enabled()
  local ui = EventHorizonDB and EventHorizonDB.ui
  return available() and not (ui and ui.exactCooldowns == false)
end
E.enabled = enabled

local function secretNow()
  return F.CooldownsSecret()
end

-- Is this bar one with a spell cooldown?
local function isCooldownBar(sf)
  return sf.CooldownFunction and sf.spellname and not sf.slotID and not sf.cooldownTable and not sf.internalcooldown
end

-- The spell ID for the timer: the bar's cooldown ID, else the known rank of its name.
local function spellIDOf(sf)
  local id = sf.cooldownID
  if type(id) == 'number' and not issecretvalue(id) then return id end
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, info = pcall(C_Spell.GetSpellInfo, sf.spellname)
    if ok and type(info) == 'table' and not issecretvalue(info) then
      local sid = info.spellID
      if type(sid) == 'number' and not issecretvalue(sid) then return sid end
    end
  end
  return nil
end

local function layer(sf)
  local x = sf.exact
  if x then return x end
  local mf = ns.mainframe
  x = {}
  -- Under the spellframe like EventHorizon's own segments (they are mainframe textures).
  x.bar = CreateFrame('StatusBar', nil, mf)
  x.bar:SetFrameLevel(math.max(mf:GetFrameLevel() + 1, sf:GetFrameLevel() - 1))
  x.bar:SetOrientation('HORIZONTAL')
  x.bar:SetMinMaxValues(0, 1)
  x.bar:SetValue(0)
  x.bar:Hide()
  x.past = mf:CreateTexture(nil, 'ARTWORK', nil, -7)
  x.past:Hide()
  x.done = CreateFrame('Cooldown', nil, mf, 'CooldownFrameTemplate')
  x.done:SetSize(1, 1)
  x.done:SetPoint('TOPLEFT', mf, 'TOPLEFT', -10000, 0)
  x.done:SetAlpha(0)
  x.done:SetScript('OnCooldownDone', function()
    local now = GetTime()
    -- right after the cast the game may not have started the cooldown yet
    if x.start and not x.stop and now - x.start >= 0.3 then x.stop = now end
  end)
  sf.exact = x
  return x
end

-- Colours and texture like the bar's normal cooldown segment.
local WHITE = 'Interface\\Buttons\\WHITE8X8'
local function style(sf, x)
  local c = ns:getColor(sf, 'cooldown') or ns.colors.default or { 1, 1, 1, 0.5 }
  local vars = ns.vars
  local tex = vars.texturedbars and (sf.bartexture or vars.bartexture) or WHITE
  x.bar:SetStatusBarTexture(tex)
  x.bar:SetStatusBarColor(c[1], c[2], c[3], c[4] or 1)
  x.past:SetTexture(tex)
  x.past:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
end

-- Give the game the hidden timer.
local function feed(sf)
  local x = layer(sf)
  local id = x.id or spellIDOf(sf)
  x.id = id
  local ok, dur = false, nil
  if id then ok, dur = pcall(C_Spell.GetSpellCooldownDuration, id, true) end
  if not (ok and dur) then ok, dur = pcall(C_Spell.GetSpellCooldownDuration, sf.spellname, true) end
  if not ok or not dur then return false end
  local ok2 = pcall(x.bar.SetTimerDuration, x.bar, dur, Enum.StatusBarInterpolation.Immediate,
    Enum.StatusBarTimerDirection.RemainingTime)
  if not ok2 then return false end
  if x.done.SetCooldownFromDurationObject then
    pcall(x.done.SetCooldownFromDurationObject, x.done, dur, true)
  end
  -- A readable "it is zero" ends the trail (reset, or no cooldown of its own).
  if dur.IsZero then
    local okz, z = pcall(dur.IsZero, dur)
    if okz and not issecretvalue(z) and z == true and x.start and not x.stop
        and GetTime() - x.start > 0.3 then
      x.stop = GetTime()
    end
  end
  return true
end

-- Start drawing a bar here (its cast, or combat began while it was cooling down).
local function begin(sf, start)
  local x = layer(sf)
  style(sf, x)
  x.start, x.stop, x.timedOut = start, nil, nil
  x.limit = (tonumber(sf.cdDuration) or 3) * 1.25 + 1
  if not feed(sf) then
    -- the client would not take it: leave this bar to the prediction
    x.start, x.active = nil, nil
    F.exactSpells[sf.spellname] = nil
    return
  end
  x.active = true
  F.exactSpells[sf.spellname] = true
  -- the normal segment would draw the same cooldown again
  if sf.coolingdown then
    sf:Remove(sf.coolingdown)
    sf.coolingdown, sf.cooldown = nil, nil
  end
end

local function finish(sf)
  local x = sf.exact
  if not x then return end
  x.bar:Hide(); x.past:Hide()
  x.start, x.stop, x.active = nil, nil, nil
  F.exactSpells[sf.spellname] = nil
end

local anyActive = false

-- Cooldowns became secret: bars already cooling down move over to the exact drawing.
local function onSecretStart()
  if not (enabled() and secretNow()) then return end
  for _, sf in ipairs(ns.frames.active or {}) do
    if isCooldownBar(sf) and sf.coolingdown and sf.coolingdown.start then
      F.Try(begin, sf, sf.coolingdown.start)
      anyActive = true
    end
  end
end

-- Readable again: EventHorizon draws it; give each bar its real cooldown back.
local function onSecretEnd()
  anyActive = false
  for _, sf in pairs(ns.frames.frames or {}) do
    if sf.exact and sf.exact.active then
      finish(sf)
      if sf.SPELL_UPDATE_COOLDOWN then F.Try(sf.SPELL_UPDATE_COOLDOWN, sf) end
    end
  end
end

-- The player cast a spell (readable): its bar starts a cooldown here.
local prevOnPredict = F.OnPredict
F.OnPredict = function(name, spellID)
  if enabled() and secretNow() then
    local now = GetTime()
    for _, sf in ipairs(ns.frames.active or {}) do
      if isCooldownBar(sf) and sf.spellname == name then
        F.Try(begin, sf, now)
        anyActive = true
      end
    end
  end
  if prevOnPredict then return prevOnPredict(name, spellID) end
end

-- Cooldowns changed (resets, reductions): hand over the new timers.
local ev = CreateFrame('Frame')
ev:RegisterEvent('SPELL_UPDATE_COOLDOWN')
ev:RegisterEvent('PLAYER_REGEN_DISABLED')
ev:RegisterEvent('PLAYER_REGEN_ENABLED')
ev:SetScript('OnEvent', function(_, event)
  if not ns.isReady then return end
  if event == 'PLAYER_REGEN_DISABLED' then
    F.Try(onSecretStart)
  elseif event == 'PLAYER_REGEN_ENABLED' then
    if not secretNow() then F.Try(onSecretEnd) end
  elseif anyActive then
    for _, sf in pairs(ns.frames.frames or {}) do
      local x = sf.exact
      if x and x.active then F.Try(feed, sf) end
    end
  end
end)

-- Place the bars every frame (the timeline scrolls).
local function place(sf, x, now)
  local vars, c = ns.vars, ns.config
  if not sf:IsShown() then x.bar:Hide(); x.past:Hide(); return end
  local span = vars.future - vars.past
  local layout = ns.layouts[sf.smallCooldown and 'smallCooldown' or 'cooldown'] or ns.layouts.default
  local h = vars.barheight
  local top, bottom = -(layout.top or 0) * h, -(layout.bottom or 1) * h
  local iconw = c.hideIcons and 0 or c.height
  local left = vars.nowleft - iconw
  local futureW = vars.future / span * vars.barwidth

  -- the bar only moves when the layout changes
  if x.k1 ~= left or x.k2 ~= top or x.k3 ~= bottom or x.k4 ~= futureW then
    x.k1, x.k2, x.k3, x.k4 = left, top, bottom, futureW
    x.bar:ClearAllPoints()
    x.bar:SetPoint('TOPLEFT', sf, 'TOPLEFT', left, top)
    x.bar:SetPoint('BOTTOMLEFT', sf, 'TOPLEFT', left, bottom)
    x.bar:SetWidth(futureW)
  end
  if x.maxv ~= vars.future then
    x.maxv = vars.future
    x.bar:SetMinMaxValues(0, vars.future)
  end
  x.bar:Show()
  local a = sf:GetAlpha()
  x.bar:SetAlpha(a)
  x.past:SetAlpha(a)

  -- trail behind now: from the cast to now (or to the end)
  if not x.start then x.past:Hide() return end
  if not x.stop and now - x.start > x.limit then x.stop, x.timedOut = x.start + x.limit, true end
  local from = math.max(x.start, now + vars.past)
  local to = math.min(x.stop or now, now)
  local x1 = left + (from - now) / span * vars.barwidth
  local x2 = left + (to - now) / span * vars.barwidth
  if x2 - x1 >= 1 then
    x.past:ClearAllPoints()
    x.past:SetPoint('TOPLEFT', sf, 'TOPLEFT', x1, top)
    x.past:SetPoint('BOTTOMLEFT', sf, 'TOPLEFT', x1, bottom)
    x.past:SetWidth(x2 - x1)
    x.past:Show()
  else
    x.past:Hide()
    -- the trail has scrolled out of sight after its end
    if x.stop then x.start, x.stop = nil, nil end
  end
end

local driver = CreateFrame('Frame')
driver:SetScript('OnUpdate', function()
  if not (ns.isReady and anyActive) then return end
  if not secretNow() then F.Try(onSecretEnd) return end
  local now = GetTime()
  for _, sf in pairs(ns.frames.frames or {}) do
    local x = sf.exact
    if x and x.active then F.Try(place, sf, x, now) end
  end
end)
