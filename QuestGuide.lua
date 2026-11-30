-- The quest guide: a panel beside the list for the quests tied to one beast (click its ! in the list).
-- Its quests on top (bright ! = you can pick it up or have it, grey = a level or another quest first, ? =
-- ready to hand in); click one for its steps below: the prerequisite quests you haven't done, the level,
-- picking it up, doing it, handing it in, each with where, numbered. Steps tick themselves off (quest log,
-- quests handed in, your level); click a step for an arrow there (click again to stop).
--
-- Opened and closed only by hand: the ! opens it, its X closes it. It sits beside the list and goes and
-- comes back with it; which beast and quest it was on are kept.

local _, ns = ...

local Try = ns.Try
local Q = ns.Quests
local G = {}
ns.QuestGuide = G

local WIDTH = 400
local ROW_WIDTH = WIDTH - 56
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

local function NewQuestRow(parent)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(ROW_WIDTH, 32)
  row:EnableMouse(true)
  if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp") end
  local glow = row:CreateTexture(nil, "HIGHLIGHT")
  glow:SetAllPoints()
  glow:SetColorTexture(1, 1, 1, 0.08)
  row.picked = row:CreateTexture(nil, "BACKGROUND")
  row.picked:SetAllPoints()
  row.picked:SetColorTexture(1, 0.82, 0, 0.14)
  row.mark = row:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
  row.mark:SetPoint("TOPLEFT", 4, -4)
  row.mark:SetWidth(16)
  row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.name:SetJustifyH("LEFT")
  row.name:SetPoint("TOPLEFT", 24, -3)
  row.name:SetWidth(ROW_WIDTH - 28)
  row.name:SetWordWrap(false)
  row.sub = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.sub:SetJustifyH("LEFT")
  row.sub:SetPoint("TOPLEFT", 24, -18)
  row.sub:SetWidth(ROW_WIDTH - 28)
  row.sub:SetWordWrap(false)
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
    GameTooltip:AddLine(G.StatusText(e), 0.6, 0.8, 1)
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
  local glow = row:CreateTexture(nil, "HIGHLIGHT")
  glow:SetAllPoints()
  glow:SetColorTexture(1, 1, 1, 0.08)
  row.current = row:CreateTexture(nil, "BACKGROUND")
  row.current:SetAllPoints()
  row.current:SetColorTexture(1, 0.82, 0, 0.14)
  row.check = row:CreateTexture(nil, "ARTWORK")
  row.check:SetSize(16, 16)
  row.check:SetPoint("TOPLEFT", 2, -4)
  row.check:SetTexture([[Interface\RaidFrame\ReadyCheck-Ready]])
  row.num = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.num:SetPoint("TOPLEFT", 2, -4)
  row.num:SetWidth(18)
  row.num:SetJustifyH("RIGHT")
  row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  row.text:SetJustifyH("LEFT")
  row.text:SetPoint("TOPLEFT", 26, -4)
  row.text:SetWidth(ROW_WIDTH - 30)
  row.text:SetWordWrap(true)
  row.where = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.where:SetJustifyH("LEFT")
  row.where:SetWidth(ROW_WIDTH - 30)
  row.where:SetTextColor(0.65, 0.65, 0.65)
  row:SetScript("OnClick", StepClick)
  row:SetScript("OnEnter", StepEnter)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return row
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
  frame.summary = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  frame.summary:SetPoint("TOPLEFT", 64, -34)
  frame.summary:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
  frame.summary:SetJustifyH("LEFT")
  frame.summary:SetWordWrap(true)
  local inset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
  inset:SetPoint("TOPLEFT", 10, -64)
  inset:SetPoint("BOTTOMRIGHT", -10, 10)
  local scroll = CreateFrame("ScrollFrame", nil, inset, "ScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 6, -6)
  scroll:SetPoint("BOTTOMRIGHT", -28, 6)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(ROW_WIDTH, 10)
  scroll:SetScrollChild(content)
  frame.content = content
  frame.stepsHead = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  frame.stepsHead:SetJustifyH("LEFT")
  frame.stepsHead:SetWidth(ROW_WIDTH - 8)
  frame.stepsHead:SetWordWrap(true)
  frame:Hide()
  panel = frame
  return frame
end

local function Place(frame)
  frame:ClearAllPoints()
  local main = _G.SkinToWinFrame
  if main and main.IsShown and main:IsShown() then
    frame:SetPoint("TOPLEFT", main, "TOPRIGHT", 2, 0)
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", 300, 40)
  end
end

function G.Refresh()
  if not (panel and panel:IsShown()) then return end
  local b = Beast()
  local c = Char()
  if not (b and c) then panel:Hide() return end
  if panel.SetTitle then panel:SetTitle("Quests: " .. b.name) end
  if not Q.Ready() then
    panel.summary:SetText("Reading QuestieDB's quests...")
    return
  end
  local list = Q.ForBeast(b.npc)
  local picked
  for _, e in ipairs(list) do if e.quest.id == c.quest[b.npc] then picked = e end end
  picked = picked or list[1]
  panel.summary:SetText(#list == 0 and "No quest left for you with this beast."
    or (#list .. (#list == 1 and " quest" or " quests") .. " tied to it. Click one for its steps; click a step for an arrow."))

  local y = 0
  for i, e in ipairs(list) do
    local row = questRows[i]
    if not row then row = NewQuestRow(panel.content) questRows[i] = row end
    row.entry = e
    local m, r, g, bl = G.MarkFor(e.status)
    row.mark:SetText(m)
    row.mark:SetTextColor(r, g, bl)
    local lr, lg, lb = ns.LevelColor(e.quest.level)
    row.name:SetText(string.format("|cff%02x%02x%02x[%d]|r %s", math.floor(lr * 255), math.floor(lg * 255), math.floor(lb * 255), e.quest.level, e.quest.name))
    row.sub:SetText(G.StatusText(e) .. "  ·  " .. G.HowText(e))
    if picked == e then row.picked:Show() else row.picked:Hide() end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", panel.content, "TOPLEFT", 0, y)
    row:Show()
    y = y - 34
  end
  for i = #list + 1, #questRows do questRows[i]:Hide() end

  local steps = picked and Q.Steps(picked.quest, b.npc) or {}
  if picked then
    y = y - 8
    panel.stepsHead:SetText("The way to " .. picked.quest.name .. ":")
    panel.stepsHead:ClearAllPoints()
    panel.stepsHead:SetPoint("TOPLEFT", panel.content, "TOPLEFT", 4, y)
    panel.stepsHead:Show()
    y = y - 20
  else
    panel.stepsHead:Hide()
  end
  local current
  local here = ns.Here()
  for i, s in ipairs(steps) do
    local row = stepRows[i]
    if not row then row = NewStepRow(panel.content) stepRows[i] = row end
    row.step, row.number = s, i
    local done = s.done and s.done() or false
    if not done and not current then current = i end
    if done then row.check:Show() row.num:SetText("") else row.check:Hide() row.num:SetText(i .. ".") end
    row.text:SetText(s.text)
    row.text:SetTextColor(done and 0.5 or 1, done and 0.5 or 1, done and 0.5 or 1)
    local where = s.place and ns.PlaceText(s.place) or nil
    if where and here then
      local d = ns.Route.Distance(here, s.place)
      if d then where = where .. "  ·  " .. math.floor(d + 0.5) .. " yd" end
    end
    if ns.ArrowId() == StepId(s) then where = (where or "") .. "  ·  |cff66ccffarrow on|r" end
    row.where:SetText(where or "")
    local h = (row.text:GetStringHeight() or 12)
    row.where:ClearAllPoints()
    row.where:SetPoint("TOPLEFT", 26, -6 - h)
    local height = math.max(24, h + (where and 22 or 10))
    row:SetHeight(height)
    if current == i then row.current:Show() else row.current:Hide() end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", panel.content, "TOPLEFT", 0, y)
    row:Show()
    y = y - height - 2
    -- an arrow on a step that's now done goes away
    if done and arrowStep and StepId(arrowStep) == StepId(s) and ns.ArrowId() == StepId(s) then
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
