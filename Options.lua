-- Last Breath Forever - the settings window. Plain frames in the look of the series (Skin.lua).

local _, ns = ...
local L = ns.L
local Skin = ns.Skin
local GOLD, GREY = Skin.GOLD, Skin.GREY
local WHITE = { 1, 1, 1 }

local COL, PAD, ROW = 370, 18, 30   -- three columns: target | focus | nameplates
local W = 3 * COL
local VALUE_X = 194 -- where the values of the steppers start, from the label's left edge
local win
local registry = {} -- everything with a Refresh (made anew with the window)
local openList    -- the open list of a dropdown: one at a time

local function Label(parent, text, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
  fs:SetJustifyH("LEFT")
  fs:SetText(text or "")
  return fs
end

-- the tooltips of the settings stand beside the window, level with the control, on the side of
-- the screen with more room, so they never cover the settings they explain
local function PlaceTip(owner)
  local w = owner
  while w.GetParent and w:GetParent() and w:GetParent() ~= UIParent do w = w:GetParent() end
  local left, right, top = w.GetLeft and w:GetLeft(), w.GetRight and w:GetRight(), owner.GetTop and owner:GetTop()
  local ui = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
  local width = UIParent.GetWidth and UIParent:GetWidth()
  if w == owner or not (left and right and top and ui and width) then
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    return
  end
  local ws, os = w:GetEffectiveScale() / ui, owner:GetEffectiveScale() / ui
  left, right, top = left * ws, right * ws, top * os
  if math.max(width - right, left) < 200 then GameTooltip:SetOwner(owner, "ANCHOR_RIGHT") return end
  GameTooltip:SetOwner(owner, "ANCHOR_NONE")
  GameTooltip:ClearAllPoints()
  -- to the right of the window while a tooltip fits there, else on the side with more room
  if width - right >= 320 or width - right >= left then
    GameTooltip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", right + 4, top)
  else
    GameTooltip:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", left - 4, top)
  end
end
ns.PlaceTip = PlaceTip

-- tooltip on hover, also on greyed-out controls: it says what the setting does
-- `extra`: a function giving one more line (orange) or nil, asked each time the tip opens
local function Tip(frame, title, text, extra)
  if frame.SetMotionScriptsWhileDisabled then frame:SetMotionScriptsWhileDisabled(true) end
  frame.tipTitle, frame.tipText = title, text
  frame:SetScript("OnEnter", function(self)
    PlaceTip(self)
    GameTooltip:SetText(title, 1, 1, 1)
    GameTooltip:AddLine(text, 0.82, 0.82, 0.82, true)
    local more = extra and extra()
    if more then GameTooltip:AddLine(more, 1, 0.5, 0.25, true) end
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function TipArea(parent, fs, title, text, extra)
  local f = CreateFrame("Frame", nil, parent)
  f:SetAllPoints(fs)
  f:EnableMouse(true)
  Tip(f, title, text, extra)
  return f
end

local function FitWidth(b, minW)
  local fs = b:GetFontString()
  if fs and fs.GetStringWidth then b:SetWidth(math.max(minW, math.ceil(fs:GetStringWidth() or 0) + 20)) end
end

local function Button(parent, text, w)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, 22)
  Skin.RedButton(b)
  b:SetNormalFontObject("GameFontNormalSmall")
  b:SetHighlightFontObject("GameFontHighlightSmall")
  b:SetDisabledFontObject("GameFontDisableSmall")
  b:SetText(text)
  FitWidth(b, w)
  return b
end

local function ArrowButton(parent, dir)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(22, 22)
  if not Skin.Arrow(b, dir) then
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.16, 0.15, 0.13, 0.95)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.82, 0, 0.2)
    b:SetNormalFontObject("GameFontHighlightSmall")
    b:SetText(dir < 0 and "-" or "+")
  end
  return b
end

