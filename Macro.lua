-- The "Skin Target" macro. A live enemy you've already targeted stays your target; otherwise (no target, a corpse,
-- a friend) it targets the beast you picked by name. /targetexact takes corpses too, so a corpse target is kept
-- rather than cleared: targeting by name with a same-named unit targeted steps on to the next one, past it. (No
-- /targetenemy fallback: 0.1.2's grabbed any enemy, the user: "the macro seems to target things that arent the
-- targeted beast".) Then a skull over the target, your pet
-- at it, and your own attack (M.AttackLine). /tm 8 sets the skull (only /tm !8 toggles); only a macro can set raid markers, the game refuses an addon's
-- own call. Made only when you ask for it (the window's Target macro button, or /skin macro),
-- then kept on the beast you pick, out of combat. No other macro, no key binds.
-- (No arrow to the targeted beast: the game gives addons no position for an NPC.)

local _, ns = ...

local Try = ns.Try
local M = {}
ns.Macro = M

M.NAME = "Skin Target"

local function MacroIcon()
  local id = GetFileIDFromPath and Try(GetFileIDFromPath, ns.ICON)
  return (type(id) == "number" and id > 0) and id or 134400
end

-- Your own attack: a hunter's Auto Shot ("!" so a second press never turns it off; the macro casts no shot, so
-- Forever's "shot needs a second press after Auto Shot" trap doesn't apply), else melee (/startattack).
function M.AttackLine()
  local _, class = Try(UnitClass, "player")
  if class == "HUNTER" then
    local name = C_Spell and C_Spell.GetSpellName and Try(C_Spell.GetSpellName, 75)
    return "/cast [@target,harm,nodead] !" .. (type(name) == "string" and name or "Auto Shot")
  end
  return "/startattack [@target,harm,nodead]"
end

function M.Body()
  local b = ns.Target and ns.Target()
  if not b then return nil end
  return "/cleartarget [help]\n/targetexact [noexists][dead] " .. b.name
    .. "\n/tm [@target,harm,nodead] 8\n/petattack [@target,harm,nodead]\n" .. M.AttackLine()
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

-- Keeps a macro you have on the beast you picked (never makes one).
function M.Update()
  if (Try(GetMacroIndexByName, M.NAME) or 0) > 0 then Write(M.Body()) end
end

function M.Pickup()
  if InCombatLockdown and InCombatLockdown() then
    ns.Print("can't make macros in combat.")
    return false
  end
  local body = M.Body()
  if not body then
    ns.Print("pick a beast in the list first: the macro targets the one you picked.")
    return false
  end
  if not Write(body) then
    ns.Print("couldn't make the \"Skin Target\" macro (macros still loading, or this character's macros are full). Try again in a moment.")
    return false
  end
  local index = Try(GetMacroIndexByName, M.NAME) or 0
  if index > 0 and PickupMacro then Try(PickupMacro, index) end
  ns.Print("\"Skin Target\" is on your cursor: drop it on an action bar. It's in your character macros (/macro) too, and follows the beast you pick.")
  return true
end

ns.On("PLAYER_REGEN_ENABLED", function() M.Update() end)
ns.On("UPDATE_MACROS", function() macrosLoaded = true end)
