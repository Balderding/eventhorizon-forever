-- EventHorizon: Hunter, for World of Warcraft: Forever (Interface 16001).
-- One rank-1 ID per spell; the addon matches auras and casts by name and hides a bar
-- until the character knows the spell. duration/cd are max-rank tooltip fallbacks.
function EventHorizon:InitializeClass()
  -- Serpent Sting (rank 1): baseline sting with no cooldown (Auto Shot is off the GCD).
  self.config.gcdSpellID = 1978

  -- Stings: Serpent (15 s DoT, ticks every 3 s), Scorpid (20 s), Viper (8 s).
  -- A hunter has one sting per target, so they share one bar.
  self:newSpell({
    debuff = {{1978, 3}, {3043, 0}, {3034, 0}},
    duration = {default = 15, [3043] = 20, [3034] = 8},
    requiredKnown = {1978, 3043, 3034},
  })

  -- Arcane Shot + Summon Hawk (Beast Mastery): one shared 6 s cooldown.
  self:newSpell({
    cooldown = {3044, 1293241},
    cd = 6,
  })

  -- Aimed Shot (2 s cast) + Multi-Shot: one shared 6 s cooldown.
  self:newSpell({
    cast = 19434,
    cooldown = {19434, 2643},
    cd = 6,
  })

  -- Sniper Shot (Marksmanship 30-point shot): 4 s cast, 15 s cooldown.
  self:newSpell({
    cast = 1310687,
    cooldown = 1310687,
    cd = 15,
  })

  -- Hunter's Mark: 2 min mark kept on the target.
  self:newSpell({
    debuff = 1130,
    duration = 120,
  })

  -- Bestial Wrath (Beast Mastery): pet rage, 2 min cooldown.
  self:newSpell({
    cooldown = 19574,
    cd = 120,
  })

  -- Rapid Fire: 15 s attack-speed buff, 5 min cooldown at half height.
  self:newSpell({
    playerbuff = 3045,
    duration = 15,
    cooldown = 3045,
    cd = 300,
    smallCooldown = true,
  })

  -- Fire traps (Immolation Trap, Explosive Trap): 30 s cooldown.
  self:newSpell({
    cooldown = {13795, 13813},
    cd = 30,
  })

  -- Raptor Strike (melee, 6 s cooldown) with the Wing Clip slow (10 s) on the target.
  self:newSpell({
    debuff = 2974,
    duration = 10,
    cooldown = 2973,
    cd = 6,
  })

  -- Mongoose Bite + Counterattack (Survival): reactive melee strikes, 5 s cooldowns.
  self:newSpell({
    cooldown = {1495, 19306},
    cd = 5,
  })

  -- Lacerating Strikes (Survival talent): 21 s bleed from Mongoose Bite.
  self:newSpell({
    debuff = 1310536,
    duration = 21,
    predictFrom = 1495,
    requiredKnown = 1310533,
  })

  -- Strider Kick (Survival): melee kick, 8 s cooldown.
  self:newSpell({
    cooldown = 1317257,
    cd = 8,
  })

  -- Concussive Shot: 12 s cooldown.
  self:newSpell({
    cooldown = 5116,
    cd = 12,
    smallCooldown = true,
  })
end