-- enabledIf(): false greys the control out (it keeps its tooltip)
local function Check(parent, text, tip, get, set, enabledIf)
  local cb = CreateFrame("CheckButton", nil, parent)
  cb:SetSize(24, 24)
  if not Skin.Check(cb) then
    cb:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
    cb:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
    cb:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
    cb:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
  end
  cb.label = Label(parent, text)
  cb.label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
  -- the label is part of the box: a click on it ticks the box
  cb:SetHitRectInsets(0, -math.ceil((cb.label:GetStringWidth() or 0) + 4), 0, 0)
  Tip(cb, text, tip)
  cb:SetScript("OnClick", function(self)
    set(self:GetChecked() and true or false)
    ns.RefreshOptions()
  end)
  cb.Refresh = function()
    cb:SetChecked(get() and true or false)
    local on = not enabledIf or enabledIf()
    cb:SetEnabled(on)
    cb:SetAlpha(on and 1 or 0.5)
    local c = on and GOLD or GREY
    cb.label:SetTextColor(c[1], c[2], c[3])
  end
  registry[#registry + 1] = cb
  return cb
end

-- "Label:   ◄ [ value ] ►"; o.next(v, dir) gives the next value (the same one at the end)
local function Stepper(parent, text, tip, get, set, o, enabledIf)
  local s = {}
  s.label = Label(parent, text .. ":")
  s.minus = ArrowButton(parent, -1)
  s.minus:SetPoint("LEFT", s.label, "LEFT", VALUE_X, 0)
  s.field = CreateFrame("Frame", nil, parent)
  s.field:SetSize(92, 20) -- one width for all: room for "Class: 20 %"
  s.field:SetPoint("LEFT", s.minus, "RIGHT", 4, 0)
  Skin.Field(s.field)
  s.value = Label(s.field, "", "GameFontHighlight")
  s.value:SetPoint("CENTER")
  s.plus = ArrowButton(parent, 1)
  s.plus:SetPoint("LEFT", s.field, "RIGHT", 4, 0)
  -- o.note: why the value does nothing right now (a text) or nil
  s.tipArea = TipArea(parent, s.label, text, tip, o.note)
  Tip(s.minus, text, tip, o.note)
  Tip(s.plus, text, tip, o.note)
  local function change(dir)
    local v = get()
    local nv = o.next(v, dir)
    if nv ~= v then set(nv) end
    ns.RefreshOptions()
  end
  s.minus:SetScript("OnClick", function() change(-1) end)
  s.plus:SetScript("OnClick", function() change(1) end)
  -- the mouse wheel over the value or its label: one step per notch, while the row is live
  local function wheel(_, delta)
    if not enabledIf or enabledIf() then change(delta > 0 and 1 or -1) end
  end
  for _, f in ipairs({ s.field, s.tipArea }) do
    if f.EnableMouseWheel then f:EnableMouseWheel(true) end
    f:SetScript("OnMouseWheel", wheel)
  end
  s.Refresh = function()
    local v = get()
    s.value:SetText(o.fmt(v))
    local live = not enabledIf or enabledIf()
    local c = live and GOLD or GREY
    s.label:SetTextColor(c[1], c[2], c[3])
    s.field:SetAlpha(live and 1 or 0.5)
    s.dead = o.note and o.note() and true or false
    local vc = s.dead and GREY or WHITE
    s.value:SetTextColor(vc[1], vc[2], vc[3])
    -- a button that would change nothing is greyed out
    for _, b in ipairs({ { s.minus, -1 }, { s.plus, 1 } }) do
      local on = live and o.next(v, b[2]) ~= v
      b[1]:SetEnabled(on)
      b[1]:SetAlpha(on and 1 or 0.35)
    end
  end
  registry[#registry + 1] = s
  return s
end

-- the next entry of a list of values
local function InList(list)
  return function(v, dir)
    for i, x in ipairs(list) do
      if x == v then return list[math.max(1, math.min(#list, i + dir))] end
    end
    return list[1]
  end
end

-- a length of time in the settings: "30 s", "1:30", "5 min"
local function Dur(v)
  if v < 60 then return string.format(L.fmtSecShort, v) end
  if v % 60 == 0 then return string.format(L.fmtMinShort, v / 60) end
  return string.format("%d:%02d", math.floor(v / 60), v % 60)
end
ns.Dur = Dur

-- a section header: white text with the game's divider under it, `width` wide
local function Header(parent, text, width)
  local fs = Label(parent, text, _G.GameFontHighlightMedium and "GameFontHighlightMedium" or "GameFontHighlight")
  local line = Skin.Divider(parent)
  line:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -3)
  line:SetWidth(width)
  fs.line = line
  return fs
end

-- a flat button: dropdown bodies and list rows
local function PlainButton(parent, text, w, h)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h or 22)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 0.82, 0, 0.12)
  b:SetNormalFontObject("GameFontHighlightSmall")
  b:SetHighlightFontObject("GameFontHighlightSmall")
  b:SetDisabledFontObject("GameFontDisableSmall")
  b:SetText(text)
  FitWidth(b, w)
  return b
end

-- a dropdown like the game's: a field that opens a list below it. dd.Select(value) is what a
-- click on a list row does (also used by the tests)
local function Dropdown(parent, width, entries, getText, onPick)
  local dd = PlainButton(parent, " ", width)
  dd:SetWidth(width)
  Skin.Field(dd)
  local fs = dd:GetFontString()
  if fs then
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", 10, 0)
    fs:SetPoint("RIGHT", -24, 0)
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
  end
  if not Skin.DropArrow(dd) then
    local arrow = dd:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    arrow:SetSize(12, 12)
    arrow:SetPoint("RIGHT", -6, 0)
    arrow:SetRotation(-math.pi / 2)
  end
  local list = CreateFrame("Frame", nil, dd)
  list:SetFrameStrata("FULLSCREEN_DIALOG")
  list:SetPoint("BOTTOMRIGHT", dd, "TOPRIGHT", 0, 2) -- it sits in the footer: the list opens upwards
  list:SetClampedToScreen(true)
  list:EnableMouse(true)
  local lbg = list:CreateTexture(nil, "BACKGROUND")
  lbg:SetAllPoints()
  lbg:SetColorTexture(Skin.BG[1], Skin.BG[2], Skin.BG[3], 0.98)
  Skin.Edge(list, Skin.EDGE, 1)
  list:Hide()
  function dd.Select(value)
    list:Hide()
    onPick(value)
  end
  local rows, maxW = {}, width
  for i, e in ipairs(entries) do
    local r = PlainButton(list, e.text, width, 20)
    local rfs = r:GetFontString()
    if rfs then
      rfs:ClearAllPoints()
      rfs:SetPoint("LEFT", 10, 0)
    end
    r:SetPoint("TOPLEFT", list, "TOPLEFT", 2, -2 - (i - 1) * 21)
    r:SetScript("OnClick", function() dd.Select(e.value) end)
    maxW = math.max(maxW, r:GetWidth() or width)
    rows[i] = r
  end
  for _, r in ipairs(rows) do r:SetWidth(maxW) end
  list:SetSize(maxW + 4, #entries * 21 + 3)
  dd.list, dd.rows = list, rows
  dd:SetScript("OnClick", function()
    if list:IsShown() then list:Hide() return end
    if openList and openList ~= list then openList:Hide() end
    openList = list
    list:Show()
  end)
  dd:SetScript("OnHide", function() list:Hide() end)
  dd.Refresh = function() dd:SetText(getText()) end
  registry[#registry + 1] = dd
  return dd
end

-- Esc closes the window (the game looks the name up in UISpecialFrames)
local function EscListed(frame, name)
  if _G[name] ~= frame then _G[name] = frame end
  if not UISpecialFrames then return end
  for _, n in ipairs(UISpecialFrames) do if n == name then return end end
  table.insert(UISpecialFrames, name)
end

local Build
-- a new language: the window is built anew in it (and opened again where it was)
local function LanguageChanged(code)
  local db = ns.db
  if code == db.language then return end
  db.language = code
  ns.SetLanguage(code)
  if ns.OnLanguageChanged then ns.OnLanguageChanged() end
  local wasShown = win and win:IsShown()
  if win then win:Hide() end
  win = nil
  Build()
  ns.RefreshOptions()
  if wasShown then win:Show() end
end

-- the window: a title band, "Target | Focus" in two columns with the same rows at the same
-- heights, and a footer across both (language, unlock, reset), as in Full Mana Forever
Build = function()
  local db = ns.db
  registry = {}
  win = CreateFrame("Frame", nil, UIParent)
  win:SetSize(W, 400)
  -- its own place, kept for the account; the first time at the right edge of the screen
  local op = db.optPoint
  if op then
    win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", op[1], op[2])
  else
    win:SetPoint("RIGHT", UIParent, "RIGHT", -20, 0)
  end
  win:SetFrameStrata("DIALOG")
  if win.SetToplevel then win:SetToplevel(true) end
  win:EnableMouse(true)
  win:SetMovable(true)
  win:SetClampedToScreen(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local l, t = self:GetLeft(), self:GetTop()
    if l and t then db.optPoint = { l, t } end
  end)
  win:Hide()
  EscListed(win, "LastBreathForeverOptions")
  Skin.Window(win, 0, { portrait = Skin.LOGO })

  local title = Label(win, "Last Breath Forever  |cff888888v" .. ns.VERSION_TEXT .. "|r", "GameFontNormalLarge")
  Skin.PlaceTitle(title, win, PAD)
  local close = Skin.Close(win)
  if not close then
    close = CreateFrame("Button", nil, win)
    close:SetSize(22, 22)
    close:SetNormalFontObject("GameFontHighlightSmall")
    close:SetText("X")
  end
  Skin.PlaceClose(close, win)
  close:SetScript("OnClick", function() win:Hide() end)
  Tip(close, L.optClose, L.tipClose)
  win.close = close

  local top = Skin.ContentTop(win) - 6
  local IN = 4 -- rows sit a little right of their header, like the game's settings
  win.controls = { close }
  local function control(...)
    for _, c in ipairs({ ... }) do win.controls[#win.controls + 1] = c end
  end

  -- the five settings of one frame, the same rows in both columns. cfg() = the table they
  -- are read and written; enabledIf() false greys them out
  local function Column(x, y, cfg, enabledIf, changed, plates, exeIf)
    local function at(widget, dy)
      widget:SetPoint("TOPLEFT", win, "TOPLEFT", x, y)
      y = y - (dy or ROW)
    end
    local size = Stepper(win, L.optSize, L.tipSize,
      function() return cfg().scale end,
      function(v) cfg().scale = v; changed() end,
      { fmt = function(v) return string.format("%d %%", math.floor(v * 100 + 0.5)) end,
        next = function(v, dir) return math.max(0.5, math.min(3, math.floor((v + dir * 0.1) * 10 + 0.5) / 10)) end },
      enabledIf)
    at(size.label)
    -- above nameplates: only up to 1:30 (their own list; the target's when they follow it)
    local limit = Stepper(win, L.optLimit, plates and L.tipPlateLimit or L.tipLimit,
      function() return cfg().limit end,
      function(v) cfg().limit = v end,
      { fmt = function(v)
          -- nameplates following the target: what really applies there (at most 1:30)
          if plates and cfg() ~= db.p and (v == 0 or v > 90) then v = 90 end
          return v == 0 and L.optAlways or Dur(v)
        end,
        next = function(v, dir)
          local list = (plates and cfg() == db.p) and ns.PLATE_LIMITS or ns.LIMITS
          return InList(list)(v, dir)
        end },
      enabledIf)
    at(limit.label)
    local urgent = Stepper(win, L.optUrgent, L.tipUrgent,
      function() return cfg().urgent end,
      function(v) cfg().urgent = v end,
      { fmt = function(v) return v == 0 and L.optOff or Dur(v) end, next = InList(ns.URGENTS) },
      enabledIf)
    at(urgent.label)
    local warn = Stepper(win, L.optWarn, L.tipWarn,
      function() return cfg().warn end,
      function(v) cfg().warn = v end,
      { fmt = function(v) return v == 0 and L.optOff or Dur(v) end, next = InList(ns.WARNS),
        note = function() -- no yellow while it is not above the red
          local c = cfg()
          if c.warn > 0 and c.warn <= c.urgent then return L.tipWarnDead end
        end },
      enabledIf)
    at(warn.label)
    -- target and focus: the time until the enemy is down to the execute share
    local execute
    if not plates then
      local function Pct(v) return v == 0 and L.optOff or (v .. " %") end
      execute = Stepper(win, L.optExe, L.tipExe,
        function() return cfg().execute end,
        function(v) cfg().execute = v; changed() end,
        { fmt = function(v)
            if v == -1 then return string.format(L.optExeClass, Pct(ns.ExecutePercent(-1))) end
            return Pct(v)
          end, next = InList(ns.EXECUTES) },
        exeIf or enabledIf)
      at(execute.label)
    else
      y = y - ROW -- no execute line at the nameplates: the rows below stay level with the other columns
    end
    local icon = Check(win, L.optIcon, L.tipIcon, function() return cfg().icon end,
      function(v) cfg().icon = v; changed() end, enabledIf)
    at(icon, 28)
    local tilde = Check(win, L.optTilde, L.tipTilde, function() return cfg().tilde end,
      function(v) cfg().tilde = v; changed() end, enabledIf)
    at(tilde, 28)
    local units = Check(win, L.optUnits, L.tipUnits, function() return cfg().units end,
      function(v) cfg().units = v; changed() end, enabledIf)
    at(units, 28)
    local elite = Check(win, L.optElite, L.tipElite, function() return cfg().elite end,
      function(v) cfg().elite = v end, enabledIf)
    at(elite, 28)
    -- where this frame shows: alone, in a party, in a raid (any combination)
    local showLabel = Label(win, L.optShowIn .. ":")
    showLabel:SetPoint("TOPLEFT", win, "TOPLEFT", x, y - 4)
    local showTip = TipArea(win, showLabel, L.optShowIn, L.tipShowIn)
    showTip.label = showLabel
    -- the label greys with its boxes
    registry[#registry + 1] = { Refresh = function()
      local c = (not enabledIf or enabledIf()) and GOLD or GREY
      showLabel:SetTextColor(c[1], c[2], c[3])
    end }
    local shows, widths, need = {}, {}, math.ceil(showLabel:GetStringWidth() or 60) + 6
    for i, key in ipairs({ "showSolo", "showParty", "showRaid" }) do
      local cb = Check(win, L[key], L.tipShowIn, function() return cfg()[key] end,
        function(v) cfg()[key] = v; changed() end, enabledIf)
      -- each box right after the label before it (label lengths differ a lot between languages)
      widths[i] = 26 + math.max(30, math.ceil(cb.label and cb.label:GetStringWidth() or 60)) + 4
      need = need + widths[i]
      shows[i] = cb
    end
    -- too long for one line in this language: the boxes go on the line under "Show:"
    local sx = x + math.ceil(showLabel:GetStringWidth() or 60) + 6
    if need > COL - 2 * PAD + 4 then
      y = y - 22
      sx = x
    end
    for i, cb in ipairs(shows) do
      cb:SetPoint("TOPLEFT", win, "TOPLEFT", sx, y)
      sx = sx + widths[i]
    end
    y = y - 28
    local list = { size.minus, size.plus, size.tipArea, limit.minus, limit.plus, limit.tipArea,
      urgent.minus, urgent.plus, urgent.tipArea, icon, tilde, units, elite, showTip, shows[1], shows[2], shows[3],
      warn.minus, warn.plus, warn.tipArea }
    if execute then
      list[#list + 1], list[#list + 2], list[#list + 3] = execute.minus, execute.plus, execute.tipArea
    end
    control(unpack(list))
    return y, list, warn, execute
  end

  local LX, RX, PX = PAD, COL + PAD, 2 * COL + PAD
  -- the same switch on the same line in all three columns: "show" first, "same as target" second
  local introY = top - 30
  local rowsY = introY - 60

  -- left: the target
  local h1 = Header(win, L.optTarget, COL - 2 * PAD)
  h1:SetPoint("TOPLEFT", win, "TOPLEFT", LX, top)
  local showTarget = Check(win, L.optShowTarget, L.tipShowTarget, function() return db.target end,
    function(v) db.target = v; ns.Apply() end)
  showTarget:SetPoint("TOPLEFT", win, "TOPLEFT", LX + IN, introY)
  control(showTarget)
  -- live while anything uses these values: the target's seconds, or a frame that follows them
  local y, leftRows, warn, execute = Column(LX + IN, rowsY, function() return db end, function()
    return db.target or (db.focus and db.focusSame) or (db.plates and db.allPlates and db.plateSame)
  end, ns.Apply, nil, function()
    return db.target or (db.focus and db.focusSame) -- the nameplates have no execute line
  end)

  -- right: the focus. Two switches, then the same rows: the target's values greyed out while
  -- the focus follows them, its own otherwise
  local h2 = Header(win, L.hudFocus, COL - 2 * PAD)
  h2:SetPoint("TOPLEFT", win, "TOPLEFT", RX, top)
  local show = Check(win, L.optFocus, L.tipFocus, function() return db.focus end,
    function(v) db.focus = v; ns.Apply() end)
  show:SetPoint("TOPLEFT", win, "TOPLEFT", RX + IN, introY)
  local sameAs = Check(win, L.optSame, L.tipSame, function() return db.focusSame end,
    function(v) db.focusSame = v; ns.Apply() end, function() return db.focus end)
  sameAs:SetPoint("TOPLEFT", win, "TOPLEFT", RX + IN, introY - 26)
  control(show, sameAs)
  local _, rightRows = Column(RX + IN, rowsY, function() return db.focusSame and db or db.f end,
    function() return db.focus and not db.focusSame end, ns.Apply)

  -- third column: the nameplates. Seconds above every enemy's nameplate (also the target's and
  -- the focus's: the same enemy shows the same number everywhere), following enemies by them
  local h3 = Header(win, L.optPlatesHead, COL - 2 * PAD)
  h3:SetPoint("TOPLEFT", win, "TOPLEFT", PX, top)
  local allPlates = Check(win, L.optAllPlates, L.tipAllPlates, function() return db.allPlates end,
    function(v) db.allPlates = v; ns.Apply() end, function() return db.plates end)
  allPlates:SetPoint("TOPLEFT", win, "TOPLEFT", PX + IN, introY)
  local plateSame = Check(win, L.optSame, L.tipSamePlates, function() return db.plateSame end,
    function(v) db.plateSame = v; ns.Apply() end, function() return db.plates and db.allPlates end)
  plateSame:SetPoint("TOPLEFT", win, "TOPLEFT", PX + IN, introY - 26)
  control(allPlates, plateSame)
  local py, plateRows = Column(PX + IN, rowsY, function() return db.plateSame and db or db.p end,
    function() return db.plates and db.allPlates and not db.plateSame end, ns.Apply, true)
  -- rows only here: where the seconds stand at the nameplate, and how far moved from there
  local platesOn = function() return db.plates and db.allPlates end
  local AT_TEXT = { TOP = "optAbove", RIGHT = "optRight", LEFT = "optLeft" }
  local plateAt = Stepper(win, L.optPlateAt, L.tipPlateAt,
    function() return db.plateAt end,
    function(v) db.plateAt = v; ns.Apply() end,
    { fmt = function(v) return L[AT_TEXT[v]] end, next = InList(ns.PLATE_AT) },
    platesOn)
  plateAt.label:SetPoint("TOPLEFT", win, "TOPLEFT", PX + IN, py)
  py = py - ROW
  local function Offset(text, tip, key, max)
    local o = Stepper(win, text, tip,
      function() return db[key] end,
      function(v) db[key] = v; ns.Apply() end,
      { fmt = function(v) return string.format("%+d", v) end,
        next = function(v, dir) return math.max(-max, math.min(max, v + dir * 2)) end },
      platesOn)
    o.label:SetPoint("TOPLEFT", win, "TOPLEFT", PX + IN, py)
    py = py - ROW
    return o
  end
  local plateY = Offset(L.optPlateY, L.tipPlateY, "plateY", ns.PLATE_Y)
  local plateX = Offset(L.optPlateX, L.tipPlateX, "plateX", ns.PLATE_X)
  control(plateAt.minus, plateAt.plus, plateAt.tipArea, plateY.minus, plateY.plus, plateY.tipArea,
    plateX.minus, plateX.plus, plateX.tipArea)
  -- every enemy with a nameplate, not only target and focus: this column needs it
  local plates = Check(win, L.optPlates, L.tipPlates, function() return db.plates end,
    function(v) db.plates = v; ns.Apply() end)
  plates:SetPoint("TOPLEFT", win, "TOPLEFT", PX + IN, py)
  control(plates)
  py = py - 28
  -- why nothing shows at the nameplates: counting is switched off (the box above), or the
  -- game's own enemy nameplates are off
  local platesOff = Label(win, L.warnNoPlates, "GameFontNormalSmall")
  platesOff:SetPoint("TOPLEFT", win, "TOPLEFT", PX + IN, py - 2)
  platesOff:SetWidth(COL - 2 * PAD - IN)
  platesOff:SetTextColor(1, 0.65, 0.1)
  platesOff.Refresh = function()
    platesOff:SetText(db.plates and L.warnNoPlates or L.warnNoCount)
    platesOff:SetShown(not db.plates or ns.EnemyPlatesOff())
  end
  registry[#registry + 1] = platesOff
  -- the nameplates can be switched on and off (key V) while the window is open: look twice a second
  local since = 0
  win:SetScript("OnUpdate", function(_, elapsed)
    since = since + elapsed
    if since < 0.5 then return end
    since = 0
    platesOff.Refresh()
  end)
  py = py - 40 -- room for two lines of the hint, also in the larger Chinese and Korean letters

  -- what the seconds are: at the bottom of the first two columns, level with the last box of
  -- the longer nameplate column
  y = y - 8
  local note = Label(win, L.optNote, "GameFontDisableSmall")
  if note.SetJustifyV then note:SetJustifyV("BOTTOM") end
  note:SetPoint("BOTTOMLEFT", win, "TOPLEFT", LX + IN, math.min(py + 28, y - 24))
  note:SetWidth(2 * COL - 2 * PAD - IN)
  note:SetTextColor(GREY[1] + 0.2, GREY[2] + 0.2, GREY[3] + 0.2)
  -- a line over the note, as wide as the two columns
  local nline = win:CreateTexture(nil, "ARTWORK")
  nline:SetColorTexture(Skin.EDGE[1], Skin.EDGE[2], Skin.EDGE[3], 0.6)
  nline:SetHeight(1)
  nline:SetPoint("BOTTOMLEFT", note, "TOPLEFT", -IN, 8)
  nline:SetPoint("BOTTOMRIGHT", note, "TOPRIGHT", 0, 8)
  y = py

  -- the lines between the columns: the first ends at the line over the note, the second at the footer line
  -- one screen pixel wide wherever the window stands: a thinner line is not drawn at all
  local function Thin(t, vertical)
    local set = PixelUtil and (vertical and PixelUtil.SetWidth or PixelUtil.SetHeight)
    if not (set and pcall(set, t, 1, 1)) then -- at least one pixel
      if vertical then t:SetWidth(1) else t:SetHeight(1) end
    end
    -- upright lines are drawn where they stand: snapped to the pixel grid they vanished at some window places
    if t.SetSnapToPixelGrid then pcall(t.SetSnapToPixelGrid, t, not vertical) end
    if t.SetTexelSnappingBias then pcall(t.SetTexelSnappingBias, t, 0) end
  end
  Thin(nline)
  local sep = win:CreateTexture(nil, "ARTWORK")
  sep:SetColorTexture(Skin.EDGE[1], Skin.EDGE[2], Skin.EDGE[3], 0.6)
  Thin(sep, true)
  -- held by its left edge: a line held by its middle can fall between two screen pixels
  sep:SetPoint("TOPLEFT", win, "TOPLEFT", COL, top - 22)
  sep:SetPoint("BOTTOMLEFT", nline, "TOP", 0, 4) -- the middle of that line is the column edge
  local sep2 = win:CreateTexture(nil, "ARTWORK")
  sep2:SetColorTexture(Skin.EDGE[1], Skin.EDGE[2], Skin.EDGE[3], 0.6)
  Thin(sep2, true)
  sep2:SetPoint("TOPLEFT", win, "TOPLEFT", 2 * COL, top - 22)
  sep2:SetPoint("BOTTOMLEFT", win, "TOPLEFT", 2 * COL, y + 4)

  -- footer across both columns: the language (left), placing the frames (right)
  local fline = win:CreateTexture(nil, "ARTWORK")
  fline:SetColorTexture(Skin.EDGE[1], Skin.EDGE[2], Skin.EDGE[3], 0.6)
  Thin(fline)
  fline:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, y)
  fline:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD, y)
  y = y - 14
  local langLabel = Label(win, L.optLang .. ":")
  langLabel:SetPoint("TOPLEFT", win, "TOPLEFT", LX + IN, y - 4)
  local entries = { { value = "auto", text = L.langAuto .. " (" .. ns.LanguageName(ns.GameLanguage()) .. ")" } }
  for _, l in ipairs(ns.LANGUAGES) do entries[#entries + 1] = { value = l.code, text = l.name } end
  local lang = Dropdown(win, 200, entries, function()
    if db.language == "auto" then return L.langAuto end
    return ns.LanguageName(db.language, true)
  end, LanguageChanged)
  lang:SetPoint("LEFT", langLabel, "LEFT", 90, 0)
  Tip(lang, L.optLang, L.tipLang)
  local langTip = TipArea(win, langLabel, L.optLang, L.tipLang)
  local reset = Button(win, L.optResetPos, 150)
  reset:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD, y)
  reset:SetScript("OnClick", function() ns.ResetPosition() end)
  Tip(reset, L.optResetPos, L.tipResetPos)
  local lock = Button(win, L.optUnlock, 150)
  lock:SetPoint("RIGHT", reset, "LEFT", -8, 0)
  lock:SetScript("OnClick", function()
    if db.locked then
      -- the frames to drag stand where this window is: out of the way (their Settings button
      -- brings it back)
      if ns.InCombat and ns.InCombat() then ns.Print("%s", L.msgNoCombat) return end
      ns.SetLocked(false)
      if not db.locked then win:Hide() end
    else
      ns.SetLocked(true)
    end
  end)
  lock.Refresh = function()
    lock:SetText(db.locked and L.optUnlock or L.optLock)
    -- the tooltip says what the button does now
    if db.locked then Tip(lock, L.optUnlock, L.tipUnlock .. "\n" .. L.msgNoCombat)
    else Tip(lock, L.optLock, L.tipHudLock) end
    FitWidth(lock, 150)
    -- unlocking hides the seconds: not during a fight (a fight locks the frames anyway)
    lock:SetEnabled(not (db.locked and ns.InCombat and ns.InCombat()))
  end
  registry[#registry + 1] = lock
  control(lang, langTip, lock, reset)
  win:SetHeight(-(y - 22 - 16))
  win.widgets = { show = show, sameAs = sameAs, lang = lang, lock = lock, reset = reset,
    plates = plates, allPlates = allPlates, plateSame = plateSame, plateRows = plateRows, plateY = plateY, plateX = plateX, plateAt = plateAt, warn = warn, execute = execute, note = note, sep = sep, sep2 = sep2, showTarget = showTarget, platesOff = platesOff,
    leftRows = leftRows, rightRows = rightRows }
  ns.optionsWindow = win
end

function ns.RefreshOptions()
  if not win then return end
  for _, r in ipairs(registry) do r.Refresh() end
end

function ns.ToggleOptions(forceShow)
  if not win then Build() end
  if win:IsShown() and not forceShow then
    win:Hide()
  else
    EscListed(win, "LastBreathForeverOptions")
    ns.RefreshOptions()
    win:Show()
  end
end

function ns.InitOptions() end
