-- The window: every skinning area in the game, at every level, as one sheet (2026-12-05, the user: "lets do a
-- way with my level range tracking. so this is a comprehensive guide which lists all potential skinning
-- farming spots ranked by leather per hour for each leather type. (still show mob level range, though)"), drawn in Forever's own art (the same
-- pieces as Bag Ledger, ns.ART in Core.lua). One line an area: every skinnable beast standing there counted,
-- whatever it is. Columns: the area, levels, where, then one column per skin type (2026-12-05, the user: "THE
-- COLOUMNS SHOULD JUST BE ALL THE DIFFERENT LEATHER TYPES"): how many of it an hour there, for every leather,
-- hide and scale some area gives at least B.TYPE_MIN of an hour (B.SkinTypes), under Leather, Hide
-- and Scales headings; then All. A type's heading picks and ranks the areas by that skin an hour (B.Spots with
-- the item as the goal); All by every skin together (the default); Level, Area and Where sort the list; a
-- second click turns it round. Tabs Leather, Hide and Scales say which group's columns show (every level has
-- about 30 kinds, too many for one screen). The window is as wide as its columns. No quests, gold, XP or sale value (same
-- day: "cut the quest functionality too", "the gold, xp, and leather sale value should be cut"). Click an area
-- to farm it: it sits on top, its middle and spawn points go on the map; click it again to stop. Shift-click:
-- an arrow there. Under the list: your Skinning. The settings are behind the Options tab; the tally line's
-- tooltip says where the numbers come from.
--
-- Opened and closed only by hand (minimap button, /skin, its X); where you put it, its height and whether
-- it was open are kept, and an open window comes back at login.

local _, ns = ...

local Try = ns.Try
local B = ns.Beasts
local ART, Art = ns.ART, ns.Art

local ROW_H, ROW_GAP = 24, 1
local TOP = 92             -- where the sheet starts, below the farming line and the tabs
local HEAD_H = 46          -- the column headings: a line for Leather / Hide / Scales, then two lines of names
local HEAD_LINE = 18       -- a heading's own line, at the bottom of that
local TYPE_HEAD = 26       -- a skin type's heading: two lines
local FOOT_H = 40          -- your Skinning and your level, under the list
local DEFAULT_H, MIN_H, MAX_H = 560, 360, 1200
local PIN_GAP = 9          -- between the area you farm and the rest
local TAB_H, TAB_PAD, TAB_GAP = 30, 18, 4
local TAB_SLICE = { 16, 14, 16, 14 }
local BAR_W = 130

local window, rows = nil, {}

----------------------------------------------------------------------
-- Columns
----------------------------------------------------------------------

local COLS = {
  { key = "icon", width = 20, pad = 6 },
  { key = "name", label = "Area", width = 150, align = "LEFT", sort = "name", pad = 8,
    tip = "Areas, the most skins an hour first. Click one to farm it." },
  { key = "level", label = "Level", width = 42, align = "RIGHT", sort = "level", pad = 4,
    tip = "Colored against your level." },
  { key = "zone", label = "Where", width = 66, align = "LEFT", sort = "zone", pad = 12,
    tip = "The area's middle on the map." },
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
-- One column per skin type, then All; placed by Layout (the window is as wide as they need).
local TYPE_W, TYPE_PAD = 52, 3
local MIN_W = 560          -- the sheet's least width: the header's four buttons and the farming line
local ALL = { key = "skins", label = "All", width = 44, align = "RIGHT", sort = "skins", pad = 12,
  tip = "Skins an hour there, every kind together, from your typical time a kill." }
local KIND_NAME = { "Leather", "Hide", "Scales" }

-- A skin's heading: its name less the word its group says ("Heavy" under Leather, "Turtle" under Scales,
-- "Worn Dragon" for Worn Dragonscale).
local function ShortName(item, kind)
  local name = B.Item(item).name or tostring(item)
  local short
  if kind == 1 then short = name:gsub(" Leather", "")
  elseif kind == 2 then short = name:gsub(" Hide", "")
  else short = name:gsub(" ?[Ss]cale$", "") end
  return short ~= "" and short or name
end

