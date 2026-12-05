-- EventHorizon: Rogue, for World of Warcraft: Forever (Interface 16001).
-- One rank-1 ID per spell; the addon matches auras and casts by name and hides a bar
-- until the character knows the spell. duration/cd are max-rank tooltip fallbacks.
function EventHorizon:InitializeClass()
  -- Sinister Strike (rank 1): baseline energy strike, no cooldown, known at level 1.
  self.config.gcdSpellID = 1752

  -- Slice and Dice: the attack-speed finisher every tree keeps up (max 21 s at 5 points).
  self:newSpell({
    playerbuff = 5171,
    duration = 21,
  })

  -- Rupture: bleed finisher (8-16 s by combo points, ticks every 2 s).
  self:newSpell({
    debuff = {1943, 2},
    duration = 16,
  })

  -- Garrote: stealth opener bleed (18 s, ticks every 3 s).
  self:newSpell({
    debuff = {703, 3},
    duration = 18,
  })

  -- Shank: new baseline off-hand strike that gives Energy, 10 s cooldown.
  self:newSpell({
    cooldown = 1329283,
    cd = 10,
  })

  -- Venom (Assassination talent): 6 s poison buff after Shank. Matched by the name "Venom";
  -- the talent's own ID names the aura, Shank's cast predicts it.
  self:newSpell({
    playerbuff = 1310703,
    duration = 6,
    predictFrom = 1329283,
    requiredKnown = 1310703,
  })

  -- Death Mark (Subtlety 30-point finisher): 6 s mark on the target, 10 s cooldown.
  self:newSpell({
    debuff = 1316709,
    duration = 6,
    cooldown = 1316709,
    cd = 10,
  })

  -- Hemorrhage (Subtlety): 15 s debuff that raises Rupture/Garrote damage.
  self:newSpell({
    debuff = 16511,
    duration = 15,
  })

  -- Ghostly Strike (Subtlety): 7 s dodge buff on the player, 20 s cooldown.
  self:newSpell({
    playerbuff = 14278,
    duration = 7,
    cooldown = 14278,
    cd = 20,
  })

  -- Expose Armor: 30 s armor-reduction finisher.
  self:newSpell({
    debuff = 8647,
    duration = 30,
  })

  -- Blade Flurry (Combat): 15 s buff, 2 min cooldown at half height.
  self:newSpell({
    playerbuff = 13877,
    duration = 15,
    cooldown = 13877,
    cd = 120,
    smallCooldown = true,
  })

  -- Adrenaline Rush (Combat): 15 s Energy buff, 5 min cooldown at half height.
  self:newSpell({
    playerbuff = 13750,
    duration = 15,
    cooldown = 13750,
    cd = 300,
    smallCooldown = true,
  })

  -- Kidney Shot: stun finisher (max 6 s), 20 s cooldown.
  self:newSpell({
    debuff = 408,
    duration = 6,
    cooldown = 408,
    cd = 20,
  })

  -- Riposte (Combat talent): usable after a parry, 6 s cooldown.
  self:newSpell({
    cooldown = 14251,
    cd = 6,
  })
end
