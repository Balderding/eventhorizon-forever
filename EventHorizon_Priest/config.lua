-- EventHorizon class config: Priest, World of Warcraft: Forever (level 60, classic trees).
-- Every ID is the rank-1 ID of its spell (the addon matches every rank by name) and was
-- checked against the Forever spell dump. duration/cd are max-rank tooltip values; they are
-- only fallbacks, the addon learns the real values out of combat.
function EventHorizon:InitializeClass()
  self.config.gcdSpellID = 585 -- Smite (known at level 1, no cooldown)

  -- *** Shadow *** --

  -- Shadow Word: Pain: the main DoT (+6 s with Improved Shadow Word: Pain), ticks every 3 s.
  self:newSpell({
    debuff = {589, 3},
    duration = 18,
  })

  -- Mind Blast cast and cooldown, with the Mind Flay channel (talent, 3 ticks) as the filler.
  self:newSpell({
    cast = 8092,
    channel = {{15407, 3}},
    cooldown = 8092,
    cd = 8,
  })

  -- Devouring Plague: 24 s DoT (ticks every 3 s) on a 24 s cooldown, all races now.
  self:newSpell({
    debuff = {2944, 3},
    cooldown = 2944,
    cd = 24,
    duration = 24,
  })

  -- Shadow Word: Death (new on Forever), 18 s cooldown execute.
  self:newSpell({
    cooldown = 1309595,
    cd = 18,
  })

  -- Vampiric Embrace (talent): 30 s debuff on a 30 s cooldown.
  self:newSpell({
    debuff = 15286,
    cooldown = 15286,
    cd = 30,
    duration = 30,
  })

  -- *** Discipline *** --

  -- Penance (new channel, talent): hits at once and then every 1 s for 2 s; 12 s cooldown.
  self:newSpell({
    channel = {{402174, 2}},
    cooldown = 402174,
    cd = 12,
  })

  -- Power Word: Shield on the player, with its 4 s cooldown.
  self:newSpell({
    playerbuff = 17,
    cooldown = 17,
    cd = 4,
    duration = 30,
  })

  -- *** Holy *** --

  -- Holy Fire DoT (ticks every 2 s) with the Holy Fire and Smite casts.
  self:newSpell({
    debuff = {14914, 2},
    cast = {14914, 585},
    duration = 10,
  })

  -- Renew on the target (ticks every 3 s) with the Prayer of Mending cooldown (talent) below.
  self:newSpell({
    playerbuff = {139, 3},
    auraunit = 'target',
    duration = 15,
    cooldown = 401859,
    cd = 10,
    smallCooldown = true,
    requiredKnown = 139,
  })

  -- *** All trees *** --

  -- Starshards: 6 s channel (6 ticks) on a 30 s cooldown.
  self:newSpell({
    channel = {{10797, 6}},
    cooldown = 10797,
    cd = 30,
  })
end