local function Layout(types)
  local x = COLS.right
  local cols = {}
  for i, t in ipairs(types) do
    x = x + TYPE_PAD
    cols[i] = { item = t.item, kind = t.kind, most = t.most, x = x, width = TYPE_W, align = "RIGHT", sort = t.item,
      label = ShortName(t.item, t.kind) }
    x = x + TYPE_W
  end
  x = x + ALL.pad
  local all = { x = x, width = ALL.width }
  x = x + ALL.width
  local sig = {}
  for i, c in ipairs(cols) do sig[i] = c.item end
  -- never narrower than the header's buttons and tabs need (no columns yet while it's first worked out)
  return { cols = cols, all = all, width = math.max(x + 10, MIN_W), sig = table.concat(sig, ",") }
end
local layout = Layout({})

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

local SORTS = { skins = true, level = true, name = true, zone = true }
-- skins an hour, a skin type (its item ID) and level start with the biggest
local function Numeric(by) return type(by) == "number" or by == "skins" or by == "level" end

-- `by` is the column the sheet is sorted by: "skins" (all together), a skin's item ID, level, name or zone;
-- `flip` turns it round. `goal` picks the areas: that skin when sorted by one, else skins an hour.
ns.LIST_AREAS = 100 -- areas in the list: the best 100 for the column it's sorted by
function ns.ListOptions()
  local p = Prefs()
  local by = (type(p.sort) == "number" or SORTS[p.sort]) and p.sort or "skins"
  return { goal = type(by) == "number" and by or "skins", by = by, flip = p.flip and true or false,
    every = true, group = KIND_NAME[p.group] and p.group or 1, want = ns.LIST_AREAS,
    elites = p.elites and true or false, unskinnable = p.unskinnable and true or false }
end

local function SetPref(key, value)
  Prefs()[key] = value
  ns.RefreshWindow()
end

-- A heading: sort by it, again to turn it round.
local function SetSort(key)
  local p = Prefs()
  if ns.ListOptions().by == key then
    p.flip = not p.flip or nil
  else
    p.sort, p.flip = key ~= "skins" and key or nil, nil
  end
  ns.Draw()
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

----------------------------------------------------------------------
-- Small parts
----------------------------------------------------------------------

local function Tip(owner, title, text)
  owner:SetScript("OnEnter", function(self)
    if self.Over then self:Over(true) end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(type(title) == "function" and title() or title, 1, 0.82, 0)
    local body = type(text) == "function" and text() or text
    for line in tostring(body or ""):gmatch("[^\n]+") do GameTooltip:AddLine(line, 1, 1, 1, true) end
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
  if self.kind ~= "spot" then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  ns.Run("tooltip", ns.SpotTip, GameTooltip, self.spot)
  local arrow = ns.ArrowId() == self.spot.at and "stop the arrow" or "arrow"
  GameTooltip:AddLine("Click: " .. (ns.IsFarmed(self.spot) and "stop farming it" or "farm it") .. " · Shift-click: " .. arrow
    .. " · Right-click: show on map", 0.4, 0.8, 1)
  GameTooltip:Show()
end

local function RowClick(self, button)
  if self.kind ~= "spot" then return end
  local s = self.spot
  if button == "RightButton" then
    ns.ShowOnMap(s)
  elseif IsShiftKeyDown and IsShiftKeyDown() then
    ns.PointAt(s.at, s, "skinning area")
  else
    ns.SetArea(s)
  end
  if self:IsShown() and self.kind then RowEnter(self) end
end

local function NewRow(parent)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(layout.width, ROW_H)
  row:EnableMouse(true)
  if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  local card = row:CreateTexture(nil, "BACKGROUND")
  card:SetAllPoints()
  Art(card, ART.row, 8, 1, 1, 1, 0.03)
  row.farmed = row:CreateTexture(nil, "BORDER")
  row.farmed:SetAllPoints()
  Art(row.farmed, ART.rowOn, 8, 1, 0.82, 0, 0.10)
  row.farmed:SetAlpha(0.55)
  local glow = row:CreateTexture(nil, "HIGHLIGHT")
  glow:SetAllPoints()
  glow:SetColorTexture(1, 0.9, 0.6, 0.08)
  row:SetScript("OnClick", RowClick)
  row:SetScript("OnEnter", RowEnter)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)

  row.icon = ns.SlotIcon(row, 18)
  row.icon:SetPoint("LEFT", COLS.icon.x + 1, 0)
  row.name = Cell(row, COLS.name, "GameFontHighlight")
  row.level = Cell(row, COLS.level)
  row.zone = Cell(row, COLS.zone)
  row.types = {}
  row.skins = Text(row, "GameFontHighlight", "OVERLAY")
  row.skins:SetJustifyH("RIGHT")
  return row
