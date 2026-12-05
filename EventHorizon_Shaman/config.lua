-- EventHorizon Shaman config for World of Warcraft: Forever (Interface 16001, max level 60).
-- Spell IDs are rank 1 and checked against the Forever spell dump; auras and casts match by name,
-- so one ID covers every rank. duration/cd values are max-rank fallbacks from the Forever tooltips.

function EventHorizon:InitializeClass()
  self.config.gcdSpellID = 403 -- Lightning Bolt rank 1 (level 1, no cooldown)

-- Elemental

  -- Flame Shock (DoT, ticks 3 s) with the shared shock cooldown (6 s).
  -- Earth, Flame and Frost Shock share one cooldown, so Earth Shock (learned at L4) stands for it
  -- and the bar shows from level 4.
  self:newSpell({
    debuff = {{8050, 3}, {8056, 0}},
    duration = {default = 12, [8056] = 8},
    cooldown = 8042,
    cd = 6,
    requiredKnown = {8042, 8050, 8056},
  })

  -- Lightning Bolt and Chain Lightning cast bars with the Chain Lightning cooldown
  self:newSpell({
    cast = {403, 421},
    cooldown = 421,
    cd = 6,
  })

  -- Lightning Mastery (Elemental 31-pt talent, was Elemental Mastery): 15 s buff, 3 min cooldown
  self:newSpell({
    playerbuff = 16166,
    duration = 15,
    cooldown = 16166,
    cd = 180,
  })

  -- Searing Totem (fire slot) with the Fire Nova cooldown at half height
  self:newSpell({
    totem = 3599,
    cooldown = 408341,
    cd = 10,
    smallCooldown = true,
  })

  -- Magma Totem (fire slot, 20 s AoE totem)
  self:newSpell({
    totem = 8190,
  })

-- Enhancement

  -- Stormstrike: 8 s cooldown and its 12 s debuff on the target
  self:newSpell({
    debuff = 17364,
    duration = 12,
    cooldown = 17364,
    cd = 8,
  })

  -- Maelstrom Weapon (Enhancement talent): stacks up to 5 for the next Lightning Bolt, 30 s.
  -- IDs from ForeverAuras' name table, not in the spell dump (unverified):
  -- 408505 aura, 408498 talent.
  self:newSpell({
    playerbuff = 408505,
    duration = 30,
    requiredKnown = 408498,
  })

  -- Rage of the Farseer (Enhancement 31-pt talent): 25 s attack speed buff, 3 min cooldown
  self:newSpell({
    playerbuff = 425336,
    duration = 25,
    cooldown = 425336,
    cd = 180,
  })

-- Restoration

  -- Riptide (Restoration 31-pt talent) on the target: HoT 15 s, 12 s cooldown
  self:newSpell({
    playerbuff = {408521, 3},
    auraunit = 'target',
    duration = 15,
    cooldown = 408521,
    cd = 12,
  })

  -- Healing Wave, Lesser Healing Wave and Chain Heal cast bars with the Nature's Swiftness
  -- cooldown at half height
  self:newSpell({
    cast = {331, 8004, 1064},
    cooldown = 16188,
    cd = 180,
    smallCooldown = true,
  })

  -- Mana Tide Totem (water slot, 12 s) with its 5 min cooldown
  self:newSpell({
    totem = 16190,
    cooldown = 16190,
    cd = 300,
  })
end
