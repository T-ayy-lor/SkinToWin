-- The quest guide: a panel beside the list for the quests tied to one beast (click its ! in the list),
-- in the same Forever art as the list (ns.ART in Core.lua). Its quests on top, one line each with the
-- game's quest icons (bright ! = you can pick it up, grey ! = a level or another quest first, gold ? =
-- ready to hand in, grey ? = in your log); click one for its steps below, numbered cards: the
-- prerequisite quests you haven't done, the level, picking it up, doing it, handing it in, each with
-- where. Steps tick themselves off (quest log, quests handed in, your level); the one to do now is lit;
-- click a step for an arrow there (click again to stop).
--
-- Opened and closed only by hand: the ! opens it, its X closes it. It sits beside the list and goes and
-- comes back with it; which beast and quest it was on are kept.

local _, ns = ...

local Try = ns.Try
local Q = ns.Quests
local G = {}
ns.QuestGuide = G

local ART, Art = ns.ART, ns.Art
local WIDTH = 470
local ROW_WIDTH = WIDTH - 52
local TOP = 64            -- where the sheet starts
local QUEST_H, BAND_H = 24, 22
local COL = { icon = 6, name = 28, nameW = 206, level = 238, levelW = 34, status = 282 }
local ICONS = {
  ready = { [[Interface\GossipFrame\ActiveQuestIcon]], true },
  log = { [[Interface\GossipFrame\ActiveQuestIcon]], false },
  open = { [[Interface\GossipFrame\AvailableQuestIcon]], true },
  later = { [[Interface\GossipFrame\AvailableQuestIcon]], false },
}
local panel
local questRows, stepRows = {}, {}

local function UIState() return ns.db and ns.db.ui end

local function Char()
  local c = ns.Char()
  if c then c.quest = type(c.quest) == "table" and c.quest or {} end
  return c
end

local function Beast()
  local c = Char()
  return c and c.questBeast and ns.Beasts.Get(c.questBeast) or nil
end

----------------------------------------------------------------------
-- Words
----------------------------------------------------------------------

local MARK = {
  ready = { "?", 1, 0.82, 0 }, log = { "!", 0.4, 0.75, 1 }, open = { "!", 1, 0.82, 0 }, later = { "!", 0.55, 0.55, 0.55 },
}

function G.MarkFor(status)
  local m = MARK[status] or MARK.later
  return m[1], m[2], m[3], m[4]
end

function G.StatusText(e)
  local q = e.quest
  if e.status == "ready" then return "Done: hand it in" end
  if e.status == "log" then return "In your quest log" end
  if e.status == "open" then return "You can pick it up now" end
  local level = ns.Level()
  if level < (q.req or 0) then return "Needs level " .. q.req end
  for _, id in ipairs(q.preAll or {}) do
    if not Q.TurnedIn(id) then
      local p = Q.Get(id)
      return "First: " .. (p and p.name or ("quest " .. id))
    end
  end
  if q.pre and q.pre[1] then
    local p = Q.Get(q.pre[1])
    return "First: " .. (p and p.name or ("quest " .. q.pre[1]))
  end
  return "Not yet"
end

-- The status in a few words, for the quest's line (the tooltip has the whole of it).
function G.ShortStatus(e)
  local q = e.quest
  if e.status == "ready" then return "Hand it in" end
  if e.status == "log" then return "In your log" end
  if e.status == "open" then return "Pick it up" end
  if ns.Level() < (q.req or 0) then return "Level " .. q.req end
  return "A quest first"
end

function G.HowText(e)
  if e.how == "loot" and e.item then return "Bring " .. Q.ItemName(e.item) .. " (it drops it)" end
  return "Kill it"
end

----------------------------------------------------------------------
-- The arrow to a step: cleared by itself once the step is done
----------------------------------------------------------------------

local arrowStep

local function StepId(s)
  return "quest:" .. tostring(s.quest) .. ":" .. s.kind
end

local function StepClick(self)
  local s = self.step
  if not s then return end
  if not s.place then
    ns.Print("no place known for this step.")
    return
  end
  local label = (s.who or (s.beast and ns.Beasts.Get(s.beast) and ns.Beasts.Get(s.beast).name)) or "quest step"
  ns.PointAt(StepId(s), s.place, label)
  arrowStep = ns.ArrowId() == StepId(s) and s or nil
  G.Refresh()
end

