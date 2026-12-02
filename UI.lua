-- The window: every skinnable beast in your level range as one sheet, drawn in Forever's own art (the
-- same pieces as Bag Ledger, ns.ART in Core.lua). Columns: quest mark, icon, beast, level, zone, its
-- likeliest skin, then gold and XP an hour at its best spot. Click a heading to sort by it, again to turn
-- it round; the three best for gold an hour (or XP, when sorted by XP) are in gold. The beast you hunt
-- sits on top, apart. Tabs: every beast, or only the ones with a quest. Under the list: your Skinning and
-- your level. The settings are behind the Options tab; the tally line's tooltip says where the numbers
-- come from. Click a beast to hunt it: its spawn points and best spots go on the map and the "Skin
-- Target" macro follows it; click it again to stop. Shift-click: an arrow to its best spot.
--
-- Opened and closed only by hand (minimap button, /skin, its X); where you put it, its height and whether
-- it was open are kept, and an open window comes back at login.

local _, ns = ...

local Try = ns.Try
local B = ns.Beasts
local ART, Art = ns.ART, ns.Art

local ROW_H, ROW_GAP = 24, 1
local TOP = 92             -- where the sheet starts, below the hunting line and the tabs
local HEAD_H = 38          -- the column headings: a line for the "an hour" group, then the headings
local HEAD_LINE = 18       -- the headings' own line, at the bottom of that
local FOOT_H = 40          -- your Skinning and your level, under the list
local DEFAULT_H, MIN_H, MAX_H = 560, 360, 1200
local PIN_GAP = 9          -- between the beast you hunt and the rest
local TAB_H, TAB_PAD, TAB_GAP = 30, 18, 4
local TAB_SLICE = { 16, 14, 16, 14 }
local BAR_W = 130
local QUEST_ICON = [[Interface\GossipFrame\AvailableQuestIcon]]

local window, rows = nil, {}

----------------------------------------------------------------------
-- Columns
----------------------------------------------------------------------

local GROUP = "An hour at its best spot"
local COLS = {
  { key = "mark", width = 16, pad = 6 },
  { key = "icon", width = 20, pad = 4 },
  { key = "name", label = "Beast", width = 160, align = "LEFT", sort = "name", pad = 8,
    tip = "Click a beast to hunt it: its spawns go on the map and the target macro follows it." },
  { key = "level", label = "Level", width = 44, align = "RIGHT", sort = "level", pad = 4,
    tip = "Its level, colored against yours." },
  { key = "zone", label = "Zone", width = 120, align = "LEFT", sort = "zone", pad = 14,
    tip = "Where it lives (+N: in more zones too; the row's tooltip lists them)." },
  { key = "skin", label = "Skins", width = 128, align = "LEFT", pad = 8,
    tip = "Its likeliest skin and the chance a corpse gives it. Red: the Skinning it needs, when yours is short." },
  { key = "hour", label = "Gold", group = GROUP, width = 84, align = "RIGHT", sort = "hour", pad = 8,
    tip = "Gold an hour at its best spot: what a kill is worth (every skin and drop at its chance) times kills an hour (your own pace once you've timed 10 kills, else an estimate). ? = no spawn points known." },
  { key = "xp", label = "XP", group = GROUP, width = 60, align = "RIGHT", sort = "xp", pad = 10,
    tip = "XP an hour at its best spot. grey = it gives you no XP." },
}
do
  local x = 0
  for _, c in ipairs(COLS) do
    x = x + c.pad
    c.x = x
    x = x + c.width
    COLS[c.key] = c
  end
  COLS.right = x
end
local ROW_WIDTH = COLS.right + 10
local WIDTH = ROW_WIDTH + 52

----------------------------------------------------------------------
-- Settings
----------------------------------------------------------------------

local function UIState() return ns.db and ns.db.ui end

local function Prefs()
  local c = ns.Char()
  if not c then return {} end
  c.prefs = type(c.prefs) == "table" and c.prefs or {}
  return c.prefs
end

local SORTS = { hour = true, xp = true, level = true, name = true, zone = true }
local NUMERIC = { hour = true, xp = true, level = true } -- numbers start with the biggest

-- `sort` is what Beasts.lua ranks by (hour, xp, level); `by` is the column the sheet is sorted by.
function ns.ListOptions()
  local p = Prefs()
  local by = SORTS[p.sort] and p.sort or "hour"
  return { sort = NUMERIC[by] and by or "hour", by = by, flip = p.flip and true or false,
    tab = p.tab == "quests" and "quests" or "all",
    over = p.over or 3, hours = p.hours or B.FARM_HOURS, elites = p.elites and true or false,
    unskinnable = p.unskinnable and true or false }
end

local function SetPref(key, value)
  Prefs()[key] = value
  ns.RefreshWindow()
end

local function SetSort(key)
  local p = Prefs()
  if ns.ListOptions().by == key then
    p.flip = not p.flip or nil
  else
    p.sort, p.flip = key, nil
  end
  ns.RefreshWindow()
end

----------------------------------------------------------------------
-- Words for a row
----------------------------------------------------------------------

local function Thousands(n)
  n = math.floor(n or 0)
  if n >= 1000 then return string.format("%d,%03d", math.floor(n / 1000), n % 1000) end
  return tostring(n)
end

