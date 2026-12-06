-- The area you farm on the map, the arrow, the minimap button, and the tooltips the window and the pins
-- share.
--
-- Only the area you picked gets pins: its middle (shown on the continent map too) and the spawn points of
-- every beast in it (zone map and minimap; OpenMap shows them too), edged in each one's level color for you.
-- Click a pin: an arrow there (ForeverDungeonJournal's when installed, else TomTom's, stop by stop); click
-- again to stop.
--
-- Show on map (2026-12-05, the user: "i need like a \"show on map\" button"): the world map opens on an area's
-- zone with its pins; an area you don't farm gets them only while the map stays open (`peek`).
--
-- Minimap button: left-click opens or closes the window, right-click shows or hides the pins.

local _, ns = ...

local Try = ns.Try
local B = ns.Beasts
local SOURCE = "SkinToWin"
local SPAWN_SIZE, SPAWN_MINI, SPOT_SIZE, SPOT_MINI = 12, 10, 22, 16

ns.ICON = [[Interface\Icons\INV_Misc_Pelt_Wolf_01]]
ns.SPOT_ICON = [[Interface\Icons\Ability_Hunter_BeastTracking]]

local function HasTomTom() return type(TomTom) == "table" and type(TomTom.AddWaypoint) == "function" end
-- ForeverDungeonJournal's namespace: the journal sets no FDJ global, only _G.ForeverDungeonJournal_NS.
local function Journal() return _G.ForeverDungeonJournal_NS or _G.FDJ end
local function HasJournal() local FDJ = Journal() return type(FDJ) == "table" and type(FDJ.FollowWaypoint) == "function" end
local function Pins() return LibStub and LibStub("HereBeDragons-Pins-2.0", true) end
local Say = ns.Print

function ns.Level()
  return tonumber((Try(UnitLevel, "player"))) or 1
end

----------------------------------------------------------------------
-- The area you farm (per character), and the pins switch
----------------------------------------------------------------------

-- Saved as the area's middle spawn point ({ map, x, y }); B.SpotAt works the area out again from it.
function ns.Area()
  local c = ns.Char()
  local a = c and c.area
  return type(a) == "table" and a.map and a or nil
end

-- The area you farm, as the list works it out now (nil: nothing listed stands there any more).
function ns.FarmSpot(opts)
  local a = ns.Area()
  return a and B.SpotAt(a, opts) or nil
end

function ns.IsFarmed(s)
  local a = ns.Area()
  return a and s and s.at and a.map == s.at.map and a.x == s.at.x and a.y == s.at.y or false
end

-- Farm this area (its pins go on the map); the same one again stops.
function ns.SetArea(s)
  local c = ns.Char()
  if not c then return end
  if not s or ns.IsFarmed(s) then
    c.area = nil
  else
    c.area = { map = s.at.map, x = s.at.x, y = s.at.y, name = ns.PlaceText(s) }
  end
  c.target = nil -- the old beast pick
  ns.ClearArrow()
  ns.Draw()
  if ns.RefreshWindow then ns.RefreshWindow() end
end


function ns.PinsOn()
  local c = ns.Char()
  if c and c.pins ~= nil then return c.pins and true or false end
  return true
end

function ns.TogglePins()
  local c = ns.Char()
  if c then c.pins = not ns.PinsOn() end
  ns.Draw()
  if ns.RefreshWindow then ns.RefreshWindow() end
  Say(ns.PinsOn() and "map pins shown." or "map pins hidden.")
end

----------------------------------------------------------------------
-- Words
----------------------------------------------------------------------

local function ZoneName(map)
  local info = map and C_Map and C_Map.GetMapInfo and Try(C_Map.GetMapInfo, map)
  return type(info) == "table" and info.name or nil
end

function ns.PlaceText(p)
  return string.format("%s %.1f, %.1f", ZoneName(p.map) or "?", p.x, p.y)
end

