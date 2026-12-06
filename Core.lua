-- Skin to Win: every skinning area in the game, at every level, by how many of each skin it gives an hour
-- (skins and everything else it drops, no world BoEs) and the XP it gives; the one you pick goes on the
-- map. This file: small helpers, the saved data, events.
--
-- SkinToWinDB.chars["First-Surname"]   target (the beast picked), pins, flightPaths, prefs
-- SkinToWinDB.kills[npc]               what you saw yourself: kills, loot, skins, XP (Record.lua)
-- SkinToWinDB.ui                       open, pos (the window), minimap (the button's place)
-- SkinToWinDB.errors                   the addon's last 30 errors

local ADDON, ns = ...

ns.VERSION = "0.3.0"

local unpackSafe = unpack or table.unpack

-- True for a value addons are allowed to read (the game hides some values during combat).
function ns.Plain(v)
  return v ~= nil and not (issecretvalue and issecretvalue(v))
end

-- Calls a game function safely. Returns nothing if it's missing or errors.
function ns.Try(f, ...)
  if type(f) ~= "function" then return nil end
  local function pack(...) return select("#", ...), { ... } end
  local n, r = pack(pcall(f, ...))
  if not r[1] then return nil end
  if issecretvalue then
    for i = 2, n do
      if r[i] ~= nil and issecretvalue(r[i]) then r[i] = nil end
    end
  end
  return unpackSafe(r, 2, n)
end

function ns.Print(text)
  if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffe6b85cSkin to Win:|r " .. text) end
end

-- "1g 20s", "4s 50c", "35c"
function ns.Money(copper)
  if type(copper) ~= "number" then return "?" end
  copper = math.floor(copper + 0.5)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. "g" end
  if s > 0 then parts[#parts + 1] = s .. "s" end
  if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
  return table.concat(parts, " ")
end

----------------------------------------------------------------------
-- Forever's own interface art, named here and drawn by the game (nothing copied): atlas element names,
-- the same pieces Bag Ledger uses. Each falls back to a plain color when the client lacks it.
----------------------------------------------------------------------

ns.ART = {
  stone = "bank-frame-background",           -- the bank's stone, tiled behind a window
  inset = "common-insideframe",              -- the bronze frame round a sheet
  head = "ui-stables-subheader-bg",          -- the band behind headings
  row = "common-button-list-small",
  rowOn = "common-button-list-small-selected",
  slot = "bank-frame-item-slotframe-c60",    -- round an icon
  tab = "common-internaltab",
  tabHover = "common-internaltab-hover",     -- drawn over the tab
  tabOn = "common-internaltab-selected",     -- drawn over the tab
  divider = "bank-divider-c60",
  barBack = "common-stat-bar-heavy-BG",
  barWhite = "common-stat-bar-white",
  barGreen = "common-stat-bar-green",
  sort = "auctionhouse-ui-sortarrow",
}

function ns.AtlasInfo(atlas)
  if not (C_Texture and C_Texture.GetAtlasInfo) then return nil end
  local info = ns.Try(C_Texture.GetAtlasInfo, atlas)
  return type(info) == "table" and info or nil
end

-- The atlas on a texture; `slice` keeps that many pixels of the art's edges unstretched at any size (one
-- number, or { left, top, right, bottom }). An atlas the client doesn't have draws nothing, so it's checked
-- first and the color goes in its place.
function ns.Art(tex, atlas, slice, r, g, b, a)
  local known = ns.AtlasInfo(atlas) ~= nil or not (C_Texture and C_Texture.GetAtlasInfo)
  if known and pcall(tex.SetAtlas, tex, atlas) then
    if slice and tex.SetTextureSliceMargins then
      if type(slice) == "table" then
        pcall(tex.SetTextureSliceMargins, tex, slice[1], slice[2], slice[3], slice[4])
      else
        pcall(tex.SetTextureSliceMargins, tex, slice, slice, slice, slice)
      end
      -- some of the game's art is marked to repeat its middle instead of stretching it: always stretch
      if tex.SetTextureSliceMode then pcall(tex.SetTextureSliceMode, tex, 0) end
    end
    return true
  end
  if r then tex:SetColorTexture(r, g, b, a) end
  return false
end

-- An end-capped bar from an atlas, drawn over `region` as three pieces with the art's own coordinates:
-- left end, stretched middle, right end (`cap` = how many of the art's pixels an end takes; `height` =
-- how tall it's drawn, so the ends keep their shape). The game's own slicing isn't used for it: the bar
-- art (common-stat-bar-heavy-BG) is marked in the game's data to REPEAT its middle, and drew side by
-- side and cut off instead of stretched (seen in game in Bag Ledger, 2026-12-01).
function ns.Capped(owner, layer, region, atlas, cap, height, r, g, b, a)
  local info = ns.AtlasInfo(atlas)
  if not (info and info.file and (info.width or 0) > cap * 2 and (info.height or 0) > 0) then
    local flat = owner:CreateTexture(nil, layer)
    flat:SetAllPoints(region)
    flat:SetColorTexture(r, g, b, a)
    return false
  end
  local l, rt, t, bt = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
  local u = (rt - l) * cap / info.width
  local w = cap * height / info.height
  local left, mid, right = owner:CreateTexture(nil, layer), owner:CreateTexture(nil, layer), owner:CreateTexture(nil, layer)
  left:SetTexture(info.file)
  left:SetTexCoord(l, l + u, t, bt)
  left:SetPoint("TOPLEFT", region, "TOPLEFT")
  left:SetPoint("BOTTOMLEFT", region, "BOTTOMLEFT")
  left:SetWidth(w)
  right:SetTexture(info.file)
  right:SetTexCoord(rt - u, rt, t, bt)
  right:SetPoint("TOPRIGHT", region, "TOPRIGHT")
  right:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT")
  right:SetWidth(w)
  mid:SetTexture(info.file)
  mid:SetTexCoord(l + u, rt - u, t, bt)
  mid:SetPoint("TOPLEFT", left, "TOPRIGHT")
  mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
  return { left = left, mid = mid, right = right }
end

-- The atlas laid side by side over a `w` x `h` area whose top left is `left, top` on the frame (stone
-- looks wrong stretched); the last tile of a row or column is cut to fit. Call again when the size changes.
function ns.Tile(frame, atlas, left, top, w, h)
  if type(rawget(frame, "tiles")) ~= "table" then frame.tiles = {} end
  local tiles, used = frame.tiles, 0
  local function Next()
    used = used + 1
    local t = tiles[used]
    if not t then
      t = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
      tiles[used] = t
    end
    t:ClearAllPoints()
    t:Show()
    return t
  end
  local info = ns.AtlasInfo(atlas)
  if not (info and info.file and (info.width or 0) > 0 and (info.height or 0) > 0) then
    local flat = Next()
    flat:SetPoint("TOPLEFT", left, -top)
    flat:SetSize(w, h)
    flat:SetColorTexture(0.07, 0.06, 0.05, 1)
  else
    local l, r, t0, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    local y = 0
    while y < h - 0.5 do
      local th = math.min(info.height, h - y)
      local x = 0
      while x < w - 0.5 do
        local tw = math.min(info.width, w - x)
        local t = Next()
        t:SetPoint("TOPLEFT", left + x, -(top + y))
        t:SetSize(tw, th)
        t:SetTexture(info.file)
        t:SetTexCoord(l, l + (r - l) * tw / info.width, t0, t0 + (b - t0) * th / info.height)
        x = x + info.width
      end
      y = y + info.height
    end
  end
  for i = used + 1, #tiles do tiles[i]:Hide() end
end

-- A window's stone, kept filling it as it's resized.
function ns.Stone(frame)
  local function Lay()
    ns.Tile(frame, ns.ART.stone, 3, 22, (frame:GetWidth() or 300) - 6, (frame:GetHeight() or 300) - 25)
  end
  Lay()
  frame:HookScript("OnSizeChanged", function() ns.Run("stone", Lay) end)
end

-- A sheet: a dark ground with Forever's bronze frame drawn over its edge (above what's put in it).
-- The caller places it.
function ns.Sheet(parent)
  local sheet = CreateFrame("Frame", nil, parent)
  local dark = sheet:CreateTexture(nil, "BACKGROUND", nil, -6)
  dark:SetPoint("TOPLEFT", 3, -3)
  dark:SetPoint("BOTTOMRIGHT", -3, 3)
  dark:SetColorTexture(0.03, 0.025, 0.02, 0.72)
  local edge = CreateFrame("Frame", nil, sheet)
  edge:SetAllPoints()
  if edge.SetFrameLevel and sheet.GetFrameLevel then edge:SetFrameLevel((sheet:GetFrameLevel() or 1) + 40) end
  local border = edge:CreateTexture(nil, "OVERLAY")
  border:SetAllPoints()
  ns.Art(border, ns.ART.inset, 26)
  return sheet
end

-- A heading band: a texture the caller places.
function ns.Band(parent, layer)
  local band = parent:CreateTexture(nil, layer or "BACKGROUND")
  ns.Art(band, ns.ART.head, nil, 0.16, 0.12, 0.08, 0.9)
  return band
end

-- An icon in Forever's slot frame.
function ns.SlotIcon(parent, size)
  local icon = parent:CreateTexture(nil, "ARTWORK")
  icon:SetSize(size, size)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local slot = parent:CreateTexture(nil, "OVERLAY")
  slot:SetPoint("TOPLEFT", icon, "TOPLEFT", -2, 2)
  slot:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 2, -2)
  ns.Art(slot, ns.ART.slot)
  icon.slot = slot
  return icon
