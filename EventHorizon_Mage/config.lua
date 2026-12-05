-- EventHorizon: Mage config for World of Warcraft: Forever (Interface 16001)
-- Spell IDs are rank 1 (bars match by name, so every rank counts).
-- Durations/cooldowns are max-rank tooltip values from the Forever spell data;
-- they are only fallbacks, the addon learns the real ones out of combat.
-- Trees: 1 Arcane, 2 Fire, 3 Frost.

function EventHorizon:InitializeClass()
  self.config.gcdSpellID = 1459 -- Arcane Intellect (rank 1, level 1, instant, no cooldown)

-- Fire / baseline

  -- Fireball (cast + its 8 s burn, ticks every 2 s); the main levelling nuke
  self:newSpell({
    debuff = {133, 2},
    cast = true,
    duration = 8,
  })

  -- Pyroblast (6 s cast + 12 s burn, ticks every 3 s)
  self:newSpell({
    debuff = {11366, 3},
    cast = true,
    duration = 12,
  })

  -- Fire Blast (8 s cooldown) with Heating Up stacks (Fire talent, 20 s, up to 3;
  -- Fire Blast adds a stack on every hit, the stacks speed up Pyroblast)
  self:newSpell({
    cooldown = 2136,
    cd = 8,
    playerbuff = 400624,
    duration = 20,
  })

  -- Scorch casts and the Fire Vulnerability they stack (Improved Scorch: 30 s, 5 stacks).
  -- Fire tree only, so untalented mages see no phantom vulnerability bar.
  self:newSpell({
    debuff = 22959,
    cast = 2948,
    predictFrom = 2948,
    duration = 30,
    requiredTree = 2,
  })

-- Frost

  -- Frostbolt (cast + its 9 s chill)
  self:newSpell({
    debuff = 116,
    cast = true,
    duration = 9,
  })

  -- Frostfire Bolt (cast + its 9 s burn and slow)
  self:newSpell({
    debuff = {401502, 3},
    cast = true,
    duration = 9,
  })

  -- Ice Lance (8 s cooldown) with Fingers of Frost charges (Frost talent, 15 s)
  self:newSpell({
    cooldown = 1312002,
    cd = 8,
    playerbuff = 400647,
    duration = 15,
  })

  -- Cone of Cold (10 s cooldown; the Winter's Chill payoff for Frost)
  self:newSpell({
    cooldown = 120,
    cd = 10,
  })

  -- Ice Barrier (1 min shield and +15% Frost damage, 30 s cooldown)
  self:newSpell({
    playerbuff = 11426,
    duration = 60,
    cooldown = 11426,
    cd = 30,
  })

-- Arcane

  -- Arcane Blast casts and its self-buff (up to 4 stacks, 18 s from the first cast;
  -- recasts add stacks but do not refresh it)
  self:newSpell({
    playerbuff = 400574,
    cast = true,
    duration = 18,
    refreshable = false,
  })

  -- Arcane Missiles (5 s channel, 5 ticks) with the Missile Barrage proc (Arcane talent)
  self:newSpell({
    channel = {{5143, 5}},
    playerbuff = 400588,
    duration = 15,
  })

  -- Arcane Wrath (3.5 s cast, 6 s cooldown)
  self:newSpell({
    cast = 1326079,
    cooldown = 1326079,
    cd = 6,
  })

  -- Arcane Power (15 s buff, 3 min cooldown)
  self:newSpell({
    playerbuff = 12042,
    duration = 15,
    cooldown = 12042,
    cd = 180,
  })

  -- Frost Nova: 25 s cooldown (the freeze enables Shatter and Ice Lance).
  self:newSpell({
    cooldown = 122,
    cd = 25,
    smallCooldown = true,
  })
end
