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
--   B.Clusters(npc)            -> up to 3 spots where that beast alone stands thickest
--   B.Spots(opts)              -> areas to farm, every listed beast standing there counted whatever it is,
--                                 best first by skins an hour
--   B.SkinTypes(opts, min)     -> the skins some area listed gives at least `min` of an hour: { { item, most } }
--                                 leathers, then hides, then scales and the rest, each by item ID
--   B.SpotAt(place, opts)      -> the area at a place (the one you farm), worked out the same way
--   B.AreaPlaces(spot)         -> the spawn points of the beasts in an area: { { place, beast } }
--   B.Grounds(npc, opts)       -> one beast's three best spots for the goal
--   B.SharedWith(npc)          -> other listed beasts that spawn on the very same spots: { { beast, n } }

local _, ns = ...

local Try = ns.Try
local B = {}
ns.Beasts = B

-- Long loops let a frame go by when they run inside the window's background job (ns.Breathe in UI.lua yields
-- once its few milliseconds are used up); anywhere else this does nothing.
local function Breathe() if ns.Breathe then ns.Breathe() end end

-- What the areas depend on beyond the options: your own record (pace, kills, skins). Bumped when it changes,
-- so the worked-out lists below are kept until then (2026-12-05, the user: "every like 5 seconds i stutter,
-- my frame freezes": the window worked everything out again on every skill-up, weapon skills too).
B.version = 0
function B.Bump() B.version = B.version + 1 end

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
  local units = {}
  for _, l in ipairs(lines) do
    if l.counted then units[l.item] = (units[l.item] or 0) + l.chance * kph end
  end
  local total, held = B.UnitsWorth(units, hours)
  return total, held
end

-- The same for items an hour from any number of beasts: { [item] = units an hour }.
--   -> copper an hour, the held-back items (as above), { [item] = copper an hour }
function B.UnitsWorth(units, hours)
  hours = math.max(1, hours or B.FARM_HOURS)
  local total, held, byItem = 0, {}, {}
  for item, n in pairs(units) do
    local each, from, _, _, perDay = B.Price(item)
    local value = n * each
    if from ~= "vendor" and perDay then
      local room = perDay * B.SHARE / hours
      if n > room then
        local vendor = B.Item(item).sell or 0
        value = room * each + (n - room) * vendor
        held[#held + 1] = { item = item, units = n, room = room, perDay = perDay }
      end
    end
    byItem[item] = value
    total = total + value
  end
  table.sort(held, function(a, b) return a.item < b.item end)
  return total, held, byItem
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

-- An enemy the game has shown can't be skinned (Record.lua's corpse check): B.BARE_MIN corpses you looted
-- empty with no "Skinnable" line, and never a skin or a "Skinnable" corpse. Left out of every list.
B.BARE_MIN = 2
function B.Unskinnable(npc)
  local k = Own(npc)
  if not k or k.skinnable or (tonumber(k.skinned) or 0) > 0 then return false end
  return (tonumber(k.bare) or 0) >= B.BARE_MIN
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

-- One beast alone: beasts (merged points) within B.RADIUS of each one, found through a grid of B.RADIUS-sized
-- cells (only the 3 x 3 cells around a point can hold its neighbours), so every beast in the list can be
-- worked out quickly. The densest few, apart. (B.Grounds, below, also counts the other beasts there.)
local groundCache = {}
function B.Clusters(npc)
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

-- How many of the beast stand within B.RADIUS of its densest spot (0 when QuestieDB has none).
function B.Spot(npc)
  local g = B.Clusters(npc)[1]
  return g and g.count or 0
end

-- Your pace: seconds from one kill to the next while farming, all beasts together (Record.lua times the XP
-- messages: gaps under 3 minutes). It includes walking, looting, skinning, eating and drinking.
-- Your typical gap between kills: the median of the gaps Record.lua counted by whole seconds (breaks over
-- Rec.BREAK left out). -> seconds, gaps.
function B.Typical(gaps)
  if type(gaps) ~= "table" then return nil, 0 end
  local secs, n = {}, 0
  for sec, c in pairs(gaps) do
    if type(sec) == "number" and type(c) == "number" and c > 0 then
      secs[#secs + 1] = sec
      n = n + c
    end
  end
  if n == 0 then return nil, 0 end
  table.sort(secs)
  local half, seen = n / 2, 0
  for i, sec in ipairs(secs) do
    seen = seen + gaps[sec]
    if seen > half then return sec, n end
    if seen == half then return (sec + (secs[i + 1] or sec)) / 2, n end
  end
  return secs[#secs], n
end

local function Typical(gaps)
  local sec, n = B.Typical(gaps)
  if sec and n >= B.PACE_MIN then return sec, n end
  return nil
end

-- Your pace over all beasts: the typical gap once B.PACE_MIN are counted, else the old average (gaps up to
-- 3 minutes, from before 2026-12-05). -> seconds, gaps, "typical" | "average"
function B.Pace()
  local sec, n = Typical(ns.db and ns.db.gaps)
  if sec then return sec, n, "typical" end
  local p = ns.db and ns.db.pace
  if type(p) == "table" and (p[2] or 0) >= B.PACE_MIN then return p[1] / p[2], p[2], "average" end
  return nil
end

-- This beast's own pace: its typical gap; its old average only while you have no typical pace overall
-- (your typical pace by its level is nearer the truth than an average with the breaks in).
function B.OwnPace(npc)
  local k = Own(npc)
  if not k then return nil end
  local sec, n = Typical(k.gaps)
  if sec then return sec, n end
  if Typical(ns.db and ns.db.gaps) then return nil end
  local p = k.pace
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
  local sec, n = B.OwnPace(beast.npc)
  if sec then
    return 3600 / sec, { from = "yours", cycle = sec, kills = n }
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

-- opts: level, skill, over (levels above yours, default 3; every = true: all levels, and Facts times each enemy as
-- if it were your level), lite (no best spot or pace per beast: for areas), hours (you farm a day), elites (rares and elites), unskinnable (ones you can't skin yet),
-- greys (ones that give no XP), sort
function B.Rows(opts)
  opts = opts or {}
  local level = opts.level or tonumber((Try(UnitLevel, "player"))) or 1
  local skill = opts.skill
  if skill == nil and not opts.anySkill then skill = B.Skinning() end
  local low = opts.greys and 1 or (B.GreyLevel(level) + 1)
  local high = level + (opts.over or 3)
  -- every level (2026-12-05, the user: "lets do a way with my level range tracking. so this is a comprehensive
  -- guide which lists all potential skinning farming spots ranked by leather per hour for each leather type")
  if opts.every then low, high = 1, 1000 end
  local rows = {}
  for i, b in ipairs(B.All()) do
    if i % 8 == 0 then Breathe() end
    local inRange = b.max >= low and b.min <= high
    local can = B.CanSkin(b, skill)
    if inRange and not b.boss and (opts.elites or not (b.elite or b.rare)) and (can or opts.unskinnable)
      and not B.Unskinnable(b.npc) then
      local worth, lines = B.Worth(b, skill)
      local xp, xpFrom = B.XP(b, level)
      if opts.lite then
        -- for areas (Listed): a beast's own best spot and pace aren't needed, and cost the most
        rows[#rows + 1] = { beast = b, worth = worth, lines = lines, xp = xp, xpFrom = xpFrom, spot = 0, kph = 0,
          hour = 0, xpHour = 0, canSkin = can }
      else
        local spot = B.Spot(b.npc)
        local kph, how = B.KillsPerHour(b, level, spot)
        rows[#rows + 1] = { beast = b, worth = worth, lines = lines, xp = xp, xpFrom = xpFrom,
          spawns = #B.Places(b.npc), spot = spot, kph = kph, how = how, hour = (B.HourWorth(lines, kph, opts.hours)), xpHour = xp * kph,
          canSkin = can }
      end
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

----------------------------------------------------------------------
-- Spots: places to farm, every listed beast standing there counted
----------------------------------------------------------------------
-- A spot is a place B.RADIUS yards around a standing beast. Every beast the list shows (in your level range,
-- with the settings' rares and the ones you can't skin yet) that stands within it counts: farming there you
-- kill whatever comes (2026-12-04, the user: "overhaul how spots are ranked and sorted ... prioritize gold, xp,
-- or sheer raw leather", then "spot is parent, skinnable enemies are children"). QuestieDB lists a spawn pool
-- under each beast that can stand on it (Tigress and Shadowmaw Panther), so points of different beasts closer
-- than B.MERGE yards are one standing beast, shared between them.
-- The window ranks them by skins an hour (leather, hides and scales, any kind): no gold, XP or sale value
-- (2026-12-05, the user: "the gold, xp, and leather sale value should be cut"). Gold and XP are still worked
-- out here (opts.goal "gold" or "xp") but nothing shows them.
--   B.Spots(opts)          -> spots best first for opts.goal, the beasts with no spawn points, low, high
--   B.Grounds(npc, opts)   -> that beast's three best spots for the goal (spots centred on it)

-- Skins an hour, whatever the beast, is the main one and the default (2026-12-04, the user: "the area that's the
-- most leather per hour, irrespective of mob type, should be the main function").
B.GOALS = { "skins" }
B.GOAL_NAME = { gold = "Gold", xp = "XP", skins = "Skins" }
B.SPOTS = 30          -- spots listed

local function Goal(opts)
  local g = opts and opts.goal
  if type(g) == "number" then return g end
  return (g == "xp" or g == "gold") and g or "skins"
end

-- Standing beasts of every listed beast, merged across beasts, then each one's neighbours within B.RADIUS.
-- Kept until the listed beasts change (level, settings, Skinning).
local slotCache = {}
-- `once`: not kept (a few enemies near one place: keeps the list's own set)
local function Candidates(npcs, once)
  local key = table.concat(npcs, ",")
  if slotCache.key == key then return slotCache.cands end
  local m = B.MERGE
  local grid, slots = {}, {}
  for _, npc in ipairs(npcs) do
    Breathe()
    for _, p in ipairs(B.Standing(npc)) do
      local c, x, y = World(p)
      if c then
        local cx, cy = math.floor(x / m), math.floor(y / m)
        local found
        for dx = -1, 1 do
          for dy = -1, 1 do
            for _, s in ipairs(grid[c .. ":" .. (cx + dx) .. ":" .. (cy + dy)] or {}) do
              if not found and not s.npcs[npc] and Near(p, s, m) then found = s end
            end
          end
        end
        if found then
          found.npcs[npc] = true
          found.list[#found.list + 1] = npc
        else
          local s = { map = p.map, x = p.x, y = p.y, wc = c, wx = x, wy = y, npcs = { [npc] = true }, list = { npc } }
          local k = c .. ":" .. cx .. ":" .. cy
          grid[k] = grid[k] or {}
          table.insert(grid[k], s)
          slots[#slots + 1] = s
        end
      end
    end
  end
  local r = B.RADIUS
  local cells = {}
  for _, s in ipairs(slots) do
    s.cx, s.cy = math.floor(s.wx / r), math.floor(s.wy / r)
    local k = s.wc .. ":" .. s.cx .. ":" .. s.cy
    cells[k] = cells[k] or {}
    table.insert(cells[k], s)
  end
  local cands = {}
  for i, s in ipairs(slots) do
    if i % 16 == 0 then Breathe() end
    local mix, n, sx, sy, same = {}, 0, 0, 0, 0
    for dx = -1, 1 do
      for dy = -1, 1 do
        for _, q in ipairs(cells[s.wc .. ":" .. (s.cx + dx) .. ":" .. (s.cy + dy)] or {}) do
          if Near(s, q, r) then
            n = n + 1
            if q.map == s.map then sx, sy, same = sx + q.x, sy + q.y, same + 1 end
            local share = 1 / #q.list
            for _, npc in ipairs(q.list) do mix[npc] = (mix[npc] or 0) + share end
          end
        end
      end
    end
    cands[#cands + 1] = { at = s, mix = mix, n = n, map = s.map,
      x = math.floor(sx / same * 10 + 0.5) / 10, y = math.floor(sy / same * 10 + 0.5) / 10 }
  end
  if B.Ready() and not once then slotCache = { key = key, cands = cands } end
  return cands
end

-- What one listed beast brings to a spot: its row (worth, lines, XP), how long a kill takes, skins a kill.
local function Facts(rows, level, every)
  local facts = {}
  for i, r in ipairs(rows) do
    if i % 32 == 0 then Breathe() end
    local b = r.beast
    local skins = 0
    for _, l in ipairs(r.lines) do
      if l.skin and l.counted then skins = skins + l.chance end
    end
    -- every level listed: each enemy's kill time as if it were your level (the guide doesn't change as you level)
    local factor = every and (b.elite and B.ELITE_TIME or 1) or LevelFactor(b, level)
    facts[b.npc] = { row = r, factor = factor, skins = skins,
      own = (B.OwnPace(b.npc)) }
  end
  return facts
end

-- An hour at a spot: kills an hour from everything standing there (each beast's own timed pace, else your
-- pace by its level, else the estimate with the walk between them), capped by respawns; then gold, XP and
-- skins an hour. With `detail`, what each beast brings too.
local function Figures(cand, facts, hours, detail)
  local n = cand.n
  local pace = B.Pace()
  local walk = math.sqrt(math.pi * B.RADIUS * B.RADIUS / n) / B.RUN_SPEED
  local sum, from, owned = 0, nil, 0
  for npc, c in pairs(cand.mix) do
    local f = facts[npc]
    local cycle
    if f.own then
      cycle, owned = f.own, owned + c
    elseif pace then
      cycle, from = pace * f.factor, from or "pace"
    else
      cycle, from = B.KILL_TIME * f.factor + walk, "estimate"
    end
    sum = sum + c * cycle
  end
  if not from then from = "yours" end
  local kph = 3600 * n / sum
  local cap = n * 3600 / B.RESPAWN
  local capped = kph > cap
  if capped then kph = cap end
  local units, xp, skins, kills, skinUnits = {}, 0, 0, {}, {}
  for npc, c in pairs(cand.mix) do
    local f = facts[npc]
    local k = kph * c / n
    kills[npc] = k
    xp = xp + f.row.xp * k
    skins = skins + f.skins * k
    for _, l in ipairs(f.row.lines) do
      if l.counted then
        units[l.item] = (units[l.item] or 0) + l.chance * k
        if l.skin then skinUnits[l.item] = (skinUnits[l.item] or 0) + l.chance * k end
      end
    end
  end
  local gold, held, byItem = B.UnitsWorth(units, hours)
  local out = { kph = kph, gold = gold, xp = xp, skins = skins, held = held, skinMix = skinUnits,
    how = { from = from, walk = from == "estimate" and walk or 0, cap = cap, capped = capped, cycle = 3600 / kph, owned = owned } }
  if detail then
    local beasts = {}
    for npc, c in pairs(cand.mix) do
      local f = facts[npc]
      local k = kills[npc]
      local g, s = 0, 0
      for _, l in ipairs(f.row.lines) do
        if l.counted then
          local u = l.chance * k
          if units[l.item] > 0 then g = g + byItem[l.item] * u / units[l.item] end
          if l.skin then s = s + u end
        end
      end
      beasts[#beasts + 1] = { beast = f.row.beast, row = f.row, n = c, kills = k, gold = g, xp = f.row.xp * k, skins = s }
    end
    out.beasts = beasts
    -- the likeliest skin there, by how many an hour
    local best, most = nil, 0
    for item, u in pairs(skinUnits) do
      if u > most or (u == most and best and item < best) then best, most = item, u end
    end
    out.skin, out.skinUnits = best, most
  end
  return out
end

-- A goal is "skins", "gold", "xp", or a skin's item ID: that skin an hour (a column of its own in the window).
local function Score(f, goal)
  if type(goal) == "number" then return f.skinMix and f.skinMix[goal] or 0 end
  return f[goal]
end

local function Better(goal)
  return function(a, b)
    local x, y = Score(a, goal), Score(b, goal)
    if x ~= y then return x > y end
    if a.skins ~= b.skins then return a.skins > b.skins end
    if a.gold ~= b.gold then return a.gold > b.gold end
    if a.at.wx ~= b.at.wx then return a.at.wx < b.at.wx end
    return a.at.wy < b.at.wy
  end
end

-- A merge sort that lets a frame go by now and then (every level listed: thousands of areas, too many to
-- sort in one frame). Stable; `less` as table.sort's.
local function SortSlowly(list, less)
  local n = #list
  if n < 2 then return list end
  local a, b = list, {}
  local width, steps = 1, 0
  while width < n do
    local i = 1
    while i <= n do
      local mid, hi = math.min(i + width, n + 1), math.min(i + 2 * width, n + 1)
      local l, r, k = i, mid, i
      while l < mid and r < hi do
        if less(a[r], a[l]) then b[k], r = a[r], r + 1 else b[k], l = a[l], l + 1 end
        k = k + 1
      end
      while l < mid do b[k], l, k = a[l], l + 1, k + 1 end
      while r < hi do b[k], r, k = a[r], r + 1, k + 1 end
      steps = steps + (hi - i)
      if steps >= 512 then steps = 0 Breathe() end
      i = hi
    end
    a, b = b, a
    width = width * 2
  end
  if a ~= list then for i = 1, n do list[i] = a[i] end end
  return list
end
B.SortSlowly = SortSlowly

-- Every candidate spot scored; picked best first, each at least two radii from the ones before.
-- `cands`: candidates, or their figures already worked out (Scored: they carry `cand`).
local function Pick(cands, facts, hours, goal, want, keep)
  local scored = {}
  for i, c in ipairs(cands) do
    if i % 8 == 0 then Breathe() end
    local cand = c.cand or c
    if not keep or keep(cand) then
      local f = c
      if not c.cand then
        f = Figures(c, facts, hours)
        f.cand, f.at = c, c.at
      end
      scored[#scored + 1] = f
    end
  end
  SortSlowly(scored, Better(goal))
  local picked = {}
  for i, f in ipairs(scored) do
    if i % 32 == 0 then Breathe() end
    if #picked >= want then break end
    local apart = true
    for _, p in ipairs(picked) do
      if Near(f.at, p.at, B.RADIUS * 2) then apart = false break end
    end
    if apart then picked[#picked + 1] = f end
  end
  local spots = {}
  for i, f in ipairs(picked) do
    Breathe()
    local c = f.cand
    local s = Figures(c, facts, hours, true)
    s.map, s.x, s.y, s.at, s.count, s.rank, s.goal = c.map, c.x, c.y, c.at, c.n, i, goal
    s.score = Score(s, goal)
    local lo, hi
    for _, e in ipairs(s.beasts) do
      lo = math.min(lo or e.beast.min, e.beast.min)
      hi = math.max(hi or e.beast.max, e.beast.max)
    end
    s.min, s.max = lo or 0, hi or 0
    table.sort(s.beasts, function(a, b)
      local by = type(goal) == "number" and "skins" or goal
      if a[by] ~= b[by] then return a[by] > b[by] end
      if a.n ~= b.n then return a.n > b.n end
      return a.beast.npc < b.beast.npc
    end)
    spots[i] = s
  end
  return spots
end

local function Listed(opts)
  local lite = {}
  for k, v in pairs(opts) do lite[k] = v end
  lite.lite = true
  local rows, low, high = B.Rows(lite)
  local npcs, spotless = {}, {}
  for i, r in ipairs(rows) do
    if i % 4 == 0 then Breathe() end
    if #B.Standing(r.beast.npc) > 0 then npcs[#npcs + 1] = r.beast.npc else spotless[#spotless + 1] = r end
  end
  table.sort(npcs)
  return rows, npcs, spotless, low, high
end

-- opts as B.Rows, plus goal ("gold", "xp", "leather"). -> spots, the beasts with no spawn points, low, high.
-- A spot: { map, x, y, at, count, rank, kph, how, gold, xp, skins (how many an hour), held, skin (the likeliest),
--           skinUnits (how many of it), skinMix ({ [item] = an hour }), min, max,
--           beasts = { { beast, row, n (standing there), kills, gold, xp, skins }, ... } (best first) }
-- Everything a list depends on, as one string: the same key, the same answer (kept in `kept`).
local function Key(opts, level, ...)
  local skill = opts.skill
  if skill == nil and not opts.anySkill then skill = B.Skinning() end
  local parts = { level, tostring(skill), opts.over or 3, tostring(opts.elites), tostring(opts.unskinnable),
    tostring(opts.greys), tostring(opts.every), opts.hours or B.FARM_HOURS, B.version, ... }
  for i = 1, #parts do parts[i] = tostring(parts[i]) end
  return table.concat(parts, ":")
end
local kept, keptVersion = {}, nil
local function Kept(key, make)
  if keptVersion ~= B.version then kept, keptVersion = {}, B.version end
  local k = kept[key]
  if not k then
    k = { make() }
    kept[key] = k
  end
  return (table.unpack or unpack)(k)
end
B.Key = Key
-- A kept answer, without working it out when there's none.
local function Has(key)
  if keptVersion ~= B.version then return nil end
  local k = kept[key]
  if k then return (table.unpack or unpack)(k) end
end

function B.Spots(opts)
  opts = opts or {}
  local level = opts.level or tonumber((Try(UnitLevel, "player"))) or 1
  return Kept("spots:" .. Key(opts, level, tostring(Goal(opts)), opts.want or B.SPOTS), function()
    local scored, facts, rows, spotless, low, high = B.Scored(opts, level)
    local spots = Pick(scored, facts, opts.hours, Goal(opts), opts.want or B.SPOTS)
    return spots, spotless, low, high, rows
  end)
end

-- B.Spots' answer when it's kept, else nil (nothing worked out).
function B.KeptSpots(opts)
  opts = opts or {}
  local level = opts.level or tonumber((Try(UnitLevel, "player"))) or 1
  return (Has("spots:" .. Key(opts, level, tostring(Goal(opts)), opts.want or B.SPOTS)))
end

-- Every candidate area's figures, worked out once for a set of options: ranking by another skin, or
-- finding the skin columns, only sorts these (2026-12-05: with every level listed, about 1,000 areas).
function B.Scored(opts, level)
  return Kept("scored:" .. Key(opts, level), function()
    local rows, npcs, spotless, low, high = Listed(opts)
    local facts = Facts(rows, level, opts.every)
    -- every item's price first, one at a time: the first look at one can be slow (Auctionator)
    for _, r in ipairs(rows) do
      for _, l in ipairs(r.lines) do
        if l.counted then B.Price(l.item) Breathe() end
      end
    end
    local scored = {}
    for i, c in ipairs(Candidates(npcs)) do
      if i % 8 == 0 then Breathe() end
      local f = Figures(c, facts, opts.hours)
      f.cand, f.at = c, c.at
      scored[#scored + 1] = f
      Breathe()
    end
    return scored, facts, rows, spotless, low, high
  end)
end

-- The skins worth a column: every kind some area listed gives at least `min` (default B.TYPE_MIN) of an hour,
-- with the most any area gives. Leathers first, then hides, then scales and the rest, each by item ID (Light,
-- Medium, Heavy, Thick, Rugged go up by ID). Kept until the listed beasts change.
B.TYPE_MIN = 3
function B.SkinTypes(opts, min)
  opts = opts or {}
  min = min or B.TYPE_MIN
  local level = opts.level or tonumber((Try(UnitLevel, "player"))) or 1
  local most = Kept("types:" .. Key(opts, level), function()
    local found = {}
    for _, f in ipairs((B.Scored(opts, level))) do
      for item, u in pairs(f.skinMix) do
        if u > (found[item] or 0) then found[item] = u end
      end
    end
    return found
  end)
  local function Kind(item)
    local name = B.Item(item).name or ""
    if name:find("Leather", 1, true) then return 1 end
    if name:find("Hide", 1, true) then return 2 end
    return 3
  end
  local out = {}
  for item, u in pairs(most) do
    if u >= min then out[#out + 1] = { item = item, most = u, kind = Kind(item) } end
  end
  table.sort(out, function(a, b)
    if a.kind ~= b.kind then return a.kind < b.kind end
    return a.item < b.item
  end)
  return out
end

-- The area at a place ({ map, x, y }: the middle spawn point of an area picked before): the candidate area
-- centred nearest it, within B.RADIUS, worked out as in the list. nil when no listed beast stands there now.
function B.SpotAt(place, opts)
  if not (place and place.map and place.x and place.y) then return nil end
  opts = opts or (ns.ListOptions and ns.ListOptions()) or {}
  local level = opts.level or tonumber((Try(UnitLevel, "player"))) or 1
  return (Kept("at:" .. Key(opts, level, tostring(Goal(opts)), place.map, place.x, place.y), function()
    return B.WorkOutSpotAt(place, opts, level)
  end))
end

function B.WorkOutSpotAt(place, opts, level)
  local here = { map = place.map, x = place.x, y = place.y }
  local pc, px, py = World(here)
  if not pc then return nil end
  -- every area's figures when the list has them already; else only the enemies standing near (every level
  -- listed: the whole game's areas take about a second, too long for the map pins at login)
  local scored, facts = Has("scored:" .. Key(opts, level))
  local cands
  if scored then
    cands = scored
  else
    local rows, npcs = Listed(opts)
    facts = Facts(rows, level, opts.every)
    local near, reach = {}, 2 * B.RADIUS + 2 * B.MERGE
    for _, npc in ipairs(npcs) do
      for _, p in ipairs(B.Places(npc)) do
        if Near(here, p, reach) then near[#near + 1] = npc break end
      end
    end
    cands = Candidates(near, true)
  end
  local best, bestD
  for _, c in ipairs(cands) do
    local cc, cx, cy = World(c.at)
    if cc and cc == pc then
      local d = (cx - px) ^ 2 + (cy - py) ^ 2
      if d <= B.RADIUS * B.RADIUS and (not bestD or d < bestD) then best, bestD = c, d end
    end
  end
  if not best then return nil end
  local s = Pick({ best }, facts, opts.hours, Goal(opts), 1)[1]
  if s then s.rank = nil end
  return s
end

-- The spawn points of an area's beasts, within it.
function B.AreaPlaces(s)
  local out = {}
  if not (s and s.at) then return out end
  for _, e in ipairs(s.beasts or {}) do
    for _, p in ipairs(B.Places(e.beast.npc)) do
      if Near(p, s.at, B.RADIUS + B.MERGE) then out[#out + 1] = { place = p, beast = e.beast } end
    end
  end
  return out
end

-- A beast's best spots: spots centred on one of its own, every listed beast there counted. A beast the list
-- doesn't show (out of your level range now) gets its densest spots alone.
function B.Grounds(npc, opts)
  opts = opts or (ns.ListOptions and ns.ListOptions()) or {}
  local level = opts.level or tonumber((Try(UnitLevel, "player"))) or 1
  local scored, facts, rows = B.Scored(opts, level)
  local listed = false
  for _, r in ipairs(rows) do if r.beast.npc == npc then listed = #B.Standing(npc) > 0 break end end
  if not listed then return B.Clusters(npc) end
  local spots = Pick(scored, facts, opts.hours, Goal(opts), B.GROUNDS,
    function(c) return c.at.npcs[npc] end)
  for _, s in ipairs(spots) do
    s.npc = npc
    for _, e in ipairs(s.beasts) do
      if e.beast.npc == npc then s.mine = e.n break end
    end
  end
  return spots
end

function B.Reset()
  B.Bump()
  places, groundCache, sharedCache, zoneNames, beastCache, slotCache = {}, {}, {}, {}, {}, {}
  B.ResetPrices()
end