local function StepEnter(self)
  local s = self.step
  if not s then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine(self.number .. ". " .. s.text, 1, 1, 1, true)
  if s.place then
    GameTooltip:AddLine(ns.PlaceText(s.place), 0.7, 0.7, 0.7)
    GameTooltip:AddLine(" ")
    ns.Run("tooltip", ns.WayLines, GameTooltip, s.place)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(ns.ArrowId() == StepId(s) and "Click: stop the arrow" or "Click: arrow there", 0.4, 0.8, 1)
  end
  GameTooltip:Show()
end

----------------------------------------------------------------------
-- Rows
----------------------------------------------------------------------

local function Text(parent, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  fs:SetWordWrap(false)
  fs:SetJustifyH("LEFT")
  return fs
end

local function Card(row, on)
  local card = row:CreateTexture(nil, "BACKGROUND")
  card:SetAllPoints()
  Art(card, ART.row, 8, 1, 1, 1, 0.03)
  local lit = row:CreateTexture(nil, "BORDER")
  lit:SetAllPoints()
  Art(lit, ART.rowOn, 8, 1, 0.82, 0, 0.12)
  lit:SetAlpha(on or 0.55)
  local glow = row:CreateTexture(nil, "HIGHLIGHT")
  glow:SetAllPoints()
  glow:SetColorTexture(1, 0.9, 0.6, 0.08)
  return card, lit
end

local function NewQuestRow(parent)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(ROW_WIDTH, QUEST_H)
  row:EnableMouse(true)
  if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp") end
  row.card, row.picked = Card(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(16, 16)
  row.icon:SetPoint("LEFT", COL.icon, 0)
  row.name = Text(row, "GameFontHighlight")
  row.name:SetPoint("LEFT", COL.name, 0)
  row.name:SetWidth(COL.nameW)
  row.level = Text(row)
  row.level:SetPoint("LEFT", COL.level, 0)
  row.level:SetWidth(COL.levelW)
  row.level:SetJustifyH("RIGHT")
  row.status = Text(row)
  row.status:SetPoint("LEFT", COL.status, 0)
  row.status:SetWidth(ROW_WIDTH - COL.status - 8)
  row:SetScript("OnClick", function(self)
    local c, b = Char(), Beast()
    if c and b and self.entry then c.quest[b.npc] = self.entry.quest.id end
    G.Refresh()
  end)
  row:SetScript("OnEnter", function(self)
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(e.quest.name, 1, 0.82, 0)
    GameTooltip:AddLine("Quest level " .. e.quest.level .. (e.quest.req > 0 and (", needs level " .. e.quest.req) or ""), 0.8, 0.8, 0.8)
    if e.quest.text then GameTooltip:AddLine(e.quest.text, 1, 1, 1, true) end
    GameTooltip:AddLine(G.StatusText(e) .. "  ·  " .. G.HowText(e), 0.6, 0.8, 1, true)
    GameTooltip:AddLine("Click: its steps", 0.4, 0.8, 1)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return row
end

local function NewStepRow(parent)
  local row = CreateFrame("Button", nil, parent)
  row:SetWidth(ROW_WIDTH)
  row:EnableMouse(true)
  if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp") end
  row.card, row.current = Card(row, 0.8)
  row.check = row:CreateTexture(nil, "ARTWORK")
  row.check:SetSize(16, 16)
  row.check:SetPoint("TOPLEFT", 8, -6)
  row.check:SetTexture([[Interface\RaidFrame\ReadyCheck-Ready]])
  row.num = row:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  row.num:SetPoint("TOPLEFT", 4, -6)
  row.num:SetWidth(22)
  row.num:SetJustifyH("CENTER")
  row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  row.text:SetJustifyH("LEFT")
  row.text:SetPoint("TOPLEFT", 32, -7)
  row.text:SetWidth(ROW_WIDTH - 40)
  row.text:SetWordWrap(true)
  row.where = Text(row)
  row.where:SetWidth(ROW_WIDTH - 40)
  row.where:SetTextColor(0.65, 0.65, 0.65)
  row:SetScript("OnClick", StepClick)
  row:SetScript("OnEnter", StepEnter)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return row
end

-- A heading band inside the list: the band art with a gold word on it, placed by Refresh.
local function NewBand(parent)
  local band = CreateFrame("Frame", nil, parent)
  band:SetSize(ROW_WIDTH, BAND_H)
  local art = ns.Band(band)
  art:SetAllPoints()
  band.label = Text(band, "GameFontNormalSmall")
  band.label:SetPoint("LEFT", 8, 0)
  band.label:SetWidth(ROW_WIDTH - 16)
  band.right = Text(band, "GameFontNormalSmall")
  band.right:SetPoint("RIGHT", -8, 0)
  band.right:SetJustifyH("RIGHT")
  return band
end

----------------------------------------------------------------------
-- The panel
----------------------------------------------------------------------

local function Build()
  if panel then return panel end
  local frame = CreateFrame("Frame", "SkinToWinQuestFrame", UIParent, "PortraitFrameTemplate")
  frame:SetSize(WIDTH, 520)
  frame:SetFrameStrata("MEDIUM")
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  if type(frame.CloseButton) == "table" and frame.CloseButton.HookScript then
    frame.CloseButton:HookScript("OnClick", function() if UIState() then UIState().questOpen = false end end)
  end
  if frame.SetPortraitToAsset then pcall(frame.SetPortraitToAsset, frame, [[Interface\GossipFrame\AvailableQuestIcon]]) end
  ns.Stone(frame)
  frame.beast = Text(frame, "GameFontHighlight")
  frame.beast:SetPoint("TOPLEFT", 70, -32)
  frame.beast:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
  frame.summary = Text(frame)
  frame.summary:SetPoint("TOPLEFT", 70, -48)
  frame.summary:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
  frame.summary:SetTextColor(0.7, 0.7, 0.7)
  local inset = ns.Sheet(frame)
  inset:SetPoint("TOPLEFT", 8, -TOP)
  inset:SetPoint("BOTTOMRIGHT", -8, 10)
  local scroll = CreateFrame("ScrollFrame", nil, inset, "ScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 6, -6)
  scroll:SetPoint("BOTTOMRIGHT", -28, 6)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(ROW_WIDTH, 10)
  scroll:SetScrollChild(content)
  frame.content = content
  frame.questBand = NewBand(content)
  frame.questBand.label:SetText("Quests")
  frame.questBand.right:SetText("Level")
  frame.stepBand = NewBand(content)
  frame:Hide()
  panel = frame
  return frame
end

-- Beside the list, as tall as it.
local function Place(frame)
  frame:ClearAllPoints()
  local main = _G.SkinToWinFrame
  if main and main.IsShown and main:IsShown() then
    frame:SetPoint("TOPLEFT", main, "TOPRIGHT", 2, 0)
    frame:SetPoint("BOTTOMLEFT", main, "BOTTOMRIGHT", 2, 0)
  else
    frame:SetHeight(520)
    frame:SetPoint("CENTER", UIParent, "CENTER", 300, 40)
  end
end

function G.Refresh()
  if not (panel and panel:IsShown()) then return end
  local b = Beast()
  local c = Char()
  if not (b and c) then panel:Hide() return end
  if panel.SetTitle then panel:SetTitle("Quests: " .. b.name) end
  local zones = ns.Beasts.ZoneNames(b)
  local lr, lg, lb = ns.LevelColor(b.max)
  panel.beast:SetText(string.format("%s  |cff%02x%02x%02x%s|r", b.name, math.floor(lr * 255), math.floor(lg * 255), math.floor(lb * 255), ns.LevelText(b))
    .. (zones[1] and ("  |cff8c8c8c" .. zones[1] .. "|r") or ""))
  if not Q.Ready() then
    panel.summary:SetText("Reading QuestieDB's quests...")
    panel.questBand:Hide()
    panel.stepBand:Hide()
    return
  end
  local list = Q.ForBeast(b.npc)
  local picked
  for _, e in ipairs(list) do if e.quest.id == c.quest[b.npc] then picked = e end end
  picked = picked or list[1]
  panel.summary:SetText(#list == 0 and "No quest left for you with this beast."
    or (#list .. (#list == 1 and " quest" or " quests") .. " tied to it. Click one for its steps; click a step for an arrow."))

  local y = 0
  panel.questBand:SetShown(#list > 0)
  if #list > 0 then
    panel.questBand:ClearAllPoints()
    panel.questBand:SetPoint("TOPLEFT", panel.content, "TOPLEFT", 0, y)
    y = y - BAND_H - 3
  end
  for i, e in ipairs(list) do
    local row = questRows[i]
    if not row then row = NewQuestRow(panel.content) questRows[i] = row end
    row.entry = e
    local icon = ICONS[e.status] or ICONS.later
    row.icon:SetTexture(icon[1])
    row.icon:SetDesaturated(not icon[2])
    row.icon:SetAlpha(icon[2] and 1 or 0.6)
    row.name:SetText(e.quest.name)
    if icon[2] then row.name:SetTextColor(1, 1, 1) else row.name:SetTextColor(0.7, 0.7, 0.7) end
    row.level:SetText(e.quest.level)
    row.level:SetTextColor(ns.LevelColor(e.quest.level))
    row.status:SetText(G.ShortStatus(e))
    local _, sr, sg, sb = G.MarkFor(e.status)
    row.status:SetTextColor(sr, sg, sb)
    row.picked:SetShown(picked == e)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", panel.content, "TOPLEFT", 0, y)
    row:Show()
    y = y - QUEST_H - 1
  end
  for i = #list + 1, #questRows do questRows[i]:Hide() end

  local steps = picked and Q.Steps(picked.quest, b.npc) or {}
  local done = 0
  for _, s in ipairs(steps) do if s.done and s.done() then done = done + 1 end end
  panel.stepBand:SetShown(picked ~= nil)
  if picked then
    y = y - 10
    panel.stepBand.label:SetText("The way to " .. picked.quest.name)
    panel.stepBand.right:SetText(#steps > 0 and (done .. " of " .. #steps .. " done") or "")
    panel.stepBand:ClearAllPoints()
    panel.stepBand:SetPoint("TOPLEFT", panel.content, "TOPLEFT", 0, y)
    y = y - BAND_H - 3
  end
  local current
  local here = ns.Here()
  for i, s in ipairs(steps) do
    local row = stepRows[i]
    if not row then row = NewStepRow(panel.content) stepRows[i] = row end
    row.step, row.number = s, i
    local isDone = s.done and s.done() or false
    if not isDone and not current then current = i end
    if isDone then row.check:Show() row.num:SetText("") else row.check:Hide() row.num:SetText(i) end
    if current == i then row.num:SetTextColor(1, 0.82, 0) else row.num:SetTextColor(0.6, 0.6, 0.6) end
    row.text:SetText(s.text)
    local shade = isDone and 0.5 or (current == i and 1 or 0.85)
    row.text:SetTextColor(shade, shade, shade)
    local where = s.place and ns.PlaceText(s.place) or nil
    if where and here then
      local d = ns.Route.Distance(here, s.place)
      if d then where = where .. "  ·  " .. math.floor(d + 0.5) .. " yd" end
    end
    if ns.ArrowId() == StepId(s) then where = (where or "") .. "  ·  |cff66ccffarrow on|r" end
    row.where:SetText(where or "")
    local h = (row.text:GetStringHeight() or 12)
    row.where:ClearAllPoints()
    row.where:SetPoint("TOPLEFT", 32, -10 - h)
    local height = math.max(30, h + (where and 30 or 16))
    row:SetHeight(height)
    row.current:SetShown(current == i)
    row.card:SetAlpha(isDone and 0.5 or 1)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", panel.content, "TOPLEFT", 0, y)
    row:Show()
    y = y - height - 3
    -- an arrow on a step that's now done goes away
    if isDone and arrowStep and StepId(arrowStep) == StepId(s) and ns.ArrowId() == StepId(s) then
      ns.ClearArrow()
      arrowStep = nil
    end
  end
  for i = #steps + 1, #stepRows do stepRows[i]:Hide() end
  panel.content:SetHeight(-y + 8)
end

function G.Open(npc)
  local c = Char()
  if not c then return end
  if panel and panel:IsShown() and c.questBeast == npc then
    G.Close()
    return
  end
  c.questBeast = npc
  if UIState() then UIState().questOpen = true end
  Q.Start()
  local frame = Build()
  Place(frame)
  frame:Show()
  G.Refresh()
end

function G.Close()
  if panel then panel:Hide() end
  if UIState() then UIState().questOpen = false end
end

-- Goes and comes back with the list window.
function G.FollowMain(shown)
  if shown then
    if UIState() and UIState().questOpen and Beast() then
      local frame = Build()
      Place(frame)
      frame:Show()
      G.Refresh()
    end
  elseif panel then
    panel:Hide()
  end
end

function G.Shown()
  return panel and panel:IsShown() or false
end

-- Steps tick themselves off.
local function Changed()
  G.Refresh()
  if ns.RefreshWindow then ns.RefreshWindow() end
end
for _, ev in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_LOG_UPDATE", "PLAYER_LEVEL_UP" }) do
  ns.On(ev, function() ns.Later("quests", 1, Changed) end)
end
