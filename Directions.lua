-- Written directions from one place to another, zone by zone and turn by turn:
--
--   Darkshore: head south 1,250 yd to 35.2, 60.1
--   then southeast 700 yd to 41.0, 78.3
--   Into Ashenvale at 27.4, 11.9
--   Ashenvale: head south 400 yd to 28.5, 18.0 (there)
--
-- Flights and boats from Route.lua come in between ("At the Stormwind Harbor dock (Stormwind City
-- 23.2, 55.1): take the boat to Auberdine."). On foot, the way follows ForeverDungeonJournal's walking net
-- (roads, passes and bridges from the game's own walking maps) when the journal is installed: its
-- arrow function hands out the way one corner at a time. Without it, the straight line.
--
--   D.Lines(from, to) -> { "line", ... } or nil

local _, ns = ...

local Try = ns.Try
local D = {}
ns.Directions = D

local CONTINENT_MAP = { [0] = 1415, [1] = 1414 }
local TURN = 35        -- degrees: a change of heading this big starts a new leg of the walk
local SHORT = 120      -- yards: legs shorter than this are folded into the next
local MAX_CORNERS = 400

local function Yards(ax, ay, bx, by)
  return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

-- World positions follow the game's own frame: x grows to the north, y to the west.
local COMPASS = { "north", "northwest", "west", "southwest", "south", "southeast", "east", "northeast" }
local atan2 = math.atan2 or math.atan
local function Heading(ax, ay, bx, by)
  return math.deg(atan2(by - ay, bx - ax)) % 360 -- 0 north, 90 west
end
local function Compass(deg)
  return COMPASS[math.floor(((deg + 22.5) % 360) / 45) + 1]
end
local function Turned(a, b)
  local d = math.abs(a - b) % 360
  return d > 180 and 360 - d or d
end

-- The zone at a world position, and the position on that zone's map (0..100): mapID, name, x, y.
function D.ZoneAt(c, x, y)
  local continentMap = CONTINENT_MAP[c]
  if not (continentMap and C_Map and C_Map.GetMapPosFromWorldPos and C_Map.GetMapInfoAtPosition and CreateVector2D) then
    return nil
  end
  local vector = CreateVector2D(x, y)
  local _, pos = Try(C_Map.GetMapPosFromWorldPos, c, vector, continentMap)
  if type(pos) ~= "table" then return nil end
  local mx, my = pos.x, pos.y
  if (mx == nil or my == nil) and pos.GetXY then mx, my = pos:GetXY() end
  if not (mx and my) then return nil end
  local info = Try(C_Map.GetMapInfoAtPosition, continentMap, mx, my)
  if type(info) ~= "table" or not info.mapID then return nil end
  local _, zpos = Try(C_Map.GetMapPosFromWorldPos, c, vector, info.mapID)
  local zx, zy
  if type(zpos) == "table" then
    zx, zy = zpos.x, zpos.y
    if (zx == nil or zy == nil) and zpos.GetXY then zx, zy = zpos:GetXY() end
  end
  return info.mapID, info.name, zx and zx * 100, zy and zy * 100
end

-- A world position on a given zone's map: name, x, y (0..100).
local function OnZone(c, x, y, zone)
  if not (zone and C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return nil end
  local _, pos = Try(C_Map.GetMapPosFromWorldPos, c, CreateVector2D(x, y), zone)
  local info = C_Map.GetMapInfo and Try(C_Map.GetMapInfo, zone)
  local zx, zy
  if type(pos) == "table" then
    zx, zy = pos.x, pos.y
    if (zx == nil or zy == nil) and pos.GetXY then zx, zy = pos:GetXY() end
  end
  return type(info) == "table" and info.name or nil, zx and zx * 100, zy and zy * 100
end

local function Coords(x, y)
  if not (x and y) then return "" end
  return string.format("%.1f, %.1f", x, y)
end

local function PlaceText(place)
  local info = place and place.map and C_Map and C_Map.GetMapInfo and Try(C_Map.GetMapInfo, place.map)
  local zone = type(info) == "table" and info.name or nil
  return (zone and (zone .. " ") or "") .. Coords(place.x, place.y)
end

-- The way on foot as corners in world yards: { {x, y}, ... } from a to b.
function D.WalkPath(c, ax, ay, bx, by)
  local pts = { { ax, ay } }
  local FDJ = _G.ForeverDungeonJournal_NS or _G.FDJ -- the journal sets no FDJ global
  if type(FDJ) == "table" and type(FDJ.WalkNetAim) == "function" then
    local memo = {}
    local px, py = ax, ay
    for _ = 1, MAX_CORNERS do
      local aim = Try(FDJ.WalkNetAim, memo, bx, by, px, py, c)
      if type(aim) ~= "table" or type(aim[1]) ~= "number" or type(aim[2]) ~= "number" then break end
      if Yards(aim[1], aim[2], px, py) < 1 then break end
      px, py = aim[1], aim[2]
      pts[#pts + 1] = { px, py }
      if Yards(px, py, bx, by) < 15 then break end
    end
  end
  pts[#pts + 1] = { bx, by }
  return pts
end

local STEP = 40 -- yards: the walk is looked at every this many yards, to see where it changes zone

-- The corners with a point every STEP yards between them, each with its zone (a point the game
-- names no zone for, out on the water, keeps the zone before it).
local function Dense(c, pts)
  local out = {}
  local zone
  local function Add(x, y)
    local z = D.ZoneAt(c, x, y)
    zone = z or zone
    out[#out + 1] = { x, y, zone = zone }
  end
  Add(pts[1][1], pts[1][2])
  for i = 2, #pts do
    local ax, ay, bx, by = pts[i - 1][1], pts[i - 1][2], pts[i][1], pts[i][2]
    local n = math.max(1, math.floor(Yards(ax, ay, bx, by) / STEP))
    for k = 1, n do Add(ax + (bx - ax) * k / n, ay + (by - ay) * k / n) end
  end
  return out
end

-- The points folded into legs with one heading and one zone each: { { x, y (end), yards, heading,
-- zone } }. A new zone always starts a new leg.
local function Legs(pts)
  local legs = {}
  local sx, sy = pts[1][1], pts[1][2]
  local cur
  for i = 2, #pts do
    local x, y = pts[i][1], pts[i][2]
    local d = Yards(sx, sy, x, y)
    if d >= 1 then
      local h = Heading(sx, sy, x, y)
      local sameZone = not cur or cur.zone == pts[i].zone
      if cur and sameZone and Turned(cur.heading, h) <= TURN then
        -- Same way on: the leg grows; its heading is from where it began to where it is now.
        cur.yards = cur.yards + d
        cur.x, cur.y = x, y
        cur.heading = Heading(cur.sx, cur.sy, x, y)
      else
        cur = { sx = sx, sy = sy, x = x, y = y, yards = d, heading = h, zone = pts[i].zone }
        legs[#legs + 1] = cur
      end
      sx, sy = x, y
    end
  end
  -- Short legs are folded into the one after them in the same zone.
  local out = {}
  for i, leg in ipairs(legs) do
    local nextLeg = legs[i + 1]
    if leg.yards < SHORT and nextLeg and nextLeg.zone == leg.zone then
      nextLeg.sx, nextLeg.sy = leg.sx, leg.sy
      nextLeg.yards = nextLeg.yards + leg.yards
      nextLeg.heading = Heading(nextLeg.sx, nextLeg.sy, nextLeg.x, nextLeg.y)
    else
      out[#out + 1] = leg
    end
  end
  return out
end

-- Lines for a walk on continent c from (ax, ay) to (bx, by), world yards.
function D.WalkLines(c, ax, ay, bx, by, lines)
  lines = lines or {}
  local legs = Legs(Dense(c, D.WalkPath(c, ax, ay, bx, by)))
  local zoneNow = D.ZoneAt(c, ax, ay)
  local first = true
  for i, leg in ipairs(legs) do
    -- Where the leg ends, on its own zone's map.
    local zoneName, zx, zy = OnZone(c, leg.x, leg.y, leg.zone)
    if leg.zone and zoneNow and leg.zone ~= zoneNow then
      -- Where the walk crosses into the next zone: where this leg begins.
      local _, cx, cy = OnZone(c, leg.sx, leg.sy, leg.zone)
      lines[#lines + 1] = "Into " .. tostring(zoneName) .. (cx and (" at " .. Coords(cx, cy)) or "") .. "."
      first = true
    end
    zoneNow = leg.zone or zoneNow
    local text = string.format("%s %s %d yd to %s", first and "head" or "then", Compass(leg.heading),
      math.floor(leg.yards / 10 + 0.5) * 10, Coords(zx, zy))
    if first and zoneName then text = zoneName .. ": " .. text end
    if i == #legs then text = text .. " (there)" end
    lines[#lines + 1] = text
    first = false
  end
  return lines
end

-- Every line from one place to another ({ map, x, y } in percent), flights and boats included.
function D.Lines(from, to)
  if not (from and to and ns.Route) then return nil end
  local R = ns.Route
  local route = R.Route(from, to)
  local lines = {}
  if not route then
    local c, ax, ay = R.World(from)
    local c2, bx, by = R.World(to)
    if c and c == c2 then return D.WalkLines(c, ax, ay, bx, by, lines) end
    return nil
  end
  for _, leg in ipairs(route.legs) do
    if leg.kind == "walk" then
      D.WalkLines(leg.from.c, leg.from.x, leg.from.y, leg.to.x, leg.to.y, lines)
    elseif leg.kind == "fly" then
      lines[#lines + 1] = string.format("At the %s flight master (%s): fly to %s.", leg.from.name,
        PlaceText(leg.from.place), leg.to.name)
    elseif leg.kind == "boat" then
      lines[#lines + 1] = string.format("At the %s dock (%s): take the boat to %s.", leg.from.name,
        PlaceText(leg.from.place), leg.to.name)
    end
  end
  return lines
end
