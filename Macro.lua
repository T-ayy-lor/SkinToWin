-- The "Skin Target" macro: a skull on your target and your pet at it, nothing else (2026-12-04, the user, after
-- the macro kept targeting the wrong beast or nothing: "i just want my pet to go attack and it be marked").
-- It never targets anything itself (the /cleartarget and /targetexact lines are gone) and doesn't start your
-- own attack; it's the same whatever beast you hunt. /tm 8 sets the skull (only /tm !8 toggles); only a
-- macro can set raid markers, the game refuses an addon's own call. Made only when you ask for it (the
-- window's macro button, or /skin macro); a "Skin Target" macro you already have is rewritten to this once
-- macros have loaded, out of combat, so its place on your bar stays. No other macro, no key binds.

local _, ns = ...

local Try = ns.Try
local M = {}
ns.Macro = M

M.NAME = "Skin Target"

local function MacroIcon()
  local id = GetFileIDFromPath and Try(GetFileIDFromPath, ns.ICON)
  return (type(id) == "number" and id > 0) and id or 134400
end

M.BODY = "/tm [@target,harm,nodead] 8\n/petattack [@target,harm,nodead]"

function M.Body()
  return M.BODY
end

local macrosLoaded = false

local function Write(body)
  if not body or (InCombatLockdown and InCombatLockdown()) then return false end
  if not (GetMacroIndexByName and CreateMacro and EditMacro) then return false end
  if not macrosLoaded then
    local account, perChar = Try(GetNumMacros)
    if (account or 0) + (perChar or 0) == 0 then return false end
    macrosLoaded = true
  end
  local index = Try(GetMacroIndexByName, M.NAME) or 0
  if index == 0 then
    local ok = pcall(CreateMacro, M.NAME, MacroIcon(), body, true)
    index = ok and (Try(GetMacroIndexByName, M.NAME) or 0) or 0
    return index > 0
  end
  local _, _, old = Try(GetMacroInfo, index)
  if old ~= body then pcall(EditMacro, index, M.NAME, nil, body) end
  return true
end

-- Brings a "Skin Target" macro you already have up to date (never makes one).
function M.Update()
  if (Try(GetMacroIndexByName, M.NAME) or 0) > 0 then Write(M.Body()) end
end

function M.Pickup()
  if InCombatLockdown and InCombatLockdown() then
    ns.Print("can't make macros in combat.")
    return false
  end
  if not Write(M.Body()) then
    ns.Print("couldn't make the \"Skin Target\" macro (macros still loading, or this character's macros are full). Try again in a moment.")
    return false
  end
  local index = Try(GetMacroIndexByName, M.NAME) or 0
  if index > 0 and PickupMacro then Try(PickupMacro, index) end
  ns.Print("\"Skin Target\" is on your cursor: drop it on an action bar (it's in your character macros too). Target an enemy and press it: skull on it, your pet at it.")
  return true
end

ns.On("PLAYER_REGEN_ENABLED", function() M.Update() end)
ns.On("UPDATE_MACROS", function()
  macrosLoaded = true
  if not (InCombatLockdown and InCombatLockdown()) then M.Update() end
end)