end

----------------------------------------------------------------------
-- Character keys. WoW Forever has no realms: characters have a first name and a surname, which
-- the name functions hand back where retail puts the realm. Saved as "First-Surname".
----------------------------------------------------------------------

function ns.Key(name, surname)
  if not ns.Plain(name) or type(name) ~= "string" or name == "" then return nil end
  if not ns.Plain(surname) or type(surname) ~= "string" then surname = nil end
  local first, joined = name:match("^(%S+)[%s%-]+(.+)$")
  if first then
    name = first
    if not surname or surname == "" then surname = joined end
  end
  if not surname or surname == "" then return name end
  return name .. "-" .. surname
end

function ns.PlayerKey()
  if not ns.playerKey then
    local name, surname = ns.Try(UnitFullName, "player")
    if not name then name, surname = ns.Try(UnitName, "player") end
    ns.playerKey = ns.Key(name, surname)
  end
  return ns.playerKey
end

----------------------------------------------------------------------
-- Saved data
----------------------------------------------------------------------

function ns.InitDB()
  local db = SkinToWinDB
  if type(db) ~= "table" then db = {} end
  db.addonVersion = ns.VERSION
  db.chars = type(db.chars) == "table" and db.chars or {}
  db.errors = type(db.errors) == "table" and db.errors or {}
  db.ui = type(db.ui) == "table" and db.ui or {}
  db.kills = type(db.kills) == "table" and db.kills or {}
  SkinToWinDB = db
  ns.db = db
