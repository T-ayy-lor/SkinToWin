-- What you see yourself, per beast: kills, corpses looted and what was in them, skins and what they gave,
-- and the XP a kill gave at each of your levels. Facts only. Once a beast has B.OWN_MIN kills (or skins)
-- on record, the list uses your numbers instead of Wowhead's.
--
--   SkinToWinDB.kills[npc] = { name, kills, looted, skinned, loot = { [item] = n },
--     skin = { [item] = n }, xp = { [your level] = { total, kills } }, pace = { seconds, gaps },
--     skinnable = true (a corpse's tooltip said "Skinnable"), bare = n (corpses you looted empty whose
--     tooltip didn't) }
--   SkinToWinDB.pace = { seconds, gaps }: your time from one kill to the next, all beasts together
--
-- No world BoEs are recorded: armor, weapons, recipes, quest items and anything green or better from a
-- corpse (a skin is recorded whatever its quality).

local _, ns = ...

local Try = ns.Try
local Rec = {}
ns.Record = Rec

local SKIN_WINDOW = 4 -- seconds between the Skinning cast ending and its loot window
local NO_CLASSES = { [2] = true, [4] = true, [9] = true, [12] = true }

local function NpcOf(guid)
  if not ns.Plain(guid) or type(guid) ~= "string" then return nil end
  local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
  if kind ~= "Creature" then return nil end
  return tonumber(id)
end
Rec.NpcOf = NpcOf

local function Entry(npc, name)
  if not (ns.db and npc) then return nil end
  local k = ns.db.kills[npc]
  if type(k) ~= "table" then
    k = { kills = 0, looted = 0, skinned = 0, loot = {}, skin = {}, xp = {} }
    ns.db.kills[npc] = k
  end
  local b = ns.Beasts.Get(npc)
  k.name = k.name or name or (b and b.name)
  return k
end

-- Each corpse counts once for its loot and once for its skin (a window opened twice doesn't count twice).
local seenLoot, seenSkin, order = {}, {}, {}
local function Seen(set, guid)
  if set[guid] then return true end
  set[guid] = true
  order[#order + 1] = { set, guid }
  if #order > 400 then
    local old = table.remove(order, 1)
    old[1][old[2]] = nil
  end
  return false
end

local skinAt = -100
local function Now() return GetTime and GetTime() or 0 end

local function SpellName(id)
  if C_Spell and C_Spell.GetSpellName then return Try(C_Spell.GetSpellName, id) end
  return nil
end

function Rec.OnCast(unit, _, spellID)
  if unit ~= "player" or not ns.Plain(spellID) then return end
  local name = SpellName(spellID)
  if name == "Skinning" or (ns.SKINNING_SPELLS and ns.SKINNING_SPELLS[spellID]) then skinAt = Now() end
end

local function ItemOfSlot(slot)
  local link = Try(GetLootSlotLink, slot)
  if type(link) ~= "string" then return nil end
  return tonumber(link:match("item:(%d+)"))
end

local function Keep(item, quality, skin)
  if skin then return true end
  if (quality or 0) >= 2 then return false end
  local class
  if C_Item and C_Item.GetItemInfoInstant then
    class = select(6, Try(C_Item.GetItemInfoInstant, item))
  end
  return not NO_CLASSES[class or -1]
end

function Rec.OnLoot()
  if not ns.db then return end
  if IsFishingLoot and Try(IsFishingLoot) then return end
  local skin = Now() - skinAt <= SKIN_WINDOW
  local n = Try(GetNumLootItems) or 0
  local corpses = {}  -- guid -> npc, for this window
  local items = {}    -- { npc, guid, item, quantity }
  for slot = 1, n do
    local slotType = Try(GetLootSlotType, slot)
    local item = ItemOfSlot(slot)
    local _, _, quantity, _, quality = Try(GetLootSlotInfo, slot)
    local sources = { Try(GetLootSourceInfo, slot) }
    for i = 1, #sources, 2 do
      local guid, qty = sources[i], sources[i + 1]
      local npc = NpcOf(guid)
      if npc and ns.Beasts.Get(npc) then
        corpses[guid] = npc
        if item and slotType ~= 2 and Keep(item, quality, skin) then
          items[#items + 1] = { npc = npc, guid = guid, item = item, n = tonumber(qty) or tonumber(quantity) or 1 }
        end
      end
    end
  end
  local fresh = {}
  for guid, npc in pairs(corpses) do
    if not Seen(skin and seenSkin or seenLoot, guid) then
      fresh[guid] = true
      local k = Entry(npc)
      if skin then k.skinned = k.skinned + 1 else k.looted = k.looted + 1 end
    end
  end
  for _, it in ipairs(items) do
    if fresh[it.guid] then
      local k = Entry(it.npc)
      local t = skin and k.skin or k.loot
      t[it.item] = (t[it.item] or 0) + it.n
    end
  end
  if skin then skinAt = -100 end
  if next(fresh) and ns.Changed then ns.Changed("record") end
end

----------------------------------------------------------------------
-- Kills: the XP messages ("X dies, you gain N experience"). Forever doesn't let addons listen to the
-- combat log (registering COMBAT_LOG_EVENT_UNFILTERED is a protected action there), so a kill that gives
-- no XP (a grey) counts only through its corpse being looted.
----------------------------------------------------------------------

local lastNpcByName = {}

----------------------------------------------------------------------
-- Skinnable or not, as the game says it (2026-12-05, the user: "SAND CRAWLERS ARENT SKINNABLE"; Wowhead's
-- Forever pages listed them skinned thousands of times). Once a corpse's loot is gone, the game puts
-- "Skinnable" in its tooltip if it can be skinned. A corpse you looted, with nothing left on it and no such
-- line, is bare; B.Unskinnable leaves an enemy out after B.BARE_MIN bare corpses and no skin ever.
-- Corpses you skinned (the line goes) and ones you didn't loot yourself (someone else's loot may still be
-- on them) are never counted.
----------------------------------------------------------------------

local checked = {}

local function SkinWords()
  local words = {}
  for _, key in ipairs({ "UNIT_SKINNABLE_LEATHER", "UNIT_SKINNABLE_HERB", "UNIT_SKINNABLE_ROCK", "UNIT_SKINNABLE_BOLTS" }) do
    local w = _G[key]
    if type(w) == "string" and w ~= "" then words[w] = true end
  end
  words["Skinnable"] = true
  return words
end

local function TipLines(unit)
  local lines = {}
  local data = C_TooltipInfo and C_TooltipInfo.GetUnit and Try(C_TooltipInfo.GetUnit, unit)
  if type(data) == "table" and type(data.lines) == "table" then
    for _, l in ipairs(data.lines) do
      if type(l) == "table" and ns.Plain(l.leftText) then lines[#lines + 1] = l.leftText end
    end
    return lines
  end
  if unit ~= "mouseover" or not (GameTooltip and GameTooltip.NumLines) then return nil end
  for i = 1, (Try(GameTooltip.NumLines, GameTooltip) or 0) do
    local fs = _G["GameTooltipTextLeft" .. i]
    local text = fs and fs.GetText and Try(fs.GetText, fs)
    if ns.Plain(text) and type(text) == "string" then lines[#lines + 1] = text end
  end
  return lines
end

function Rec.CheckCorpse(unit)
  local guid = Try(UnitGUID, unit)
  local npc = NpcOf(guid)
  if not npc or checked[guid] or not ns.Beasts.Get(npc) then return end
  if not Try(UnitIsDead, unit) or seenSkin[guid] then return end
  local lines = TipLines(unit)
  if not lines or #lines == 0 then return end
  local words, skinnable = SkinWords(), false
  for _, text in ipairs(lines) do
    if words[text] then skinnable = true end
  end
  local k
  if skinnable then
    checked[guid] = true
    k = Entry(npc)
    if k.skinnable then return end
    k.skinnable = true
  else
    if not seenLoot[guid] then return end
    local hasLoot = CanLootUnit and Try(CanLootUnit, guid)
    if hasLoot ~= false then return end
    checked[guid] = true
    k = Entry(npc)
    k.bare = (k.bare or 0) + 1
  end
  if ns.Changed then ns.Changed("record") end
end

-- Whoever you target or point at, so an XP message's name finds the right beast.
function Rec.Notice(unit)
  local npc = NpcOf(Try(UnitGUID, unit))
  local name = Try(UnitName, unit)
  if npc and ns.Plain(name) and ns.Beasts.Get(npc) then lastNpcByName[name] = npc end
  if npc then Rec.CheckCorpse(unit) end
end

local function NpcByName(name)
  if lastNpcByName[name] then return lastNpcByName[name] end
  local level = tonumber((Try(UnitLevel, "player"))) or 1
  local best, bestGap
  for _, b in ipairs(ns.Beasts.All()) do
    if b.name == name then
      local gap = level < b.min and b.min - level or (level > b.max and level - b.max or 0)
      if not bestGap or gap < bestGap then best, bestGap = b.npc, gap end
    end
  end
  return best
end

-- "Stranglethorn Tiger dies, you gain 182 experience. (+91 exp Rested bonus)": the XP without bonuses.
function Rec.ParseXP(text)
  if type(text) ~= "string" then return nil end
  local name, total = text:match("^(.+) dies, you gain (%d+) experience")
  if not name then return nil end
  local xp = tonumber(total)
  for bonus in text:gmatch("%+(%d+) exp") do xp = xp - tonumber(bonus) end
  return name, math.max(0, xp)
end

-- Your pace: the time from one kill to the next. Each gap of up to Rec.BREAK seconds goes into a count by
-- whole seconds (SkinToWinDB.gaps[sec] = n, and kills[npc].gaps when both kills were the same beast), so
-- the list can use your typical gap, not the average (2026-12-05, the user: "i feel like ur underestimating
-- my damage": the average of gaps up to 3 minutes counted every drink, run back and trip as a slow kill).
-- Longer gaps are breaks. The old sums (SkinToWinDB.pace = { seconds, gaps }, kills[npc].pace, gaps up to
-- Rec.PACE_GAP) are still kept: they stand in until Beasts.lua has B.PACE_MIN gaps of the new kind.
Rec.PACE_GAP = 180
Rec.BREAK = 90
local function Count(t, gap)
  local sec = math.max(1, math.floor(gap + 0.5))
  t[sec] = (t[sec] or 0) + 1
end
local lastKillAt, lastKillNpc

function Rec.OnXP(text)
  if not ns.Plain(text) then return end
  local name, xp = Rec.ParseXP(text)
  if not name then return end
  local npc = NpcByName(name)
  if not npc then return end
  local k = Entry(npc, name)
  k.kills = k.kills + 1
  local now = GetTime and GetTime() or 0
  if lastKillAt and now - lastKillAt > 0 and now - lastKillAt <= Rec.PACE_GAP then
    local gap = now - lastKillAt
    ns.db.pace = type(ns.db.pace) == "table" and ns.db.pace or { 0, 0 }
    ns.db.pace[1], ns.db.pace[2] = ns.db.pace[1] + gap, ns.db.pace[2] + 1
    if lastKillNpc == npc then
      k.pace = type(k.pace) == "table" and k.pace or { 0, 0 }
      k.pace[1], k.pace[2] = k.pace[1] + gap, k.pace[2] + 1
    end
    if gap <= Rec.BREAK then
      ns.db.gaps = type(ns.db.gaps) == "table" and ns.db.gaps or {}
      Count(ns.db.gaps, gap)
      if lastKillNpc == npc then
        k.gaps = type(k.gaps) == "table" and k.gaps or {}
        Count(k.gaps, gap)
      end
    end
  end
  lastKillAt, lastKillNpc = now, npc
  local level = tonumber((Try(UnitLevel, "player")))
  if level and xp > 0 then
    local t = k.xp[level] or { 0, 0 }
    t[1], t[2] = t[1] + xp, t[2] + 1
    k.xp[level] = t
  end
  if ns.Changed then ns.Changed("record") end
end

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, ...) Rec.OnCast(...) end)
ns.On("LOOT_OPENED", function() Rec.OnLoot() end)
ns.On("CHAT_MSG_COMBAT_XP_GAIN", function(_, text) Rec.OnXP(text) end)
ns.On("PLAYER_TARGET_CHANGED", function() Rec.Notice("target") end)
ns.On("UPDATE_MOUSEOVER_UNIT", function() Rec.Notice("mouseover") end)