end

-- A row's skin cells where the layout puts them (made as needed).
local function PlaceCells(row)
  row:SetWidth(layout.width)
  for i, col in ipairs(layout.cols) do
    local fs = row.types[i]
    if not fs then
      fs = Text(row, "GameFontHighlightSmall", "OVERLAY")
      fs:SetJustifyH("RIGHT")
      row.types[i] = fs
    end
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", row, "LEFT", col.x, 0)
    fs:SetWidth(col.width)
    fs:Show()
  end
  for i = #layout.cols + 1, #row.types do row.types[i]:Hide() end
  row.skins:ClearAllPoints()
  row.skins:SetPoint("LEFT", row, "LEFT", layout.all.x, 0)
  row.skins:SetWidth(layout.all.width)
  row.layout = layout.sig
end

local function SkinIcon(item)
  local it = item and B.Item(item)
  if it and it.icon and it.icon ~= 0 then return it.icon end
  local icon = item and GetItemIcon and Try(GetItemIcon, item)
  return icon or ns.ICON
end

local function FillSpot(row, s, farmed, by)
  row.kind, row.spot = "spot", s
  row.farmed:SetShown(farmed and true or false)
  row.icon:SetTexture(SkinIcon(s.skin))
  local zone = (ns.PlaceText(s):match("^(.-) %-?[%d%.]+, %-?[%d%.]+$")) or "?"
  row.name:SetText("|cff8c8c8c" .. (s.list or s.rank or "-") .. "|r  " .. zone)
  row.name:SetTextColor(1, 0.82, 0)
  row.level:SetText(s.min == s.max and tostring(s.min) or (s.min .. "-" .. s.max))
  row.level:SetTextColor(ns.LevelColor(s.max))
  row.zone:SetText(string.format("%.1f, %.1f", s.x, s.y))
  row.zone:SetTextColor(0.85, 0.85, 0.85)
  if row.layout ~= layout.sig then PlaceCells(row) end
  -- each skin an hour; the sorted column brighter, its three best in gold
  for i, col in ipairs(layout.cols) do
    local n = s.skinMix and s.skinMix[col.item] or 0
    local fs = row.types[i]
    fs:SetText(n >= 0.5 and Thousands(n + 0.5) or "|cff5a5a5a-|r")
    if by == col.item then
      if s.top then fs:SetTextColor(1, 0.82, 0) else fs:SetTextColor(1, 1, 1) end
    else
      fs:SetTextColor(0.72, 0.72, 0.72)
    end
  end
  row.skins:SetText(s.skins > 0 and Thousands(s.skins + 0.5) or "|cff8888880|r")
  if by == "skins" and s.top then row.skins:SetTextColor(1, 0.82, 0)
  elseif by == "skins" then row.skins:SetTextColor(1, 1, 1)
  else row.skins:SetTextColor(0.85, 0.85, 0.85) end
end

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------

-- The settings, in a small framed panel under the Options tab: set once, out of the way.
local function Options(frame, anchor)
  local p = CreateFrame("Frame", nil, frame)
  p:SetSize(240, 66)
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
  local elites = Check(p, "Rares and elites", "List rares and elites too.",
    function() return ns.ListOptions().elites end, function(on) SetPref("elites", on) end)
  if elites then elites:SetPoint("TOPLEFT", 12, -12) end
  local unskinnable = Check(p, "Ones I can't skin yet", "List enemies your Skinning is too low for.",
    function() return ns.ListOptions().unskinnable end, function(on) SetPref("unskinnable", on) end)
  if unskinnable then unskinnable:SetPoint("TOPLEFT", 12, -36) end
  p.Sync = function()
    if elites then elites:Sync() end
    if unskinnable then unskinnable:Sync() end
  end
  p:Hide()
  return p
