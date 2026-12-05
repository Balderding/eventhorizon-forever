-- EventHorizon: Warrior config for World of Warcraft: Forever (Interface 16001)
-- Spell IDs are rank 1 (bars match by name, so every rank counts).
-- Durations/cooldowns are max-rank tooltip values from the Forever spell data;
-- they are only fallbacks, the addon learns the real ones out of combat.
-- Trees: 1 Arms, 2 Fury, 3 Protection. Stances: 1 Battle, 2 Defensive, 3 Berserker.
-- Only abilities that cannot be used outside one stance are stance-gated.

function EventHorizon:InitializeClass()
  self.config.gcdSpellID = 6673 -- Battle Shout (rank 1, level 1, instant, no cooldown)

-- Arms / baseline

  -- Rend (bleed, 21 s, ticks every 3 s); the warrior's own DoT from level 4
  self:newSpell({
    debuff = {772, 3},
    duration = 21,
  })

  -- Mortal Strike (6 s cooldown) and its healing debuff (10 s)
  self:newSpell({
    debuff = 12294,
    duration = 10,
    cooldown = 12294,
    cd = 6,
  })

  -- Overpower (5 s cooldown after a dodge); Battle Stance only
  self:newSpell({
    cooldown = 7384,
    cd = 5,
    stance = 1,
  })

  -- Slam (1.5 s cast, 15 s cooldown)
  self:newSpell({
    cast = 1240193,
    cooldown = 1240193,
    cd = 15,
  })

-- Fury

  -- Bloodthirst (6 s cooldown)
  self:newSpell({
    cooldown = 23881,
    cd = 6,
  })

  -- Whirlwind (10 s cooldown); Berserker Stance only
  self:newSpell({
    cooldown = 1680,
    cd = 10,
    stance = 3,
  })

  -- Reckless Swings (8 s rage buff, 15 s cooldown)
  self:newSpell({
    playerbuff = 1329555,
    duration = 8,
    cooldown = 1329555,
    cd = 15,
  })

-- Protection

  -- Shield Slam (6 s cooldown)
  self:newSpell({
    cooldown = 23922,
    cd = 6,
  })

  -- Revenge (5 s cooldown after a block/dodge/parry); Defensive Stance only
  self:newSpell({
    cooldown = 6572,
    cd = 5,
    stance = 2,
  })

  -- Shield Block (7 s buff, 5 s cooldown); Defensive Stance only
  self:newSpell({
    playerbuff = 2565,
    duration = 7,
    cooldown = 2565,
    cd = 5,
    stance = 2,
  })

-- Debuffs kept on the target (all trees)

  -- Sunder Armor (30 s, 5 stacks; other warriors' stacks count too)
  self:newSpell({
    debuff = 7386,
    duration = 30,
    unique = true,
  })

  -- Thunder Clap (30 s attack-speed slow, 6 s cooldown)
  self:newSpell({
    debuff = 6343,
    duration = 30,
    cooldown = 6343,
    cd = 6,
  })

  -- Demoralizing Shout (45 s)
  self:newSpell({
    debuff = 1160,
    duration = 45,
  })

  -- Victory Rush (new baseline, L20): 30 s cooldown, heals.
  self:newSpell({
    cooldown = 402927,
    cd = 30,
    smallCooldown = true,
  })

  -- Spearing Strike (new Arms talent): 20 s cooldown, Battle Stance.
  self:newSpell({
    cooldown = 1310222,
    cd = 20,
    stance = 1,
  })

  -- Sweeping Strikes: 30 s cooldown, Battle Stance.
  self:newSpell({
    cooldown = 12292,
    cd = 30,
    stance = 1,
    smallCooldown = true,
  })
end
