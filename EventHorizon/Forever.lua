-- Forever.lua: readable timing data for EventHorizon on World of Warcraft: Forever.
--
-- Forever runs with the Midnight addon restrictions:
--   * no combat log for addons,
--   * aura and cooldown numbers are "secret" in combat (they cannot be
--     compared or used in arithmetic), and the presence of the player's
--     debuffs on an enemy target is secret too.
-- EventHorizon draws every bar from plain numbers. This file hands it plain
-- numbers in every case:
--   1. Readable values are used as they are, and teach us each spell's
--      aura duration and cooldown ("learned" values, saved per class).
--   2. When values are secret, the last readable state is kept and the
--      player's own casts (UNIT_SPELLCAST_SUCCEEDED, which stays readable for
--      the player's own spells) predict new auras and cooldowns from the
--      learned durations (or the spell tooltip, or the class config).
-- It also keeps a small log and error list in SavedVariables
-- (EventHorizonDBG.forever) so problems can be read after a session.
local _, ns = ...
local compat = ns.compat
local issecret = compat.issecretvalue
local anysecret = compat.anysecret

local F = { mirrorActive = {} }
ns.forever = F

local GetTime, pcall, type, pairs, ipairs, tonumber, select =
      GetTime, pcall, type, pairs, ipairs, tonumber, select
local C_Spell, C_UnitAuras = C_Spell, C_UnitAuras

F.isForever = (select(4, GetBuildInfo()) or 0) >= 16000 and (select(4, GetBuildInfo()) or 0) < 17000

------------------------------------------------------------------------
-- Logging (kept in SavedVariables so it can be read outside the game)
------------------------------------------------------------------------
local LOGMAX, ERRMAX = 400, 60
local pendingLog = {}

local function store()
  if type(EventHorizonDBG) ~= 'table' then return nil end
  local s = EventHorizonDBG.forever
  if type(s) ~= 'table' then
    s = {}
    EventHorizonDBG.forever = s
  end
  s.log = s.log or {}
  s.errors = s.errors or {}
  s.learn = s.learn or {}
  return s
end

local function safestr(v)
  if issecret(v) then return '<secret>' end
  return tostring(v)
end

