-- Skin to Win: every skinnable beast within your level range, ranked by what a kill is worth
-- (skins and everything else it drops, no world BoEs) and the XP it gives; the one you pick goes on the
-- map. This file: small helpers, the saved data, events.
--
-- SkinToWinDB.chars["First-Surname"]   target (the beast picked), pins, flightPaths, prefs
-- SkinToWinDB.kills[npc]               what you saw yourself: kills, loot, skins, XP (Record.lua)
-- SkinToWinDB.ui                       open, pos (the window), minimap (the button's place)
-- SkinToWinDB.errors                   the addon's last 30 errors

local ADDON, ns = ...

ns.VERSION = "0.1.2"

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
