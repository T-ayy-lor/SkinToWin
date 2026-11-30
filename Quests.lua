-- Quests tied to the beasts: ones that ask you to kill a beast, or to bring something it drops. Read from
-- QuestieDB in game (never copied), a few hundred quests a frame the first time they're needed. Nothing here
-- touches windows.
--
--   Q.Ready()           -> true once every quest has been read
--   Q.Start()           -> starts reading them (once)
--   Q.ForBeast(npc)     -> { { quest, how = "kill" | "loot", item, status }, ... } you can still do, best first
--   Q.Get(id)           -> { id, name, level, req, starts = { npcs, objects, items }, ends = { npcs, objects },
--                            pre, preAll, races, classes, text, exclusive }
--   Q.Status(q)         -> "done", "ready" (in your log, complete), "log", "open" (can pick it up now),
--                          "later" (a level or another quest first), or "no" (not for your race, class or faction)
--   Q.Steps(q)          -> the way to do it: { { kind, quest, text, place, who, done }, ... }
--                          kinds: "level", "pickup", "do", "turnin"; prerequisite quests first

local _, ns = ...

local Try = ns.Try
local Q = {}
ns.Quests = Q

Q.PER_STEP = 150      -- quests read a frame while indexing
Q.MAX_CHAIN = 8       -- prerequisite quests written out at most
Q.MAX_DROPPERS = 30   -- an item more kinds of mob than this drop is a world drop, not this beast's (potions, cloth)

local function Lib()
  local lib = _G.LibQuestieDB
  if type(lib) == "table" and type(lib.Quest) == "table" and type(lib.Quest.Get) == "function" then return lib end
  return nil
end

----------------------------------------------------------------------
-- The index: beast -> quests
----------------------------------------------------------------------

local byBeast = {}      -- npc -> { { id, how, item } }
local ready, started = false, false