local function Yards(n)
  n = math.floor(n + 0.5)
  if n >= 1000 then return string.format("%d,%03d yd", math.floor(n / 1000), n % 1000) end
  return n .. " yd"
end

function ns.Pct(v)
  local p = v * 100
  if p < 9.95 then return string.format("%.1f%%", p) end
  return math.floor(p + 0.5 + 1e-9) .. "%"
end

-- "1g 2s 30c" with the coins colored.
function ns.Coins(copper)
  copper = math.floor((copper or 0) + 0.5)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. "|cffffd700g|r" end
  if s > 0 then parts[#parts + 1] = s .. "|cffc7c7cfs|r" end
  if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "|cffeda55fc|r" end
  return table.concat(parts, " ")
end

function ns.LevelColor(level)
  local f = GetCreatureDifficultyColor or GetQuestDifficultyColor
  local c = f and level and Try(f, level)
  if type(c) == "table" and c.r then return c.r, c.g, c.b end
  return 1, 0.82, 0
end

function ns.LevelText(b)
  local text = b.min == b.max and tostring(b.min) or (b.min .. "-" .. b.max)
  if b.boss then text = text .. " boss"
  elseif b.elite and b.rare then text = text .. " rare elite"
  elseif b.elite then text = text .. " elite"
  elseif b.rare then text = text .. " rare" end
  return text
end

local QUALITY = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 } }
function ns.QualityColor(q)
  local c = QUALITY[q or 1] or QUALITY[1]
  return c[1], c[2], c[3]
end

----------------------------------------------------------------------
-- The arrow
----------------------------------------------------------------------

local arrow = nil     -- { stops, leg, uid, id } for TomTom
local journalId = nil

function ns.ClearArrow()
  if arrow and arrow.uid and HasTomTom() and TomTom.RemoveWaypoint then
    pcall(TomTom.RemoveWaypoint, TomTom, arrow.uid)
  end
  arrow = nil
  if journalId and HasJournal() then pcall(Journal().FollowWaypoint, SOURCE, nil) end
  journalId = nil
end

function ns.ArrowId()
  return (arrow and arrow.id) or journalId
end

local function ShowStop()
  local stop = arrow and arrow.stops[arrow.leg]
  if not stop then return end
  local ok, uid = pcall(TomTom.AddWaypoint, TomTom, stop.map, stop.x / 100, stop.y / 100, {
    title = stop.title, from = SOURCE, persistent = false, crazy = true,
  })
  arrow.uid = ok and uid or nil
end

