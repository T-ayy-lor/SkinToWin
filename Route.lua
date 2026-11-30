-- The way from one place to another: on foot, by the flight points this character knows, and by
-- WoW Forever's boats between the continents. Shortest by travel time (counted in yards on foot).
--
--   R.Route(from, to) -> { cost, legs = { { kind = "walk"|"fly"|"boat", from, to }, ... } } or nil
--   R.Cost(from, to)  -> number or nil
--   R.Stops(route)    -> arrow stops, "Fly Darkshire to Menethil Harbor, boat to Auberdine, then on foot"
--
-- Places are { map = uiMapID, x = 0..100, y = 0..100 }. Which flight points are known: what this
-- addon recorded when a flight map was open, and what Logbook and Quartermaster recorded (when
-- they're installed). Where the flight points are: the game's own flight map data (C_TaxiMap).

local _, ns = ...

local Try = ns.Try
local R = {}
ns.Route = R

-- Time, as yards on foot: a flight covers ground about four times faster, plus getting on and
-- off; a boat costs its wait and crossing.
local FLY_FACTOR, FLY_FIXED, BOAT_COST = 0.25, 150, 1200

-- Boats between the continents on WoW Forever, from where each leaves to where it lands
-- ({ map, x, y } in percent, where the dock's NPCs stand; positions as ForeverDungeonJournal
-- lists them). faction nil: both factions.
R.RIDES = {
  { "Alliance", { 1453, 23.22, 55.05 }, { 1439, 30.79, 40.82 }, "Stormwind Harbor", "Auberdine" },
  { "Alliance", { 1439, 30.79, 40.82 }, { 1453, 23.22, 55.05 }, "Auberdine", "Stormwind Harbor" },
  { "Alliance", { 1439, 32.30, 43.76 }, { 1437, 4.83, 57.04 }, "Auberdine", "Menethil Harbor" },
  { "Alliance", { 1424, 50.68, 69.35 }, { 1439, 32.30, 43.76 }, "Southshore", "Auberdine" },
  { "Alliance", { 1437, 5.21, 63.71 }, { 1445, 71.28, 56.29 }, "Menethil Harbor", "Theramore" },
  { "Alliance", { 1445, 71.28, 56.29 }, { 1437, 5.21, 63.71 }, "Theramore", "Menethil Harbor" },
  { nil, { 1434, 26.08, 73.35 }, { 1413, 63.74, 38.50 }, "Booty Bay", "Ratchet" },
  { nil, { 1413, 63.74, 38.50 }, { 1434, 26.08, 73.35 }, "Ratchet", "Booty Bay" },
  { "Horde", { 1411, 50.82, 13.54 }, { 1420, 60.74, 58.87 }, "Orgrimmar", "Undercity" },
  { "Horde", { 1420, 60.74, 58.87 }, { 1411, 50.82, 13.54 }, "Undercity", "Orgrimmar" },
  { "Horde", { 1411, 50.69, 12.89 }, { 1434, 31.43, 29.91 }, "Orgrimmar", "Grom'gol" },
  { "Horde", { 1434, 31.43, 29.91 }, { 1411, 50.69, 12.89 }, "Grom'gol", "Orgrimmar" },
}

local CONTINENT_MAPS = { 1415, 1414, 2665 } -- Eastern Kingdoms, Kalimdor, the Skyborne's isles

----------------------------------------------------------------------
-- World positions
----------------------------------------------------------------------

-- continent, x, y in world yards (nil when the game can't place it).
function R.World(p)
  if not (p and p.map and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
  local continent, pos = Try(C_Map.GetWorldPosFromMapPos, p.map, CreateVector2D(p.x / 100, p.y / 100))
  if not continent or type(pos) ~= "table" then return nil end
  local x, y = pos.x, pos.y
  if (x == nil or y == nil) and pos.GetXY then x, y = pos:GetXY() end
  if not (x and y) then return nil end
  return continent, x, y
end

local function Node(p, extra)
  local c, x, y = R.World(p)
  if not c then return nil end
  local n = extra or {}
  n.c, n.x, n.y, n.place = c, x, y, p
  return n
end

local function Yards(a, b)
  if a.c ~= b.c then return nil end
  return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

----------------------------------------------------------------------
-- Flight points: where they are (the game's flight map data) and which ones are known
----------------------------------------------------------------------

local flightCache

-- Every flight point the game lists: { name = { map, x, y } }.
local function AllFlightPoints()
  if flightCache then return flightCache end
  local out = {}
  if C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap and C_Map and C_Map.GetMapChildrenInfo then
    for _, continent in ipairs(CONTINENT_MAPS) do
      for _, zone in ipairs(Try(C_Map.GetMapChildrenInfo, continent, 3, true) or {}) do
        for _, node in ipairs(Try(C_TaxiMap.GetTaxiNodesForMap, zone.mapID) or {}) do
          local pos = type(node) == "table" and node.position
          if type(node.name) == "string" and type(pos) == "table" and not out[node.name] then
            local x, y = pos.x, pos.y
            if (x == nil or y == nil) and pos.GetXY then x, y = pos:GetXY() end
            if x and y then out[node.name] = { map = zone.mapID, x = x * 100, y = y * 100 } end
          end
        end
      end
    end
  end
  if next(out) then flightCache = out end
  return out
end

-- Names of the flight points this character knows.
function R.KnownFlights()
  local known = {}
  local c = ns.Char()
  for name, n in pairs(c and c.flightPaths and c.flightPaths.nodes or {}) do
    if n.known then known[name] = true end
  end
  -- Logbook and Quartermaster record the same thing, often from before this addon was installed.
  local key = ns.PlayerKey() or ""
  local function Add(other)
    local ch = type(other) == "table" and type(other.chars) == "table" and other.chars[key]
    local nodes = type(ch) == "table" and type(ch.flightPaths) == "table" and ch.flightPaths.nodes
    for name, n in pairs(type(nodes) == "table" and nodes or {}) do
      if type(n) == "table" and n.known then known[name] = true end
    end
  end
  Add(LogbookDB)
  Add(QuartermasterDB)
  Add(AgilityCookbookDB)
  Add(LibraryBooksDB)
  Add(ArrowVendorsDB)
  Add(TigerSpawnsDB)
  return known
end

-- For tests: the flight points to use, instead of the game's.
function R.SetFlightPoints(points)
  flightCache = points
end

----------------------------------------------------------------------
-- The search
----------------------------------------------------------------------

local function Faction()
  return Try(UnitFactionGroup, "player")
end

-- Short place names: "Menethil Harbor, Wetlands" -> "Menethil Harbor".
local function Short(name)
  return (tostring(name or ""):gsub(",.*$", ""))
end

function R.Route(from, to)
  local start, goal = Node(from, { name = "start" }), Node(to, { name = "goal" })
  if not (start and goal) then return nil end
  local nodes = { start, goal }
  local known = R.KnownFlights()
  for name, p in pairs(AllFlightPoints()) do
    if known[name] then
      local n = Node(p, { name = Short(name), flight = true })
      if n then nodes[#nodes + 1] = n end
    end
  end
  local faction = Faction()
  local rides = {}
  for _, ride in ipairs(R.RIDES) do
    if ride[1] == nil or ride[1] == faction then
      local a = Node({ map = ride[2][1], x = ride[2][2], y = ride[2][3] }, { name = ride[4] })
      local b = Node({ map = ride[3][1], x = ride[3][2], y = ride[3][3] }, { name = ride[5] })
      if a and b then
        nodes[#nodes + 1] = a
        nodes[#nodes + 1] = b
        rides[a] = b
      end
    end
  end

  -- Dijkstra over every pair (a few dozen places at most).
  local dist, prev, how, done = {}, {}, {}, {}
  dist[start] = 0
  while true do
    local u, best
    for _, n in ipairs(nodes) do
      if not done[n] and dist[n] and (not best or dist[n] < best) then u, best = n, dist[n] end
    end
    if not u or u == goal then break end
    done[u] = true
    for _, v in ipairs(nodes) do
      if not done[v] and v ~= u then
        local d = Yards(u, v)
        local cost, kind = d, "walk"
        if d and u.flight and v.flight then
          local f = d * FLY_FACTOR + FLY_FIXED
          if f < cost then cost, kind = f, "fly" end
        end
        if rides[u] == v then cost, kind = BOAT_COST, "boat" end
        if cost and (not dist[v] or best + cost < dist[v]) then
          dist[v], prev[v], how[v] = best + cost, u, kind
        end
      end
    end
  end
  if not dist[goal] then return nil end

  local path = {}
  local n = goal
  while n and n ~= start do
    table.insert(path, 1, n)
    n = prev[n]
  end
  local legs, at = {}, start
  for _, v in ipairs(path) do
    local kind = how[v]
    local last = legs[#legs]
    if kind == "walk" and last and last.kind == "walk" then
      last.to = v
    else
      legs[#legs + 1] = { kind = kind, from = at, to = v }
    end
    at = v
  end
  return { cost = dist[goal], legs = legs }
end

function R.Cost(from, to)
  local r = R.Route(from, to)
  return r and r.cost or nil
end

-- Straight-line yards between two places on one continent (nil: different continents).
function R.Distance(a, b)
  local ca, ax, ay = R.World(a)
  local cb, bx, by = R.World(b)
  if not (ca and cb) or ca ~= cb then return nil end
  return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

function R.SameContinent(a, b)
  local ca = R.World(a)
  local cb = R.World(b)
  return ca ~= nil and ca == cb
end

-- What to do, in order: the stops for an arrow ({ map, x, y, title }) and one line of text.
function R.Stops(route)
  local stops, parts = {}, {}
  for _, leg in ipairs(route and route.legs or {}) do
    if leg.kind == "fly" then
      stops[#stops + 1] = { map = leg.from.place.map, x = leg.from.place.x, y = leg.from.place.y,
        title = leg.from.name .. ": fly to " .. leg.to.name }
      parts[#parts + 1] = "fly " .. leg.from.name .. " to " .. leg.to.name
    elseif leg.kind == "boat" then
      stops[#stops + 1] = { map = leg.from.place.map, x = leg.from.place.x, y = leg.from.place.y,
        title = leg.from.name .. ": boat to " .. leg.to.name }
      parts[#parts + 1] = "boat from " .. leg.from.name .. " to " .. leg.to.name
    elseif leg.to.name == "goal" then
      parts[#parts + 1] = #parts > 0 and "then on foot" or "on foot"
    end
  end
  local text = table.concat(parts, ", ")
  return stops, (text:gsub("^%l", string.upper))
end

----------------------------------------------------------------------
-- Recording which flight points this character knows (when a flight map is open)
----------------------------------------------------------------------

local function SaveFlightPaths()
  local c = ns.Char()
  if not c then return end
  local nodes = {}
  for name, node in pairs((c.flightPaths and c.flightPaths.nodes) or {}) do nodes[name] = node end
  local found = 0
  if C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and C_Map then
    local mapID = Try(C_Map.GetBestMapForUnit, "player")
    local states = (Enum and Enum.FlightPathState) or {}
    for _, node in ipairs(Try(C_TaxiMap.GetAllTaxiNodes, mapID) or {}) do
      if node.name then
        found = found + 1
        local known = node.state == states.Current or node.state == states.Reachable
        nodes[node.name] = { known = known or (nodes[node.name] and nodes[node.name].known) or false }
      end
    end
  end
  if found == 0 and NumTaxiNodes and TaxiNodeName and TaxiNodeGetType then
    for i = 1, Try(NumTaxiNodes) or 0 do
      local name, kind = Try(TaxiNodeName, i), Try(TaxiNodeGetType, i)
      if name and kind ~= "NONE" then
        found = found + 1
        nodes[name] = { known = kind == "CURRENT" or kind == "REACHABLE" or (nodes[name] and nodes[name].known) or false }
      end
    end
  end
  if found > 0 then c.flightPaths = { nodes = nodes, savedAt = time() } end
end

ns.On("TAXIMAP_OPENED", function() ns.Later("flightPaths", 0.5, SaveFlightPaths) end)
