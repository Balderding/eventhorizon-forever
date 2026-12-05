-- Check.lua: /eh check — which spell IDs in the class config this client
-- does not know. A bar with an unknown aura or spell never shows, so this
-- finds wrong IDs in a second. Output goes to chat and to the saved log.
local _, ns = ...
local F = ns.forever

local FIELDS = { 'spellID', 'cooldown', 'recharge', 'debuff', 'playerbuff', 'cast', 'channeled',
  'requiredKnown', 'predictFrom', 'totem', 'itemID' }

-- Spell IDs in a config value (numbers >= 100; smaller numbers are tick counts).
local function ids(v, out)
  if type(v) == 'number' then
    if v >= 100 then out[#out + 1] = v end
  elseif type(v) == 'table' then
    for k, x in pairs(v) do
      if type(k) == 'number' then ids(x, out) end
    end
  end
  return out
end

local function spellName(id)
  if C_Spell and C_Spell.GetSpellName then
    local ok, n = pcall(C_Spell.GetSpellName, id)
    if ok and not issecretvalue(n) and n then return n end
  end
  return nil
end

function ns.SelfCheck()
  local configs = ns.frames and ns.frames.config
  if not configs then print('EventHorizon: nothing loaded for this character.') return end
  local bad, total = 0, 0
  for i, config in ipairs(configs) do
    local barName
    for _, field in ipairs(FIELDS) do
      if field ~= 'itemID' then
        for _, id in ipairs(ids(config[field], {})) do
          total = total + 1
          local n = spellName(id)
          barName = barName or n
          if not n then
            bad = bad + 1
            local msg = string.format('bar %d (%s): %s %d is unknown to this client', i, barName or '?', field, id)
            print('|cffffd200EventHorizon|r ' .. msg)
            if F and F.Log then F.Log('check', msg) end
          end
        end
      end
    end
  end
  print(string.format('|cffffd200EventHorizon|r check: %d spell IDs, %d unknown.%s', total, bad,
    bad > 0 and ' Bars using an unknown ID never show.' or ' All good.'))
  if F and F.Log then F.Log('check done', total, bad) end
end
