-- Objectives.lua: optionally hide Blizzard's "All Objectives" tracker.
--
-- The tracker is moved into an invisible frame, so the game cannot show it
-- again when quests update. Turning the option off moves it back. Off by
-- default. /eh window: "Hide the All Objectives tracker"; /eh objectives.
local _, ns = ...
local F = ns.forever

local O = {}
ns.objectives = O

local hidden = CreateFrame('Frame')
hidden:Hide()
local origParent -- the tracker's own parent (UIParent), kept to put it back
local pending = false -- a change waiting for the end of combat

local function wanted()
  local ui = EventHorizonDB and EventHorizonDB.ui
  return ui and ui.hideObjectives == true
end

-- Put the tracker where the setting says.
function O.Apply()
  local t = ObjectiveTrackerFrame
  if not t then return end
  -- a protected tracker cannot be moved in combat: wait for the end of it
  if InCombatLockdown() and t:IsProtected() then
    pending = true
    return
  end
  pending = false
  if not origParent then
    local p = t:GetParent()
    origParent = (p and p ~= hidden) and p or UIParent
  end
  if wanted() then
    if t:GetParent() ~= hidden then t:SetParent(hidden) end
  elseif t:GetParent() == hidden then
    t:SetParent(origParent)
  end
end

function O.IsPending() return pending end

local ev = CreateFrame('Frame')
ev:RegisterEvent('ADDON_LOADED')
ev:RegisterEvent('PLAYER_ENTERING_WORLD')
ev:RegisterEvent('PLAYER_REGEN_ENABLED')
ev:SetScript('OnEvent', function(_, event, name)
  if event == 'ADDON_LOADED' and name ~= 'Blizzard_ObjectiveTracker' then return end
  if event == 'PLAYER_REGEN_ENABLED' and not pending then return end
  F.Try(O.Apply)
end)
