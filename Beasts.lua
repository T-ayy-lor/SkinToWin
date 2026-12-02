-- The beasts, what a kill is worth, the XP, where they stand. Nothing here touches windows.
--
--   B.All()                    -> every beast (ns.BEASTS, read once): { npc, name, min, max, elite, rare, boss,
--                                 family, zones, skinKills, skins, lootKills, drops }
--   B.Get(npc)                 -> one of them
--   B.Price(item)              -> copper one is worth to you, where that comes from ("TSM", "Auctionator",
--                                 "vendor"), the chance a posting sells (TSM) or nil, the auction price after the cut
--   B.Skinning()               -> your Skinning skill, 0 without it, nil when the game hasn't said
--   B.SkinNeeded(beast)        -> the Skinning a beast needs (its top level x 5 from 20 up)
--   B.Rates(beast)             -> skins, drops ({ [item] = expected a kill }), skin kills, loot kills, source
--   B.Worth(beast, skill)      -> copper a kill, { { item, chance, each, value, skin }, ... } best first
--   B.XP(beast, level)         -> XP a kill, "yours" when you've seen it at this level, else "formula"
--   B.GreyLevel(level)         -> the highest level that gives you no XP
--   B.Rows(opts)               -> the list for the window: { beast, worth, lines, xp, xpFrom, spawns, canSkin }
--   B.Places(npc)              -> spawn points { { map, x, y } } (QuestieDB, read in game)
--   B.Grounds(npc)             -> up to 3 hunting spots for that beast, densest first
--   B.SharedWith(npc)          -> other listed beasts that spawn on the very same spots: { { beast, n } }

local _, ns = ...

local Try = ns.Try
local B = {}
ns.Beasts = B

B.OWN_MIN = 30        -- your own record is used once it has this many kills (or skins)
B.RADIUS = 150        -- yards: beasts this close to a spot's middle count toward it
B.MERGE = 25          -- yards: QuestieDB points closer than this are one beast seen in two places
-- Kills an hour (rough, until your own pace is known; Record.lua measures it):
B.KILL_TIME = 30      -- seconds to kill, loot and skin a beast of your level
B.PER_LEVEL_UP = 0.08 -- each level it's above you: that much longer
B.PER_LEVEL_DOWN = 0.05 -- each level below: that much quicker (never under half)
B.ELITE_TIME = 3      -- an elite takes this many times as long
B.RUN_SPEED = 7       -- yards a second, on foot
B.RESPAWN = 300       -- seconds for a killed beast to come back (Classic's usual 5 minutes; Forever's unconfirmed)
B.GROUNDS = 3
B.AH_CUT = 0.05
B.UNKNOWN_RATE = 0.5
B.HOUSES = 8          -- TSM's region sales are for all of Forever's US auction houses (ruleset x faction)
B.SHARE = 0.5         -- of what your auction house buys a day, what you'd sell yourself
B.FARM_HOURS = 2      -- hours you farm a day, unless the window says otherwise

----------------------------------------------------------------------
-- The data
----------------------------------------------------------------------

local all, byNpc

