-- Pulse.lua: when a cooldown is ready, the bar's icon pulses (grows and fades)
-- so you see at once that the spell is back. Works out of combat (EventHorizon's
-- own cooldown segments) and in combat (Exact.lua's end signal).
local _, ns = ...
local F = ns.forever

local function enabled()
  local ui = EventHorizonDB and EventHorizonDB.ui
  return not (ui and ui.cooldownPulse == false)
end

local pool, live = {}, {}
local holder -- above the bars, so the pulse is not hidden under the icon
local DURATION = 0.6

local function pulse(sf)
  if not (sf.icon and sf:IsShown()) then return end
  local tex = sf.icon:GetTexture()
  if not tex then return end
  local p = tremove(pool)
  if not holder then
    holder = CreateFrame('Frame', nil, UIParent)
    holder:SetAllPoints(UIParent)
    holder:SetFrameStrata('HIGH')
  end
  if not p then
    p = holder:CreateTexture(nil, 'OVERLAY')
    p:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    p:SetBlendMode('ADD')
  end
  p:SetTexture(tex)
  p.sf, p.t0 = sf, GetTime()
  live[#live + 1] = p
end

local function animate(now)
  for i = #live, 1, -1 do
    local p = live[i]
    local t = (now - p.t0) / DURATION
    local sf = p.sf
    if t >= 1 or not sf:IsShown() then
      p:Hide()
      tremove(live, i)
      pool[#pool + 1] = p
    else
      local size = sf.icon:GetHeight() * (1 + 1.5 * t)
      local k = sf.icon:GetEffectiveScale() / UIParent:GetEffectiveScale()
      local cx, cy = sf.icon:GetCenter()
      if cx then
        p:ClearAllPoints()
        p:SetPoint('CENTER', UIParent, 'BOTTOMLEFT', cx * k, cy * k)
        p:SetSize(size * k, size * k)
        p:SetAlpha(1 - t)
        p:Show()
      end
    end
  end
end

local function check(sf, now)
  local x = sf.exact
  if x and x.active then
    -- in combat: the exact timer's end (from the game) is the moment
    sf.ehCdEnd = nil
    if x.stop and x.stop ~= sf.ehPulsed then
      sf.ehPulsed = x.stop
      if not x.timedOut and now - x.stop < 0.5 then pulse(sf) end
    end
    return
  end
  local seg = sf.coolingdown
  if seg and seg.stop and seg.stop ~= sf.ehPulsedEnd then
    sf.ehCdSeg, sf.ehCdEnd = seg, seg.stop
  end
  local e = sf.ehCdEnd
  if not e then return end
  -- EventHorizon let go of the segment: a reset sets its stop to now; a
  -- cooldown that ends during the GCD keeps its stop. Either way the
  -- segment's stop is the real end.
  if not seg and sf.ehCdSeg and sf.ehCdSeg.stop then e = math.min(e, sf.ehCdSeg.stop) end
  if now >= e then
    sf.ehPulsedEnd = sf.ehCdEnd
    sf.ehCdEnd, sf.ehCdSeg = nil, nil
    if now - e < 0.5 then pulse(sf) end
  end
end

local driver = CreateFrame('Frame')
driver:SetScript('OnUpdate', function()
  if not ns.isReady then return end
  local now = GetTime()
  if enabled() then
    for _, sf in ipairs(ns.frames.active or {}) do
      if sf:IsShown() then
        F.Try(check, sf, now)
      else
        sf.ehCdEnd, sf.ehCdSeg = nil, nil -- hidden (stance, Choose bars): forget it
      end
    end
  end
  if #live > 0 then F.Try(animate, now) end
end)
