-- The window: every skinnable beast in your level range, ranked by what a kill is worth (or by XP, level,
-- spawn points). The three best for money have their worth in gold, the three best for XP their XP in
-- blue. Click a beast to hunt it: its spawn points and best spots go on the map and the "Skin Target"
-- macro follows it; click it again to stop. Shift-click: an arrow to its best spot.
--
-- Opened and closed only by hand (minimap button, /skin, its X); where you put it and whether it was
-- open are kept, and an open window comes back at login.

local _, ns = ...

local Try = ns.Try
local B = ns.Beasts

local WIDTH, HEIGHT = 680, 534
local ROW_WIDTH = WIDTH - 66
local ROW_HEIGHT = 34
local COL_ROUND, COL_PROFIT, COL_XP, COL_SPOT = 80, 66, 46, 36
-- right edges of the columns, from the row's right
local R_SPOT, R_XP = 2, 2 + COL_SPOT + 6
local R_PROFIT = R_XP + COL_XP + 6
local R_ROUND = R_PROFIT + COL_PROFIT + 6

local window, rows = nil, {}

local function UIState() return ns.db and ns.db.ui end

local function Prefs()
  local c = ns.Char()
  if not c then return {} end
  c.prefs = type(c.prefs) == "table" and c.prefs or {}
  return c.prefs
end

function ns.ListOptions()
  local p = Prefs()
  return { sort = (p.sort and B.SORT_NAME[p.sort]) and p.sort or "hour", over = p.over or 3, hours = p.hours or B.FARM_HOURS, elites = p.elites and true or false,
    unskinnable = p.unskinnable and true or false }
end

local function SetPref(key, value)
  Prefs()[key] = value
  ns.RefreshWindow()
end

----------------------------------------------------------------------
-- Words for a row
----------------------------------------------------------------------

local function Short(name)
  return (name:gsub(" Leather$", ""):gsub("^Ruined Leather Scraps$", "Scraps"))
end