function F.Log(...)
  local n = select('#', ...)
  local parts = {}
  for i = 1, n do parts[i] = safestr((select(i, ...))) end
  local line = string.format('%.2f %s', GetTime(), table.concat(parts, ' '))
  local s = store()
  if not s then
    pendingLog[#pendingLog + 1] = line
    return
  end
  if #pendingLog > 0 then
    for _, l in ipairs(pendingLog) do s.log[#s.log + 1] = l end
    pendingLog = {}
  end
  s.log[#s.log + 1] = line
  while #s.log > LOGMAX do table.remove(s.log, 1) end
end

local errorsSeen = {}
function F.Error(err)
  local msg = safestr(err)
  local key = msg:sub(1, 200)
  if errorsSeen[key] then
    errorsSeen[key] = errorsSeen[key] + 1
    return
  end
  errorsSeen[key] = 1
  local trace = debugstack and debugstack(2, 12, 0) or ''
  local s = store()
  if s then
    s.errors[#s.errors + 1] = { time = date and date('%Y-%m-%d %H:%M:%S') or '', msg = msg, stack = trace }
    while #s.errors > ERRMAX do table.remove(s.errors, 1) end
  end
  if DEFAULT_CHAT_FRAME and F.chatErrors ~= false then
    DEFAULT_CHAT_FRAME:AddMessage('|cffffd200EventHorizon error|r (saved for /eh errors): ' .. msg:sub(1, 180))
  end
end

-- Call f(...) and log any error instead of breaking the caller.
function F.Try(f, ...)
  local ok, a, b, c, d, e, g, h = xpcall(f, F.Error, ...)
  if ok then return a, b, c, d, e, g, h end
end

------------------------------------------------------------------------
-- Restriction state
------------------------------------------------------------------------
function F.AurasSecret()
  if C_Secrets and C_Secrets.ShouldAurasBeSecret then
    local ok, v = pcall(C_Secrets.ShouldAurasBeSecret)
    if ok and not issecret(v) then return v and true or false end
  end
  return InCombatLockdown and InCombatLockdown() or false
end

function F.CooldownsSecret()
  if C_Secrets and C_Secrets.ShouldCooldownsBeSecret then
    local ok, v = pcall(C_Secrets.ShouldCooldownsBeSecret)
    if ok and not issecret(v) then return v and true or false end
  end
  return false
end

-- A readable value or nil.
-- (Secret checks always come first: comparing or testing a secret value errors.)
local function R(v)
  if issecret(v) or v == nil then return nil end
  return v
end
F.R = R

-- A readable boolean, or the given default when secret/unknown.
function F.Bool(v, default)
  if issecret(v) then return default end
  if v == nil then return default end
  return v and true or false
end

-- Identity of a unit for bookkeeping: its GUID when readable, else the last
-- readable GUID of that unit token (kept until the target/focus changes),
-- else the token itself.
local lastGUID = {}
function F.UnitKey(unit)
  if not unit then return nil end
  local ok, guid = pcall(UnitGUID, unit)
  if ok and not issecret(guid) and guid then
    lastGUID[unit] = guid
    return guid
  end
  if lastGUID[unit] then return lastGUID[unit] end
  return 'unit:' .. unit
end

-- The unit token now points at another unit: forget its cached GUID.
function F.ClearUnitKey(unit)
  lastGUID[unit] = nil
end

function F.UnitExists(unit)
  local ok, v = pcall(UnitExists, unit)
  if not ok then return false end
  return F.Bool(v, true)
end

function F.UnitIsDead(unit)
  local ok, v = pcall(UnitIsDead, unit)
  if not ok then return false end
  return F.Bool(v, false)
end

------------------------------------------------------------------------
-- Spell names (spell data loads lazily on the modern client)
------------------------------------------------------------------------
function F.SpellName(id)
  if issecret(id) or id == nil then return nil end
  if C_Spell and C_Spell.GetSpellName then
    local ok, n = pcall(C_Spell.GetSpellName, id)
    if ok and not issecret(n) and n then return n end
  end
  local n = compat.GetSpellInfo(id)
  if not issecret(n) and n then return n end
  if C_Spell and C_Spell.RequestLoadSpellData and type(id) == 'number' then
    pcall(C_Spell.RequestLoadSpellData, id)
  end
end

------------------------------------------------------------------------
-- Learned durations
------------------------------------------------------------------------
-- learn.aura[id] / learn.aura[name] = seconds
-- learn.cd[id]   / learn.cd[name]   = seconds
-- learn.gcd = seconds
local learnMem = { aura = {}, cd = {}, channel = {} }
local function learn()
  local s = store()
  if not s then return learnMem end
  local cls = select(2, UnitClass('player')) or 'ANY'
  local L = s.learn[cls]
  if type(L) ~= 'table' then
    L = { aura = {}, cd = {}, channel = {} }
    s.learn[cls] = L
  end
  L.aura = L.aura or {}
  L.cd = L.cd or {}
  L.channel = L.channel or {}
  -- merge whatever was learned before SavedVariables existed
  if learnMem ~= L then
    for k, t in pairs(learnMem) do
      if type(t) == 'table' then for a, b in pairs(t) do L[k][a] = L[k][a] or b end end
    end
    learnMem = L
  end
  return L
end
F.Learned = learn

local function learnAura(id, name, duration)
  duration = R(duration)
  if not duration or duration <= 0 or duration > 3600 then return end
  local L = learn()
  if id and not issecret(id) then L.aura[id] = duration end
  if name and not issecret(name) then L.aura[name] = duration end
end

local learnCD
function F.LearnCD(id, name, duration) return learnCD(id, name, duration) end
function learnCD(id, name, duration)
  duration = R(duration)
  if not duration or duration <= 1.6 or duration > 3600 then return end
  local L = learn()
  if id and not issecret(id) and type(id) == 'number' then L.cd[id] = duration end
  if name and not issecret(name) then L.cd[name] = duration end
end

-- Parse a duration out of a spell tooltip ("for 18 sec", "over 12 sec", "lasts 2 min").
local function descDuration(id)
  if not (C_Spell and C_Spell.GetSpellDescription) or type(id) ~= 'number' then return nil end
  local ok, d = pcall(C_Spell.GetSpellDescription, id)
  if not ok or issecret(d) or not d or d == '' then return nil end
  local function timeUnit(u)
    return u and (u:find('^sec') or u:find('^min') or u:find('^hour')) and u or nil
  end
  local n, unit
  for _, pat in ipairs({ '[Oo]ver (%d+%.?%d*) (%a+)', '[Ff]or (%d+%.?%d*) (%a+)', '[Ll]asts (%d+%.?%d*) (%a+)',
                         '(%d+%.?%d*) (sec)' }) do
    for a, b in d:gmatch(pat) do
      if timeUnit(b) then n, unit = a, b break end
    end
    if n then break end
  end
  n = tonumber(n)
  if not n then return nil end
  if unit:find('^min') then n = n * 60 elseif unit:find('^hour') then n = n * 3600 end
  return n
end

-- Best guess for how long the aura `auraName` lasts when spell `castID` is cast.
function F.AuraDuration(castID, auraName, configured)
  local L = learn()
  return (castID and L.aura[castID]) or (auraName and L.aura[auraName]) or configured or descDuration(castID)
end

function F.CooldownDuration(id, name, configured)
  local L = learn()
  local d = (id and L.cd[id]) or (name and L.cd[name]) or configured
  if d then return d end
  if GetSpellBaseCooldown and type(id) == 'number' then
    local ok, ms = pcall(GetSpellBaseCooldown, id)
    ms = ok and R(ms)
    if ms and ms > 1600 then return ms / 1000 end
  end
end

------------------------------------------------------------------------
-- Rank families: every spell ID that shares a name with a watched spell
------------------------------------------------------------------------
local family = {}   -- name -> { [id] = true }
F.family = family
function F.AddToFamily(id)
  if type(id) ~= 'number' or issecret(id) then return end
  local name = F.SpellName(id)
  if not name then return end
  family[name] = family[name] or {}
  family[name][id] = true
end

-- Names of every spell in the player's spellbook (any rank).
F.knownNames = {}
F.spellbookOK = false

function F.ScanSpellbook()
  if not (C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines) then return end
  local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
  local okN, lines = pcall(C_SpellBook.GetNumSpellBookSkillLines)
  if not okN or not R(lines) then return end
  local names, count = {}, 0
  for l = 1, lines do
    local okL, info = pcall(C_SpellBook.GetSpellBookSkillLineInfo, l)
    if okL and type(info) == 'table' and R(info.itemIndexOffset) and R(info.numSpellBookItems) then
      for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
        local okI, item = pcall(C_SpellBook.GetSpellBookItemInfo, i, bank)
        if okI and type(item) == 'table' and R(item.spellID) and R(item.name) then
          local notOffSpec = item.isOffSpec == nil or issecret(item.isOffSpec) or not item.isOffSpec
          local notFuture = item.itemType == nil or issecret(item.itemType) or not (Enum and Enum.SpellBookItemType
            and Enum.SpellBookItemType.FutureSpell and item.itemType == Enum.SpellBookItemType.FutureSpell)
          if notOffSpec and notFuture then
            names[item.name] = true
            count = count + 1
          end
          if family[item.name] then family[item.name][item.spellID] = true end
        end
      end
    end
  end
  if count > 0 then
    F.knownNames = names
    F.spellbookOK = true
  end
end

------------------------------------------------------------------------
-- Watch list, filled by EventHorizon when it builds its bars
------------------------------------------------------------------------
-- watch.aura[unitKind][auraName] = { castNames = {[name]=true}, duration = n }
--   unitKind is 'player' (buffs on the player) or the configured auraunit.
-- watch.cast[castName] = list of { unit = auraunit, aura = auraName, kind = 'buff'|'debuff', duration = n }
local watch = { cast = {} }
F.watch = watch

function F.ResetWatch()
  watch.cast = {}
end

-- A bar that shows aura `auraName` on `unit` (kind 'buff' or 'debuff') can be
-- started by casting `castName`.
-- resolve (optional): function returning the aura name to predict at cast time
-- (e.g. Judgement applies a different debuff for each seal), or nil for none.
-- durations (optional): { [auraName] = seconds } for bars whose auras last differently.
local watchedAuras = {} -- unit -> kind -> { auraName = true }
local watchedAny = { buff = {}, debuff = {} } -- kind -> names on any unit (mouseover bars)
F.watchedAuras = watchedAuras

function F.WatchCast(castName, unit, auraName, kind, duration, resolve, durations, stacks)
  if not (castName and auraName and unit) then return end
  watchedAuras[unit] = watchedAuras[unit] or {}
  watchedAuras[unit][kind] = watchedAuras[unit][kind] or {}
  watchedAuras[unit][kind][auraName] = true
  if watchedAny[kind] then watchedAny[kind][auraName] = true end
  if durations then
    for n in pairs(durations) do
      watchedAuras[unit][kind][n] = true
      if watchedAny[kind] then watchedAny[kind][n] = true end
    end
  end
  family[auraName] = family[auraName] or {}
  family[castName] = family[castName] or {}
  local list = watch.cast[castName]
  if not list then list = {}; watch.cast[castName] = list end
  for _, w in ipairs(list) do
    if w.unit == unit and w.aura == auraName then
      w.duration = w.duration or duration
      w.resolve = w.resolve or resolve
      w.durations = w.durations or durations
      w.stacks = w.stacks or stacks
      return
    end
  end
  list[#list + 1] = { unit = unit, aura = auraName, kind = kind, duration = duration, resolve = resolve,
    durations = durations, stacks = stacks }
end

------------------------------------------------------------------------
-- Aura state
------------------------------------------------------------------------
-- last readable snapshot per unit key: snap[key] = { buff = list, debuff = list, time = t }
local snap = {}
-- predictions per unit key: pred[key][kind][auraName] = entry
local pred = {}
F.snap, F.pred = snap, pred

local function copyAura(a, sourceOverride)
  return {
    name = a.name, icon = a.icon, count = a.count, duration = a.duration,
    expirationTime = a.expirationTime, source = sourceOverride or a.source,
    spellID = a.spellID, predicted = a.predicted, stale = a.stale,
  }
end

-- Read all auras of a unit with a filter; nil when anything is secret.
local function readList(unit, filter)
  local out = {}
  if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then
    -- very old client: the compat UnitAura
    for i = 1, 100 do
      local name, icon, count, _, duration, expirationTime, source, _, _, spellID = compat.UnitAura(unit, i, filter)
      if not name then break end
      if anysecret(name, icon, count, duration, expirationTime, source, spellID) then return nil end
      out[#out + 1] = { name = name, icon = icon, count = count, duration = duration,
        expirationTime = expirationTime, source = source, spellID = spellID }
    end
    return out
  end
  for i = 1, 100 do
    local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
    if not ok then return nil end
    if issecret(a) then return nil end
    if a == nil then break end
    local name, icon, count, duration, expirationTime, source, spellID =
      a.name, a.icon, a.applications, a.duration, a.expirationTime, a.sourceUnit, a.spellId
    if anysecret(name, icon, count, duration, expirationTime, source, spellID) then return nil end
    if name and spellID then
      out[#out + 1] = { name = name, icon = icon, count = count, duration = duration,
        expirationTime = expirationTime, source = source, spellID = spellID }
    end
  end
  return out
end

-- Per-ID lookups for the watched names: used when the full list is secret.
local noAuras = {}
local function readWatched(unit, kind)
  local names = (watchedAuras[unit] and watchedAuras[unit][kind]) or watchedAny[kind]
  if not (names and C_UnitAuras) then return noAuras end
  local out = {}
  local filter = kind == 'buff' and 'HELPFUL' or 'HARMFUL'
  for name in pairs(names) do
    for id in pairs(family[name] or noAuras) do
      local ok, a
      if unit == 'player' and C_UnitAuras.GetPlayerAuraBySpellID then
        ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
      elseif C_UnitAuras.GetUnitAuraBySpellID then
        ok, a = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, id, filter)
      end
      if ok and type(a) == 'table' and not issecret(a) then
        local isHelpful = R(a.isHelpful)
        local okKind = (isHelpful == nil) or (kind == 'buff' and isHelpful) or (kind == 'debuff' and not isHelpful)
        local n, ic, ct, du, ex, src, sid =
          a.name, a.icon, a.applications, a.duration, a.expirationTime, a.sourceUnit, a.spellId
        if okKind and not anysecret(n, ic, ct, du, ex, src, sid) and n then
          out[#out + 1] = { name = n, icon = ic, count = ct, duration = du,
            expirationTime = ex, source = src, spellID = sid }
          break
        end
      end
    end
  end
  return out
end

local function dropExpired(list, now)
  if not list then return end
  for i = #list, 1, -1 do
    local a = list[i]
    if a.expirationTime and a.expirationTime > 0 and a.expirationTime < now - 0.5 then
      table.remove(list, i)
    end
  end
end

-- Merge readable/stale/predicted information into `out` (EventHorizon's vars.buff[unit] or vars.debuff[unit]).
-- kind is 'buff' or 'debuff'.
function F.FillAuras(unit, kind, out)
  table.wipe(out)
  local now = GetTime()
  local key = F.UnitKey(unit)
  local filter = kind == 'buff' and 'HELPFUL' or 'HARMFUL'
  local list = readList(unit, filter)
  snap[key] = snap[key] or {}
  local s = snap[key]
  s.time = now

  -- While auras are restricted, a readable list may still leave out what the
  -- client hides; then it only adds to what we know and never removes.
  local restricted = F.AurasSecret()
  if list and not restricted then
    -- Fully readable: this is the truth. Learn durations and keep a snapshot.
    for _, a in ipairs(list) do
      out[#out + 1] = a
      if a.source == 'player' or a.source == 'pet' then
        learnAura(a.spellID, a.name, a.duration)
      end
    end
    s[kind] = {}
    for i, a in ipairs(list) do s[kind][i] = copyAura(a) end
    s.time = now
    -- keep very fresh predictions for auras that have not landed yet (spell travel time)
    local p = pred[key] and pred[key][kind]
    if p then
      for name, e in pairs(p) do
        local present = false
        for _, a in ipairs(list) do if a.name == name then present = true break end end
        if present or now - e.cast > 1.5 then
          p[name] = nil
        elseif e.expirationTime > now then
          out[#out + 1] = copyAura(e)
        end
      end
    end
    F.lastReadable = now
    return true
  end

  -- Secret: start from the last readable snapshot of this unit.
  local merged, byName = {}, {}
  if s[kind] then
    dropExpired(s[kind], now)
    for _, a in ipairs(s[kind]) do
      local c = copyAura(a); c.stale = true
      merged[#merged + 1] = c; byName[c.name] = c
    end
  end
  -- Readable results (the restricted list, or per-ID lookups) win over the snapshot.
  for _, a in ipairs(list or readWatched(unit, kind)) do
    local old = byName[a.name]
    if old then
      for k, v in pairs(a) do old[k] = v end
      old.stale = nil
    else
      merged[#merged + 1] = a; byName[a.name] = a
    end
  end
  -- Predictions win over stale entries when they are newer.
  local p = pred[key] and pred[key][kind]
  if p then
    for name, e in pairs(p) do
      if e.expirationTime < now then
        p[name] = nil
      else
        local old = byName[name]
        if not old then
          local c = copyAura(e)
          merged[#merged + 1] = c; byName[name] = c
        elseif old.stale or (old.predicted and (e.start or 0) > ((old.expirationTime or 0) - (old.duration or 0))) then
          for k, v in pairs(e) do old[k] = v end
          old.stale = nil
          old.predicted = true
        end
      end
    end
  end
  -- Newest first: a bar with several auras (seals, Judgements) shows the one
  -- just cast rather than an older entry kept from the snapshot.
  -- Auras drawn exactly from the Cooldown Manager (Mirror.lua) are left out.
  local mirrored = F.mirrorActive
  for _, a in ipairs(merged) do if not a.stale and not mirrored[a.name] then out[#out + 1] = a end end
  for _, a in ipairs(merged) do if a.stale and not mirrored[a.name] then out[#out + 1] = a end end
  return false
end

-- Drop bookkeeping of units not seen for 10 minutes.
function F.Purge()
  local now = GetTime()
  for key, s in pairs(snap) do
    if (s.time or 0) < now - 600 then snap[key] = nil; pred[key] = nil end
  end
end

-- Forget what we know about a unit (it died, or the target is gone).
function F.ForgetUnit(unit)
  local key = F.UnitKey(unit)
  snap[key] = nil
  pred[key] = nil
end

local function addPrediction(unit, kind, auraName, castID, duration, icon, stacks)
  if not duration or duration <= 0 then return end
  local key = F.UnitKey(unit)
  pred[key] = pred[key] or {}
  pred[key][kind] = pred[key][kind] or {}
  local now = GetTime()
  local old = pred[key][kind][auraName]
  local count = 1
  -- stacking auras: keep counting up while the old one is still running
  if old and old.expirationTime > now then count = (old.count or 1) + (old.stacks and 1 or 0) end
  pred[key][kind][auraName] = {
    name = auraName, icon = icon, count = count, duration = duration,
    expirationTime = now + duration, source = 'player', spellID = castID,
    predicted = true, start = now, cast = now, stacks = stacks,
  }
  F.Log('predict', kind, auraName, unit, string.format('%.1f', duration))
end

------------------------------------------------------------------------
-- Cooldowns
------------------------------------------------------------------------
local cdState = {}  -- key (id or name) -> { start, duration }
local lastCast = {} -- spell name -> GetTime() of the last successful cast
local lastCastID = {}
F.lastCast = lastCast

local gcd = { start = 0, duration = 0 }

-- start, duration, enabled(1/0) with readable numbers, or nil when nothing is known.
function F.SpellCooldown(spell, configuredCD)
  if spell == nil then return end
  local name = type(spell) == 'string' and spell or F.SpellName(spell)
  -- Drawn exactly by Exact.lua while in combat: no predicted segment as well.
  if name and F.exactSpells and F.exactSpells[name] and F.CooldownsSecret() then return 0, 0, 1 end
  -- Ranks have their own IDs; ask by name so the known rank answers.
  local start, duration, enabled = compat.GetSpellCooldown(name or spell)
  if not issecret(start) and start == nil and name then start, duration, enabled = compat.GetSpellCooldown(spell) end
  local key = name or spell
  local now = GetTime()
  if not anysecret(start, duration) and start ~= nil and duration ~= nil then
    if issecret(enabled) then enabled = 1 end
    if duration and duration > 1.6 then
      learnCD(type(spell) == 'number' and spell or nil, name, duration)
      cdState[key] = { start = start, duration = duration }
    elseif duration == 0 then
      cdState[key] = nil
    end
    return start, duration, enabled or 1
  end
  -- Secret: use what we saw last, or predict from our own cast.
  local st = cdState[key]
  local lc = name and lastCast[name]
  if lc and (not st or lc > st.start + 0.5) then
    local d = F.CooldownDuration(lastCastID[name] or (type(spell) == 'number' and spell) or nil, name, configuredCD)
    if d then
      st = { start = lc, duration = d }
      cdState[key] = st
    end
  end
  -- The duration object can still tell "ready" publicly.
  if st and C_Spell and C_Spell.GetSpellCooldownDuration then
    local ok, dobj = pcall(C_Spell.GetSpellCooldownDuration, spell, true)
    if ok and dobj and dobj.IsZero then
      local ok2, z = pcall(dobj.IsZero, dobj)
      if ok2 and not issecret(z) and z == true and st.start + st.duration > now + 0.5 then
        -- it is ready already (reset or reduced)
        st.duration = math.max(0, now - st.start)
      end
    end
  end
  if st then
    if st.start + st.duration > now then return st.start, st.duration, 1 end
    return 0, 0, 1
  end
  return nil
end

-- The current shapeshift form as a table key ('0' when none or unknown).
function F.FormKey()
  local ok, f = pcall(GetShapeshiftForm)
  f = ok and R(f) or 0
  return tostring(f)
end

local function learnedGCD()
  local L = learn()
  return (L.gcdForm and L.gcdForm[F.FormKey()]) or L.gcd or 1.5
end

-- GCD: start, duration (readable or predicted)
function F.GCD(spell)
  local start, duration = compat.GetSpellCooldown(spell)
  if not anysecret(start, duration) and start ~= nil and duration ~= nil then
    if duration > 0 and duration <= 1.6 then
      local L = learn()
      L.gcd = duration
      L.gcdForm = L.gcdForm or {}
      L.gcdForm[F.FormKey()] = duration
    end
    return start, duration
  end
  if gcd.start + gcd.duration > GetTime() then return gcd.start, gcd.duration end
  return 0, 0
end

function F.ItemCooldown(item)
  local start, duration, enabled = compat.GetItemCooldown(item)
  if not anysecret(start, duration) and start ~= nil and duration ~= nil then
    if issecret(enabled) or enabled == nil then enabled = 1
    elseif enabled == true then enabled = 1
    elseif enabled == false then enabled = 0 end
    cdState['item:' .. tostring(item)] = { start = start, duration = duration }
    return start, duration, enabled
  end
  local st = cdState['item:' .. tostring(item)]
  if st then
    if st.start + st.duration > GetTime() then return st.start, st.duration, 1 end
    return 0, 0, 1
  end
  return nil
end

function F.SpellCharges(spell)
  local cur, max, start, duration = compat.GetSpellCharges(spell)
  if anysecret(cur, max, start, duration) or cur == nil or max == nil then return nil end
  return cur, max, start, duration
end

------------------------------------------------------------------------
-- Casts
------------------------------------------------------------------------
-- startMS, endMS for the player's cast/channel, readable or predicted.
function F.CastTimes(func, unit, spellID, isChannel, update)
  local ok, name, text, tex, startMS, endMS = pcall(func, unit)
  if ok and not anysecret(startMS, endMS) and startMS and endMS then
    if isChannel and not update and not issecret(spellID) and spellID then
      learn().channel[spellID] = (endMS - startMS) / 1000
    end
    return startMS, endMS
  end
  if update then return nil end -- keep the current end: a guess would restart the cast
  local now = GetTime()
  local ct
  if isChannel then
    ct = not issecret(spellID) and spellID and learn().channel[spellID]
  else
    local _, _, _, _, _, _, castMS = compat.GetSpellInfo(spellID)
    ct = R(castMS) and castMS / 1000
  end
  if ct and ct > 0 then return now * 1000, (now + ct) * 1000 end
end

------------------------------------------------------------------------
-- Events: the player's own casts drive the predictions
------------------------------------------------------------------------
local ev = CreateFrame('Frame')
F.frame = ev

-- Does this spell trigger the global cooldown? (unknown -> yes)
local function triggersGCD(spellID)
  if not GetSpellBaseCooldown or type(spellID) ~= 'number' then return true end
  local ok, _, gcdMS = pcall(GetSpellBaseCooldown, spellID)
  if ok and not issecret(gcdMS) and gcdMS == 0 then return false end
  return true
end

local startedCasts = {} -- castGUID -> true for casts that began with UNIT_SPELLCAST_START
local sentCasts = {}    -- castGUID -> true when UNIT_SPELLCAST_SENT already started the GCD
local sentTarget = {}   -- castGUID -> target name given at the key press (readable only)

-- Spell queue window in seconds (the game sends a queued spell up to this
-- long before the GCD ends; the server starts it when the GCD ends).
function F.QueueWindow()
  local get = (C_CVar and C_CVar.GetCVar) or GetCVar
  local ok, raw = pcall(get, 'SpellQueueWindow')
  local v = ok and tonumber(R(raw))
  return (v or 400) / 1000
end

-- World latency in seconds (round trip), 0 if unknown.
function F.Latency()
  if not GetNetStats then return 0 end
  local ok, _, _, home, world = pcall(GetNetStats)
  if not ok then return 0 end
  local ms = R(world) or R(home) or 0
  return ms / 1000
end

-- Predict the GCD. fromSent: the key was just pressed (UNIT_SPELLCAST_SENT),
-- which is when the game really starts the GCD, so lag does not delay it.
local function predictGCD(spellID, fromSent, castGUID)
  if not triggersGCD(spellID) then return false end
  local now = GetTime()
  local prevEnd = gcd.start + gcd.duration
  local start
  if prevEnd < now - 0.05 then
    start = now
  elseif fromSent and prevEnd - now <= F.QueueWindow() + 0.05 then
    start = prevEnd -- queued: it starts when the current GCD ends
  else
    return false
  end
  gcd.prev = { start = gcd.start, duration = gcd.duration }
  gcd.start, gcd.duration = start, learnedGCD()
  gcd.guid = castGUID
  if F.OnGCD then F.Try(F.OnGCD) end
  return true
end

-- The player's current cast or channel end (seconds), for the lag zone.
F.castEnd = nil

local function onSent(unit, target, castGUID, spellID)
  if unit ~= 'player' or issecret(spellID) or spellID == nil then return end
  local guid = not issecret(castGUID) and castGUID or nil
  local started = predictGCD(spellID, true, guid)
  if guid and started then sentCasts[guid] = true end
  if guid and not issecret(target) and type(target) == 'string' and target ~= '' then
    sentTarget[guid] = target
  end
end

-- A cast that failed before it began: take back the GCD it predicted.
local function onFailed(unit, castGUID)
  if unit ~= 'player' or issecret(castGUID) or castGUID == nil then return end
  if sentCasts[castGUID] and gcd.guid == castGUID and not startedCasts[castGUID] then
    local p = gcd.prev
    gcd.start, gcd.duration = p and p.start or 0, p and p.duration or 0
    gcd.guid = nil
    if F.OnGCD then F.Try(F.OnGCD) end
  end
  sentCasts[castGUID] = nil
  sentTarget[castGUID] = nil
end

local function onSucceeded(unit, castGUID, spellID)
  if unit ~= 'player' or issecret(spellID) or spellID == nil then return end
  local name = F.SpellName(spellID)
  if not name then return end
  local now = GetTime()
  lastCast[name] = now
  lastCastID[name] = spellID
  if family[name] then family[name][spellID] = true end
  -- GCD prediction for instant casts (hard casts got theirs at cast start)
  local guid = not issecret(castGUID) and castGUID or nil
  local started = guid and (startedCasts[guid] or sentCasts[guid])
  local castTarget = guid and sentTarget[guid]
  if guid then
    startedCasts[guid] = nil
    sentCasts[guid] = nil
    sentTarget[guid] = nil
  end
  if not started then predictGCD(spellID) end
  -- Predicted auras
  local list = watch.cast[name]
  if list then
    for _, w in ipairs(list) do
      local unitToken = w.unit
      local exists = unitToken == 'player' or F.UnitExists(unitToken)
      -- Cast on someone else (focus or mouseover macro): not on this unit.
      if exists and castTarget and unitToken ~= 'player' then
        local ok, un = pcall(UnitName, unitToken)
        if ok and not issecret(un) and type(un) == 'string' and un ~= castTarget
            and castTarget:sub(1, #un + 1) ~= un .. '-' then
          exists = false
        end
      end
      local auraName = w.aura
      if w.resolve then
        local ok, r = pcall(w.resolve, name, spellID)
        auraName = ok and r or nil
      end
      if exists and auraName then
        -- learned-by-cast-ID only when the aura is the spell itself
        local castKey = (auraName == name) and spellID or nil
        local configured = (w.durations and w.durations[auraName]) or w.duration
        local d = F.AuraDuration(castKey, auraName, configured)
        local icon
        if C_Spell and C_Spell.GetSpellTexture then
          local ok, t = pcall(C_Spell.GetSpellTexture, spellID)
          icon = ok and R(t) or nil
        end
        addPrediction(unitToken, w.kind, auraName, spellID, d, icon, w.stacks)
      end
    end
  end
  if F.OnPredict then F.OnPredict(name, spellID) end
end

local function onStart(unit, castGUID, spellID, isChannel, isUpdate)
  if unit ~= 'player' then return end
  local guid = not issecret(castGUID) and castGUID or nil
  if not isUpdate then
    if not (guid and sentCasts[guid]) then
      predictGCD(not issecret(spellID) and spellID or nil, false, guid)
    end
    if guid then startedCasts[guid] = true end
  end
  local id = not issecret(spellID) and spellID or nil
  if id then
    local func = isChannel and UnitChannelInfo or UnitCastingInfo
    local _, endMS = F.CastTimes(func, 'player', id, isChannel, isUpdate)
    if endMS then
      F.castEnd = endMS / 1000
    elseif not isUpdate then
      F.castEnd = nil
    end
    if not isUpdate then F.castGUID = guid end
  end
end

-- Only the cast in progress ends it (a failed second spell pressed mid-cast does not).
local function onStop(unit, castGUID)
  if unit ~= 'player' then return end
  local guid = not issecret(castGUID) and castGUID or nil
  if guid then sentTarget[guid] = nil end
  if guid and F.castGUID and guid ~= F.castGUID then return end
  F.castEnd, F.castGUID = nil, nil
end

ev:SetScript('OnEvent', function(self, event, ...)
  if event == 'UNIT_SPELLCAST_SUCCEEDED' then
    F.Try(onSucceeded, ...)
  elseif event == 'UNIT_SPELLCAST_START' then
    F.Try(onStart, ...)
  elseif event == 'UNIT_SPELLCAST_CHANNEL_START' then
    local unit, castGUID, spellID = ...
    F.Try(onStart, unit, castGUID, spellID, true)
  elseif event == 'UNIT_SPELLCAST_SENT' then
    F.Try(onSent, ...)
  elseif event == 'UNIT_SPELLCAST_FAILED' or event == 'UNIT_SPELLCAST_FAILED_QUIET' then
    F.Try(onFailed, ...)
    F.Try(onStop, ...)
  elseif event == 'UNIT_SPELLCAST_STOP' or event == 'UNIT_SPELLCAST_CHANNEL_STOP' or event == 'UNIT_SPELLCAST_INTERRUPTED' then
    F.Try(onStop, ...)
  elseif event == 'UNIT_SPELLCAST_DELAYED' or event == 'UNIT_SPELLCAST_CHANNEL_UPDATE' then
    local unit, castGUID, spellID = ...
    if unit == 'player' and F.castEnd then
      F.Try(onStart, unit, castGUID, spellID, event == 'UNIT_SPELLCAST_CHANNEL_UPDATE', true)
    end
  elseif event == 'SPELLS_CHANGED' or event == 'PLAYER_ENTERING_WORLD' then
    F.Try(F.ScanSpellbook)
  elseif event == 'PLAYER_TARGET_CHANGED' then
    F.ClearUnitKey('target')
  elseif event == 'PLAYER_FOCUS_CHANGED' then
    F.ClearUnitKey('focus')
  elseif event == 'UPDATE_MOUSEOVER_UNIT' then
    F.ClearUnitKey('mouseover')
  elseif event == 'PLAYER_REGEN_ENABLED' then
    F.Log('combat end')
    F.Try(F.Purge)
    wipe(startedCasts)
    wipe(sentCasts)
    wipe(sentTarget)
    if F.OnCombatEnd then F.Try(F.OnCombatEnd) end
  elseif event == 'PLAYER_REGEN_DISABLED' then
    F.Log('combat start; auras secret:', F.AurasSecret(), 'cooldowns secret:', F.CooldownsSecret())
  end
end)
if ev.RegisterUnitEvent then
  pcall(ev.RegisterUnitEvent, ev, 'UNIT_SPELLCAST_SUCCEEDED', 'player')
  pcall(ev.RegisterUnitEvent, ev, 'UNIT_SPELLCAST_START', 'player')
  pcall(ev.RegisterUnitEvent, ev, 'UNIT_SPELLCAST_CHANNEL_START', 'player')
  for _, e in ipairs({ 'UNIT_SPELLCAST_SENT', 'UNIT_SPELLCAST_FAILED', 'UNIT_SPELLCAST_FAILED_QUIET',
      'UNIT_SPELLCAST_STOP', 'UNIT_SPELLCAST_CHANNEL_STOP', 'UNIT_SPELLCAST_INTERRUPTED',
      'UNIT_SPELLCAST_DELAYED', 'UNIT_SPELLCAST_CHANNEL_UPDATE' }) do
    pcall(ev.RegisterUnitEvent, ev, e, 'player')
  end
else
  pcall(ev.RegisterEvent, ev, 'UNIT_SPELLCAST_SUCCEEDED')
  pcall(ev.RegisterEvent, ev, 'UNIT_SPELLCAST_START')
  pcall(ev.RegisterEvent, ev, 'UNIT_SPELLCAST_CHANNEL_START')
end
for _, e in ipairs({ 'SPELLS_CHANGED', 'PLAYER_ENTERING_WORLD', 'PLAYER_REGEN_ENABLED', 'PLAYER_REGEN_DISABLED',
                     'PLAYER_TARGET_CHANGED', 'PLAYER_FOCUS_CHANGED', 'UPDATE_MOUSEOVER_UNIT' }) do
  pcall(ev.RegisterEvent, ev, e)
end

------------------------------------------------------------------------
-- Talents on Forever: three classic trees stored as one trait tree
------------------------------------------------------------------------
-- Points per tree {t1, t2, t3}, or nil.
function F.TreePoints()
  if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo
    and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo) then return nil end
  local ok, configID = pcall(C_ClassTalents.GetActiveConfigID)
  if not ok or not R(configID) then return nil end
  local okI, info = pcall(C_Traits.GetConfigInfo, configID)
  local treeID = okI and type(info) == 'table' and type(info.treeIDs) == 'table' and info.treeIDs[1]
  if not R(treeID) then return nil end
  local okN, nodes = pcall(C_Traits.GetTreeNodes, treeID)
  if not okN or type(nodes) ~= 'table' or #nodes == 0 then return nil end
  local col, xs = {}, {}
  for _, nodeID in ipairs(nodes) do
    local okNode, node = pcall(C_Traits.GetNodeInfo, configID, nodeID)
    if okNode and type(node) == 'table' and R(node.posX) then
      local r = R(node.ranksPurchased) or 0
      if not col[node.posX] then col[node.posX] = 0; xs[#xs + 1] = node.posX end
      col[node.posX] = col[node.posX] + r
    end
  end
  if #xs < 3 then return nil end
  table.sort(xs)
  local step
  for i = 2, #xs do
    local g = xs[i] - xs[i - 1]
    if g > 0 and (not step or g < step) then step = g end
  end
  if not step then return nil end
  local trees = { col[xs[1]] }
  for i = 2, #xs do
    if xs[i] - xs[i - 1] > step * 2 then trees[#trees + 1] = 0 end
    trees[#trees] = trees[#trees] + col[xs[i]]
  end
  if #trees ~= 3 then return nil end
  return trees
end

-- Tree with the most points (1..3); 0 when no points are spent / unknown.
function F.ActiveTree()
  local t = F.TreePoints()
  if not t then return 0 end
  local best, bi = 0, 0
  for i = 1, 3 do
    if t[i] > best then best, bi = t[i], i end
  end
  return bi
end

function F.IsKnown(id)
  if type(id) ~= 'number' then return false end
  local api = (C_SpellBook and C_SpellBook.IsSpellKnown) or IsPlayerSpell or IsSpellKnown
  if not api then return false end
  local ok, v = pcall(api, id)
  if ok and not issecret(v) and v then return true end
  if IsPlayerSpell and api ~= IsPlayerSpell then
    ok, v = pcall(IsPlayerSpell, id)
    if ok and not issecret(v) and v then return true end
  end
  return false
end

------------------------------------------------------------------------
-- Probe: one line per watched spell showing what the client gives us
------------------------------------------------------------------------
function F.Probe()
  F.Log('probe build', select(4, GetBuildInfo()), 'project', WOW_PROJECT_ID, 'combat', InCombatLockdown and InCombatLockdown(),
    'aurasSecret', F.AurasSecret(), 'cdSecret', F.CooldownsSecret(), 'tree', F.ActiveTree())
  local tp = F.TreePoints()
  F.Log('probe treepoints', tp and table.concat(tp, '/') or 'nil')
  for name, ids in pairs(family) do
    local idl = {}
    for id in pairs(ids) do idl[#idl + 1] = id end
    local s, d = compat.GetSpellCooldown(name)
    F.Log('probe spell', name, 'ids', table.concat(idl, ','), 'cd', s, d,
      'learnedAura', learn().aura[name], 'learnedCD', learn().cd[name])
  end
  local ok, g = pcall(UnitGUID, 'target')
  F.Log('probe target guid', ok and (issecret(g) and 'secret' or tostring(g)) or 'error')
end