-- An arrow to a place; the same place again stops it.
function ns.PointAt(id, place, text)
  if not place then return end
  if ns.ArrowId() == id then
    ns.ClearArrow()
    Say("arrow stopped.")
    return
  end
  ns.ClearArrow()
  if HasJournal() then
    local ok = pcall(Journal().FollowWaypoint, SOURCE, { mapID = place.map, x = place.x / 100, y = place.y / 100,
      label = text }, text, false, nil, true)
    if ok then
      journalId = id
      Say("arrow to " .. text .. ", " .. ns.PlaceText(place) .. ".")
      return
    end
  end
  if not HasTomTom() then
    Say(text .. " is at " .. ns.PlaceText(place) .. ". (Install TomTom or ForeverDungeonJournal for an arrow.)")
    return
  end
  local stops = {}
  local here = ns.Here()
  local route = here and ns.Route.Route(here, place)
  if route then stops = ns.Route.Stops(route) end
  stops[#stops + 1] = { map = place.map, x = place.x, y = place.y, title = text }
  arrow = { stops = stops, leg = 1, id = id }
  ShowStop()
  Say("arrow to " .. text .. ", " .. ns.PlaceText(place) .. ".")
end

local function WaypointRemoved(uid)
  if not (arrow and uid and arrow.uid == uid) then return end
  arrow.uid = nil
  if arrow.leg < #arrow.stops then
    arrow.leg = arrow.leg + 1
    ShowStop()
  else
    arrow = nil
  end
end

-- The picked beast's best spot: the best of its three for skins an hour, or the nearest
-- when you're on its continent and the nearest is close to as good (at least 70% of the best).
function ns.BestSpot(beast)
  local spots = B.Grounds(beast.npc)
  local best = spots[1]
  if not best then return nil end
  local function Score(s) return s.score or s.count end
  local here = ns.Here()
  if here then
    local bestD = ns.Route.Distance(here, best)
    local top = Score(best)
    for _, s in ipairs(spots) do
      local d = ns.Route.Distance(here, s)
      if d and Score(s) >= top * 0.7 and (not bestD or d < bestD) then best, bestD = s, d end
    end
  end
  return best
end

-- An arrow to the area you farm; again stops it.
function ns.GoTarget()
  local a = ns.Area()
  if not a then
    Say("pick an area in the list first.")
    return
  end
  if ns.ArrowId() then
    ns.ClearArrow()
    Say("arrow stopped.")
    return
  end
  local s = ns.FarmSpot()
  local place = s or a
  ns.PointAt(s and s.at or a, place, "skinning area")
end

----------------------------------------------------------------------
-- The beast tooltip
----------------------------------------------------------------------

local MAX_LINES = 12

function ns.WayLines(tip, place)
  local here = ns.Here()
  if not (here and place) then return end
  local d = ns.Route.Distance(here, place)
  if d and d < 300 then
    tip:AddLine(Yards(d) .. " away", 0.6, 0.8, 1)
    return
  end
  local route = ns.Route.Route(here, place)
  local _, how = ns.Route.Stops(route)
  if d then
    tip:AddLine(Yards(d) .. " away" .. (how and how ~= "" and (": " .. how:lower()) or ""), 0.6, 0.8, 1, true)
  elseif how and how ~= "" then
    tip:AddLine(how, 0.6, 0.8, 1, true)
  end
  local lines = ns.Directions and ns.Directions.Lines(here, place)
  if lines and #lines > 0 then
    for i = 1, math.min(#lines, MAX_LINES) do tip:AddLine(lines[i], 0.85, 0.85, 0.85, true) end
    if #lines > MAX_LINES then tip:AddLine("...", 0.85, 0.85, 0.85) end
  elseif not d and not (how and how ~= "") then
    tip:AddLine("On another continent: no known way there (open a flight map to record your flight points).", 1, 0.5, 0.25, true)
  end
end

local function Thousands(n)
  n = math.floor(n or 0)
  if n >= 1000 then return string.format("%d,%03d", math.floor(n / 1000), n % 1000) end
  return tostring(n)
end

-- "14 Swamp Jaguar, 1 Young Sawtooth Crocolisk"
function ns.SpotMix(s)
  local parts = {}
  for i, e in ipairs(s.beasts or {}) do
    if i > 4 then parts[#parts + 1] = "and " .. (#s.beasts - 4) .. " more" break end
    local n = e.n >= 0.95 and tostring(math.floor(e.n + 0.5)) or "1 in " .. math.floor(1 / e.n + 0.5)
    parts[#parts + 1] = n .. " " .. e.beast.name
  end
  return table.concat(parts, ", ")
end

-- One line: how far, and how (no turn-by-turn: the arrow does that).
function ns.AwayLine(tip, place)
  local here = ns.Here()
  if not (here and place) then return end
  local d = ns.Route.Distance(here, place)
  local how
  if not d or d >= 300 then
    -- the first leg only, and how many more (the arrow leads stop by stop)
    local _, h = ns.Route.Stops(ns.Route.Route(here, place))
    local legs = {}
    for part in (h or ""):gmatch("[^,]+") do legs[#legs + 1] = part:gsub("^%s+", "") end
    if #legs > 2 or (#legs == 2 and not legs[2]:find("on foot", 1, true)) then
      how = legs[1] .. ", then " .. (#legs - 1) .. " more " .. (#legs == 2 and "leg" or "legs")
    elseif #legs > 0 then
      how = table.concat(legs, ", ")
    end
  end
  if d then
    tip:AddLine(Yards(d) .. " away" .. (how and (": " .. how:lower()) or ""), 0.6, 0.8, 1, true)
  elseif how then
    tip:AddLine(how, 0.6, 0.8, 1, true)
  end
end

-- What your pace is worked out from, in one line (the tally's tooltip).
function ns.PaceLine()
  local sec, n, kind = B.Pace()
  local typical, counted = B.Typical(ns.db and ns.db.gaps)
  if kind == "typical" then
    return string.format("Your typical kill: every %d s (%d timed; gaps over %d s are breaks).", math.floor(sec + 0.5), n,
      ns.Record.BREAK)
  elseif kind == "average" then
    return string.format("Your average kill so far: every %d s, breaks in. Your typical time takes over in %d kills.",
      math.floor(sec + 0.5), math.max(1, B.PACE_MIN - (counted or 0)))
  end
  return string.format("An estimate (%d s a kill at your level, plus the walk) until you've timed %d kills.",
    B.KILL_TIME, B.PACE_MIN)
end

local FROM = { yours = "your own times for these", pace = "your pace", estimate = "an estimate" }

-- A spot: where, who stands there, kills an hour and what that's from, how far. The row shows the figures.
function ns.SpotTip(tip, s)
  tip:AddLine(ns.PlaceText(s), 1, 0.82, 0)
  tip:AddLine(ns.SpotMix(s), 1, 1, 1, true)
  tip:AddLine(string.format("About %d kills and %d skins an hour", math.floor(s.kph + 0.5), math.floor((s.skins or 0) + 0.5)),
    0.7, 0.7, 0.7)
  local how = s.how or {}
  local from = FROM[how.from] or FROM.estimate
  if how.from == "pace" then
    local _, _, kind = B.Pace()
    from = kind == "typical" and "your typical pace" or "your average so far, breaks in"
  end
  local each = s.kph > 0 and 3600 / s.kph or 0
  tip:AddLine(string.format("A kill every %d s: %s%s", math.floor(each + 0.5), from,
    how.capped and " (as fast as they respawn)" or ""), 0.6, 0.6, 0.6)
  ns.AwayLine(tip, s)
end

-- A beast, 6 lines at most: name and level, its 3 likeliest skins with their chance, Skinning when short.
-- No gold or XP (2026-12-05, the user: "the gold, xp, and leather sale value should be cut"). `place`: a pin's
-- spot or spawn point (how far it is).
function ns.BeastTip(tip, b, place)
  local skill = B.Skinning()
  local r, g, bl = ns.LevelColor(b.max)
  local fam = b.family and ns.FAMILIES and ns.FAMILIES[b.family]
  tip:AddDoubleLine(b.name, "Level " .. ns.LevelText(b) .. (fam and fam ~= "" and (" " .. fam) or ""), r, g, bl, 0.7, 0.7, 0.7)
  local skins = {}
  for item, chance in pairs((B.Rates(b))) do skins[#skins + 1] = { item = item, chance = chance } end
  table.sort(skins, function(x, y)
    if x.chance ~= y.chance then return x.chance > y.chance end
    return x.item < y.item
  end)
  if #skins > 0 then tip:AddLine("A skin:", 1, 0.82, 0) end
  for i = 1, math.min(3, #skins) do
    local it = B.Item(skins[i].item)
    local cr, cg, cb = ns.QualityColor(it.quality)
    tip:AddDoubleLine("  " .. it.name, ns.Pct(skins[i].chance), cr, cg, cb, 0.85, 0.85, 0.85)
  end
  local need = B.SkinNeeded(b)
  if skill == 0 then
    tip:AddLine("No Skinning: skins not counted", 1, 0.5, 0.25)
  elseif skill and skill < need then
    tip:AddLine("Needs Skinning " .. need .. " (you have " .. skill .. ")", 1, 0.25, 0.25)
  end
  if place then ns.AwayLine(tip, place) end
end

----------------------------------------------------------------------
-- Pins
----------------------------------------------------------------------

local pools = { world = {}, mini = {}, sworld = {}, smini = {} }
local used = { world = 0, mini = 0, sworld = 0, smini = 0 }

local function NewPin(size, spot)
  local f = CreateFrame("Button")
  f:SetSize(size, size)
  local edge = f:CreateTexture(nil, "BACKGROUND")
  edge:SetPoint("TOPLEFT", -1, 1)
  edge:SetPoint("BOTTOMRIGHT", 1, -1)
  edge:SetColorTexture(0, 0, 0, 0.9)
  f.edge = edge
  local tex = f:CreateTexture(nil, "ARTWORK")
  tex:SetAllPoints()
  tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f.tex = tex
  if spot then
    local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetPoint("CENTER", 0, 0)
    f.label = label
  end
  f:EnableMouse(true)
  f:RegisterForClicks("LeftButtonUp")
  f:SetScript("OnEnter", function(self)
    if not (self.spot or self.beast) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.spot then
      ns.Run("tooltip", ns.SpotTip, GameTooltip, self.spot)
    else
      ns.Run("tooltip", ns.BeastTip, GameTooltip, self.beast, self.place)
    end
    GameTooltip:AddLine(ns.ArrowId() == (self.spot and self.spot.at or self.place) and "Click: stop the arrow" or "Click: arrow here", 0.4, 0.8, 1)
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- A pin only ever shows on a map (HereBeDragons parks a closed map's icon on UIParent, and OpenMap's
  -- own view would show it there).
  local function OffScreen(self)
    if self:GetParent() == UIParent and self:IsShown() then self:Hide() end
  end
  f:SetScript("OnShow", OffScreen)
  if hooksecurefunc then
    hooksecurefunc(f, "SetParent", OffScreen)
    hooksecurefunc(f, "Show", OffScreen)
  end
  f:SetScript("OnClick", function(self)
    if self.spot then
      ns.Run("click", ns.PointAt, self.spot.at, self.spot, "skinning area")
    elseif self.place then
      ns.Run("click", ns.PointAt, self.place, self.place, self.beast.name)
    end
    GameTooltip:Hide()
  end)
  return f
end

local function Take(kind, size, spot)
  used[kind] = used[kind] + 1
  local f = pools[kind][used[kind]]
  if not f then
    f = NewPin(size, spot)
    pools[kind][used[kind]] = f
  end
  return f
end

local peek -- { map, x, y }: an area shown on the map that you don't farm

local function DrawArea(pins, spot)
  for _, sp in ipairs(B.AreaPlaces(spot)) do
    local b, place = sp.beast, sp.place
    local r, g, bl = ns.LevelColor(b.max)
    for _, kind in ipairs({ "world", "mini" }) do
      local f = Take(kind, kind == "world" and SPAWN_SIZE or SPAWN_MINI)
      f.beast, f.place, f.spot = b, place, nil
      f.tex:SetTexture(ns.ICON)
      f.edge:SetColorTexture(r, g, bl, 1)
      if kind == "world" then
        pins:AddWorldMapIconMap(ns, f, place.map, place.x / 100, place.y / 100, 0)
      else
        pins:AddMinimapIconMap(ns, f, place.map, place.x / 100, place.y / 100, false, false)
      end
    end
  end
  local showFlag = HBD_PINS_WORLDMAP_SHOW_CONTINENT or 2
  for _, kind in ipairs({ "sworld", "smini" }) do
    local f = Take(kind, kind == "sworld" and SPOT_SIZE or SPOT_MINI, true)
    f.beast, f.spot, f.place = nil, spot, nil
    f.tex:SetTexture(ns.SPOT_ICON)
    f.edge:SetColorTexture(0.25, 1, 0.25, 1)
    if f.label then f.label:SetText("") end
    if kind == "sworld" then
      pins:AddWorldMapIconMap(ns, f, spot.map, spot.x / 100, spot.y / 100, showFlag)
    else
      pins:AddMinimapIconMap(ns, f, spot.map, spot.x / 100, spot.y / 100, false, true)
    end
  end
end

function ns.Draw()
  local pins = Pins()
  if not pins then return end
  pins:RemoveAllWorldMapIcons(ns)
  pins:RemoveAllMinimapIcons(ns)
  for k in pairs(used) do used[k] = 0 end
  if not B.Ready() then return end
  local farmed = ns.Area() and ns.PinsOn() and ns.FarmSpot() or nil
  if farmed then DrawArea(pins, farmed) end
  local shown = peek and B.SpotAt(peek) or nil
  if shown and not (farmed and shown.at and farmed.at and shown.at.map == farmed.at.map
      and shown.at.x == farmed.at.x and shown.at.y == farmed.at.y) then
    DrawArea(pins, shown)
  end
end

function ns.Peek() return peek end

local hooked
local function MapClosed()
  if peek then
    peek = nil
    ns.Draw()
  end
end

-- The world map on an area's zone, its pins on it: `s` an area from the list, nil = the one you farm.
function ns.ShowOnMap(s)
  local place = s and s.at or ns.Area()
  if not place or not place.map then
    Say("pick an area in the list first.")
    return
  end
  peek = (s and not ns.IsFarmed(s) or (not s and not ns.PinsOn())) and { map = place.map, x = place.x, y = place.y } or nil
  ns.Draw()
  local map = _G.WorldMapFrame
  if type(map) ~= "table" then
    Say(ns.PlaceText(s or place) .. ": the world map isn't loaded.")
    return
  end
  if not hooked and map.HookScript then
    hooked = true
    map:HookScript("OnHide", function() ns.Run("map closed", MapClosed) end)
  end
  if not (map.IsShown and map:IsShown()) then
    if OpenWorldMap then Try(OpenWorldMap, place.map)
    elseif ToggleWorldMap then Try(ToggleWorldMap) end
  end
  if map.SetMapID then Try(map.SetMapID, map, place.map) end
end

----------------------------------------------------------------------
-- The minimap button
----------------------------------------------------------------------

local function ButtonTip(tip)
  tip:AddLine("Skin to Win")
  local a = ns.Area()
  if a then tip:AddDoubleLine("Farming", a.name or "?", 0.8, 0.8, 0.8, 1, 1, 1) end
  -- the list's own answer when it has one (with every level, working it out here would freeze the game a moment)
  local opts = ns.ListOptions and ns.ListOptions() or {}
  opts.goal, opts.by = "skins", "skins"
  local spots = B.KeptSpots(opts) or {}
  if #spots > 0 then
    tip:AddLine("Most skins an hour:", 1, 0.82, 0)
    for i = 1, math.min(3, #spots) do
      local s = spots[i]
      tip:AddDoubleLine(ns.PlaceText(s), Thousands(s.skins + 0.5), 1, 1, 1, 1, 1, 1)
    end
  else
    tip:AddLine("Open the list for the best areas.", 0.7, 0.7, 0.7)
  end
  tip:AddLine("Click: the list · Right-click: pins " .. (ns.PinsOn() and "off" or "on"), 0.4, 0.8, 1)
end

function ns.ButtonClick(button)
  if button == "RightButton" then ns.TogglePins() elseif ns.Toggle then ns.Toggle() end
end

local function MinimapButton()
  local broker = LibStub and LibStub("LibDataBroker-1.1", true)
  local dbIcon = LibStub and LibStub("LibDBIcon-1.0", true)
  if broker and dbIcon then
    local done = pcall(function()
      local object = broker:NewDataObject("SkinToWin", {
        type = "launcher", text = "Skin to Win", icon = ns.ICON,
        OnClick = function(_, button) ns.Run("button", ns.ButtonClick, button) end,
        OnTooltipShow = function(tip) ns.Run("button tooltip", ButtonTip, tip) end,
      })
      ns.db.ui.minimap = type(ns.db.ui.minimap) == "table" and ns.db.ui.minimap or {}
      ns.db.ui.minimap.hide = false
      dbIcon:Register("SkinToWin", object, ns.db.ui.minimap)
    end)
    if done then return end
  end
  if not Minimap then return end
  local btn = CreateFrame("Button", "SkinToWinMinimapButton", Minimap)
  btn:SetSize(31, 31)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(8)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  local icon = btn:CreateTexture(nil, "BACKGROUND")
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER")
  icon:SetTexture(ns.ICON)
  local border = btn:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  border:SetTexture([[Interface\Minimap\MiniMap-TrackingBorder]])
  btn:SetHighlightTexture([[Interface\Minimap\UI-Minimap-ZoomButton-Highlight]])
  local radius = (Minimap:GetWidth() or 140) / 2 + 5
  local a = math.rad(210)
  btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * radius, math.sin(a) * radius)
  btn:SetScript("OnClick", function(_, button) ns.Run("button", ns.ButtonClick, button) end)
  btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    ns.Run("button tooltip", ButtonTip, GameTooltip)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

----------------------------------------------------------------------
-- Start
----------------------------------------------------------------------

local function DrawWhenReady(tries)
  if B.Ready() then
    B.Reset()
    ns.Draw()
    if ns.RefreshWindow then ns.RefreshWindow() end
  elseif tries > 0 and C_Timer then
    C_Timer.After(2, function() ns.Run("draw", DrawWhenReady, tries - 1) end)
  end
end

function ns.Slash(msg)
  msg = type(msg) == "string" and msg:lower() or ""
  if msg:match("pins") then ns.TogglePins()
  elseif msg:match("macro") then ns.Macro.Pickup()
  elseif msg:match("go") or msg:match("arrow") then ns.GoTarget()
  elseif msg:match("map") then ns.ShowOnMap()
  elseif ns.Toggle then ns.Toggle() end
end

ns.On("PLAYER_LOGIN", function()
  if not ns.db then ns.InitDB() end
  if HasTomTom() and TomTom.RegisterCallback then
    pcall(TomTom.RegisterCallback, ns, "WaypointRemoved", function(_, uid) WaypointRemoved(uid) end)
  end
  SLASH_SKINTOWIN1, SLASH_SKINTOWIN2 = "/skin", "/skintowin"
  if SlashCmdList then SlashCmdList.SKINTOWIN = function(msg) ns.Run("slash", ns.Slash, msg) end end
  MinimapButton()
  if type(OpenMapAPI) == "table" and type(OpenMapAPI.RegisterMenuToggle) == "function" then
    pcall(OpenMapAPI.RegisterMenuToggle, "SkinToWin", {
      id = "pins", label = "Skinning area", icon = ns.ICON,
      get = function() return ns.PinsOn() end,
      set = function(on) if on ~= ns.PinsOn() then ns.TogglePins() end end,
    })
  end
  DrawWhenReady(30)
end)

-- A new level or a new Skinning rank changes what's listed. SKILL_LINES_CHANGED fires for every skill-up,
-- weapon and defense skills in a fight too: only a change to Skinning itself counts (2026-12-05, the user:
-- "every like 5 seconds i stutter, my frame freezes"). The window works it out in the background.
local function Changed()
  ns.Draw()
  if ns.RefreshSoon then ns.RefreshSoon() end
end
local lastSkinning
ns.On("PLAYER_LEVEL_UP", function() ns.Later("changed", 1, Changed) end)
ns.On("SKILL_LINES_CHANGED", function()
  local rank, max = B.Skinning()
  local now = tostring(rank) .. "/" .. tostring(max)
  if now == lastSkinning then return end
  local first = lastSkinning == nil
  lastSkinning = now
  if not first then ns.Later("changed", 2, Changed) end
end)

-- Your own record changed (Record.lua): what depends on it is worked out again, the open list in the
-- background a moment later.
function ns.Changed()
  B.Bump()
  ns.Later("record", 2, function() if ns.RefreshSoon then ns.RefreshSoon() end end)
end
