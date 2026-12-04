-- EventHorizon class config: Warlock, World of Warcraft: Forever (level 60, classic trees).
-- Every ID is the rank-1 ID of its spell (the addon matches every rank by name) and was
-- checked against the Forever spell dump. duration/cd are max-rank tooltip values; they are
-- only fallbacks, the addon learns the real values out of combat.
function EventHorizon:InitializeClass()
  self.config.gcdSpellID = 686 -- Shadow Bolt (known at level 1, no cooldown)

  -- *** Affliction *** --

  -- Corruption: the core DoT of every tree (2 s cast until Improved Corruption), ticks every 3 s.
  self:newSpell({
    debuff = {172, 3},
    cast = true,
    duration = 18,
  })

  -- Bane of Agony (the old Curse of Agony; Banes are separate from Curses now), ticks every 2 s.
  self:newSpell({
    debuff = {980, 2},
    duration = 24,
  })

  -- Siphon Life (Affliction talent), ticks every 3 s.
  self:newSpell({
    debuff = {18265, 3},
    duration = 30,
  })

  -- Channels: Wrack (30-pt Affliction talent; DoTs tick 100% faster while it channels),
  -- Drain Life and Drain Soul, with their ticks.
  self:newSpell({
    channel = {{1316697, 6}, {689, 5}, {1120, 5}},
  })

  -- *** Destruction *** --

  -- Immolate (ticks every 3 s) with the Conflagrate cooldown, which consumes it.
  self:newSpell({
    debuff = {348, 3},
    cast = true,
    duration = 15,
    cooldown = 1293817,
    cd = 10,
    smallCooldown = true,
  })

  -- Filler casts (Shadow Bolt, Incinerate, Searing Pain) with the Shadowburn cooldown.
  self:newSpell({
    cast = {686, 412758, 5676},
    cooldown = 17877,
    cd = 15,
  })

  -- *** Demonology *** --

  -- Soul Fire: long cast and 1 min cooldown (Decimation cuts the cooldown by up to 90%).
  self:newSpell({
    cast = true,
    cooldown = 6353,
    cd = 60,
  })

  -- Bane of Doom: 1 min debuff with a 1 min cooldown (level 60).
  self:newSpell({
    debuff = 603,
    cooldown = 603,
    cd = 60,
    duration = 60,
  })

  -- *** All trees *** --

  -- Curses: Elements, Weakness, Recklessness, Tongues, Exhaustion (one per Warlock per target).
  -- No duration on purpose: they range from 12 s to 5 min, so the per-spell tooltip/learned
  -- value is the better fallback than one number for the whole bar.
  self:newSpell({
    debuff = {{440892}, {702}, {704}, {1714}, {18223}},
    requiredKnown = {702, 704, 1714, 18223, 440892},
  })

  -- AoE channels: Rain of Fire (8 s, 4 ticks) and Hellfire (15 s, 1 s ticks).
  self:newSpell({
    channel = {{5740, 4}, {1949, 15}},
  })
end