local function Summary(row)
  local skins, drops = {}, {}
  for _, l in ipairs(row.lines) do
    local it = B.Item(l.item)
    if l.skin then
      if #skins < 2 then skins[#skins + 1] = (#skins == 0 and it.name or Short(it.name)) .. " " .. ns.Pct(l.chance) end
    elseif #drops < 2 and l.value >= 1 then
      drops[#drops + 1] = it.name .. " " .. ns.Pct(l.chance)
    end
  end
  local zones = B.ZoneNames(row.beast)
  local parts = {}
  if zones[1] then parts[#parts + 1] = zones[1] .. (#zones > 1 and (" +" .. (#zones - 1)) or "") end
  if #skins > 0 then parts[#parts + 1] = (row.canSkin and "" or "|cffff4040can't skin:|r ") .. table.concat(skins, ", ") end
  if #drops > 0 then parts[#parts + 1] = table.concat(drops, ", ") end
  return table.concat(parts, "  ·  ")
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

local function Thousands(n)
  n = math.floor(n or 0)
  if n >= 1000 then return string.format("%d,%03d", math.floor(n / 1000), n % 1000) end
  return tostring(n)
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
  row:SetSize(ROW_WIDTH, ROW_HEIGHT)
  row:EnableMouse(true)
  if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp") end
  local glow = row:CreateTexture(nil, "HIGHLIGHT")
  glow:SetAllPoints()
  glow:SetColorTexture(1, 1, 1, 0.08)
  row.picked = row:CreateTexture(nil, "BACKGROUND")
  row.picked:SetAllPoints()
  row.picked:SetColorTexture(1, 0.82, 0, 0.14)
  row:SetScript("OnClick", RowClick)
  row:SetScript("OnEnter", RowEnter)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(26, 26)
  row.icon:SetPoint("TOPLEFT", 2, -4)
  -- The quest mark on the icon's corner, the game's own quest-giver "!": click it for the quest guide.
  local mark = CreateFrame("Button", nil, row)
  mark:SetSize(20, 20)
  mark:SetPoint("TOPLEFT", 14, 2)
  if mark.SetFrameLevel and row.GetFrameLevel then mark:SetFrameLevel((row:GetFrameLevel() or 1) + 2) end
  if mark.RegisterForClicks then mark:RegisterForClicks("LeftButtonUp") end
  mark.icon = mark:CreateTexture(nil, "OVERLAY")
  mark.icon:SetAllPoints()
  mark.icon:SetTexture([[Interface\GossipFrame\AvailableQuestIcon]])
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
  local textWidth = ROW_WIDTH - 36 - R_ROUND - COL_ROUND - 6
  row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.name:SetJustifyH("LEFT")
  row.name:SetPoint("TOPLEFT", 34, -4)
  row.name:SetWidth(textWidth)
  row.name:SetWordWrap(false)
  row.sub = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.sub:SetJustifyH("LEFT")
  row.sub:SetPoint("TOPLEFT", 34, -19)
  row.sub:SetWidth(textWidth)
  row.sub:SetWordWrap(false)
  row.sub:SetTextColor(0.75, 0.75, 0.75)
  local function Col(font, right, width)
    local f = row:CreateFontString(nil, "OVERLAY", font)
    f:SetJustifyH("RIGHT")
    f:SetPoint("TOPRIGHT", -right, -10)
    f:SetWidth(width)
    return f
  end
  row.spot = Col("GameFontHighlightSmall", R_SPOT, COL_SPOT)
  row.xp = Col("GameFontHighlightSmall", R_XP, COL_XP)
  row.profit = Col("GameFontHighlightSmall", R_PROFIT, COL_PROFIT)
  row.hour = Col("GameFontHighlight", R_ROUND, COL_ROUND)
  return row
end

local function FillRow(row, r, picked)
  row.row = r
  local b = r.beast
  local cr, cg, cb = ns.LevelColor(b.max)
  row.icon:SetTexture(Icon(r))
  row.icon:SetDesaturated(not r.canSkin)
  row.name:SetText(b.name .. "  |cffbbbbbb" .. ns.LevelText(b) .. "|r")
  row.name:SetTextColor(cr, cg, cb)
  row.sub:SetText(Summary(r))
  local est = (r.how and r.how.from ~= "yours") and "|cff888888~|r" or ""
  row.hour:SetText(r.kph > 0 and (est .. ns.Coins(r.hour)) or "|cff888888?|r")
  if r.topHour then row.hour:SetTextColor(1, 0.82, 0) else row.hour:SetTextColor(1, 1, 1) end
  row.profit:SetText(ns.Coins(r.worth))
  if r.topWorth then row.profit:SetTextColor(1, 0.82, 0) else row.profit:SetTextColor(0.85, 0.85, 0.85) end
  local xph = r.xpHour or 0
  local xpText = xph >= 10000 and string.format("%.1fk", xph / 1000) or Thousands(xph)
  row.xp:SetText(r.xp <= 0 and "|cff888888grey|r" or (r.kph <= 0 and "|cff888888?|r")
    or (xpText .. (r.xpFrom == "yours" and "" or "|cff888888*|r")))
  if r.topXP then row.xp:SetTextColor(0.4, 0.75, 1) else row.xp:SetTextColor(0.85, 0.85, 0.85) end
  row.spot:SetText(r.spot > 0 and tostring(r.spot) or "|cff888888?|r")
  if picked then row.picked:Show() else row.picked:Hide() end
  local q = ns.Quests.Mark(b.npc)
  if q then
    row.mark.icon:SetDesaturated(q ~= "now")
    row.mark.icon:SetAlpha(q == "now" and 1 or 0.6)
    row.mark:Show()
  else
    row.mark:Hide()
  end
end

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------

local function SmallButton(parent, text, width)
  local ok, b = pcall(CreateFrame, "Button", nil, parent, "SharedButtonSmallTemplate")
  if not ok or not b then b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate") end
  b:SetSize(width, 22)
  b:SetText(text)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local function Tip(button, title, text)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title)
    if text then GameTooltip:AddLine(type(text) == "function" and text() or text, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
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
  c:SetScript("OnLeave", function() GameTooltip:Hide() end)
  c.Sync = function(self) self:SetChecked(get()) end
  return c
end

local function Build()
  if window then return window end
  local frame = CreateFrame("Frame", "SkinToWinFrame", UIParent, "PortraitFrameTemplate")
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetFrameStrata("MEDIUM")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local left, top = self:GetLeft(), self:GetTop()
    if UIState() and left and top then UIState().pos = { left, top - (UIParent:GetHeight() or 0) } end
  end)
  if type(frame.CloseButton) == "table" and frame.CloseButton.HookScript then
    frame.CloseButton:HookScript("OnClick", function() if UIState() then UIState().open = false end end)
  end
  if frame.SetTitle then frame:SetTitle("Skin to Win") end
  if frame.SetPortraitToAsset then pcall(frame.SetPortraitToAsset, frame, ns.ICON) end

  frame.summary = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  frame.summary:SetPoint("TOPLEFT", 64, -32)
  frame.summary:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
  frame.summary:SetJustifyH("LEFT")
  frame.prices = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  frame.prices:SetPoint("TOPLEFT", 64, -48)
  frame.prices:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
  frame.prices:SetJustifyH("LEFT")
  frame.prices:SetTextColor(0.7, 0.7, 0.7)
  frame.quests = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  frame.quests:SetPoint("TOPLEFT", 64, -60)
  frame.quests:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
  frame.quests:SetJustifyH("LEFT")
  frame.quests:SetTextColor(1, 0.82, 0)

  -- Sort buttons
  local label = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  label:SetPoint("TOPLEFT", 16, -86)
  label:SetText("Rank by:")
  frame.sorts = {}
  local x = 64
  for _, key in ipairs(B.SORTS) do
    local b = SmallButton(frame, B.SORT_NAME[key], 70)
    b:SetPoint("TOPLEFT", x, -82)
    b:SetScript("OnClick", function() SetPref("sort", key) end)
    Tip(b, "Rank by " .. B.SORT_NAME[key]:lower(), ({
      hour = "Gold an hour at its best spot: a kill's worth times kills an hour. Kills an hour: your own pace with this beast once you've timed 10 kills, else your pace overall (or 30 s a kill) longer for higher levels, plus the walk between its beasts, and never more than its beasts can respawn (each every 5 minutes). ~ = an estimate.",
      profit = "What a kill is likely worth: every skin and drop (no world BoEs) at its chance, at your auction house's price after the cut, or the vendor's when that pays more.",
      xp = "XP an hour at its best spot (XP a kill times kills an hour). A * means the XP a kill is Classic's formula (an estimate) until you've killed one at this level. The three best are in blue.",
      level = "Highest level first.",
      spot = "Most beasts within 150 yd of its best spot first (QuestieDB's spawn points, those closer than 25 yd taken as one beast): less running between kills. ? = QuestieDB doesn't know where it spawns.",
    })[key])
    frame.sorts[key] = b
    x = x + 72
  end

  -- How far above your level
  local over = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  over:SetPoint("TOPLEFT", x + 12, -86)
  frame.over = over
  local minus = SmallButton(frame, "-", 22)
  minus:SetPoint("LEFT", over, "RIGHT", 4, 0)
  minus:SetScript("OnClick", function() SetPref("over", math.max(0, ns.ListOptions().over - 1)) end)
  Tip(minus, "Fewer levels above yours")
  local plus = SmallButton(frame, "+", 22)
  plus:SetPoint("LEFT", minus, "RIGHT", 2, 0)
  plus:SetScript("OnClick", function() SetPref("over", math.min(10, ns.ListOptions().over + 1)) end)
  Tip(plus, "More levels above yours")

  frame.elites = Check(frame, "Rares and elites", "List rare and elite beasts too. Rares are one at a time with a long respawn; elites are slower to kill (their XP is doubled).",
    function() return ns.ListOptions().elites end, function(on) SetPref("elites", on) end)
  if frame.elites then frame.elites:SetPoint("TOPLEFT", 16, -106) end
  frame.unskinnable = Check(frame, "Ones I can't skin yet", "List beasts your Skinning is too low for (their skins aren't counted in the worth).",
    function() return ns.ListOptions().unskinnable end, function(on) SetPref("unskinnable", on) end)
  if frame.unskinnable then frame.unskinnable:SetPoint("TOPLEFT", 140, -106) end

  -- Hours you farm a day: how much of a slow seller the auction house takes from you each hour
  local hours = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  hours:SetPoint("TOPLEFT", 330, -110)
  frame.hours = hours
  local hMinus = SmallButton(frame, "-", 22)
  hMinus:SetPoint("LEFT", hours, "RIGHT", 4, 0)
  hMinus:SetScript("OnClick", function() SetPref("hours", math.max(1, ns.ListOptions().hours - 1)) end)
  local hPlus = SmallButton(frame, "+", 22)
  hPlus:SetPoint("LEFT", hMinus, "RIGHT", 2, 0)
  hPlus:SetScript("OnClick", function() SetPref("hours", math.min(12, ns.ListOptions().hours + 1)) end)
  local hoursTip = "Some things sell slowly: your auction house buys only about 54 Scorpid Scales or 80 Tiger Meat a day. Per hour counts each at the auction price only up to half of what your house buys a day, spread over the hours you farm; the rest at what a vendor pays. Leather sells by the hundred and isn't held back."
  Tip(hMinus, "Hours you farm a day", hoursTip)
  Tip(hPlus, "Hours you farm a day", hoursTip)

  -- Column headings
  local function Head(text, right, width)
    local h = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    h:SetJustifyH("RIGHT")
    h:SetWidth(width)
    h:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(right + 50), -112)
    h:SetText(text)
    return h
  end
  Head("Spot", R_SPOT, COL_SPOT)
  Head("XP/h", R_XP, COL_XP)
  Head("A kill", R_PROFIT, COL_PROFIT)
  Head("Per hour", R_ROUND, COL_ROUND)

  local inset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
  inset:SetPoint("TOPLEFT", 10, -128)
  inset:SetPoint("BOTTOMRIGHT", -10, 34)
  local scroll = CreateFrame("ScrollFrame", nil, inset, "ScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 6, -6)
  scroll:SetPoint("BOTTOMRIGHT", -28, 6)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(ROW_WIDTH, 10)
  scroll:SetScrollChild(content)
  frame.content, frame.scroll = content, scroll
  frame.empty = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  frame.empty:SetPoint("TOPLEFT", 8, -8)
  frame.empty:SetWidth(ROW_WIDTH - 16)
  frame.empty:SetJustifyH("LEFT")
  frame.empty:SetWordWrap(true)

  -- Footer
  local go = SmallButton(frame, "Arrow to spot", 110)
  go:SetPoint("BOTTOMLEFT", 12, 8)
  go:SetScript("OnClick", function() ns.GoTarget() end)
  Tip(go, "Arrow to the best spot", "An arrow to where the beast you're hunting stands thickest (of its three best spots, the nearest one that's close to as good). Click again to stop.")
  local macro = SmallButton(frame, "Target macro", 110)
  macro:SetPoint("LEFT", go, "RIGHT", 4, 0)
  macro:SetScript("OnClick", function() ns.Macro.Pickup() end)
  Tip(macro, "Skin Target macro", "Click, then click an empty action bar slot to put it there. It keeps a live enemy you've already targeted; otherwise it targets the beast you're hunting by name (from a corpse of it, the next one). Then it puts a skull over the target, sends your pet at it and starts your attack (Auto Shot for a hunter). It follows the beast you pick. It's in your character macros as \"Skin Target\".")
  local pins = SmallButton(frame, "Map pins", 90)
  pins:SetPoint("BOTTOMRIGHT", -12, 8)
  pins:SetScript("OnClick", function() ns.TogglePins() end)
  Tip(pins, "Map pins", function() return "The beast you're hunting on the world map and minimap: " .. (ns.PinsOn() and "shown. Click to hide them." or "hidden. Click to show them.") end)
  frame.pinsButton = pins
  frame.hunting = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  frame.hunting:SetPoint("LEFT", macro, "RIGHT", 10, 0)
  frame.hunting:SetPoint("RIGHT", pins, "LEFT", -8, 0)
  frame.hunting:SetJustifyH("LEFT")
  frame.hunting:SetWordWrap(false)

  frame:SetScript("OnHide", function() ns.QuestGuide.FollowMain(false) end)
  frame:Hide()
  window = frame
  return frame
end

function ns.RefreshWindow()
  if not (window and window:IsShown()) then return end
  local opts = ns.ListOptions()
  local level, skill = ns.Level(), B.Skinning()
  local list, low, high = B.Rows(opts)
  local skillText = skill == nil and "Skinning ?" or (skill == 0 and "no Skinning" or ("Skinning " .. skill))
  window.summary:SetText(string.format("Level %d · %s · beasts level %d to %d · %d listed", level, skillText, low, high, #list))
  window.prices:SetText(PricesLine() .. " · chances: Wowhead's Forever loot counts, then your own")
  -- quests: how many listed beasts have one, or how far the reading has got
  local Q = ns.Quests
  local questText
  if Q.Ready() then
    local now, later = 0, 0
    for _, r in ipairs(list) do
      local m = Q.Mark(r.beast.npc)
      if m == "now" then now = now + 1 elseif m == "later" then later = later + 1 end
    end
    questText = string.format("|TInterface\\GossipFrame\\AvailableQuestIcon:14|t quests: %d beasts here have one you can do now, %d later. Click the icon on a beast for its guide.", now, later)
  elseif Q.total then
    questText = string.format("Reading quests from QuestieDB: %d of %d...", Q.done or 0, Q.total)
  else
    questText = "Quests: waiting for QuestieDB."
  end
  window.quests:SetText(questText)
  window.over:SetText("Up to " .. opts.over .. " above you:")
  window.hours:SetText("Farm " .. opts.hours .. " h a day:")
  for key, b in pairs(window.sorts) do
    if key == opts.sort then b:LockHighlight() else b:UnlockHighlight() end
  end
  if window.elites then window.elites:Sync() end
  if window.unskinnable then window.unskinnable:Sync() end
  window.pinsButton:SetText(ns.PinsOn() and "Pins: on" or "Pins: off")

  local target = ns.Target()
  if target then
    local r, g, bl = ns.LevelColor(target.max)
    window.hunting:SetText(string.format("Hunting: |cff%02x%02x%02x%s|r", math.floor(r * 255), math.floor(g * 255), math.floor(bl * 255), target.name))
  else
    window.hunting:SetText("|cff888888Click a beast to hunt it.|r")
  end

  local y = 0
  for i, r in ipairs(list) do
    local row = rows[i]
    if not row then
      row = NewRow(window.content)
      rows[i] = row
    end
    FillRow(row, r, target and target.npc == r.beast.npc)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", window.content, "TOPLEFT", 0, y)
    row:Show()
    y = y - ROW_HEIGHT - 2
  end
  for i = #list + 1, #rows do rows[i]:Hide() end
  if #list == 0 then
    window.empty:SetText(B.All()[1] and "No skinnable beast in this level range" .. (skill == 0 and "." or " that your Skinning can skin. Tick \"Ones I can't skin yet\" or raise the levels above you.")
      or "No beast data: SkinToWin/Data.lua is missing.")
    window.empty:Show()
    y = -40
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

-- An open window comes back at login and /reload.
ns.On("PLAYER_LOGIN", function()
  if UIState() and UIState().open and C_Timer then
    C_Timer.After(1, function() ns.Run("show", Show) end)
  end
end)
