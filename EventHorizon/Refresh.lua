-- Refresh.lua: the refresh zone at the end of your DoTs, HoTs and buffs.
--
-- The last part of each aura segment is highlighted: for a spell with a cast
-- time it is as long as the cast plus your ping, so starting the cast when the
-- "now" line enters the zone lands the new one as the old one runs out; for
-- an instant spell it is one GCD long. Works in combat too: the aura's end is
-- the readable or predicted one EventHorizon already draws.
local _, ns = ...
local F = ns.forever
local compat = ns.compat

local function enabled()
  local ui = EventHorizonDB and EventHorizonDB.ui
  return not (ui and ui.refreshZone == false)
end

-- Seconds of the zone for a bar's spell.
local function zoneLength(sf)
  local ms
  local name = sf.spellname
  if name and compat and compat.GetSpellInfo then
    local ok, _, _, _, _, _, _, castMS = pcall(compat.GetSpellInfo, name)
    if ok and not issecretvalue(castMS) then ms = castMS end
  end
  local lag = F.Latency and F.Latency() or 0
  if type(ms) == 'number' and ms > 0 then return ms / 1000 + lag, true end
  local gcd = 1.5
  if F.Learned then
    local L = F.Learned()
    gcd = (L.gcdForm and F.FormKey and L.gcdForm[F.FormKey()]) or L.gcd or 1.5
  end
  return gcd + lag
end

local zones = {}
local function zoneOf(sf)
  local z = zones[sf]
  if not z then
    z = ns.mainframe:CreateTexture(nil, 'ARTWORK', nil, 6)
    z:SetColorTexture(1, 1, 1, 0.3)
    z:Hide()
    zones[sf] = z
  end
  return z
end

local function place(sf, now)
  local seg = sf.aurasegment
  local z = zoneOf(sf)
  if not (seg and seg.stop and seg.start and sf:IsShown()) then z:Hide() return end
  local stop = seg.stop
  if stop <= now then z:Hide() return end
  local vars, c = ns.vars, ns.config
  local span = vars.future - vars.past
  local len = sf.ehZoneLen
  if not len or (sf.ehZoneAt or 0) < now - 2 then
    local l, fromCast = zoneLength(sf)
    -- a cast time hidden in combat: keep the last good length
    if fromCast or not sf.ehZoneFromCast then
      len = l
      sf.ehZoneLen, sf.ehZoneFromCast = l, fromCast
    end
    sf.ehZoneAt = now
  end
  local from = math.max(stop - len, seg.start, now + vars.past)
  local to = math.min(stop, now + vars.future)
  if to - from <= 0 then z:Hide() return end
  local iconw = c.hideIcons and 0 or c.height
  local left = vars.nowleft - iconw
  local x1 = left + (from - now) / span * vars.barwidth
  local x2 = left + (to - now) / span * vars.barwidth
  if x2 - x1 < 1 then z:Hide() return end
  local layout = ns.layouts[seg.layoutid] or ns.layouts.default
  local h = vars.barheight
  z:ClearAllPoints()
  z:SetPoint('TOPLEFT', sf, 'TOPLEFT', x1, -(layout.top or 0) * h)
  z:SetPoint('BOTTOMLEFT', sf, 'TOPLEFT', x1, -(layout.bottom or 1) * h)
  z:SetWidth(x2 - x1)
  z:SetAlpha(sf:GetAlpha())
  z:Show()
end

local acc = 0
local driver = CreateFrame('Frame')
driver:SetScript('OnUpdate', function(_, elapsed)
  if not ns.isReady then return end
  if not enabled() then
    for _, z in pairs(zones) do z:Hide() end
    return
  end
  local now = GetTime()
  for _, sf in ipairs(ns.frames.shown or {}) do F.Try(place, sf, now) end
  -- bars no longer shown
  acc = acc + elapsed
  if acc > 0.5 then
    acc = 0
    for sf, z in pairs(zones) do
      if not sf:IsShown() then z:Hide() end
    end
  end
end)
