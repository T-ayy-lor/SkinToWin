-- The beast you picked on the map, the arrow, the minimap button, and the beast tooltip the window
-- and the pins share.
--
-- Only the picked beast gets pins: every spawn point (zone map and minimap; OpenMap shows them too), edged
-- in its level color for you, plus its three best hunting spots (most beasts within 150 yd), numbered,
-- shown on the continent map too. Click a pin: an arrow there (ForeverDungeonJournal's when installed,
-- else TomTom's, stop by stop); click again to stop.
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
-- The beast you picked (per character), and the pins switch
----------------------------------------------------------------------

function ns.Target()
  local c = ns.Char()
  return c and c.target and B.Get(c.target) or nil
end

function ns.PinsOn()
  local c = ns.Char()
  if c and c.pins ~= nil then return c.pins and true or false end
  return true
end

function ns.SetTarget(npc)
  local c = ns.Char()
  if not c then return end
  if npc and c.target == npc then npc = nil end
  c.target = npc
  ns.ClearArrow()
  ns.Draw()
  if ns.Macro then ns.Macro.Update() end
  if ns.RefreshWindow then ns.RefreshWindow() end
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

-- The picked beast's best spot: the densest of its three, or the nearest when you're on its continent and
-- the nearest is close to as good (at least 70% of the spawns).
function ns.BestSpot(beast)
  local spots = B.Grounds(beast.npc)
  local best = spots[1]
  if not best then return nil end
  local here = ns.Here()
  if here then
    local bestD = ns.Route.Distance(here, best)
    for _, s in ipairs(spots) do
      local d = ns.Route.Distance(here, s)
      if d and s.count >= best.count * 0.7 and (not bestD or d < bestD) then best, bestD = s, d end
    end
  end
  return best
end

function ns.GoTarget()
  local b = ns.Target()
  if not b then
    Say("pick a beast in the list first.")
    return
  end
  if ns.ArrowId() then
    ns.ClearArrow()
    Say("arrow stopped.")
    return
  end
  local spot = ns.BestSpot(b)
  if not spot then
    Say(b.name .. ": no spawn points known (QuestieDB doesn't have this beast). Zones: "
      .. table.concat(B.ZoneNames(b), ", ") .. ".")
    return
  end
  ns.PointAt(spot.at, spot, b.name .. " (spot " .. spot.rank .. ")")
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

function ns.BeastTip(tip, b, place)
  local level, skill = ns.Level(), B.Skinning()
  local r, g, bl = ns.LevelColor(b.max)
  tip:AddLine(b.name, r, g, bl)
  local fam = b.family and ns.FAMILIES and ns.FAMILIES[b.family]
  tip:AddLine("Level " .. ns.LevelText(b) .. (fam and fam ~= "" and ("  " .. fam) or ""), r, g, bl)
  local zones = B.ZoneNames(b)
  if #zones > 0 then tip:AddLine(table.concat(zones, ", "), 0.7, 0.7, 0.7, true) end
  if place then tip:AddLine(ns.PlaceText(place), 0.7, 0.7, 0.7) end
  tip:AddLine(" ")
  local worth, lines = B.Worth(b, skill)
  tip:AddDoubleLine("A kill is worth about", ns.Coins(worth), 1, 0.82, 0, 1, 1, 1)
  local spot = B.Spot(b.npc)
  local kph, how = B.KillsPerHour(b, level, spot)
  local hours = ns.ListOptions and ns.ListOptions().hours or B.FARM_HOURS
  if kph > 0 then
    local hourWorth, held = B.HourWorth(lines, kph, hours)
    tip:AddDoubleLine("An hour at its best spot" .. (how.from == "yours" and "" or " (estimate)"), ns.Coins(hourWorth), 1, 0.82, 0, 1, 1, 1)
    for _, h in ipairs(held) do
      tip:AddLine(string.format("%s: about %d an hour, but your auction house buys about %d a day: %d an hour count at its price (farming %d h a day), the rest at a vendor's.",
        B.Item(h.item).name, math.floor(h.units + 0.5), math.floor(h.perDay + 0.5), math.floor(h.room + 0.5), hours), 1, 0.5, 0.25, true)
    end
    local why
    if how.from == "yours" then
      why = string.format("About %d kills an hour: your own %d timed kills of it, %d s each.", math.floor(kph + 0.5), how.kills, math.floor(how.cycle + 0.5))
    elseif how.capped then
      why = string.format("About %d kills an hour: its %d beasts there each respawn about every %d min, so that's the most.", math.floor(kph + 0.5), spot, math.floor(B.RESPAWN / 60))
    elseif how.from == "pace" then
      why = string.format("About %d kills an hour: your pace, %d s a kill at its level.", math.floor(kph + 0.5), math.floor(how.cycle + 0.5))
    else
      why = string.format("About %d kills an hour: about %d s to kill, loot and skin one, %d s walking to the next (rough until you've timed 10 kills).",
        math.floor(kph + 0.5), math.floor(how.cycle - how.walk + 0.5), math.floor(how.walk + 0.5))
    end
    tip:AddLine(why, 0.6, 0.6, 0.6, true)
  end
  tip:AddLine("Each item: chance x what one is likely worth (an auction price counts as often as postings sell).", 0.6, 0.6, 0.6, true)
  for i, l in ipairs(lines) do
    if i > 14 then break end
    local it = B.Item(l.item)
    local cr, cg, cb = ns.QualityColor(it.quality)
    if not l.counted then cr, cg, cb = 0.5, 0.5, 0.5 end
    local _, from, rate, net = B.Price(l.item)
    local tag = from == "vendor" and " (vendor)"
      or (" (AH " .. ns.Coins(net or l.each) .. ", sells " .. (rate and ns.Pct(rate) or "?") .. ")")
    local right = ns.Pct(l.chance) .. " x " .. ns.Coins(l.each) .. tag
    tip:AddDoubleLine((l.skin and "Skin: " or "") .. it.name .. (l.counted and "" or " (can't skin yet)"),
      right, cr, cg, cb, 0.85, 0.85, 0.85)
  end
  local need = B.SkinNeeded(b)
  if skill == 0 then
    tip:AddLine("You don't have Skinning: skins aren't counted (Skinning " .. need .. " skins it).", 1, 0.5, 0.25, true)
  elseif skill then
    local ok = skill >= need
    tip:AddLine("Skinning " .. need .. " needed: you have " .. skill .. ".", ok and 0.25 or 1, ok and 1 or 0.25, 0.25)
  else
    tip:AddLine("Skinning " .. need .. " needed.", 0.8, 0.8, 0.8)
  end
  local xp, xpFrom = B.XP(b, level)
  tip:AddDoubleLine("XP a kill", xp > 0 and Thousands(xp) or "none (grey)", 1, 0.82, 0, 0.6, 0.8, 1)
  if xp > 0 and kph > 0 then tip:AddDoubleLine("XP an hour", Thousands(xp * kph), 1, 0.82, 0, 0.6, 0.8, 1) end
  if xpFrom == "formula" and xp > 0 then
    tip:AddLine("Classic's XP formula: an estimate until you've killed one at this level.", 0.6, 0.6, 0.6, true)
  end
  local _, _, skinKills, lootKills, source = B.Rates(b)
  if source == "yours" then
    tip:AddLine("Chances from your own " .. Thousands(lootKills) .. " kills and " .. Thousands(skinKills) .. " skins.", 0.6, 0.6, 0.6, true)
  else
    tip:AddLine("Chances: Wowhead's Forever loot counts (" .. Thousands(lootKills) .. " kills, "
      .. Thousands(skinKills) .. " skins)" .. ((skinKills < 100 or lootKills < 100) and ": few, so rough." or "."), 0.6, 0.6, 0.6, true)
  end
  local spawns = #B.Places(b.npc)
  if spawns > 0 then
    tip:AddLine(spawns .. " spawn points.", 0.7, 0.7, 0.7)
  elseif B.Ready() then
    tip:AddLine("No spawn points known (not in QuestieDB): no map pins.", 1, 0.5, 0.25, true)
  end
  for i, s in ipairs(B.SharedWith(b.npc)) do
    if i > 3 then break end
    tip:AddLine(s.n .. " of its spawn points can be a " .. s.beast.name .. " instead.", 1, 0.5, 0.25, true)
  end
  local spot = place or (spawns > 0 and ns.BestSpot(b)) or nil
  if spot then
    tip:AddLine(" ")
    if not place then tip:AddLine("Best spot: " .. ns.PlaceText(spot) .. " (" .. spot.count .. " beasts within " .. B.RADIUS .. " yd)", 1, 1, 1, true) end
    ns.WayLines(tip, spot)
  end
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
    if not self.beast then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.spot then
      GameTooltip:AddLine("Spot " .. self.spot.rank .. ": " .. self.spot.count .. " " .. self.beast.name
        .. "s within " .. B.RADIUS .. " yd", 1, 0.82, 0, true)
      GameTooltip:AddLine("Spawn points, not live beasts: how many are up depends on respawns and other players.", 0.7, 0.7, 0.7, true)
      GameTooltip:AddLine(" ")
    end
    ns.Run("tooltip", ns.BeastTip, GameTooltip, self.beast, self.spot or self.place)
    GameTooltip:AddLine(" ")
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
      ns.Run("click", ns.PointAt, self.spot.at, self.spot, self.beast.name .. " (spot " .. self.spot.rank .. ")")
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

function ns.Draw()
  local pins = Pins()
  if not pins then return end
  pins:RemoveAllWorldMapIcons(ns)
  pins:RemoveAllMinimapIcons(ns)
  for k in pairs(used) do used[k] = 0 end
  local b = ns.Target()
  if not (b and ns.PinsOn() and B.Ready()) then return end
  local r, g, bl = ns.LevelColor(b.max)
  for _, place in ipairs(B.Places(b.npc)) do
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
  for _, spot in ipairs(B.Grounds(b.npc)) do
    for _, kind in ipairs({ "sworld", "smini" }) do
      local f = Take(kind, kind == "sworld" and SPOT_SIZE or SPOT_MINI, true)
      f.beast, f.spot, f.place = b, spot, nil
      f.tex:SetTexture(ns.SPOT_ICON)
      f.edge:SetColorTexture(0.25, 1, 0.25, 1)
      if f.label then f.label:SetText(spot.rank) end
      if kind == "sworld" then
        pins:AddWorldMapIconMap(ns, f, spot.map, spot.x / 100, spot.y / 100, showFlag)
      else
        pins:AddMinimapIconMap(ns, f, spot.map, spot.x / 100, spot.y / 100, false, spot.rank == 1)
      end
    end
  end
end

----------------------------------------------------------------------
-- The minimap button
----------------------------------------------------------------------

local function ButtonTip(tip)
  tip:AddLine("Skin to Win")
  local b = ns.Target()
  if b then
    local r, g, bl = ns.LevelColor(b.max)
    tip:AddDoubleLine("Hunting", b.name .. " (" .. ns.LevelText(b) .. ")", 0.8, 0.8, 0.8, r, g, bl)
    tip:AddDoubleLine("A kill is worth about", ns.Coins((B.Worth(b, B.Skinning()))), 0.8, 0.8, 0.8, 1, 1, 1)
  else
    tip:AddLine("No beast picked: open the list and click one.", 0.8, 0.8, 0.8, true)
  end
  local opts = ns.ListOptions and ns.ListOptions() or {}
  opts.sort = "hour"
  local rows = B.Rows(opts)
  if #rows > 0 then
    tip:AddLine(" ")
    tip:AddLine("Best an hour near your level (estimates):", 1, 0.82, 0, true)
    for i = 1, math.min(3, #rows) do
      local row = rows[i]
      tip:AddDoubleLine(row.beast.name .. " (" .. ns.LevelText(row.beast) .. ")", ns.Coins(row.hour), 1, 1, 1, 1, 1, 1)
    end
  end
  tip:AddLine(" ")
  tip:AddLine("Left-click: open or close the list", 0.4, 0.8, 1)
  tip:AddLine("Right-click: " .. (ns.PinsOn() and "hide" or "show") .. " the map pins", 0.4, 0.8, 1)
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
    if ns.Quests then ns.Quests.Start() end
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
      id = "pins", label = "Skinning target", icon = ns.ICON,
      get = function() return ns.PinsOn() end,
      set = function(on) if on ~= ns.PinsOn() then ns.TogglePins() end end,
    })
  end
  DrawWhenReady(30)
end)

-- Level and Skinning change what's worth it; new prices too.
local function Changed()
  B.ResetPrices()
  ns.Draw()
  if ns.RefreshWindow then ns.RefreshWindow() end
end
ns.On("PLAYER_LEVEL_UP", function() ns.Later("changed", 1, Changed) end)
ns.On("SKILL_LINES_CHANGED", function() ns.Later("changed", 2, Changed) end)
ns.On("AUCTION_HOUSE_CLOSED", function() ns.Later("changed", 1, Changed) end)

-- Your own record changed (Record.lua): the open list shows it a moment later.
function ns.Changed()
  ns.Later("record", 2, function() if ns.RefreshWindow then ns.RefreshWindow() end end)
end