local function Add(npc, id, how, item)
  if not ns.Beasts.Get(npc) then return end
  local list = byBeast[npc]
  if not list then list = {} byBeast[npc] = list end
  for _, e in ipairs(list) do if e.id == id then return end end
  list[#list + 1] = { id = id, how = how, item = item }
end

local dropsOf = {}
local function Droppers(lib, item)
  local d = dropsOf[item]
  if d == nil then
    d = Try(lib.Item.Get, item, "npcDrops")
    d = type(d) == "table" and d or false
    dropsOf[item] = d
  end
  return d or nil
end

local function IndexQuest(lib, id)
  -- Craftsman's Writs are crafting orders: what they ask for is made, not hunted.
  local name = Try(lib.Quest.Get, id, "name")
  if type(name) == "string" and name:find("^Craftsman's Writ") then return end
  local obj = Try(lib.Quest.Get, id, "objectives")
  if type(obj) ~= "table" then return end
  local source = Try(lib.Quest.Get, id, "sourceItemId")
  for _, row in ipairs(type(obj[1]) == "table" and obj[1] or {}) do
    local npc = type(row) == "table" and tonumber(row[1])
    if npc then Add(npc, id, "kill") end
  end
  for _, row in ipairs(type(obj[5]) == "table" and obj[5] or {}) do
    if type(row) == "table" then
      if tonumber(row[2]) then Add(tonumber(row[2]), id, "kill") end
      for _, npc in ipairs(type(row[1]) == "table" and row[1] or {}) do Add(npc, id, "kill") end
    end
  end
  for _, row in ipairs(type(obj[3]) == "table" and obj[3] or {}) do
    local item = type(row) == "table" and tonumber(row[1])
    if item and item ~= source and lib.Item and lib.Item.Get then
      local who = Droppers(lib, item) or {}
      if #who <= Q.MAX_DROPPERS then
        for _, npc in ipairs(who) do Add(npc, id, "loot", item) end
      end
    end
  end
end

-- Reads every quest, Q.PER_STEP a frame (all at once when there's no timer, as in tests).
function Q.Start()
  if started then return end
  local lib = Lib()
  if not (lib and lib.Quest.GetAllIds) then return end
  local ids = Try(lib.Quest.GetAllIds) or {}
  if #ids == 0 then return end -- not loaded yet: the next call tries again
  started = true
  Q.total, Q.done, Q.failed = #ids, 0, 0
  local i = 1
  local function Step()
    local stop = math.min(#ids, i + Q.PER_STEP - 1)
    for j = i, stop do
      -- one quest QuestieDB stores oddly is skipped, never the rest
      local ok, err = pcall(IndexQuest, lib, ids[j])
      if not ok then
        Q.failed = Q.failed + 1
        if Q.failed <= 3 then ns.Error("quest " .. tostring(ids[j]), err) end
      end
    end
    i = stop + 1
    Q.done = math.min(#ids, stop)
    if i > #ids then
      ready = true
      dropsOf = {}
      if ns.RefreshWindow then ns.RefreshWindow() end
      return true
    end
  end
  if C_Timer and C_Timer.After and not Q.syncForTests then
    local function Tick()
      ns.Run("quest index", Step)
      if not ready then C_Timer.After(0, Tick) end
    end
    C_Timer.After(0, Tick)
  else
    while not Step() do end
  end
end

function Q.Ready() return ready end

----------------------------------------------------------------------
-- One quest
----------------------------------------------------------------------

local cache = {}

local function Field(lib, id, key)
  local v = Try(lib.Quest.Get, id, key)
  return v
end

local function List(v)
  return type(v) == "table" and #v > 0 and v or nil
end

function Q.Get(id)
  local q = cache[id]
  if q ~= nil then return q or nil end
  local lib = Lib()
  if not lib then return nil end
  local name = Field(lib, id, "name")
  if type(name) ~= "string" then cache[id] = false return nil end
  local starts = Field(lib, id, "startedBy")
  local ends = Field(lib, id, "finishedBy")
  local text = Field(lib, id, "objectivesText")
  if type(text) == "table" then text = table.concat(text, " ") end
  local obj = Field(lib, id, "objectives")
  local kills = {}
  for _, row in ipairs(type(obj) == "table" and type(obj[1]) == "table" and obj[1] or {}) do
    if type(row) == "table" and tonumber(row[1]) then kills[#kills + 1] = tonumber(row[1]) end
  end
  local any = false
  for i = 1, 6 do if type(obj) == "table" and type(obj[i]) == "table" and #obj[i] > 0 then any = true end end
  if type(Field(lib, id, "triggerEnd")) == "table" then any = true end
  q = {
    kills = kills, talkOnly = not any,
    id = id, name = name,
    level = tonumber(Field(lib, id, "questLevel")) or 0,
    req = tonumber(Field(lib, id, "requiredLevel")) or 0,
    starts = type(starts) == "table" and { npcs = List(starts[1]), objects = List(starts[2]), items = List(starts[3]) } or {},
    ends = type(ends) == "table" and { npcs = List(ends[1]), objects = List(ends[2]) } or {},
    pre = List(Field(lib, id, "preQuestSingle")),
    preAll = List(Field(lib, id, "preQuestGroup")),
    races = tonumber(Field(lib, id, "requiredRaces")) or 0,
    classes = tonumber(Field(lib, id, "requiredClasses")) or 0,
    exclusive = List(Field(lib, id, "exclusiveTo")),
    text = type(text) == "string" and text ~= "" and text or nil,
  }
  cache[id] = q
  return q
end

----------------------------------------------------------------------
-- Where you stand with a quest
----------------------------------------------------------------------

function Q.TurnedIn(id)
  if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
    return Try(C_QuestLog.IsQuestFlaggedCompleted, id) == true
  end
  return Try(IsQuestFlaggedCompleted, id) == true
end

function Q.InLog(id)
  if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
    local i = Try(C_QuestLog.GetLogIndexForQuestID, id)
    return type(i) == "number" and i > 0
  end
  return false
end

function Q.Complete(id)
  if C_QuestLog and C_QuestLog.IsComplete then return Try(C_QuestLog.IsComplete, id) == true end
  return false
end

local function Band(a, b)
  if bit and bit.band then return bit.band(a, b) end
  local r, m = 0, 1
  while a > 0 and b > 0 do
    if a % 2 == 1 and b % 2 == 1 then r = r + m end
    a, b, m = math.floor(a / 2), math.floor(b / 2), m * 2
  end
  return r
end

local function Faction()
  local f = Try(UnitFactionGroup, "player")
  return (f == "Alliance" or f == "Horde") and f or nil
end

local function Questie(name)
  local loader = _G.QuestieLoader
  local modules = type(loader) == "table" and rawget(loader, "_modules")
  return type(modules) == "table" and rawget(modules, name) or nil
end

-- Your race, class and faction may take it.
function Q.Mine(q)
  if q.races and q.races > 0 then
    local player = Questie("QuestiePlayer")
    local ok, yes = false, nil
    if player and player.HasRequiredRace then ok, yes = pcall(player.HasRequiredRace, q.races) end
    if ok then
      if not yes then return false end
    else
      local lib = Lib()
      local masks = lib and lib.Enum and lib.Enum.factionRaceMasks
      local mask = masks and Faction() and masks[Faction()]
      if mask and Band(q.races, mask) == 0 then return false end
    end
  end
  if q.classes and q.classes > 0 then
    local _, _, classID = Try(UnitClass, "player")
    if classID and Band(q.classes, 2 ^ (classID - 1)) == 0 then return false end
  end
  -- A quest only givers of the other faction start isn't yours either.
  local npcs = q.starts.npcs
  if npcs and Faction() then
    local lib = Lib()
    local any = false
    for _, npc in ipairs(npcs) do
      local side = lib and Try(lib.Npc.Get, npc, "friendlyToFaction")
      if side == nil or (type(side) == "string" and side:find(Faction():sub(1, 1), 1, true)) then any = true break end
    end
    if not any then return false end
  end
  return true
end

local function PreDone(q)
  for _, id in ipairs(q.preAll or {}) do if not Q.TurnedIn(id) then return false end end
  if q.pre then
    local any = false
    for _, id in ipairs(q.pre) do if Q.TurnedIn(id) then any = true break end end
    if not any then return false end
  end
  return true
end

function Q.Status(q)
  if Q.TurnedIn(q.id) then return "done" end
  if Q.InLog(q.id) then return Q.Complete(q.id) and "ready" or "log" end
  if not Q.Mine(q) then return "no" end
  for _, id in ipairs(q.exclusive or {}) do
    if Q.TurnedIn(id) or Q.InLog(id) then return "no" end
  end
  local level = tonumber((Try(UnitLevel, "player"))) or 1
  if level < q.req or not PreDone(q) then return "later" end
  return "open"
end

local ORDER = { ready = 1, log = 2, open = 3, later = 4 }

function Q.ForBeast(npc)
  local out = {}
  for _, e in ipairs(byBeast[npc] or {}) do
    local q = Q.Get(e.id)
    if q then
      local status = Q.Status(q)
      if ORDER[status] then out[#out + 1] = { quest = q, how = e.how, item = e.item, status = status } end
    end
  end
  table.sort(out, function(a, b)
    if ORDER[a.status] ~= ORDER[b.status] then return ORDER[a.status] < ORDER[b.status] end
    if a.quest.level ~= b.quest.level then return a.quest.level < b.quest.level end
    return a.quest.id < b.quest.id
  end)
  return out
end

-- "open" or "log" quests make a bright !, "later" ones a grey one; nil: none.
function Q.Mark(npc)
  if not ready then return nil end
  local best
  for _, e in ipairs(Q.ForBeast(npc)) do
    if e.status ~= "later" then return "now" end
    best = "later"
  end
  return best
end

----------------------------------------------------------------------
-- Who and where: the nearest spawn of an NPC or object
----------------------------------------------------------------------

local function Spawns(kind, id)
  local lib = Lib()
  local t = lib and lib[kind] and Try(lib[kind].Get, id, "spawns")
  local out = {}
  for area, pts in pairs(type(t) == "table" and t or {}) do
    local map = ns.Beasts.MapOfArea(area)
    if map and type(pts) == "table" then
      for _, pt in ipairs(pts) do
        if type(pt) == "table" and type(pt[1]) == "number" and type(pt[2]) == "number" and pt[1] > 0 and pt[2] > 0 then
          out[#out + 1] = { map = map, x = pt[1], y = pt[2] }
        end
      end
    end
  end
  return out
end

local function Nearest(points)
  local here = ns.Here()
  local best, bestD = points[1], nil
  if here then
    for _, p in ipairs(points) do
      local d = ns.Route.Distance(here, p)
      if d and (not bestD or d < bestD) then best, bestD = p, d end
    end
  end
  return best
end

local function NameOf(kind, id)
  local lib = Lib()
  local n = lib and lib[kind] and Try(lib[kind].Get, id, "name")
  return type(n) == "string" and n or nil
end

-- The friendliest, nearest one of some NPCs or objects: name, place.
local function Who(npcs, objects)
  local f = Faction()
  local lib = Lib()
  for _, npc in ipairs(npcs or {}) do
    local side = lib and Try(lib.Npc.Get, npc, "friendlyToFaction")
    if side == nil or not f or (type(side) == "string" and side:find(f:sub(1, 1), 1, true)) then
      return NameOf("Npc", npc) or ("NPC " .. npc), Nearest(Spawns("Npc", npc)), npc
    end
  end
  for _, obj in ipairs(objects or {}) do
    return NameOf("Object", obj) or "an object", Nearest(Spawns("Object", obj))
  end
  if npcs and npcs[1] then return NameOf("Npc", npcs[1]), Nearest(Spawns("Npc", npcs[1])), npcs[1] end
  return nil
end
Q.Who = Who

----------------------------------------------------------------------
-- The steps
----------------------------------------------------------------------

local function Wanted(q, out, seen, depth)
  if seen[q.id] or depth > 10 then return end
  seen[q.id] = true
  for _, id in ipairs(q.preAll or {}) do
    local p = Q.Get(id)
    if p and not Q.TurnedIn(id) then Wanted(p, out, seen, depth + 1) end
  end
  if q.pre then
    local any = false
    for _, id in ipairs(q.pre) do if Q.TurnedIn(id) then any = true break end end
    if not any then
      for _, id in ipairs(q.pre) do
        local p = Q.Get(id)
        if p and Q.Mine(p) then Wanted(p, out, seen, depth + 1) break end
      end
    end
  end
  out[#out + 1] = q
end

local function ItemName(item)
  local lib = Lib()
  local n = lib and lib.Item and Try(lib.Item.Get, item, "name")
  if type(n) == "string" then return n end
  local it = ns.Beasts.Item(item)
  return it and it.name or ("item " .. item)
end
Q.ItemName = ItemName

local function QuestSteps(q, beastNpc, out)
  local id = q.id
  local function InOrDone() return Q.InLog(id) or Q.TurnedIn(id) end
  -- Picking it up
  local who, place, npc = Who(q.starts.npcs, q.starts.objects)
  if who then
    out[#out + 1] = { kind = "pickup", quest = id, who = who, place = place, npc = npc,
      text = "Pick up |cffffd100" .. q.name .. "|r from " .. who, done = InOrDone }
  elseif q.starts.items then
    local item = q.starts.items[1]
    local lib = Lib()
    local drops = lib and Droppers(lib, item) or {}
    local dropper = drops[1] and (NameOf("Npc", drops[1]) or ("NPC " .. drops[1]))
    out[#out + 1] = { kind = "pickup", quest = id, place = drops[1] and Nearest(Spawns("Npc", drops[1])) or nil,
      text = "Loot |cffffffff" .. ItemName(item) .. "|r" .. (dropper and (" from " .. dropper) or "")
        .. " and use it: it starts |cffffd100" .. q.name .. "|r", done = InOrDone }
  else
    out[#out + 1] = { kind = "pickup", quest = id, text = "Pick up |cffffd100" .. q.name .. "|r (QuestieDB doesn't say where)", done = InOrDone }
  end
  -- Doing it
  -- where: the beast's best spot, else (a quest earlier in the chain) the first beast it asks you to kill
  local doPlace
  local target = beastNpc or q.kills[1]
  local b = target and ns.Beasts.Get(target)
  if b and ns.BestSpot then doPlace = ns.BestSpot(b) end
  if not doPlace and target then doPlace = Nearest(Spawns("Npc", target)) end
  if not q.talkOnly then
    out[#out + 1] = { kind = "do", quest = id, place = doPlace, beast = target,
      text = q.text or ("Do " .. q.name),
      done = function() return Q.TurnedIn(id) or (Q.InLog(id) and Q.Complete(id)) end }
  end
  -- Handing it in
  local endWho, endPlace, endNpc = Who(q.ends.npcs, q.ends.objects)
  out[#out + 1] = { kind = "turnin", quest = id, who = endWho, place = endPlace, npc = endNpc,
    text = "Hand in |cffffd100" .. q.name .. "|r" .. (endWho and (" to " .. endWho) or ""),
    done = function() return Q.TurnedIn(id) end }
end

-- The way to do quest q for beast npc: the prerequisite quests you haven't done (first), reaching the
-- level, then picking it up, doing it and handing it in.
function Q.Steps(q, beastNpc)
  local chain = {}
  Wanted(q, chain, {}, 0)
  local steps = {}
  local level = tonumber((Try(UnitLevel, "player"))) or 1
  local first = math.max(1, #chain - Q.MAX_CHAIN)
  if first > 1 then
    steps[#steps + 1] = { kind = "note", text = (first - 1) .. " earlier quests in the chain first (Questie shows them)", done = function() return false end }
  end
  local need = 0
  for i = first, #chain do need = math.max(need, chain[i].req or 0) end
  if level < need then
    steps[#steps + 1] = { kind = "level", text = "Reach level " .. need,
      done = function() return (tonumber((Try(UnitLevel, "player"))) or 1) >= need end }
  end
  for i = first, #chain do
    QuestSteps(chain[i], chain[i] == q and beastNpc or nil, steps)
  end
  -- Handing one in and picking the next up from the same person is one stop.
  local merged = {}
  for _, s in ipairs(steps) do
    local last = merged[#merged]
    if last and last.kind == "turnin" and s.kind == "pickup" and last.npc and last.npc == s.npc then
      local a, b = last, s
      merged[#merged] = { kind = "visit", quest = b.quest, npc = a.npc, who = a.who, place = a.place or b.place,
        text = "At " .. a.who .. ": hand in " .. a.text:match("Hand in (.-|r)") .. ", pick up " .. b.text:match("Pick up (.-|r)"),
        done = function() return a.done() and b.done() end, parts = { a, b } }
    else
      merged[#merged + 1] = s
    end
  end
  return merged
end

function Q.Reset()
  cache = {}
end
