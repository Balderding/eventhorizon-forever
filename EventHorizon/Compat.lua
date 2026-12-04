-- Compat.lua: API shims for World of Warcraft: Forever (Interface 16001).
-- Forever runs the modern client: the old globals (GetSpellInfo, UnitBuff,
-- GetSpellCooldown, GetAddOnInfo, ...) are gone. EventHorizon.lua takes its
-- file-local copies of those functions from ns.compat, so the rest of the
-- code keeps the old call shapes.
local _, ns = ...
local compat = {}
ns.compat = compat

local C_Spell, C_Item, C_UnitAuras, C_AddOns, C_Container =
      C_Spell, C_Item, C_UnitAuras, C_AddOns, C_Container
local issecretvalue = issecretvalue or function() return false end
compat.issecretvalue = issecretvalue

-- True when any of the values is a secret (unreadable in Lua arithmetic).
function compat.anysecret(...)
  for i = 1, select('#', ...) do
    if issecretvalue((select(i, ...))) then return true end
  end
  return false
end

-- WoD-shaped GetSpellInfo: name, rank, icon, nil, nil, nil, castTimeMs, minRange, maxRange, spellID
function compat.GetSpellInfo(spell)
  if spell == nil then return end
  if C_Spell and C_Spell.GetSpellInfo then
    local info = C_Spell.GetSpellInfo(spell)
    if not info then return end
    return info.name, nil, info.iconID, nil, nil, nil, info.castTime, info.minRange, info.maxRange, info.spellID
  elseif GetSpellInfo then
    local name, rank, icon, castTime, minRange, maxRange, spellID = GetSpellInfo(spell)
    return name, rank, icon, nil, nil, nil, castTime, minRange, maxRange, spellID
  end
end

function compat.GetItemInfo(item)
  if item == nil then return end
  if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(item) end
  if GetItemInfo then return GetItemInfo(item) end
end

-- Old shape: start, duration, enabled (1/0)
function compat.GetSpellCooldown(spell)
  if spell == nil then return end
  if C_Spell and C_Spell.GetSpellCooldown then
    local cd = C_Spell.GetSpellCooldown(spell)
    if not cd then return end
    local enabled = cd.isEnabled
    if not issecretvalue(enabled) then enabled = (enabled and 1 or 0) end
    return cd.startTime, cd.duration, enabled, cd.modRate
  elseif GetSpellCooldown then
    return GetSpellCooldown(spell)
  end
end

-- Old shape: currentCharges, maxCharges, cooldownStart, cooldownDuration
function compat.GetSpellCharges(spell)
  if spell == nil then return end
  if C_Spell and C_Spell.GetSpellCharges then
    local c = C_Spell.GetSpellCharges(spell)
    if not c then return end
    return c.currentCharges, c.maxCharges, c.cooldownStartTime, c.cooldownDuration, c.chargeModRate
  elseif GetSpellCharges then
    return GetSpellCharges(spell)
  end
end

function compat.GetItemCooldown(item)
  if item == nil then return end
  if C_Item and C_Item.GetItemCooldown then return C_Item.GetItemCooldown(item) end
  if C_Container and C_Container.GetItemCooldown then return C_Container.GetItemCooldown(item) end
  if GetItemCooldown then return GetItemCooldown(item) end
end

-- Old UnitBuff/UnitDebuff shape:
-- name, icon, count, dispelType, duration, expirationTime, source, isStealable, nameplateShowPersonal, spellID
local function unitAura(unit, index, filter)
  if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    local a = C_UnitAuras.GetAuraDataByIndex(unit, index, filter)
    if not a then return end
    return a.name, a.icon, a.applications, a.dispelName, a.duration, a.expirationTime,
           a.sourceUnit, a.isStealable, a.nameplateShowPersonal, a.spellId, a.auraInstanceID
  elseif UnitAura then
    return UnitAura(unit, index, filter)
  end
end
compat.UnitAura = unitAura
function compat.UnitBuff(unit, index, filter)
  return unitAura(unit, index, filter and ('HELPFUL|' .. filter) or 'HELPFUL')
end
function compat.UnitDebuff(unit, index, filter)
  return unitAura(unit, index, filter and ('HARMFUL|' .. filter) or 'HARMFUL')
end

-- Add-on management
function compat.GetAddOnInfo(name)
  if C_AddOns and C_AddOns.GetAddOnInfo then return C_AddOns.GetAddOnInfo(name) end
  if GetAddOnInfo then return GetAddOnInfo(name) end
end
compat.LoadAddOn    = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
compat.DisableAddOn = (C_AddOns and C_AddOns.DisableAddOn) or DisableAddOn
compat.EnableAddOn  = (C_AddOns and C_AddOns.EnableAddOn) or EnableAddOn
compat.GetNumAddOns = (C_AddOns and C_AddOns.GetNumAddOns) or GetNumAddOns
compat.IsAddOnLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded

-- Frames that use SetBackdrop must inherit BackdropTemplate on the modern client.
local _CreateFrame = CreateFrame
function compat.CreateFrame(frameType, name, parent, template, id)
  if not template and BackdropTemplateMixin then template = 'BackdropTemplate' end
  return _CreateFrame(frameType, name, parent, template, id)
end

-- Safe event registration: events that do not exist on this client are skipped
-- (RegisterEvent errors on unknown events in the modern client).
function compat.RegisterEvent(frame, event)
  local ok = pcall(frame.RegisterEvent, frame, event)
  return ok
end
