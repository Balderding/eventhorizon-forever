-- EventHorizon Druid config for World of Warcraft: Forever (Interface 16001, max level 60).
-- Spell IDs are rank 1 and checked against the Forever spell dump; auras and casts match by name,
-- so one ID covers every rank. duration/cd values are max-rank fallbacks from the Forever tooltips.

function EventHorizon:InitializeClass()
  self.config.gcdSpellID = 5176 -- Wrath rank 1 (level 1, no cooldown)

-- Forms are given by the form's spell ID; the addon finds it on the stance bar
-- (the bar position depends on which forms the character has learned).
-- Caster bars use notstance (hidden in Bear/Cat).
  local bear = 5487      -- Bear Form
  local direbear = 9634  -- Dire Bear Form
  local cat = 768        -- Cat Form

-- Balance

  -- Moonfire (DoT, ticks 3 s) with the Wrath and Starfire cast bars
  self:newSpell({
    debuff = {8921, 3},
    cast = {5176, 2912},
    duration = 12,
    notstance = {bear, direbear, cat},
  })

  -- Insect Swarm (Balance talent DoT, ticks 2 s)
  self:newSpell({
    debuff = {5570, 2},
    duration = 12,
    notstance = {bear, direbear, cat},
  })

  -- Eclipse (Balance talent): every Wrath stores Starfire charges for 15 s.
  -- Aura ID 408248 is from ForeverAuras' name table, not in the spell dump (unverified).
  self:newSpell({
    playerbuff = 408248,
    duration = 15,
    requiredKnown = 408248,
    predictFrom = 5176,
    notstance = {bear, direbear, cat},
  })

  -- Faerie Fire (armor debuff, kept up by every tree; no Faerie Fire (Feral) on Forever)
  self:newSpell({
    debuff = 770,
    duration = 40,
  })

-- Feral

  -- Rip (cat finisher bleed, ticks 2 s)
  self:newSpell({
    stance = cat,
    debuff = {1079, 2},
    duration = 12,
  })

  -- Rake (cat bleed, ticks 3 s) with the Shifting Power cooldown (energy, L40) at half height
  self:newSpell({
    stance = cat,
    debuff = {1822, 3},
    duration = 9,
    cooldown = 1322605,
    cd = 8,
    smallCooldown = true,
    requiredKnown = 1822,
  })

  -- Lacerate (bear talent bleed, 5 stacks, ticks 3 s) with the Primal Bite cooldown at half height
  self:newSpell({
    stance = {bear, direbear},
    debuff = {1328617, 3},
    duration = 15,
    cooldown = 407995,
    cd = 6,
    smallCooldown = true,
    requiredKnown = {1328617, 407995},
  })

  -- Demoralizing Roar (bear debuff on the target, from level 10)
  self:newSpell({
    stance = {bear, direbear},
    debuff = 99,
    duration = 30,
  })

  -- Clearcasting from Omen of Clarity (trained passive, L20), any form.
  -- Aura ID 16870 is the classic one, not in the spell dump (unverified; matched by name).
  self:newSpell({
    playerbuff = 16870,
    duration = 15,
    requiredKnown = 16864,
  })

-- Restoration

  -- Rejuvenation on the target (HoT, ticks 3 s) with the Swiftmend cooldown at half height
  self:newSpell({
    playerbuff = {774, 3},
    auraunit = 'target',
    duration = 12,
    cooldown = 18562,
    cd = 15,
    smallCooldown = true,
    requiredKnown = 774,
    notstance = {bear, direbear, cat},
  })

  -- Regrowth on the target (HoT part, ticks 3 s) with its cast bar
  self:newSpell({
    playerbuff = {8936, 3},
    auraunit = 'target',
    cast = true,
    duration = 21,
    notstance = {bear, direbear, cat},
  })

  -- Wild Growth (Restoration talent, 3 s cast, 6 s cooldown)
  self:newSpell({
    cast = 408120,
    cooldown = 408120,
    cd = 6,
    notstance = {bear, direbear, cat},
  })

  -- Enrage (bear): 1 min cooldown.
  self:newSpell({
    cooldown = 5229,
    cd = 60,
    stance = {bear, direbear},
    smallCooldown = true,
  })
end