end

-- This character's table. Nil until the name is known.
function ns.Char()
  if not ns.db then return nil end
  local key = ns.PlayerKey()
  if not key then return nil end
  local c = ns.db.chars[key]
  if not c then
    c = {}
    ns.db.chars[key] = c
  end
  return c
end

-- Keeps the last 30 errors in the saved data and passes each to the game's error handler.
function ns.Error(where, err)
  if ns.db then
    local list = ns.db.errors
    list[#list + 1] = { at = time(), where = tostring(where), err = tostring(err), version = ns.VERSION }
    while #list > 30 do table.remove(list, 1) end
  end
  local handler = geterrorhandler and geterrorhandler()
  if handler then pcall(handler, "Skin to Win (" .. tostring(where) .. "): " .. tostring(err)) end
end

function ns.Run(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then ns.Error(where, err) end
  return ok
end

----------------------------------------------------------------------
-- Events: ns.On("EVENT", function(event, ...) end). Events this client doesn't have are skipped.
----------------------------------------------------------------------

local frame = CreateFrame("Frame")
local handlers = {}

function ns.On(event, fn)
  local list = handlers[event]
  if not list then
    list = {}
    handlers[event] = list
    pcall(frame.RegisterEvent, frame, event)
  end
  list[#list + 1] = fn
end

frame:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do ns.Run(event, list[i], event, ...) end
end)

-- Events come in bursts: each key runs once, a moment after the first call.
local pending = {}

function ns.Later(key, delay, fn)
  if pending[key] then
    pending[key] = fn
    return
  end
  pending[key] = fn
  C_Timer.After(delay, function()
    local f = pending[key]
    pending[key] = nil
    if f then ns.Run(key, f) end
  end)
end

----------------------------------------------------------------------
-- Where you are: { map = uiMapID, x = 0..100, y = 0..100 }, or nil (inside an instance).
----------------------------------------------------------------------

function ns.Here()
  local map = C_Map and C_Map.GetBestMapForUnit and ns.Try(C_Map.GetBestMapForUnit, "player")
  if not map then return nil end
  local pos = ns.Try(C_Map.GetPlayerMapPosition, map, "player")
  if not (pos and pos.GetXY) then return nil end
  local x, y = pos:GetXY()
  if not (ns.Plain(x) and ns.Plain(y)) or not (x and y) or (x <= 0 and y <= 0) then return nil end
  return { map = map, x = math.floor(x * 10000 + 0.5) / 100, y = math.floor(y * 10000 + 0.5) / 100 }
end

ns.On("ADDON_LOADED", function(_, name)
  if name == ADDON then ns.InitDB() end
end)