local function Hex(r, g, b)
  return string.format("|cff%02x%02x%02x", math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end

local function Zone(b)
  local zones = B.ZoneNames(b)
  if not zones[1] then return "" end
  return zones[1] .. (#zones > 1 and (" |cff8c8c8c+" .. (#zones - 1) .. "|r") or "")
end

local function Tag(b)
  if b.boss then return "boss" end
  if b.elite and b.rare then return "rare elite" end
  if b.elite then return "elite" end
  if b.rare then return "rare" end
end

local function SkinText(r)
  if not r.canSkin then
    return "|cffff4040Skinning " .. B.SkinNeeded(r.beast) .. "|r"
  end
  for _, l in ipairs(r.lines) do
    if l.skin then return B.Item(l.item).name .. " |cff8c8c8c" .. ns.Pct(l.chance) .. "|r" end
  end
  return "|cff8c8c8cnone|r"
end

local function Icon(row)
  for _, l in ipairs(row.lines) do
    if l.skin then
      local it = B.Item(l.item)
      if it.icon and it.icon ~= 0 then return it.icon end
      local icon = GetItemIcon and Try(GetItemIcon, l.item)
      if icon then return icon end
    end
  end
  return ns.ICON
end

local function PricesLine()
  local data = ns.marketData
  local slug, name = B.House()
  local h = data and slug and data.houses and data.houses[slug]
  if h and h.updatedAt then
    local age = math.max(0, (time() - h.updatedAt) / 3600)
    return "Prices: lowest of TradeSkillMaster's (" .. (name or slug) .. ", " .. (age < 1 and "under an hour" or (math.floor(age + 0.5) .. " h")) .. " old), its sale price and your scans"
  end
  if type(Auctionator) == "table" then return "Prices: your Auctionator scans (no TSM data for this auction house)" end
  return "Prices: what vendors pay (no auction data)"
end

----------------------------------------------------------------------
-- Small parts
----------------------------------------------------------------------

local function Tip(owner, title, text)
  owner:SetScript("OnEnter", function(self)
    if self.Over then self:Over(true) end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(title, 1, 0.82, 0)
    local body = type(text) == "function" and text() or text
    if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  owner:SetScript("OnLeave", function(self)
    if self.Over then self:Over(false) end
    GameTooltip:Hide()
  end)
end

local function SmallButton(parent, text, width)
  local ok, b = pcall(CreateFrame, "Button", nil, parent, "SharedButtonSmallTemplate")
  if not ok or not b then b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate") end
  b:SetSize(width, 22)
  b:SetText(text)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local function Text(parent, font, layer)
  local fs = parent:CreateFontString(nil, layer or "ARTWORK", font or "GameFontHighlightSmall")
  fs:SetWordWrap(false)
  return fs
end

local function Cell(row, col, font)
  local fs = Text(row, font, "OVERLAY")
  fs:SetPoint("LEFT", row, "LEFT", col.x, 0)
  fs:SetWidth(col.width)
  fs:SetJustifyH(col.align or "LEFT")
  return fs
end

-- Forever's tab: the bronze tab always, with the hover outline or the gold "selected" glass drawn over it.
-- `on()` says whether it's the one in use; `empty` greys its word.
local function TabButton(parent, label, on, click)
  local tab = CreateFrame("Button", nil, parent)
  tab.label = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  tab.label:SetPoint("CENTER", 0, -3)
  tab.label:SetText(label)
  local wide = tab.label.GetStringWidth and tab.label:GetStringWidth()
  if type(wide) ~= "number" or wide <= 0 then wide = #label * 6 end
  tab:SetSize(math.floor(wide + 0.5) + TAB_PAD * 2, TAB_H)
  tab.back = tab:CreateTexture(nil, "BACKGROUND")
  tab.back:SetAllPoints()
  Art(tab.back, ART.tab, TAB_SLICE, 0.1, 0.08, 0.06, 0.9)
  tab.glass = tab:CreateTexture(nil, "BORDER")
  tab.glass:SetAllPoints()
  tab.glass:Hide()
  tab.Paint = function(self)
    local isOn = on()
    if isOn then
      Art(self.glass, ART.tabOn, TAB_SLICE, 1, 0.82, 0, 0.25)
    elseif self.over then
      Art(self.glass, ART.tabHover, TAB_SLICE, 1, 1, 1, 0.1)
    end
    self.glass:SetShown(isOn or self.over or false)
    if isOn then self.label:SetTextColor(1, 1, 1)
    elseif self.empty then self.label:SetTextColor(0.45, 0.45, 0.45)
    else self.label:SetTextColor(1, 0.82, 0) end
  end
  tab.Over = function(self, over)
    self.over = over or nil
    self:Paint()
  end
  tab:SetScript("OnClick", function(self)
    if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB) end
    click(self)
  end)
  tab:SetScript("OnEnter", function(self) self:Over(true) end)
  tab:SetScript("OnLeave", function(self) self:Over(false) end)
  return tab
end

local function Check(parent, label, tip, get, set)
  local ok, c = pcall(CreateFrame, "CheckButton", nil, parent, "UICheckButtonTemplate")
  if not ok or not c then return nil end
  c:SetSize(22, 22)
  local text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  text:SetPoint("LEFT", c, "RIGHT", 1, 0)
  text:SetText(label)
  c.label = text
  c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
  Tip(c, label, tip)
  c.Sync = function(self) self:SetChecked(get()) end
  return c
end

-- A stat bar in Forever's art: back, then a fill that `Set(share)` sizes.
local function Bar(parent, width)
  local back = parent:CreateTexture(nil, "ARTWORK") -- draws nothing itself: where the bar's back goes
  back:SetSize(width, 16)
  back.capped = ns.Capped(parent, "ARTWORK", back, ART.barBack, 12, 16, 0, 0, 0, 0.6)
  local fill = parent:CreateTexture(nil, "OVERLAY")
  fill:SetHeight(8)
  fill:SetPoint("LEFT", back, "LEFT", 5, 0)
  back.fill = fill
  back.Set = function(self, share, atlas, r, g, b)
    share = math.max(0, math.min(1, share or 0))
    self.fill:SetWidth(math.max(1, math.floor((width - 10) * share + 0.5)))
    self.fill:SetShown(share > 0)
    self.fill:SetVertexColor(1, 1, 1)
    Art(self.fill, atlas, nil, r, g, b, 1)
    if atlas == ART.barWhite and r then self.fill:SetVertexColor(r, g, b) end
  end
  return back
end

----------------------------------------------------------------------
-- Rows
----------------------------------------------------------------------

local function RowEnter(self)
  if not self.row then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  ns.Run("tooltip", ns.BeastTip, GameTooltip, self.row.beast)
  local quests = ns.Quests.Ready() and ns.Quests.ForBeast(self.row.beast.npc) or {}
  if #quests > 0 then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Quests tied to it:", 1, 0.82, 0)
    for i, e in ipairs(quests) do
      if i > 5 then GameTooltip:AddLine("and " .. (#quests - 5) .. " more", 0.7, 0.7, 0.7) break end
      local m, r, g, bl = ns.QuestGuide.MarkFor(e.status)
      GameTooltip:AddDoubleLine(m .. " " .. e.quest.name .. " [" .. e.quest.level .. "]", ns.QuestGuide.StatusText(e), r, g, bl, 0.8, 0.8, 0.8)
    end
    GameTooltip:AddLine("Click the ! for the way to do them.", 0.4, 0.8, 1)
  end
  GameTooltip:AddLine(" ")
  local picked = ns.Target() and ns.Target().npc == self.row.beast.npc
  GameTooltip:AddLine(picked and "Click: stop hunting it (pins off the map)" or "Click: hunt it (its spawns on the map, the target macro on it)", 0.4, 0.8, 1, true)
  GameTooltip:AddLine("Shift-click: arrow to its best spot", 0.4, 0.8, 1)
  GameTooltip:Show()
end

local function RowClick(self)
  if not self.row then return end
  local npc = self.row.beast.npc
  if IsShiftKeyDown and IsShiftKeyDown() then
    if not (ns.Target() and ns.Target().npc == npc) then ns.SetTarget(npc) end
    ns.GoTarget()
  else
    ns.SetTarget(npc)
  end
  RowEnter(self)
end

local function NewRow(parent)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(ROW_WIDTH, ROW_H)
  row:EnableMouse(true)
  if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp") end
  local card = row:CreateTexture(nil, "BACKGROUND")
  card:SetAllPoints()
  Art(card, ART.row, 8, 1, 1, 1, 0.03)
  row.hunted = row:CreateTexture(nil, "BORDER")
  row.hunted:SetAllPoints()
  Art(row.hunted, ART.rowOn, 8, 1, 0.82, 0, 0.10)
  row.hunted:SetAlpha(0.55)
  local glow = row:CreateTexture(nil, "HIGHLIGHT")
  glow:SetAllPoints()
  glow:SetColorTexture(1, 0.9, 0.6, 0.08)
  row:SetScript("OnClick", RowClick)
  row:SetScript("OnEnter", RowEnter)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- The quest mark, the game's own quest-giver "!": click it for the quest guide.
  local mark = CreateFrame("Button", nil, row)
  mark:SetSize(COLS.mark.width, COLS.mark.width)
  mark:SetPoint("LEFT", COLS.mark.x, 0)
  if mark.SetFrameLevel and row.GetFrameLevel then mark:SetFrameLevel((row:GetFrameLevel() or 1) + 2) end
  if mark.RegisterForClicks then mark:RegisterForClicks("LeftButtonUp") end
  mark.icon = mark:CreateTexture(nil, "OVERLAY")
  mark.icon:SetAllPoints()
  mark.icon:SetTexture(QUEST_ICON)
  mark:SetScript("OnClick", function(self)
    local r = self:GetParent().row
    if r then ns.QuestGuide.Open(r.beast.npc) end
  end)
  mark:SetScript("OnEnter", function(self)
    local r = self:GetParent().row
    if not r then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Quests tied to " .. r.beast.name, 1, 0.82, 0)
    for i, e in ipairs(ns.Quests.ForBeast(r.beast.npc)) do
      if i > 6 then break end
      local m, cr, cg, cb = ns.QuestGuide.MarkFor(e.status)
      GameTooltip:AddDoubleLine(m .. " " .. e.quest.name, ns.QuestGuide.StatusText(e), cr, cg, cb, 0.8, 0.8, 0.8)
    end
    GameTooltip:AddLine("Click: the way to do them, step by step", 0.4, 0.8, 1)
    GameTooltip:Show()
  end)
  mark:SetScript("OnLeave", function() GameTooltip:Hide() end)
  row.mark = mark

  row.icon = ns.SlotIcon(row, 18)
  row.icon:SetPoint("LEFT", COLS.icon.x + 1, 0)
  row.name = Cell(row, COLS.name, "GameFontHighlight")
  row.level = Cell(row, COLS.level)
  row.zone = Cell(row, COLS.zone)
  row.skin = Cell(row, COLS.skin)
  row.hour = Cell(row, COLS.hour, "GameFontHighlight")
  row.xp = Cell(row, COLS.xp)
  return row
end

local function FillRow(row, r, hunted, by)
  row.row = r
  local b = r.beast
  row.hunted:SetShown(hunted and true or false)
  row.icon:SetTexture(Icon(r))
  row.icon:SetDesaturated(not r.canSkin)
  local tag = Tag(b)
  row.name:SetText(b.name .. (tag and (" |cff8c8c8c" .. tag .. "|r") or ""))
  if r.canSkin then row.name:SetTextColor(1, 1, 1) else row.name:SetTextColor(0.6, 0.6, 0.6) end
  row.level:SetText(b.min == b.max and tostring(b.min) or (b.min .. "-" .. b.max))
  row.level:SetTextColor(ns.LevelColor(b.max))
  row.zone:SetText(Zone(b))
  row.zone:SetTextColor(0.85, 0.85, 0.85)
  row.skin:SetText(SkinText(r))
  row.skin:SetTextColor(0.85, 0.85, 0.85)
  -- gold for the three best in the column that counts: XP when sorted by XP, else gold an hour
  row.hour:SetText(r.kph > 0 and ns.Coins(r.hour) or "|cff888888?|r")
  if by ~= "xp" and r.topHour then row.hour:SetTextColor(1, 0.82, 0) else row.hour:SetTextColor(1, 1, 1) end
  local xph = r.xpHour or 0
  row.xp:SetText(r.xp <= 0 and "|cff888888grey|r" or (r.kph <= 0 and "|cff888888?|r")
    or (xph >= 10000 and string.format("%.1fk", xph / 1000) or Thousands(xph)))
  if by == "xp" and r.topXP then row.xp:SetTextColor(1, 0.82, 0) else row.xp:SetTextColor(0.85, 0.85, 0.85) end
  local q = ns.Quests.Mark(b.npc)
  if q then
    row.mark.icon:SetDesaturated(q ~= "now")
    row.mark.icon:SetAlpha(q == "now" and 1 or 0.5)
    row.mark:Show()
  else
    row.mark:Hide()
  end
end

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------

-- The settings, in a small framed panel under the Options tab: set once, out of the way.
local function Options(frame, anchor)
  local p = CreateFrame("Frame", nil, frame)
  p:SetSize(240, 122)
  p:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
  if p.SetFrameLevel and frame.GetFrameLevel then p:SetFrameLevel((frame:GetFrameLevel() or 1) + 60) end
  p:EnableMouse(true)
  local base = p:CreateTexture(nil, "BACKGROUND", nil, -8)
  base:SetPoint("TOPLEFT", 3, -3)
  base:SetPoint("BOTTOMRIGHT", -3, 3)
  base:SetColorTexture(0.05, 0.04, 0.03, 0.97)
  local border = p:CreateTexture(nil, "OVERLAY")
  border:SetAllPoints()
  Art(border, ART.inset, 26)
  local elites = Check(p, "Rares and elites", "List rare and elite beasts too. Rares are one at a time with a long respawn; elites are slower to kill (their XP is doubled).",
    function() return ns.ListOptions().elites end, function(on) SetPref("elites", on) end)
  if elites then elites:SetPoint("TOPLEFT", 12, -12) end
  local unskinnable = Check(p, "Ones I can't skin yet", "List beasts your Skinning is too low for (their skins aren't counted in the worth).",
    function() return ns.ListOptions().unskinnable end, function(on) SetPref("unskinnable", on) end)
  if unskinnable then unskinnable:SetPoint("TOPLEFT", 12, -36) end
  local function Stepper(y, key, low, high, title, tip)
    local label = Text(p)
    label:SetPoint("TOPLEFT", 18, y - 5)
    local plus = SmallButton(p, "+", 22)
    plus:SetPoint("TOPRIGHT", -14, y)
    plus:SetScript("OnClick", function() SetPref(key, math.min(high, ns.ListOptions()[key] + 1)) end)
    local minus = SmallButton(p, "-", 22)
    minus:SetPoint("RIGHT", plus, "LEFT", -2, 0)
    minus:SetScript("OnClick", function() SetPref(key, math.max(low, ns.ListOptions()[key] - 1)) end)
    Tip(plus, title, tip)
    Tip(minus, title, tip)
    return label
  end
  local over = Stepper(-64, "over", 0, 10, "Levels above yours", "How far above your level beasts are listed.")
  local hours = Stepper(-90, "hours", 1, 12, "Hours you farm a day",
    "Some things sell slowly: your auction house buys only about 54 Scorpid Scales or 80 Tiger Meat a day. Gold an hour counts each at the auction price only up to half of what your house buys a day, spread over the hours you farm; the rest at what a vendor pays. Leather sells by the hundred and isn't held back.")
  p.Sync = function()
    local o = ns.ListOptions()
    if elites then elites:Sync() end
    if unskinnable then unskinnable:Sync() end
    over:SetText("Levels above yours: " .. o.over)
    hours:SetText("Hours you farm a day: " .. o.hours)
  end
  p:Hide()
  return p
end

-- What's behind the numbers, for the tally's tooltip.
local function AboutText()
  local a = window and window.about or {}
  local lines = {}
  if a.low then lines[#lines + 1] = string.format("Beasts level %d to %d.", a.low, a.high) end
  lines[#lines + 1] = PricesLine() .. "."
  lines[#lines + 1] = "Chances: Wowhead's Forever loot counts, then your own once you've killed or skinned 30 of a beast."
  lines[#lines + 1] = "Kills an hour (and so gold and XP an hour) are estimates until you've timed 10 kills of your own."
  if a.quests then lines[#lines + 1] = a.quests end
  return table.concat(lines, "\n\n")
end

local function MakeHead(strip, col)
  local h = CreateFrame("Button", nil, strip)
  h:SetSize(col.width, HEAD_LINE)
  h:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", col.x, 2)
  h.label = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  h.label:SetJustifyH(col.align)
  h.label:SetText(col.label)
  h.arrow = h:CreateTexture(nil, "OVERLAY")
  h.arrow:SetSize(9, 9)
  h.arrowInfo = Art(h.arrow, ART.sort, nil, 1, 0.82, 0, 1) and ns.AtlasInfo(ART.sort) or false
  if col.align == "RIGHT" then
    h.label:SetPoint("RIGHT", 0, 0)
    h.arrow:SetPoint("RIGHT", h.label, "LEFT", -3, 0)
  else
    h.label:SetPoint("LEFT", 0, 0)
    h.arrow:SetPoint("LEFT", h.label, "RIGHT", 3, 0)
  end
  h.col = col
  h:SetScript("OnClick", function() SetSort(col.sort) end)
  Tip(h, col.group and (col.label .. " an hour") or col.label, col.tip .. " Click to sort by it; click again to turn it round.")
  return h
end

-- "An hour at its best spot" over the Gold and XP columns, a thin line under it.
local function MakeGroup(strip)
  local left, right
  for _, col in ipairs(COLS) do
    if col.group then
      left = left or col.x
      right = col.x + col.width
    end
  end
  local inset = 16 -- the numbers are right-aligned, so the pair's left edge is mostly empty
  local label = strip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint("TOP", strip, "TOPLEFT", (left + inset + right) / 2, -4)
  label:SetText(GROUP)
  label:SetTextColor(1, 0.82, 0)
  local line = strip:CreateTexture(nil, "ARTWORK")
  line:SetPoint("TOPLEFT", strip, "TOPLEFT", left + inset, -(HEAD_H - HEAD_LINE - 2))
  line:SetSize(right - left - inset, 1)
  line:SetColorTexture(0.75, 0.6, 0.3, 0.45)
end

-- Your Skinning or your level under the list: a label, a bar, a number; hover for more.
local function Gauge(parent, x, icon, tip)
  local g = CreateFrame("Frame", nil, parent)
  g:SetPoint("LEFT", parent, "LEFT", x, 0)
  g:SetSize(BAR_W + 150, 22)
  g:EnableMouse(true)
  if icon then
    g.icon = ns.SlotIcon(g, 18)
    g.icon:SetPoint("LEFT", 1, 0)
    g.icon:SetTexture(icon)
  end
  g.label = Text(g, "GameFontNormal")
  g.label:SetPoint("LEFT", icon and 26 or 0, 0)
  g.bar = Bar(g, BAR_W)
  g.bar:SetPoint("LEFT", icon and 100 or 74, 0)
  g.value = Text(g)
  g.value:SetPoint("LEFT", g.bar, "RIGHT", 8, 0)
  g:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    ns.Run("tooltip", tip, GameTooltip)
    GameTooltip:Show()
  end)
  g:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return g
end

local function SkinTip(tip)
  local skill, max = B.Skinning()
  tip:AddLine("Skinning", 1, 0.82, 0)
  if not skill or skill == 0 then
    tip:AddLine("You don't have Skinning: skins aren't counted in what a kill is worth.", 1, 1, 1, true)
    return
  end
  tip:AddLine(string.format("%d of %d. You can skin beasts up to level %d (level x 5).", skill, max or skill, math.floor(skill / 5)), 1, 1, 1, true)
  if max and skill >= max then tip:AddLine("At the top of your rank: train the next one to go on.", 1, 0.5, 0.25, true) end
end

local function XPTip(tip)
  local level = ns.Level()
  local xp, max = Try(UnitXP, "player"), Try(UnitXPMax, "player")
  tip:AddLine("Level " .. level, 1, 0.82, 0)
  if type(xp) == "number" and type(max) == "number" and max > 0 then
    tip:AddLine(string.format("%s of %s XP: %s to level %d.", Thousands(xp), Thousands(max), Thousands(max - xp), level + 1), 1, 1, 1, true)
    local rested = Try(GetXPExhaustion)
    if type(rested) == "number" and rested > 0 then tip:AddLine(Thousands(rested) .. " rested XP.", 0.4, 0.75, 1) end
  end
end

local function SavePlace(frame)
  local ui = UIState()
  local left, top = frame:GetLeft(), frame:GetTop()
  if ui and left and top then
    ui.pos = { left, top - (UIParent:GetHeight() or 0) }
    ui.height = math.floor((frame:GetHeight() or DEFAULT_H) + 0.5)
  end
end

local function Build()
  if window then return window end
  local ui = UIState()
  local height = ui and type(ui.height) == "number" and math.max(MIN_H, math.min(MAX_H, ui.height)) or DEFAULT_H
  local frame = CreateFrame("Frame", "SkinToWinFrame", UIParent, "PortraitFrameTemplate")
  frame:SetSize(WIDTH, height)
  frame:SetFrameStrata("MEDIUM")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SavePlace(self)
  end)
  if type(frame.CloseButton) == "table" and frame.CloseButton.HookScript then
    frame.CloseButton:HookScript("OnClick", function() if UIState() then UIState().open = false end end)
  end
  if frame.SetTitle then frame:SetTitle("Skin to Win") end
  if frame.SetPortraitToAsset then pcall(frame.SetPortraitToAsset, frame, ns.ICON) end
  ns.Stone(frame)

  -- The beast you hunt, and what to do about it
  local pins = SmallButton(frame, "Pins: on", 76)
  pins:SetPoint("TOPRIGHT", -14, -32)
  pins:SetScript("OnClick", function() ns.TogglePins() end)
  Tip(pins, "Map pins", function() return "The beast you're hunting on the world map and minimap: " .. (ns.PinsOn() and "shown. Click to hide them." or "hidden. Click to show them.") end)
  frame.pinsButton = pins
  local macro = SmallButton(frame, "Target macro", 100)
  macro:SetPoint("RIGHT", pins, "LEFT", -4, 0)
  macro:SetScript("OnClick", function() ns.Macro.Pickup() end)
  Tip(macro, "Skin Target macro", "Click, then click an empty action bar slot to put it there. It keeps a live enemy you've already targeted; otherwise it targets the beast you're hunting by name (from a corpse of it, the next one). Then it puts a skull over the target, sends your pet at it and starts your attack (Auto Shot for a hunter). It follows the beast you pick. It's in your character macros as \"Skin Target\".")
  local go = SmallButton(frame, "Arrow to spot", 100)
  go:SetPoint("RIGHT", macro, "LEFT", -4, 0)
  go:SetScript("OnClick", function() ns.GoTarget() end)
  Tip(go, "Arrow to the best spot", "An arrow to where the beast you're hunting stands thickest (of its three best spots, the nearest one that's close to as good). Click again to stop.")
  frame.hunting = Text(frame, "GameFontHighlight")
  frame.hunting:SetPoint("TOPLEFT", 70, -36)
  frame.hunting:SetPoint("RIGHT", go, "LEFT", -10, 0)
  frame.hunting:SetJustifyH("LEFT")

  -- Tabs, the tally, and the Options tab
  frame.tabs = {}
  local tabX = 12
  for _, spec in ipairs({ { key = "all", label = "All beasts" }, { key = "quests", label = "With quests" } }) do
    local tab = TabButton(frame, spec.label, function() return ns.ListOptions().tab == spec.key end,
      function() SetPref("tab", spec.key ~= "all" and spec.key or nil) end)
    tab:SetPoint("TOPLEFT", tabX, -(TOP - TAB_H - 4))
    tab.key = spec.key
    frame.tabs[#frame.tabs + 1] = tab
    tabX = tabX + (tab:GetWidth() or 80) + TAB_GAP
  end
  local options
  options = TabButton(frame, "Options", function() return frame.options and frame.options:IsShown() end, function()
    if frame.options:IsShown() then frame.options:Hide() else frame.options:Show() end
    options:Paint()
  end)
  options:SetPoint("TOPRIGHT", -12, -(TOP - TAB_H - 4))
  frame.options = Options(frame, options)
  frame.optionsTab = options
  frame.tally = Text(frame)
  frame.tally:SetPoint("RIGHT", options, "LEFT", -10, -2)
  frame.tally:SetJustifyH("RIGHT")
  frame.tally:SetTextColor(0.7, 0.7, 0.7)
  local about = CreateFrame("Frame", nil, frame)
  about:SetPoint("TOPRIGHT", frame.tally, "TOPRIGHT", 0, 4)
  about:SetPoint("BOTTOMRIGHT", frame.tally, "BOTTOMRIGHT", 0, -4)
  about:SetWidth(200)
  about:EnableMouse(true)
  Tip(about, "Where the numbers come from", AboutText)

  -- The sheet: headings, the list, then your Skinning and your level
  local inset = ns.Sheet(frame)
  inset:SetPoint("TOPLEFT", 8, -TOP)
  inset:SetPoint("BOTTOMRIGHT", -8, 10)
  local strip = CreateFrame("Frame", nil, inset)
  strip:SetPoint("TOPLEFT", 6, -6)
  strip:SetSize(ROW_WIDTH, HEAD_H)
  local band = ns.Band(strip)
  band:SetPoint("TOPLEFT", 0, 0)
  band:SetPoint("BOTTOMRIGHT", inset, "TOPRIGHT", -6, -6 - HEAD_H)
  frame.heads = {}
  for _, col in ipairs(COLS) do
    if col.sort then frame.heads[#frame.heads + 1] = MakeHead(strip, col) end
  end
  local skinHead = Text(strip, "GameFontNormalSmall", "OVERLAY")
  skinHead:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", COLS.skin.x, 4)
  skinHead:SetText(COLS.skin.label)
  skinHead:SetTextColor(0.85, 0.7, 0.35)
  MakeGroup(strip)

  local scroll = CreateFrame("ScrollFrame", nil, inset, "ScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 6, -(6 + HEAD_H + 2))
  scroll:SetPoint("BOTTOMRIGHT", -28, 6 + FOOT_H)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(ROW_WIDTH, 10)
  scroll:SetScrollChild(content)
  frame.content, frame.scroll = content, scroll
  frame.pinLine = content:CreateTexture(nil, "ARTWORK")
  frame.pinLine:SetSize(ROW_WIDTH - 40, 7)
  Art(frame.pinLine, ART.divider, nil, 0.6, 0.45, 0.2, 0.6)
  frame.empty = content:CreateFontString(nil, "ARTWORK", "GameFontDisable")
  frame.empty:SetPoint("TOP", 0, -24)
  frame.empty:SetWidth(ROW_WIDTH - 60)
  frame.empty:SetWordWrap(true)

  local foot = CreateFrame("Frame", nil, inset)
  foot:SetPoint("BOTTOMLEFT", 6, 6)
  foot:SetSize(ROW_WIDTH, FOOT_H)
  local footLine = foot:CreateTexture(nil, "ARTWORK")
  footLine:SetPoint("TOPLEFT", 14, 1)
  footLine:SetPoint("TOPRIGHT", inset, "BOTTOMRIGHT", -20, 6 + FOOT_H + 1)
  footLine:SetHeight(7)
  Art(footLine, ART.divider, nil, 0.6, 0.45, 0.2, 0.6)
  local card = CreateFrame("Frame", nil, foot)
  card:SetPoint("BOTTOMLEFT", 0, 4)
  card:SetSize(ROW_WIDTH, 28)
  local cardArt = card:CreateTexture(nil, "BACKGROUND")
  cardArt:SetAllPoints()
  Art(cardArt, ART.row, 8, 1, 1, 1, 0.03)
  frame.skill = Gauge(card, COLS.icon.x, ns.ICON, SkinTip)
  frame.skill.label:SetText("Skinning")
  frame.level = Gauge(card, COLS.skin.x - 40, nil, XPTip)

  -- Taller or shorter: drag the corner
  if frame.SetResizable then
    frame:SetResizable(true)
    if frame.SetResizeBounds then frame:SetResizeBounds(WIDTH, MIN_H, WIDTH, MAX_H) end
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    if grip.SetFrameLevel and frame.GetFrameLevel then grip:SetFrameLevel((frame:GetFrameLevel() or 1) + 60) end
    grip:SetNormalTexture([[Interface\ChatFrame\UI-ChatIM-SizeGrabber-Up]])
    grip:SetHighlightTexture([[Interface\ChatFrame\UI-ChatIM-SizeGrabber-Highlight]])
    grip:SetPushedTexture([[Interface\ChatFrame\UI-ChatIM-SizeGrabber-Down]])
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOM") end)
    grip:SetScript("OnMouseUp", function()
      frame:StopMovingOrSizing()
      SavePlace(frame)
    end)
    Tip(grip, "Height", "Drag to make the list taller or shorter.")
  end

  frame:SetScript("OnHide", function()
    frame.options:Hide()
    ns.QuestGuide.FollowMain(false)
  end)
  frame:Hide()
  window = frame
  return frame
end

----------------------------------------------------------------------
-- Filling it in
----------------------------------------------------------------------

local function PaintGauges(frame)
  local skill, max = B.Skinning()
  local g = frame.skill
  if not skill or skill == 0 then
    g.bar:Set(0)
    g.value:SetText(skill == 0 and "|cff888888none|r" or "|cff888888?|r")
  else
    max = max or skill
    g.bar:Set(max > 0 and skill / max or 0, skill >= max and ART.barWhite or ART.barGreen, 1, 0.82, 0.2)
    g.value:SetText(skill .. " |cff8c8c8c/ " .. max .. "|r")
  end
  local level = ns.Level()
  local xp, xpMax = Try(UnitXP, "player"), Try(UnitXPMax, "player")
  frame.level.label:SetText("Level " .. level)
  if type(xp) == "number" and type(xpMax) == "number" and xpMax > 0 then
    frame.level.bar:Set(xp / xpMax, ART.barWhite, 0.62, 0.38, 1)
    frame.level.value:SetText(math.floor(xp / xpMax * 100) .. "% |cff8c8c8cto " .. (level + 1) .. "|r")
  else
    frame.level.bar:Set(1, ART.barWhite, 0.62, 0.38, 1)
    frame.level.value:SetText("")
  end
end

function ns.RefreshWindow()
  if not (window and window:IsShown()) then return end
  local opts = ns.ListOptions()
  local skill = B.Skinning()
  local all, low, high = B.Rows(opts)
  local Q = ns.Quests

  -- the tab: every beast, or only those with a quest
  local list, withQuests = {}, 0
  for _, r in ipairs(all) do
    local has = Q.Mark(r.beast.npc) ~= nil
    if has then withQuests = withQuests + 1 end
    if opts.tab == "all" or has then list[#list + 1] = r end
  end
  -- the column it's sorted by: Beasts.lua ranks the numbers, biggest first; names and zones here
  if opts.by == "name" or opts.by == "zone" then
    local function Key(r) return opts.by == "name" and r.beast.name or (B.ZoneNames(r.beast)[1] or "~") end
    table.sort(list, function(a, b)
      local x, y = Key(a), Key(b)
      if x ~= y then
        if opts.flip then return x > y end
        return x < y
      end
      if a.hour ~= b.hour then return a.hour > b.hour end
      return a.beast.npc < b.beast.npc
    end)
  elseif opts.flip then
    local n = #list
    for i = 1, math.floor(n / 2) do list[i], list[n - i + 1] = list[n - i + 1], list[i] end
  end
  -- the beast you hunt on top
  local target = ns.Target()
  local huntedAt
  if target then
    for i, r in ipairs(list) do
      if r.beast.npc == target.npc then huntedAt = i break end
    end
    if huntedAt and huntedAt > 1 then table.insert(list, 1, table.remove(list, huntedAt)) end
  end

  -- the header
  if target then
    window.hunting:SetText("Hunting  " .. Hex(ns.LevelColor(target.max)) .. target.name .. "|r")
  else
    window.hunting:SetText("|cff8c8c8cClick a beast to hunt it.|r")
  end
  window.pinsButton:SetText(ns.PinsOn() and "Pins: on" or "Pins: off")
  for _, tab in ipairs(window.tabs) do
    tab.empty = tab.key == "quests" and withQuests == 0
    tab:Paint()
  end
  window.optionsTab:Paint()
  window.options:Sync()
  window.tally:SetText(opts.tab == "all" and string.format("%d beasts · level %d to %d", #all, low, high)
    or string.format("%d of %d beasts", #list, #all))
  local questText
  if Q.Ready() then
    local now = 0
    for _, r in ipairs(all) do if Q.Mark(r.beast.npc) == "now" then now = now + 1 end end
    questText = string.format("Quests: %d beasts here have one you can do now, %d more later. Click the ! on a beast for the way.", now, withQuests - now)
  elseif Q.total then
    questText = string.format("Reading quests from QuestieDB: %d of %d...", Q.done or 0, Q.total)
  else
    questText = "Quests: waiting for QuestieDB."
  end
  window.about = { low = low, high = high, quests = questText }
  for _, h in ipairs(window.heads) do
    local on = h.col.sort == opts.by
    h.label:SetTextColor(on and 1 or 0.85, on and 1 or 0.7, on and 1 or 0.35)
    h.arrow:SetShown(on)
    if on and h.arrowInfo then
      local a = h.arrowInfo -- the art points down: biggest (or A) first
      local down = NUMERIC[opts.by] and not opts.flip or (not NUMERIC[opts.by] and opts.flip)
      h.arrow:SetTexCoord(a.leftTexCoord, a.rightTexCoord, down and a.topTexCoord or a.bottomTexCoord, down and a.bottomTexCoord or a.topTexCoord)
    end
  end
  PaintGauges(window)

  -- the rows
  local y = 0
  for i, r in ipairs(list) do
    local row = rows[i]
    if not row then
      row = NewRow(window.content)
      rows[i] = row
    end
    if i == 2 and huntedAt then y = y - PIN_GAP end
    FillRow(row, r, huntedAt and i == 1, opts.by)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", window.content, "TOPLEFT", 0, y)
    row:Show()
    y = y - ROW_H - ROW_GAP
  end
  for i = #list + 1, #rows do rows[i]:Hide() end
  if huntedAt and #list > 1 then
    window.pinLine:ClearAllPoints()
    window.pinLine:SetPoint("TOP", window.content, "TOP", 0, -(ROW_H + ROW_GAP) - 1)
    window.pinLine:Show()
  else
    window.pinLine:Hide()
  end
  if #list == 0 then
    local text
    if not B.All()[1] then text = "No beast data: SkinToWin/Data.lua is missing."
    elseif opts.tab == "quests" and #all > 0 then text = Q.Ready() and "None of these beasts has a quest for you." or "Reading quests..."
    elseif skill == 0 then text = "No skinnable beast in this level range."
    else text = "No skinnable beast in this level range that your Skinning can skin. In Options, list the ones you can't skin yet or more levels above you." end
    window.empty:SetText(text)
    window.empty:Show()
    y = -60
  else
    window.empty:Hide()
  end
  window.content:SetHeight(-y + 8)
end

local function Show()
  local frame = Build()
  frame:ClearAllPoints()
  local pos = UIState() and UIState().pos
  if type(pos) == "table" and type(pos[1]) == "number" and type(pos[2]) == "number" then
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", pos[1], pos[2])
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  end
  frame:Show()
  ns.Quests.Start()
  ns.RefreshWindow()
  ns.QuestGuide.FollowMain(true)
end

function ns.Toggle()
  if window and window:IsShown() then
    window:Hide()
    if UIState() then UIState().open = false end
    return
  end
  if UIState() then UIState().open = true end
  Show()
end

-- An open window comes back at login and /reload; the level and Skinning bars follow the game.
ns.On("PLAYER_LOGIN", function()
  if UIState() and UIState().open and C_Timer then
    C_Timer.After(1, function() ns.Run("show", Show) end)
  end
end)
for _, ev in ipairs({ "PLAYER_XP_UPDATE", "SKILL_LINES_CHANGED" }) do
  ns.On(ev, function()
    if window and window:IsShown() then ns.Later("gauges", 0.5, function() PaintGauges(window) end) end
  end)
end
