-- EventHorizon Paladin config for World of Warcraft: Forever.
-- One spell ID per spell (rank 1); auras and casts are matched by name, so
-- every rank works. Bars stay hidden until the character knows the spell.
-- duration/cd are fallbacks for combat, when aura and cooldown numbers are
-- secret; the addon learns the real values out of combat.

local function name(id)
  local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
  if n and not (issecretvalue and issecretvalue(n)) then return n end
end

-- Judgement debuff for each seal (Judgement does not consume the seal on Forever).
-- false = that seal's Judgement leaves no debuff.
local sealJudgement = {
  [20154] = false,   -- Seal of Righteousness: instant damage
  [1311649] = false, -- Seal of Fury: damage + taunt
  [20375] = false,   -- Seal of Command: instant damage
  [21082] = 20188,   -- Seal of the Crusader -> Judgement of the Crusader
  [20165] = 20185,   -- Seal of Light -> Judgement of Light
  [20166] = 20186,   -- Seal of Wisdom -> Judgement of Wisdom
  [20164] = 20184,   -- Seal of Justice -> Judgement of Justice
}

-- Which Judgement debuff the next Judgement applies: look at the seal on the player.
local function judgementFromSeal()
  local buffs = EventHorizon.vars.buff.player
  if not buffs then return nil end
  for sealID, judgementID in pairs(sealJudgement) do
    local sealName = name(sealID)
    if sealName then
      for _, aura in ipairs(buffs) do
        if aura.name == sealName then
          return judgementID and name(judgementID) or nil
        end
      end
    end
  end
end

function EventHorizon:InitializeClass()
  self.config.gcdSpellID = 635 -- Holy Light (known at level 1, no cooldown)

  -- Seals: the active seal on the player (30 s). One bar for all seals.
  self:newSpell({
    playerbuff = {
      {20154, 0},   -- Seal of Righteousness
      {21082, 0},   -- Seal of the Crusader
      {1311649, 0}, -- Seal of Fury (tank seal)
      {20375, 0},   -- Seal of Command
      {20165, 0},   -- Seal of Light
      {20166, 0},   -- Seal of Wisdom
      {20164, 0},   -- Seal of Justice
    },
    duration = 30,
    requiredKnown = {20154, 21082, 1311649, 20375, 20165, 20166, 20164},
  })

  -- Judgement: 10 s cooldown, plus the Judgement debuff it leaves on the target.
  self:newSpell({
    cooldown = 20271,
    cd = 10,
    debuff = {
      {20188, 0},   -- Judgement of the Crusader (40 s)
      {20185, 0},   -- Judgement of Light (40 s)
      {20186, 0},   -- Judgement of Wisdom (40 s)
      {20184, 0},   -- Judgement of Justice (10 s)
    },
    duration = {default = 40, [20184] = 10},
    predictFrom = 20271,
    predictAura = judgementFromSeal,
    requiredKnown = 20271,
  })

  -- Holy Strike: new baseline melee strike, 10 s cooldown.
  self:newSpell({
    cooldown = 679,
    cd = 10,
  })

  -- Consecration: trained on Forever, 8 s cooldown (and 8 s on the ground).
  self:newSpell({
    cooldown = 26573,
    cd = 8,
  })

  -- Exorcism: undead/demons, 15 s cooldown.
  self:newSpell({
    cooldown = 879,
    cd = 15,
  })

  -- Hammer of Wrath: execute below 20%, 1 s cast, 6 s cooldown.
  self:newSpell({
    cooldown = 24275,
    cd = 6,
    cast = true,
  })

  -- Holy Shock (Holy): 10 s cooldown, instant.
  self:newSpell({
    cooldown = 1311606,
    cd = 10,
  })

  -- Light's Vigil (Holy, 30-point talent): 1.5 s cast, 6 s cooldown.
  self:newSpell({
    cooldown = 1310911,
    cd = 6,
    cast = true,
  })

  -- Holy Shield (Protection): 10 s buff, 10 s cooldown.
  self:newSpell({
    cooldown = 20925,
    cd = 10,
    playerbuff = 20925,
    duration = 10,
  })

  -- Swift Judgement (Protection): extra Judgement on its own 1 min cooldown.
  self:newSpell({
    cooldown = 1310994,
    cd = 60,
    smallCooldown = true,
  })

  -- Holy Light / Flash of Light casts (healing), with Divine Favor's cooldown.
  self:newSpell({
    cast = {635, 19750},
    cooldown = 20216,
    cd = 120,
    requiredKnown = {635, 19750},
  })

  -- Hammer of Justice: 6 s stun on the target, 1 min cooldown.
  self:newSpell({
    debuff = 853,
    duration = 6,
    cooldown = 853,
    cd = 60,
    smallCooldown = true,
  })
end