end

-- What's behind the numbers, for the tally's tooltip.
local function AboutText()
  local a = window and window.about or {}
  local lines = {}
  lines[#lines + 1] = string.format("An area: every skinnable enemy within %d yards.", B.RADIUS)
  if (a.spotless or 0) > 0 then lines[#lines + 1] = a.spotless .. " enemies have no known spawn points: not counted." end
  lines[#lines + 1] = ns.PaceLine and ns.PaceLine() or ""
  return table.concat(lines, "\n")
end

local function MakeHead(strip, col, tall)
  local h = CreateFrame("Button", nil, strip)
  h:SetSize(col.width, tall and TYPE_HEAD or HEAD_LINE)
  h:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", col.x, 2)
  h.label = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  h.label:SetJustifyH(col.align)
  if tall then
    h.label:SetWidth(col.width)
    h.label:SetWordWrap(true)
    if h.label.SetJustifyV then h.label:SetJustifyV("BOTTOM") end
  end
  h.label:SetText(col.label)
  h.arrow = h:CreateTexture(nil, "OVERLAY")
  h.arrow:SetSize(9, 9)
  -- Drawn from the art's file, so it can be turned over with the file's own coordinates: on a texture
  -- that has an atlas the game reads SetTexCoord as places inside that piece (0 to 1), not the file's.
  do
    local info = ns.AtlasInfo(ART.sort)
    if info and info.file and info.leftTexCoord then
      h.arrow:SetTexture(info.file)
      h.arrow:SetTexCoord(info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord)
      h.arrowInfo = info
    else
      Art(h.arrow, ART.sort, nil, 1, 0.82, 0, 1)
      h.arrowInfo = false
    end
  end
  if tall then
    h.label:SetPoint("BOTTOMRIGHT", 0, 0)
    h.arrow:SetPoint("RIGHT", h.label, "LEFT", 0, 0) -- moved beside the word's last line in ApplyLayout
  elseif col.align == "RIGHT" then
    h.label:SetPoint("RIGHT", 0, 0)
    h.arrow:SetPoint("RIGHT", h.label, "LEFT", -3, 0)
  else
    h.label:SetPoint("LEFT", 0, 0)
    h.arrow:SetPoint("LEFT", h.label, "RIGHT", 3, 0)
  end
  h.col = col
  h:SetScript("OnClick", function() SetSort(h.col.sort) end)
  if tall then
    Tip(h, function() return B.Item(h.col.item).name or "?" end, function()
      return "How many an hour in each area; at most " .. Thousands(h.col.most + 0.5) .. " in one.\nClick to rank the areas by it."
    end)
  else
    Tip(h, col.label, col.tip .. " Click to sort.")
  end
  return h
end

-- The skin types' headings, the Leather / Hide / Scales lines over them, All, and every width that follows
-- the columns. Run when the types change (level, settings, Skinning).
local function ApplyLayout(frame, types)
  local new = Layout(types)
  if frame.layoutSig == new.sig and frame.layoutDone then return end
  layout = new
  frame.layoutSig, frame.layoutDone = new.sig, true
  local width = layout.width
  frame:SetWidth(width + 52)
  if frame.SetResizeBounds then frame:SetResizeBounds(width + 52, MIN_H, width + 52, MAX_H) end
  frame.strip:SetWidth(width)
  frame.content:SetWidth(width)
  frame.pinLine:SetWidth(width - 40)
  frame.empty:SetWidth(width - 60)
  frame.foot:SetWidth(width)
  frame.card:SetWidth(width)
  frame.typeHeads = frame.typeHeads or {}
  for i, col in ipairs(layout.cols) do
    local h = frame.typeHeads[i]
    if not h then
      h = MakeHead(frame.strip, col, true)
      frame.typeHeads[i] = h
    end
    h.col = col
    h.label:SetText(col.label)
    -- the sort arrow left of the name, on its bottom line
    local wide = h.label.GetStringWidth and h.label:GetStringWidth()
    wide = type(wide) == "number" and math.min(wide, col.width) or col.width
    h.arrow:ClearAllPoints()
    h.arrow:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", -(wide + 2), 2)
    h:ClearAllPoints()
    h:SetPoint("BOTTOMLEFT", frame.strip, "BOTTOMLEFT", col.x, 2)
    h:Show()
  end
  for i = #layout.cols + 1, #frame.typeHeads do frame.typeHeads[i]:Hide() end
  frame.allHead:ClearAllPoints()
  frame.allHead:SetPoint("BOTTOMLEFT", frame.strip, "BOTTOMLEFT", layout.all.x, 2)
  -- Leather / Hide / Scales over their columns, a thin line under each
  frame.groups = frame.groups or {}
  for _, g in ipairs(frame.groups) do g.label:Hide() g.line:Hide() end
  local n = 0
  local i = 1
  while i <= #layout.cols do
    local kind, first = layout.cols[i].kind, layout.cols[i]
    local last = first
    while layout.cols[i + 1] and layout.cols[i + 1].kind == kind do i = i + 1 last = layout.cols[i] end
    n = n + 1
    local g = frame.groups[n]
    if not g then
      g = { label = frame.strip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"),
        line = frame.strip:CreateTexture(nil, "ARTWORK") }
      g.label:SetTextColor(1, 0.82, 0)
      g.line:SetColorTexture(0.75, 0.6, 0.3, 0.45)
      frame.groups[n] = g
    end
    local left, right = first.x + 6, last.x + last.width
    g.label:ClearAllPoints()
    g.label:SetPoint("TOP", frame.strip, "TOPLEFT", (left + right) / 2, -4)
    g.label:SetText(KIND_NAME[kind])
    g.line:ClearAllPoints()
    g.line:SetPoint("TOPLEFT", frame.strip, "TOPLEFT", left, -(HEAD_H - TYPE_HEAD - 4))
    g.line:SetSize(right - left, 1)
    g.label:Show()
    g.line:Show()
    i = i + 1
  end
  frame.heads = {}
  for _, h in ipairs(frame.fixedHeads) do frame.heads[#frame.heads + 1] = h end
  for i2 = 1, #layout.cols do frame.heads[#frame.heads + 1] = frame.typeHeads[i2] end
  frame.heads[#frame.heads + 1] = frame.allHead
  for _, row in ipairs(rows) do PlaceCells(row) end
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
    tip:AddLine("You don't have Skinning.", 1, 1, 1)
    return
  end
  tip:AddLine(string.format("%d of %d: skins enemies up to level %d", skill, max or skill, math.floor(skill / 5)), 1, 1, 1)
  if max and skill >= max then tip:AddLine("Top of your rank: train the next", 1, 0.5, 0.25) end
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
  frame:SetSize(layout.width + 52, height)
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

  -- The area you farm, and what to do about it
  local pins = SmallButton(frame, "Pins: on", 76)
  pins:SetPoint("TOPRIGHT", -14, -32)
  pins:SetScript("OnClick", function() ns.TogglePins() end)
  Tip(pins, "Map pins", function() return "The area you farm on the map: click to " .. (ns.PinsOn() and "hide" or "show") .. "." end)
  frame.pinsButton = pins
  local macro = SmallButton(frame, "Pet macro", 100)
  macro:SetPoint("RIGHT", pins, "LEFT", -4, 0)
  macro:SetScript("OnClick", function() ns.Macro.Pickup() end)
  Tip(macro, "Skin Target macro", "Click, then drop it on an action bar. Skull on your target, your pet at it.")
  local go = SmallButton(frame, "Arrow there", 100)
  go:SetPoint("RIGHT", macro, "LEFT", -4, 0)
  go:SetScript("OnClick", function() ns.GoTarget() end)
  Tip(go, "Arrow to the area", "To the area you farm. Click again to stop.")
  local mapButton = SmallButton(frame, "Show on map", 104)
  mapButton:SetPoint("RIGHT", go, "LEFT", -4, 0)
  mapButton:SetScript("OnClick", function() ns.ShowOnMap() end)
  Tip(mapButton, "Show on map", "The world map on the area you farm, with its pins. Right-click any area in the list to show that one.")
  frame.mapButton = mapButton
  frame.farming = Text(frame, "GameFontHighlight")
  frame.farming:SetPoint("TOPLEFT", 70, -36)
  frame.farming:SetPoint("RIGHT", mapButton, "LEFT", -10, 0)
  frame.farming:SetJustifyH("LEFT")

  -- The tally and the Options tab
  local options
  options = TabButton(frame, "Options", function() return frame.options and frame.options:IsShown() end, function()
    if frame.options:IsShown() then frame.options:Hide() else frame.options:Show() end
    options:Paint()
  end)
  options:SetPoint("TOPRIGHT", -12, -(TOP - TAB_H - 4))
  -- Leather, Hide, Scales: which group's columns show
  frame.groupTabs = {}
  local last
  for i, name in ipairs(KIND_NAME) do
    local tab = TabButton(frame, name, function() return ns.ListOptions().group == i end, function()
      SetPref("group", i ~= 1 and i or nil)
    end)
    if last then tab:SetPoint("LEFT", last, "RIGHT", TAB_GAP, 0) else tab:SetPoint("TOPLEFT", 12, -(TOP - TAB_H - 4)) end
    Tip(tab, name, "Show the " .. name:lower() .. " columns: each one an hour at every area.")
    frame.groupTabs[i] = tab
    last = tab
  end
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
  strip:SetSize(layout.width, HEAD_H)
  frame.strip = strip
  local band = ns.Band(strip)
  band:SetPoint("TOPLEFT", 0, 0)
  band:SetPoint("BOTTOMRIGHT", inset, "TOPRIGHT", -6, -6 - HEAD_H)
  frame.fixedHeads = {}
  for _, col in ipairs(COLS) do
    if col.sort then frame.fixedHeads[#frame.fixedHeads + 1] = MakeHead(strip, col) end
  end
  frame.allHead = MakeHead(strip, ALL)
  frame.heads = {}

  local scroll = CreateFrame("ScrollFrame", nil, inset, "ScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 6, -(6 + HEAD_H + 2))
  scroll:SetPoint("BOTTOMRIGHT", -28, 6 + FOOT_H)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(layout.width, 10)
  scroll:SetScrollChild(content)
  frame.content, frame.scroll = content, scroll
  frame.pinLine = content:CreateTexture(nil, "ARTWORK")
  frame.pinLine:SetSize(layout.width - 40, 7)
  Art(frame.pinLine, ART.divider, nil, 0.6, 0.45, 0.2, 0.6)
  frame.empty = content:CreateFontString(nil, "ARTWORK", "GameFontDisable")
  frame.empty:SetPoint("TOP", 0, -24)
  frame.empty:SetWidth(layout.width - 60)
  frame.empty:SetWordWrap(true)

  local foot = CreateFrame("Frame", nil, inset)
  foot:SetPoint("BOTTOMLEFT", 6, 6)
  foot:SetSize(layout.width, FOOT_H)
  frame.foot = foot
  local footLine = foot:CreateTexture(nil, "ARTWORK")
  footLine:SetPoint("TOPLEFT", 14, 1)
  footLine:SetPoint("TOPRIGHT", inset, "BOTTOMRIGHT", -20, 6 + FOOT_H + 1)
  footLine:SetHeight(7)
  Art(footLine, ART.divider, nil, 0.6, 0.45, 0.2, 0.6)
  local card = CreateFrame("Frame", nil, foot)
  card:SetPoint("BOTTOMLEFT", 0, 4)
  card:SetSize(layout.width, 28)
  frame.card = card
  local cardArt = card:CreateTexture(nil, "BACKGROUND")
  cardArt:SetAllPoints()
  Art(cardArt, ART.row, 8, 1, 1, 1, 0.03)
  frame.skill = Gauge(card, COLS.icon.x, ns.ICON, SkinTip)
  frame.skill.label:SetText("Skinning")

  -- Taller or shorter: drag the corner
  if frame.SetResizable then
    frame:SetResizable(true)
    if frame.SetResizeBounds then frame:SetResizeBounds(layout.width + 52, MIN_H, layout.width + 52, MAX_H) end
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

  frame:SetScript("OnHide", function() frame.options:Hide() end)
  frame:Hide()
  window = frame
  frame.rows = rows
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
end

-- The lines to draw: the area you farm first, then the rest.
local function Lines(spots, farmed)
  local out = {}
  if farmed then out[#out + 1] = { kind = "spot", spot = farmed, farmed = true } end
  local split = #out
  for _, s in ipairs(spots) do out[#out + 1] = { kind = "spot", spot = s, farmed = ns.IsFarmed(s) } end
  return out, split
end

-- What the window shows, worked out (the slow part: Beasts.lua keeps the answers until something they
-- depend on changes).
local function Gather()
  local opts = ns.ListOptions()
  -- the skin types of the group on show are the columns; sorted by a type not shown, it falls back to All
  local types = {}
  for _, t in ipairs(B.SkinTypes(opts)) do
    if t.kind == opts.group then types[#types + 1] = t end
  end
  if type(opts.by) == "number" then
    local there = false
    for _, t in ipairs(types) do if t.item == opts.by then there = true end end
    if not there then opts.by, opts.goal, opts.flip = "skins", "skins", false end
  end
  local all, spotless, low, high = B.Spots(opts)
  local farmed = ns.Area() and ns.FarmSpot(opts) or nil
  return { opts = opts, types = types, all = all, spotless = spotless, low = low, high = high, farmed = farmed }
end

local function Paint(d)
  if not (window and window:IsShown()) then return end
  local opts, types, all, spotless, low, high = d.opts, d.types, d.all, d.spotless, d.low, d.high
  local skill = B.Skinning()
  ApplyLayout(window, types)

  local list = {}
  for i, s in ipairs(all) do
    s.list = i
    list[i] = s
  end
  -- the three best for the column it's sorted by (all skins, or one), in gold
  for _, s in ipairs(all) do s.top = nil end
  for i = 1, math.min(3, #all) do all[i].top = true end
  -- the column it's sorted by: skins an hour (the list's own order), skin type, level, name or zone
  local by = opts.by
  if by == "level" or by == "name" or by == "zone" then
    local function Key(s)
      if by == "level" then return s.max end
      return (ns.PlaceText(s):match("^(.-) %-?[%d%.]+, %-?[%d%.]+$")) or "~"
    end
    table.sort(list, function(a, b)
      local x, y = Key(a), Key(b)
      if x ~= y then
        if by == "level" then return (x > y) ~= opts.flip end
        return (x < y) ~= opts.flip
      end
      return a.list < b.list
    end)
  end
  if opts.flip and (by == "skins" or type(by) == "number") then
    local n = #list
    for i = 1, math.floor(n / 2) do list[i], list[n - i + 1] = list[n - i + 1], list[i] end
  end
  -- the area you farm on top, out of its place in the list
  local farmed = d.farmed
  if farmed then
    for i, s in ipairs(list) do
      if s.at == farmed.at then
        farmed.list, farmed.top = s.list, s.top
        table.remove(list, i)
        break
      end
    end
  end
  local lines, split = Lines(list, farmed)
  window.lines, window.split = lines, split

  -- the header
  local area = ns.Area()
  if area then
    window.farming:SetText("Farming  |cffffffff" .. (area.name or "?") .. "|r" .. (farmed and "" or "  |cff8c8c8c(nothing listed there now)|r"))
  else
    window.farming:SetText("|cff8c8c8cClick an area to farm it.|r")
  end
  window.pinsButton:SetText(ns.PinsOn() and "Pins: on" or "Pins: off")
  window.optionsTab:Paint()
  for _, tab in ipairs(window.groupTabs) do tab:Paint() end
  window.options:Sync()
  window.tally:SetText(string.format("%d areas · every level", #list))
  window.about = { low = low, high = high, spotless = #spotless }
  for _, h in ipairs(window.heads) do
    local on = h.col.sort == by
    h.label:SetTextColor(on and 1 or 0.85, on and 1 or 0.7, on and 1 or 0.35)
    h.arrow:SetShown(on)
    if on and h.arrowInfo then
      local a = h.arrowInfo -- the art points down: biggest (or A) first
      local down = Numeric(by) and not opts.flip or (not Numeric(by) and opts.flip)
      h.arrow:SetTexCoord(a.leftTexCoord, a.rightTexCoord, down and a.topTexCoord or a.bottomTexCoord, down and a.bottomTexCoord or a.topTexCoord)
    end
  end
  PaintGauges(window)

  -- the rows
  local y = 0
  for i, l in ipairs(lines) do
    local row = rows[i]
    if not row then
      row = NewRow(window.content)
      rows[i] = row
    end
    if i == split + 1 and split > 0 then y = y - PIN_GAP end
    FillSpot(row, l.spot, l.farmed, by)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", window.content, "TOPLEFT", 0, y)
    row:Show()
    y = y - ROW_H - ROW_GAP
  end
  for i = #lines + 1, #rows do rows[i]:Hide() end
  if split > 0 and #lines > split then
    window.pinLine:ClearAllPoints()
    window.pinLine:SetPoint("TOP", window.content, "TOP", 0, -(ROW_H + ROW_GAP) * split - 1)
    window.pinLine:Show()
  else
    window.pinLine:Hide()
  end
  if #lines == 0 then
    local text
    if not B.All()[1] then text = "No skinning data: SkinToWin/Data.lua is missing."
    else text = "No area has enemies your Skinning can skin. In Options, list the ones you can't skin yet." end
    window.empty:SetText(text)
    window.empty:Show()
    y = -60
  else
    window.empty:Hide()
  end
  window.content:SetHeight(-y + 8)
end

-- At once: a click, a setting, opening the window.
-- For a click (opening, a tab, a heading, a setting): drawn at once when it takes under ns.CLICK_BUDGET (kept
-- answers: tabs, sorting again); else the list showing stays, "Working it out..." in the tally, and the rest
-- goes on in the background (with every level listed, the first look takes about a second).
ns.CLICK_BUDGET = 0.05
function ns.RefreshWindow()
  if not (window and window:IsShown()) then return end
  ns.RefreshSoon(ns.CLICK_BUDGET)
end

-- In the background, a few milliseconds a frame, the list showing kept until the new one is ready: for what
-- the game does by itself (a kill, a skill-up). Nothing runs while the window is closed.
local job, jobFrame
local BUDGET = 0.004 -- seconds a frame
local started, budget = 0, BUDGET
local function Clock() return (debugprofilestop and debugprofilestop() / 1000) or (GetTime and GetTime()) or os.clock() end

function ns.Breathe()
  if job and coroutine.running() == job and Clock() - started > budget then coroutine.yield() end
end

function ns.StopJob()
  job = nil
  if jobFrame then jobFrame:Hide() end
end

-- One slice of the job: true when it's finished (drawn, or failed).
local function Step(co, allowed)
  started, budget = Clock(), allowed
  local ok, d = coroutine.resume(co)
  budget = BUDGET
  if job ~= co then return true end -- stopped or started over meanwhile
  if not ok then
    job = nil
    if ns.Error then ns.Error("refresh", d) end
    return true
  elseif coroutine.status(co) == "dead" then
    job = nil
    ns.Run("paint", Paint, d)
    return true
  end
  return false
end

-- `first`: seconds the first slice may take at once (a click), else none: all in the background.
function ns.RefreshSoon(first)
  if not (window and window:IsShown()) then return end
  local co = coroutine.create(function() return Gather() end)
  job = co
  if not jobFrame then
    jobFrame = CreateFrame("Frame")
    jobFrame:SetScript("OnUpdate", function(self)
      if not job or Step(job, BUDGET) then self:Hide() end
    end)
  end
  if first then
    if Step(co, first) then
      if jobFrame then jobFrame:Hide() end
      return
    end
    if window.tally then window.tally:SetText("Working it out...") end
  end
  jobFrame:Show()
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
  ns.RefreshWindow()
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

-- An open window comes back at login and /reload; the Skinning bar follows the game.
ns.On("PLAYER_LOGIN", function()
  if UIState() and UIState().open and C_Timer then
    C_Timer.After(1, function() ns.Run("show", Show) end)
  end
end)
for _, ev in ipairs({ "SKILL_LINES_CHANGED" }) do
  ns.On(ev, function()
    if window and window:IsShown() then ns.Later("gauges", 0.5, function() PaintGauges(window) end) end
  end)
end