function B.All()
  if all then return all end
  all, byNpc = {}, {}
  for npc, r in pairs(ns.BEASTS or {}) do
    local class = r[4] or 0
    local b = {
      npc = npc, name = r[1], min = r[2], max = r[3] > 0 and r[3] or r[2], class = class,
      elite = class == 1 or class == 2 or class == 3, rare = class == 2 or class == 4, boss = class == 3,
      family = r[5], zones = r[6] or {}, skinKills = r[7] or 0, skins = r[8] or {}, lootKills = r[9] or 0,
      drops = r[10] or {},
    }
    all[#all + 1] = b
    byNpc[npc] = b
  end
  table.sort(all, function(a, b) return a.npc < b.npc end)
  return all
end

function B.Get(npc)
  B.All()
  return byNpc[npc]
end

-- An item's name, quality, vendor price, class, icon: the built-in facts, else the game's.
function B.Item(item)
  local it = ns.ITEMS and ns.ITEMS[item]
  if it then return { name = it[1], quality = it[2], sell = it[3], class = it[4], icon = it[5] } end
  local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local name, _, quality, _, _, _, _, _, _, icon, sell, class = Try(f, item)
  if not name then return { name = "item " .. item, quality = 1, sell = 0 } end
  return { name = name, quality = quality, sell = sell or 0, class = class, icon = icon }
end

----------------------------------------------------------------------
-- Prices (2026-11-30, the user: "are you sure the ah prices are right??"; TSM's market value alone ran 10-45%
-- above what things sell for): the auction price is the LOWEST of TSM's market value for your house, TSM's
-- average sale price (what things actually sold for, region-wide) and your own Auctionator price when seen in
-- the last B.SCAN_FRESH days (you sell by undercutting the cheapest listing); with no TSM data, your Auctionator
-- price alone; else what a vendor pays. An auction price counts after the house's cut, and only as often as a
-- posting sells (TSM's sale rate; B.UNKNOWN_RATE when not known): one is worth the vendor price plus that
-- share of what the auction house pays more. Leathers sell 95% of postings and count nearly in full; a
-- claw that sells 20% counts little over its vendor price.
----------------------------------------------------------------------

local RULESET_SLUG = { PvE = "normal", PvP = "pvp", RP = "roleplay", RPPvP = "roleplay-pvp" }

function B.Ruleset()
  local rules, kinds = C_GameRules, Enum and Enum.GameRule
  if not (rules and rules.IsGameRuleActive and kinds) then return nil end
  local function on(rule)
    if rule == nil then return false end
    local ok, active = pcall(rules.IsGameRuleActive, rule)
    return ok and active and true or false
  end
  local pvp, rp, hc = on(kinds.PvPRuleset), on(kinds.RPRuleset), on(kinds.HardcoreRuleset)
  if pvp and rp then return "RPPvP" end
  if pvp then return "PvP" end
  if rp then return "RP" end
  if hc then return "HC" end
  return "PvE"
end

function B.House()
  local data = ns.marketData
  local region = GetCurrentRegion and Try(GetCurrentRegion)
  if region and region ~= 1 and data and data.region == "us" then return nil end
  local ruleset, faction = B.Ruleset(), Try(UnitFactionGroup, "player")
  local slug = ruleset and RULESET_SLUG[ruleset]
  if not slug or (faction ~= "Alliance" and faction ~= "Horde") then return nil end
  return slug .. "-" .. faction:lower(), ruleset .. " " .. faction
end

local priceCache = {}
function B.ResetPrices() priceCache = {} end

-- Your own Auctionator price (the lowest it saw) and how many days ago it saw it.
local function Auctionator(item)
  local addon = _G.Auctionator -- (this function's own name hides the addon's: ask _G)
  local api = type(addon) == "table" and addon.API and addon.API.v1
  if not (api and api.GetAuctionPriceByItemID) then return nil end
  local p = Try(api.GetAuctionPriceByItemID, "SkinToWin", item)
  if type(p) ~= "number" or p <= 0 then return nil end
  local age = api.GetAuctionAgeByItemID and Try(api.GetAuctionAgeByItemID, "SkinToWin", item)
  return p, type(age) == "number" and age or nil
end
B.SCAN_FRESH = 3 -- days: a scan of yours this recent counts as the lowest price now

function B.Price(item)
  local c = priceCache[item]
  if c then return c[1], c[2], c[3], c[4], c[5] end
  local it = B.Item(item)
  local vendor = it.sell or 0
  local data, house = ns.marketData, B.House()
  local h = data and house and data.houses and data.houses[house]
  local hi = h and h.items and h.items[item]
  local ri = data and data.region and data.region.items and data.region.items[item]
  local market = (hi and hi[1]) or (ri and ri[1])
  local from = market and "TSM" or nil
  local sold = ri and ri[3]
  if market and sold and sold > 0 and sold < market then market = sold end
  local scan, age = Auctionator(item)
  if scan and (not market or (age and age <= B.SCAN_FRESH and scan < market)) then
    market, from = scan, "Auctionator"
  end
  local rate = ri and ri[4] or nil
  local each, why, net = vendor, "vendor", market and market * (1 - B.AH_CUT) or nil
  if net and net > vendor then
    local p = math.min(1, math.max(0, rate or B.UNKNOWN_RATE))
    each, why = vendor + p * (net - vendor), from
  end
  -- what your auction house buys a day: TSM's region figure shared out over its houses
  local perDay = ri and ri[5] and ri[5] / B.HOUSES or nil
  priceCache[item] = { each, why, rate, net, perDay }
  return each, why, rate, net, perDay
end

-- What an hour of farming is worth, when an item sells only so fast: of each auction-priced item, no more than
-- B.SHARE of what your auction house buys a day counts at the auction price, spread over the hours you farm a
-- day (2026-11-30, the user: "only about 54 scorpid skin sell a day, i don't think theyre the most profitable");
-- the rest counts at the vendor's price. Leather sells by the hundred and is never held back; Scorpid Scale (54
-- a day) and Tiger Meat (80) are.
--   -> copper an hour, { { item, units (an hour), room (an hour at the AH price), perDay }, ... } held back
function B.HourWorth(lines, kph, hours)
  hours = math.max(1, hours or B.FARM_HOURS)
  local total, held = 0, {}
  for _, l in ipairs(lines) do
    if l.counted then
      local units = l.chance * kph
      local each, from, _, _, perDay = B.Price(l.item)
      local value = units * each
      if from ~= "vendor" and perDay then
        local room = perDay * B.SHARE / hours
        if units > room then
          local vendor = B.Item(l.item).sell or 0
          value = room * each + (units - room) * vendor
          held[#held + 1] = { item = l.item, units = units, room = room, perDay = perDay }
        end
      end
      total = total + value
    end
  end
  return total, held
end

----------------------------------------------------------------------
-- Skinning
----------------------------------------------------------------------

local SKINNING = 393
local lastSkill, lastMax

-- Your Skinning skill (0 without it, nil when not known yet), and second the most your rank allows.
function B.Skinning()
  if B.skillForTests ~= nil then return B.skillForTests or nil end
  if not (GetProfessions and GetProfessionInfo) then return lastSkill, lastMax end
  local found = { Try(GetProfessions) }
  local any = false
  for i = 1, 6 do
    local index = found[i]
    if index then
      any = true
      local name, _, rank, max, _, _, line = Try(GetProfessionInfo, index)
      if line == SKINNING or name == "Skinning" then
        lastSkill = tonumber(rank) or lastSkill
        lastMax = tonumber(max) or lastMax
        return lastSkill, lastMax
      end
    end
  end
  if any then lastSkill, lastMax = 0, nil end
  return lastSkill, lastMax
end

-- Classic's rule: level x 5 from level 20 up, (level - 10) x 10 below.
function B.SkinNeeded(beast)
  local level = beast.max or beast.min or 1
  if level >= 20 then return level * 5 end
  return math.max(1, (level - 10) * 10)
end

function B.CanSkin(beast, skill)
  return skill == nil or skill >= B.SkinNeeded(beast)
end

----------------------------------------------------------------------
-- What a kill gives: your own record once it's big enough, else Wowhead's
----------------------------------------------------------------------

local function Own(npc)
  local k = ns.db and ns.db.kills and ns.db.kills[npc]
  return type(k) == "table" and k or nil
end

function B.Rates(beast)
  local skins, drops = beast.skins, beast.drops
  local skinKills, lootKills, source = beast.skinKills, beast.lootKills, "Wowhead"
  local own = Own(beast.npc)
  if own then
    local skinned = own.skinned or 0
    if skinned >= B.OWN_MIN and type(own.skin) == "table" then
      skins = {}
      for item, n in pairs(own.skin) do skins[item] = n / skinned end
      skinKills, source = skinned, "yours"
    end
    local kills = math.max(own.kills or 0, own.looted or 0)
    if kills >= B.OWN_MIN and type(own.loot) == "table" then
      drops = {}
      for item, n in pairs(own.loot) do drops[item] = n / kills end
      lootKills, source = kills, "yours"
    end
  end
  return skins, drops, skinKills, lootKills, source
end

function B.Worth(beast, skill)
  local skins, drops = B.Rates(beast)
  local can = B.CanSkin(beast, skill)
  local total, lines = 0, {}
  local function Add(item, chance, skin)
    local each = B.Price(item)
    local value = chance * each
    lines[#lines + 1] = { item = item, chance = chance, each = each, value = value, skin = skin, counted = not skin or can }
    if not skin or can then total = total + value end
  end
  for item, chance in pairs(skins) do Add(item, chance, true) end
  for item, chance in pairs(drops) do Add(item, chance, false) end
  table.sort(lines, function(a, b)
    if a.counted ~= b.counted then return a.counted end
    if a.value ~= b.value then return a.value > b.value end
    return a.item < b.item
  end)
  return total, lines
end

----------------------------------------------------------------------
-- XP: what you've seen at this level, else Classic's formula (an estimate on Forever)
----------------------------------------------------------------------

function B.GreyLevel(level)
  if level <= 5 then return 0 end
  if level <= 39 then return level - 5 - math.floor(level / 10) end
  if level <= 59 then return level - 1 - math.floor(level / 5) end
  return level - 9
end

local function ZeroDifference(level)
  if level < 8 then return 5 end
  if level < 10 then return 6 end
  if level < 12 then return 7 end
  if level < 16 then return 8 end
  if level < 20 then return 9 end
  if level < 30 then return 11 end
  if level < 40 then return 12 end
  if level < 45 then return 13 end
  if level < 50 then return 14 end
  if level < 55 then return 15 end
  return 16
end

function B.FormulaXP(mob, level, elite)
  if mob <= B.GreyLevel(level) then return 0 end
  local base = level * 5 + 45
  local xp
  if mob >= level then
    xp = base * (1 + 0.05 * math.min(mob - level, 4))
  else
    xp = base * (1 - (level - mob) / ZeroDifference(level))
  end
  if elite then xp = xp * 2 end
  return math.max(0, math.floor(xp + 0.5))
end

function B.XP(beast, level)
  local own = Own(beast.npc)
  local seen = own and type(own.xp) == "table" and own.xp[level]
  if type(seen) == "table" and (seen[2] or 0) > 0 then
    return math.floor(seen[1] / seen[2] + 0.5), "yours"
  end
  local sum, n = 0, 0
  for l = beast.min, math.max(beast.min, beast.max) do
    sum, n = sum + B.FormulaXP(l, level, beast.elite), n + 1
  end
  return math.floor(sum / math.max(1, n) + 0.5), "formula"
end

----------------------------------------------------------------------
-- Spawn points: QuestieDB, read in game (never copied into this addon)
----------------------------------------------------------------------

local function Lib()
  local lib = _G.LibQuestieDB
  if type(lib) == "table" and type(lib.Npc) == "table" and type(lib.Npc.Get) == "function" then return lib end
  return nil
end

function B.Ready()
  return Lib() ~= nil
end

local zoneTables = {}
local function ZoneTable(private, field)
  local t = zoneTables[field]
  if t ~= nil then return t or nil end
  local value = private[field]
  if type(value) == "string" then
    local compile = _G.loadstring or load
    local chunk = compile and compile(value)
    local ok, result = false, nil
    if chunk then ok, result = pcall(chunk) end
    value = ok and result or nil
  end
  zoneTables[field] = type(value) == "table" and value or false
  return zoneTables[field] or nil
end

local function QuestieZoneDB()
  local loader = _G.QuestieLoader
  local modules = type(loader) == "table" and rawget(loader, "_modules")
  local zones = type(modules) == "table" and rawget(modules, "ZoneDB")
  if type(zones) == "table" and type(zones.GetUiMapIdByAreaId) == "function" then return zones end
  return nil
end

local mapOfArea = {}
function B.MapOfArea(area)
  local m = mapOfArea[area]
  if m ~= nil then return m or nil end
  local zones = QuestieZoneDB()
  if zones then m = Try(zones.GetUiMapIdByAreaId, zones, area) end
  if type(m) ~= "number" or m <= 0 then
    m = nil
    local lib = _G.LibQuestieDB
    local support = lib and lib.Support and Try(lib.Support.Get, "ZoneDB")
    local private = type(support) == "table" and type(support.private) == "table" and support.private
    if private then
      local override = ZoneTable(private, "areaIdToUiMapIdOverride")
      m = override and override[area]
      if m == nil then
        local main = ZoneTable(private, "areaIdToUiMapId")
        m = main and main[area]
      end
      m = tonumber(m)
      if m and m <= 0 then m = nil end
    end
  end
  mapOfArea[area] = m or false
  return m
end

local places = {}
function B.Places(npc)
  local p = places[npc]
  if p then return p end
  p = {}
  local lib = Lib()
  local spawns = lib and Try(lib.Npc.Get, npc, "spawns")
  for area, points in pairs(type(spawns) == "table" and spawns or {}) do
    local map = B.MapOfArea(area)
    if map and type(points) == "table" then
      for _, pt in ipairs(points) do
        if type(pt) == "table" and type(pt[1]) == "number" and type(pt[2]) == "number"
            and pt[1] > 0 and pt[2] > 0 and pt[1] < 100 and pt[2] < 100 then
          p[#p + 1] = { map = map, x = pt[1], y = pt[2], npc = npc }
        end
      end
    end
  end
  if lib then places[npc] = p end
  return p
end

-- Zone names for a beast: where its spawn points are, else Wowhead's areas.
local zoneNames = {}
function B.ZoneNames(beast)
  if zoneNames[beast.npc] then return zoneNames[beast.npc] end
  local seen, out = {}, {}
  for _, p in ipairs(B.Places(beast.npc)) do
    local info = C_Map and C_Map.GetMapInfo and Try(C_Map.GetMapInfo, p.map)
    local name = type(info) == "table" and info.name
    if name and not seen[name] then seen[name] = true out[#out + 1] = name end
  end
  if #out == 0 then
    for _, z in ipairs(beast.zones) do
      local name = ns.ZONES and ns.ZONES[z]
      if name and not seen[name] then seen[name] = true out[#out + 1] = name end
    end
  end
  if B.Ready() then zoneNames[beast.npc] = out end
  return out
end

local function World(p)
  if p.wc == nil then
    local c, x, y = ns.Route.World(p)
    if c then p.wc, p.wx, p.wy = c, x, y else p.wc = false end
  end
  return p.wc or nil, p.wx, p.wy
end

local function Near(a, b, r)
  local ca, ax, ay = World(a)
  local cb, bx, by = World(b)
  if not (ca and cb) or ca ~= cb then return false end
  local dx, dy = ax - bx, ay - by
  return dx * dx + dy * dy <= r * r
end

-- QuestieDB's points are where a beast has been seen, so one beast that wanders is often several points
-- a few yards apart. Points closer than B.MERGE yards are taken as one beast (the first stands for it).
local beastCache = {}
function B.Standing(npc)
  if beastCache[npc] then return beastCache[npc] end
  local m = B.MERGE
  local cells, out = {}, {}
  for _, p in ipairs(B.Places(npc)) do
    local c, x, y = World(p)
    if c then
      local cx, cy = math.floor(x / m), math.floor(y / m)
      local near = false
      for dx = -1, 1 do
        for dy = -1, 1 do
          for _, q in ipairs(cells[c .. ":" .. (cx + dx) .. ":" .. (cy + dy)] or {}) do
            if Near(p, q, m) then near = true break end
          end
          if near then break end
        end
        if near then break end
      end
      if not near then
        local key = c .. ":" .. cx .. ":" .. cy
        cells[key] = cells[key] or {}
        table.insert(cells[key], p)
        out[#out + 1] = p
      end
    end
  end
  if B.Ready() then beastCache[npc] = out end
  return out
end

-- Beasts (merged points) within B.RADIUS of each one, found through a grid of B.RADIUS-sized cells (only the
-- 3 x 3 cells around a point can hold its neighbours), so every beast in the list can be worked out quickly.
local groundCache = {}
function B.Grounds(npc)
  if groundCache[npc] then return groundCache[npc] end
  local points, cells = {}, {}
  local r = B.RADIUS
  for _, p in ipairs(B.Standing(npc)) do
    local c, x, y = World(p)
    if c then
      points[#points + 1] = p
      p.cx, p.cy = math.floor(x / r), math.floor(y / r)
      local key = c .. ":" .. p.cx .. ":" .. p.cy
      local cell = cells[key]
      if not cell then cell = {} cells[key] = cell end
      cell[#cell + 1] = p
    end
  end
  local cands = {}
  for i = 1, #points do
    local p = points[i]
    local members = {}
    for dx = -1, 1 do
      for dy = -1, 1 do
        for _, q in ipairs(cells[p.wc .. ":" .. (p.cx + dx) .. ":" .. (p.cy + dy)] or {}) do
          if Near(p, q, r) then members[#members + 1] = q end
        end
      end
    end
    cands[#cands + 1] = { at = p, members = members }
  end
  table.sort(cands, function(a, b)
    if #a.members ~= #b.members then return #a.members > #b.members end
    if a.at.x ~= b.at.x then return a.at.x < b.at.x end
    return a.at.y < b.at.y
  end)
  local grounds = {}
  for _, c in ipairs(cands) do
    if #grounds >= B.GROUNDS then break end
    local apart = true
    for _, g in ipairs(grounds) do
      if Near(c.at, g.at, B.RADIUS * 2) then apart = false break end
    end
    if apart then
      local sx, sy = 0, 0
      for _, m in ipairs(c.members) do sx, sy = sx + m.x, sy + m.y end
      local n = #c.members
      grounds[#grounds + 1] = { map = c.at.map, x = math.floor(sx / n * 10 + 0.5) / 10,
        y = math.floor(sy / n * 10 + 0.5) / 10, at = c.at, count = n, rank = #grounds + 1, npc = npc }
    end
  end
  if B.Ready() then groundCache[npc] = grounds end
  return grounds
end

-- Beasts that spawn on the very same spots (QuestieDB lists one spawn pool under each of them: either
-- can be standing there; Shadowmaw Panthers and Stranglethorn Tigresses are one such pair).
local sharedCache = {}
function B.SharedWith(npc)
  if sharedCache[npc] then return sharedCache[npc] end
  local mine = {}
  for _, p in ipairs(B.Places(npc)) do mine[p.map .. ":" .. p.x .. ":" .. p.y] = true end
  local out = {}
  if next(mine) then
    local me = B.Get(npc)
    for _, other in ipairs(B.All()) do
      -- (only beasts of about the same level can share a spawn pool: fewer to read)
      if other.npc ~= npc and (not me or (other.min <= me.max + 3 and other.max >= me.min - 3)) then
        local n = 0
        for _, p in ipairs(B.Places(other.npc)) do
          if mine[p.map .. ":" .. p.x .. ":" .. p.y] then n = n + 1 end
        end
        if n > 0 then out[#out + 1] = { beast = other, n = n } end
      end
    end
  end
  table.sort(out, function(a, b) return a.n > b.n end)
  if B.Ready() then sharedCache[npc] = out end
  return out
end

----------------------------------------------------------------------
-- The list
----------------------------------------------------------------------

B.SORTS = { "hour", "profit", "xp", "level", "spot" }
B.SORT_NAME = { hour = "Per hour", profit = "A kill", xp = "XP", level = "Level", spot = "Spot" }
B.PACE_MIN = 10       -- kills of your own timed before your pace is used

-- How many beasts stand within B.RADIUS of the beast's best spot (0 when QuestieDB has none).
function B.Spot(npc)
  local g = B.Grounds(npc)[1]
  return g and g.count or 0
end

-- Your pace: seconds from one kill to the next while farming, all beasts together (Record.lua times the XP
-- messages: gaps under 3 minutes). It includes walking, looting, skinning, eating and drinking.
function B.Pace()
  local p = ns.db and ns.db.pace
  if type(p) == "table" and (p[2] or 0) >= B.PACE_MIN then return p[1] / p[2], p[2] end
  return nil
end

local function LevelFactor(beast, level)
  local d = (beast.min + beast.max) / 2 - level
  local f = d > 0 and (1 + B.PER_LEVEL_UP * d) or math.max(0.5, 1 + B.PER_LEVEL_DOWN * d)
  if beast.elite then f = f * B.ELITE_TIME end
  return f
end

-- Kills an hour at the beast's best spot, and how that was worked out:
--   { from = "yours" (this beast's own timed kills) | "pace" (your pace, by level) | "estimate",
--     cycle = seconds a kill, walk = seconds between beasts, cap = most kills an hour respawns allow, capped }
-- The cap: the spot's beasts each come back every B.RESPAWN seconds, so no more than spot x 3600 / RESPAWN.
function B.KillsPerHour(beast, level, spot)
  spot = spot or B.Spot(beast.npc)
  local own = Own(beast.npc)
  local p = own and own.pace
  if type(p) == "table" and (p[2] or 0) >= B.PACE_MIN then
    local sec = p[1] / p[2]
    return 3600 / sec, { from = "yours", cycle = sec, kills = p[2] }
  end
  if spot <= 0 then return 0, { from = "none" } end
  local f = LevelFactor(beast, level)
  local pace = B.Pace()
  local cycle, walk, from
  if pace then
    cycle, walk, from = pace * f, 0, "pace"
  else
    -- walking: about the spacing of the spot's beasts
    walk = math.sqrt(math.pi * B.RADIUS * B.RADIUS / spot) / B.RUN_SPEED
    cycle, from = B.KILL_TIME * f + walk, "estimate"
  end
  local kph = 3600 / cycle
  local cap = spot * 3600 / B.RESPAWN
  local capped = kph > cap
  if capped then kph = cap end
  return kph, { from = from, cycle = cycle, walk = walk, cap = cap, capped = capped }
end

-- opts: level, skill, over (levels above yours, default 3), hours (you farm a day), elites (rares and elites), unskinnable (ones you can't skin yet),
-- greys (ones that give no XP), sort
function B.Rows(opts)
  opts = opts or {}
  local level = opts.level or tonumber((Try(UnitLevel, "player"))) or 1
  local skill = opts.skill
  if skill == nil and not opts.anySkill then skill = B.Skinning() end
  local low = opts.greys and 1 or (B.GreyLevel(level) + 1)
  local high = level + (opts.over or 3)
  local rows = {}
  for _, b in ipairs(B.All()) do
    local inRange = b.max >= low and b.min <= high
    local can = B.CanSkin(b, skill)
    if inRange and not b.boss and (opts.elites or not (b.elite or b.rare)) and (can or opts.unskinnable) then
      local worth, lines = B.Worth(b, skill)
      local xp, xpFrom = B.XP(b, level)
      local spot = B.Spot(b.npc)
      local kph, how = B.KillsPerHour(b, level, spot)
      rows[#rows + 1] = { beast = b, worth = worth, lines = lines, xp = xp, xpFrom = xpFrom,
        spawns = #B.Places(b.npc), spot = spot, kph = kph, how = how, hour = (B.HourWorth(lines, kph, opts.hours)), xpHour = xp * kph,
        canSkin = can }
    end
  end
  local key = opts.sort or "hour"
  table.sort(rows, function(a, b)
    local x, y
    if key == "xp" then x, y = a.xpHour, b.xpHour
    elseif key == "level" then x, y = a.beast.max, b.beast.max
    elseif key == "spot" then x, y = a.spot, b.spot
    elseif key == "profit" then x, y = a.worth, b.worth
    else x, y = a.hour, b.hour end
    if x ~= y then return x > y end
    if a.worth ~= b.worth then return a.worth > b.worth end
    return a.beast.npc < b.beast.npc
  end)
  -- The best few, marked for the window: gold an hour (gold), a kill's worth, XP an hour (blue).
  local function Mark(field, flag)
    local sorted = {}
    for i, r in ipairs(rows) do sorted[i] = r end
    table.sort(sorted, function(a, b) return a[field] > b[field] end)
    for i = 1, math.min(3, #sorted) do
      if sorted[i][field] > 0 then sorted[i][flag] = i end
    end
  end
  Mark("hour", "topHour")
  Mark("worth", "topWorth")
  Mark("xpHour", "topXP")
  return rows, low, high
end

function B.Reset()
  places, groundCache, sharedCache, zoneNames, beastCache = {}, {}, {}, {}, {}
  B.ResetPrices()
end
