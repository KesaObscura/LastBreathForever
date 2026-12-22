-- Last Breath Forever - about how many seconds the current target has left.
-- The target's health is secret for addons: nothing here compares it or calculates with it.
-- The game works the seconds out itself and hands back a value that can only be shown.

local ADDON, ns = ...
ns.VERSION = "1.1.4"
-- the commit of a packaged build (filled in by git archive); nil in a checkout
ns.BUILD = ("$Format:%h$"):match("^%x+$")
ns.VERSION_TEXT = ns.VERSION .. (ns.BUILD and " (" .. ns.BUILD .. ")" or "")
local L = ns.L
local Skin = ns.Skin

local TICK = 0.2
local MIN_HITS = 3         -- hits on the target before an estimate shows
local MIN_TIME = 2         -- seconds since the first hit before an estimate shows
local GROUP = {            -- how the damage of a group goes, by where it fights
  bend = 1.5,              -- a party dungeon: it grows during the fight, the health lost goes with the
  bossBend = 1.4,          -- time to this power (1 = evenly): trash, and a boss
  early = 3,               -- a boss elsewhere: seconds of the pull not counted (the tank alone)
  share = 0.6,             -- ... but at least this share of the time counts; trash in a raid: always this share
}
local STALE = 30           -- a target met again after this long without a hit is counted anew
local PAUSE = 4            -- no hit for this long (and four times the usual gap): the time stands still
local HOLD, HOLD_MOST = 0.4, 0.8 -- solo: after a hit the number shown stays this long (the health the game
                                 -- shows follows the hit), but is worked out again at least this often
local FULL = 0.90          -- a target taken out of combat counts as full from here up
local STEP = 0.025         -- other targets: bands of this width, each with its own estimate
local LOWEST = 0.20        -- a target first hit below this share gets no estimate
-- how much must be lost since the start before a number shows. Solo: 5 % (a target that
-- was already hurt: 7.5 % below its band's middle). In a group or on a boss the damage
-- needs time to build up: after 10 s and 3 % (hurt: 7.5 %), or earlier once 20 % is lost
local LOST_SOLO, LOST_HURT = 0.05, 0.075
local GROUP_TIME, LOST_GROUP, LOST_EARLY = 10, 0.03, 0.20 -- bosses
local LOST_TRASH, LOST_TRASH_HURT = 0.08, 0.10            -- other enemies in a group
local MIN_HITS_PLATE = 5   -- nameplates that are neither target nor focus: hits come in bursts
local IDLE_PLATE = 4       -- such a nameplate shows nothing when its last hit is older than this
local IDLE_VIEW = 10       -- target / focus: no hit for this long -> the dim sign instead of the number
local EVADE = 3            -- a unit out of combat with no hit for this long starts anew
local CAP = 3600           -- the longest estimate (seconds)
local SLOTS = 8            -- targets remembered during one fight
local PLATES = 20          -- enemies followed by their nameplates at once
ns.LIMITS = { 0, 30, 60, 120, 300, 600 } -- "Show from": 0 = always
ns.PLATE_AT = { "TOP", "RIGHT", "LEFT" } -- above, right or left of the nameplate
ns.PLATE_Y, ns.PLATE_X = 60, 100 -- the offsets go from minus to plus this
ns.PLATE_LIMITS = { 30, 60, 90 } -- above nameplates: seconds only, up to 1:30
ns.URGENTS = { 0, 5, 10, 15, 20, 30, 45, 60 } -- "Last seconds in red": 0 = off
ns.EXECUTES = { -1, 0, 10, 15, 20, 25, 30, 35 } -- "Time to execute" (target and focus)
ns.WARNS = { 0, 15, 20, 30, 45, 60 } -- "Yellow before the red": 0 = off
-- longer times read as minutes: "~2:30" (to 10 s) from LONG s up, "~12 min" from MINUTES s up
local LONG, MINUTES = 90, 600
local SECONDS = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 16, 18, 20, 25, 30, 35, 40, 50, 60,
  75, 90, 120, 150, 180, 240, 300, 450, 600, 900, 1200, 1800, 2700, 3600 }

local DEFAULTS = {
  locked = true,
  scale = 1,       -- size of the seconds and the icon
  icon = true,
  tilde = true,    -- "~" before the seconds (they are an estimate)
  units = true,    -- "s" after the seconds ("6" instead of "6 s" when off; "2:30" and "12 min" stay)
  target = true,   -- the target frame (off: the target is still counted for its nameplate)
  showSolo = true, -- where a frame shows: alone / in a party / in a raid (any combination, per frame)
  showParty = true,
  showRaid = true,
  limit = 300,     -- seconds: show from here down (0 = always)
  urgent = 10,     -- seconds: red from here down (0 = off)
  elite = false,   -- only elite, rare and boss targets
  focus = false,   -- a second frame for the focus
  focusSame = true, -- the focus frame uses the target frame's settings
  plates = true,   -- follow enemies by their nameplates, also while they are not the target
  allPlates = true, -- seconds above every enemy's nameplate
  plateSame = false, -- the nameplates use the target frame's settings (own ones by default)
  warn = 20,       -- seconds: yellow from here down until the red (0 = off)
  execute = -1,    -- percent: a line "to 20 %: ~12 s" under the target and focus seconds
                   -- (-1 = by class: 20 for warriors and paladins, off for the others; 0 = off)
  plateAt = "LEFT", -- where the seconds stand at the nameplate: from its left edge (with the offsets
                    -- below: over the left end of the game's own nameplates), right of it or above it
  plateY = 24,     -- moved up (+) or down (-) from there (pixels)
  plateX = 60,     -- moved right (+) or left (-) from there (pixels)
  language = "auto", -- "auto" = the game's language, else one of ns.LANGUAGES
}
ns.DEFAULTS = DEFAULTS
ns.LOOK = { "scale", "icon", "tilde", "units", "limit", "urgent", "elite", "showSolo", "showParty", "showRaid", "warn", "execute" } -- what each frame can have of its own

local db
local function Print(fmt, ...)
  DEFAULT_CHAT_FRAME:AddMessage("|cffd650f0Last Breath Forever|r " .. string.format(fmt, ...))
end
ns.Print = Print

------------------------------------------------------------------------
-- /lbf log: what the addon counted and when, kept with the settings for bug reports. Off by
-- default; no names, no health. One line: the game's clock, a letter, what happened
------------------------------------------------------------------------
local logOn = false
local Log, LogHit, LogSettings, LogHeader
do
local LOG_HALF = 15000 -- the newest lines are kept: a full half becomes the old one, the old one before it goes
local hb, nhb = {}, 0 -- hits and health updates since the last line, written as one line
function Log(code, ...)
  if not logOn then return end
  local lines = db.logLines
  if #lines >= LOG_HALF then
    db.logOld, db.logLines = lines, {}
    lines = db.logLines
    LogHeader("turn")
  end
  if nhb > 0 then
    local n = nhb
    nhb = 0
    lines[#lines + 1] = string.format("%.2f h %s", GetTime(), table.concat(hb, " ", 1, n))
  end
  if not code then return end
  local line = string.format("%.2f %s", GetTime(), code)
  for i = 1, select("#", ...) do line = line .. " " .. tostring((select(i, ...))) end
  lines[#lines + 1] = line
end
function LogHit(what, now)
  if not what then nhb = 0 return end -- an emptied log
  if not logOn then return end
  nhb = nhb + 1
  hb[nhb] = string.format("%s@%.2f", what, now)
end
-- the settings, written when they are not the ones last written
local logSet
function LogSettings()
  if not logOn then return end
  local set = {}
  for _, k in ipairs({ "target", "focus", "focusSame", "plates", "allPlates", "plateSame", "plateAt", "locked" }) do
    set[#set + 1] = k .. "=" .. tostring(db[k])
  end
  for _, name in ipairs({ "t", "f", "p" }) do
    local c = name == "t" and db or db[name]
    for _, k in ipairs(ns.LOOK) do set[#set + 1] = name .. "." .. k .. "=" .. tostring(c and c[k]) end
  end
  local now = table.concat(set, " ")
  if now == logSet then return end
  logSet = now
  Log("set", now)
end
-- the first lines of a stretch: version, class, level, languages, the clock on the wall, settings
function LogHeader(why)
  if not logOn then return end
  -- a plain string or number, else "?"
  local function try(f, ...)
    if type(f) ~= "function" then return "?" end
    local ok, a, b = pcall(f, ...)
    if not ok then return "?" end
    if b ~= nil then a = b end
    if issecretvalue and issecretvalue(a) then return "?" end
    if type(a) ~= "string" and type(a) ~= "number" then return "?" end
    return a
  end
  pcall(function()
    Log("on", why, "v=" .. tostring(ns.VERSION), "build=" .. (ns.BUILD or "-"), "class=" .. try(UnitClass, "player"),
      "level=" .. try(UnitLevel, "player"), "game=" .. try(GetLocale), "lang=" .. tostring(db.language),
      "wall=" .. try(date, "%H:%M:%S"), "group=" .. try(GetNumGroupMembers))
    logSet = nil
    LogSettings()
  end)
end
end

------------------------------------------------------------------------
-- safe reads
------------------------------------------------------------------------
local function IsSecret(v) return issecretvalue ~= nil and issecretvalue(v) or false end

-- a plain boolean, or nil when the game keeps the answer to itself
local function Bool(f, ...)
  if type(f) ~= "function" then return nil end
  local ok, v = pcall(f, ...)
  if not ok or IsSecret(v) or type(v) ~= "boolean" then return nil end
  return v
end

-- a plain string or number, else nil
local function Plain(f, ...)
  if type(f) ~= "function" then return nil end
  local ok, v = pcall(f, ...)
  if not ok or IsSecret(v) then return nil end
  local t = type(v)
  if t ~= "string" and t ~= "number" then return nil end
  return v
end

-- where bugs go: named after help, after /lbf check and with the warning
local BUG_URL = "https://github.com/KesaObscura/LastBreathForever/issues"
ns.BUG_URL = BUG_URL
local function BugLink() Print(L.bugReport, BUG_URL) end
ns.Print, ns.BugLink = Print, BugLink

local warned
local function Broken(why)
  -- during /lbf selftest the trouble goes into its list instead of the chat
  if ns.selfTestNote then ns.selfTestNote(why or "the game did not answer as expected") return end
  if not warned then
    warned = true
    Print("%s", L.warnBroken)
    BugLink()
  end
end

------------------------------------------------------------------------
-- settings
------------------------------------------------------------------------
local function InList(list, v)
  for _, x in ipairs(list) do if x == v then return true end end
  return false
end

-- places at the nameplate that earlier versions gave by default: a player who kept one gets the new one
local OLD_PLATE_PLACES = { { "TOP", 6, 0 }, { "RIGHT", 6, 0 }, { nil, 6, 0 } }

local function InitDB()
  if type(LastBreathForeverDB) ~= "table" then LastBreathForeverDB = {} end
  db = LastBreathForeverDB
  if not db.platePlace2 then
    db.platePlace2 = true -- once: later choices of the player are never changed
    for _, o in ipairs(OLD_PLATE_PLACES) do
      if db.plateAt == o[1] and db.plateY == o[2] and (db.plateX == o[3] or db.plateX == nil) then
        db.plateAt, db.plateY, db.plateX = nil, nil, nil -- the new defaults fill them in below
      end
    end
  end
  for k, v in pairs(DEFAULTS) do
    if type(db[k]) ~= type(v) then db[k] = v end
  end
  -- the look of a frame: the target's lies in db itself, the focus' own in db.f
  local function look(t, limits)
    for _, k in ipairs(ns.LOOK) do
      if type(t[k]) ~= type(DEFAULTS[k]) then t[k] = DEFAULTS[k] end
    end
    if t.scale < 0.5 or t.scale > 3 then t.scale = DEFAULTS.scale end
    if not InList(limits or ns.LIMITS, t.limit) then t.limit = limits and limits[1] or DEFAULTS.limit end
    if not InList(ns.URGENTS, t.urgent) then t.urgent = DEFAULTS.urgent end
    if not InList(ns.WARNS, t.warn) then t.warn = DEFAULTS.warn end
    if not InList(ns.EXECUTES, t.execute) then t.execute = DEFAULTS.execute end
  end
  look(db)
  -- once one value for all frames: frames with their own settings start from the target's
  local function own(t)
    if t.warn == nil then t.warn = db.warn end
    if t.execute == nil then t.execute = db.execute end
  end
  if type(db.f) ~= "table" then
    db.f = {}
    for _, k in ipairs(ns.LOOK) do db.f[k] = db[k] end
  end
  own(db.f)
  look(db.f)
  if type(db.p) ~= "table" then
    -- plain numbers at the nameplates: only the last half minute, red like the target frame
    db.p = { scale = 0.8, icon = false, tilde = false, limit = 30, urgent = 10, elite = false }
  end
  if type(db.plateY) ~= "number" or math.abs(db.plateY) > ns.PLATE_Y then db.plateY = DEFAULTS.plateY end
  if type(db.plateX) ~= "number" or math.abs(db.plateX) > ns.PLATE_X then db.plateX = DEFAULTS.plateX end
  if not InList(ns.PLATE_AT, db.plateAt) then db.plateAt = DEFAULTS.plateAt end
  db.where, db.probeLog, db.probeBar = nil, nil, nil -- old keys no longer used
  own(db.p)
  look(db.p, ns.PLATE_LIMITS)
  db.onPlate = nil -- an old key no longer used
  local known = db.language == "auto"
  for _, l in ipairs(ns.LANGUAGES) do if l.code == db.language then known = true end end
  if not known then db.language = "auto" end
  ns.SetLanguage(db.language)
  for _, key in ipairs({ "point", "focusPoint", "optPoint" }) do
    local p = db[key]
    if p ~= nil and (type(p) ~= "table" or type(p[1]) ~= "number" or type(p[2]) ~= "number") then db[key] = nil end
  end
  if type(db.checks) ~= "table" then db.checks = {} end
  db.shots = nil -- an old key no longer used
  if type(db.logLines) ~= "table" then db.logLines = {} end
  if db.logOld ~= nil and type(db.logOld) ~= "table" then db.logOld = nil end
  if db.log ~= true then db.log = nil end
  logOn = db.log == true
  ns.db = db
end

------------------------------------------------------------------------
-- bands
------------------------------------------------------------------------
-- The addon cannot read how much health a unit had when it was first hit, so the health scale
-- is cut into bands: BANDS[k] = { lo, hi, start } (start = the share the estimate of that band
-- counts from). The game marks, once, the band the unit is in at its first hit; every band
-- has its own seconds on screen, and only the marked band's are seen.
-- Band 1 is "full" (90-100 %, counted from 100 %): only for a unit taken out of combat, whose
-- first hit may already take a big bite. A unit already fighting uses 2.5 % bands from 100 %
-- down (a mob at 91 % after an AoE is not taken for full).
local BANDS = { { lo = FULL, hi = 1.01, start = 1, full = true } }
do
  local hi = 1
  while hi - STEP >= LOWEST - 0.001 do
    BANDS[#BANDS + 1] = { lo = hi - STEP, hi = hi >= 1 and 1.01 or hi, start = hi - STEP / 2 }
    hi = hi - STEP
  end
end
-- below the lowest share there is too little left to count from: such a unit gets no seconds,
-- only the sign that it is followed
BANDS[#BANDS + 1] = { lo = 0, hi = LOWEST, start = LOWEST, low = true }
-- the bands a unit can be in: taken out of combat, or already fighting
local FRESH, FIGHTING = { 1 }, {}
for k = 2, #BANDS do
  FIGHTING[#FIGHTING + 1] = k
  if BANDS[k].hi <= FULL + 0.001 then FRESH[#FRESH + 1] = k end
end
ns.BANDS = BANDS

------------------------------------------------------------------------
-- what the game is asked
------------------------------------------------------------------------
-- the curves: the seconds, "Show from", red / white / yellow, the wait sign; the seconds to the
-- execute share and yes above it; which of the three texts, the minutes and tens of "~2:30"
local cv = {}
local bandCurves = {} -- [k]: yes while the health is inside band k
local ON, OFF -- the two colours of the yes / no curves, made once

local function NewCurve(colour)
  local make = C_CurveUtil and (colour and C_CurveUtil.CreateColorCurve or C_CurveUtil.CreateCurve)
  if not make then return nil end
  local ok, c = pcall(make)
  if not ok or not c then return nil end
  pcall(c.SetType, c, colour and Enum.LuaCurveType.Step or Enum.LuaCurveType.Linear)
  return c
end

local function InitCurves()
  cv.ttdCurve = NewCurve(false)
  cv.limitCurve, cv.urgentCurve, cv.normalCurve, cv.waitCurve = NewCurve(true), NewCurve(true), NewCurve(true), NewCurve(true)
  cv.warnCurve = NewCurve(true)
  cv.exeCurve, cv.exeGate = NewCurve(false), NewCurve(true)
  cv.formCurve = NewCurve(true)
  cv.minCurve, cv.tenCurve = NewCurve(false), NewCurve(false)
  if cv.minCurve then pcall(cv.minCurve.SetType, cv.minCurve, Enum.LuaCurveType.Step) end
  if cv.tenCurve then pcall(cv.tenCurve.SetType, cv.tenCurve, Enum.LuaCurveType.Step) end
  if not (cv.ttdCurve and cv.limitCurve and cv.urgentCurve and cv.normalCurve and cv.waitCurve and cv.warnCurve and cv.formCurve
      and cv.exeCurve and cv.exeGate
      and cv.minCurve and cv.tenCurve and CreateColor) then return false end
  ON, OFF = CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 0)
  for k, b in ipairs(BANDS) do
    local c = NewCurve(true)
    if not c then return false end
    if b.lo > 0 then
      c:AddPoint(0, OFF)
      c:AddPoint(b.lo, ON)
    else
      c:AddPoint(0, ON)
    end
    if b.hi <= 1 then c:AddPoint(b.hi, OFF) end
    bandCurves[k] = c
  end
  return true
end

-- the share of health at which a unit has `seconds` left, when it has been losing health
-- evenly for T seconds since it was at `start`: the same rule the seconds themselves follow
-- seconds = T * h / (start - h) - shift: shift > 0 when counted from the last hit (solo)
-- bend > 1: the loss speeds up, seconds = T * ((start / (start - h)) ^ (1 / bend) - 1)
local shift, bend = 0, 1
local function ShareAt(seconds, T, start)
  local x = math.max(seconds + shift, 0)
  return start * (1 - (T / (x + T)) ^ bend)
end

-- yes below the share, no above it (yesBelow) or the other way round
local function Band(curve, share, yesBelow)
  curve:ClearPoints()
  if share <= 0 then curve:AddPoint(0, yesBelow and OFF or ON) return end -- one point: the same everywhere
  curve:AddPoint(0, yesBelow and ON or OFF)
  curve:AddPoint(math.min(share, 1), yesBelow and OFF or ON)
end

-- a unit's nameplate frame, when the game shows one
local function PlateFrame(unit)
  local get = C_NamePlate and C_NamePlate.GetNamePlateForUnit
  if type(get) ~= "function" then return nil end
  local ok, f = pcall(get, unit)
  if not ok or IsSecret(f) or type(f) ~= "table" then return nil end
  return f
end
local function TargetPlateFrame() return PlateFrame("target") end

local function Percent(unit, curve) return pcall(UnitHealthPercent, unit, false, curve) end

-- the game's yes / no as the opacity of a frame or text; false when that did not work
local function Opacity(region, unit, curve)
  local ok, colour = Percent(unit, curve)
  if not ok or type(colour) ~= "table" then return false end
  local okA, _, _, _, a = pcall(colour.GetRGBA, colour)
  return okA and (pcall(region.SetAlpha, region, a)) or false
end

------------------------------------------------------------------------
-- tracks: one unit followed through a fight
------------------------------------------------------------------------
-- A track counts the hits on its unit and holds one frame per band. The game sets the opacity
-- of these frames once, at the first hit: visible for the band the unit was in, invisible for
-- the others. Whatever is shown for the unit sits inside them.
local root            -- parent of all tracks' frames; it carries the size
local targetSlots = {} -- tracks of "target": several, so a target met again keeps its count
local focusTrack
local cur             -- the track of the current target among targetSlots, or nil
-- enemies with a nameplate: counted from their first hit while they are not the target, so
-- their seconds are there the moment they become it (also in dungeons, where a target met
-- again cannot be told apart otherwise)
local plateTracks = {} -- [nameplate token] = track
local platePool = {}   -- free tracks
local platesOf = {}    -- ["target"] / ["focus"] = the track of that unit's nameplate, or nil
local plateStat = { seen = 0, hits = 0, yes = 0, no = 0, unknown = 0, shown = 0, kept = 0, reset = 0 } -- for /lbf check
local cost = { n = 0, sum = 0, max = 0 } -- milliseconds per update, for /lbf check
local errs = { n = 0 }                   -- errors in the update, for /lbf check
ns.errs = errs
local inCombat = false
local encounters = {} -- [id] = true: the boss encounters running now (two bosses can be fought at once)

local trackIds = 0
local function NewTrack(unit)
  trackIds = trackIds + 1
  local t = { id = trackIds, unit = unit, gates = {}, hits = 0, used = 0, maxHits = 0, asked = 0, failed = 0, paused = 0, bands = FIGHTING }
  for k = 1, #BANDS do
    local g = CreateFrame("Frame", nil, root)
    g:SetAlpha(0)
    t.gates[k] = g
  end
  return t
end

-- was the unit out of combat when its count began? yes / no / nil (the game did not say)
local fights = { yes = 0, no = 0, unknown = 0 } -- counted for /lbf check
local function Fighting(unit)
  local r = Bool(UnitAffectingCombat, unit)
  if r == true then fights.yes = fights.yes + 1 elseif r == false then fights.no = fights.no + 1
  else fights.unknown = fights.unknown + 1 end
  return r
end

-- a new count for the unit now in this track
local function Clear(t, why)
  if t.hit then Log("x", t.id, why) end -- a count ends, and what ended it
  t.guid, t.hit, t.lastHit, t.hits = nil, nil, nil, 0
  t.paused, t.workedAt, t.healthAt = 0, nil, nil
  t.away, t.dead = nil, nil
  for _, g in ipairs(t.gates) do g:SetAlpha(0) end
  -- only a unit known to be out of combat may count as full (when the game does not say:
  -- the narrow bands, which cost at most 1.25 % on a full one)
  t.bands = (Bool(UnitExists, t.unit) == true and Fighting(t.unit) == false) and FRESH or FIGHTING
end

local function Hit(t)
  if not t then return end
  local now = GetTime()
  if t.hit then
    if t.away then
      -- the target was away and is back: what hit it meanwhile was not seen, so the gap is no pause
      t.away = nil
    else
      -- a pause before this hit (crowd control, a boss out of reach, everyone on another enemy)
      -- is no part of the time the health was lost in: of a long gap only PAUSE seconds count
      -- (or four usual gaps, when that is more)
      local gap = t.hits > 1 and (t.lastHit - t.hit - t.paused) / (t.hits - 1) or 0
      local most = math.max(PAUSE, 4 * gap)
      if now - t.lastHit > most then t.paused = t.paused + (now - t.lastHit - most) end
    end
  end
  t.hits = t.hits + 1
  if t.hits > t.maxHits then t.maxHits = t.hits end
  t.lastHit = now
  if not t.hit then
    t.hit = now
    -- the game marks, once, the band this unit is in now; all other bands stay invisible
    local marked = true
    for _, k in ipairs(t.bands) do
      if not Opacity(t.gates[k], t.unit, bandCurves[k]) then
        for _, x in ipairs(t.gates) do x:SetAlpha(0) end
        t.failed = t.failed + 1
        marked = false
        break
      end
    end
    -- a count begins: its unit, whether it may count as full, and whether its band was found
    Log("f", t.id, t.unit, t.bands == FRESH and "full" or "hurt", marked and "ok" or "fail")
    -- the game did not answer: no count; the next hit asks again
    if not marked then t.hit, t.lastHit, t.hits = nil, nil, 0 end
  else
    LogHit(t.id, now)
  end
end

local function Hostile(unit)
  return Bool(UnitExists, unit) == true and Bool(UnitCanAttack, "player", unit) == true
    and Bool(UnitIsDeadOrGhost, unit) == false
end

local STRONG = { elite = true, rareelite = true, rare = true, worldboss = true }
local function Wanted(unit, cfg)
  if not cfg.elite then return true end
  if STRONG[Plain(UnitClassification, unit) or ""] then return true end
  return Plain(UnitLevel, unit) == -1
end

-- counting: the unit has been hit and is alive and wanted. Ready: enough hits and time
local function Counting(t, cfg)
  if not t or not t.hit then return false end
  if Bool(UnitExists, t.unit) ~= true then return false end
  local dead = Bool(UnitIsDeadOrGhost, t.unit)
  if dead == true and logOn and not t.dead then
    t.dead = true
    Log("d", t.id) -- it died
  end
  if dead ~= false then return false end
  return Wanted(t.unit, cfg)
end
local function Ready(t, plate)
  return t.hits >= (plate and MIN_HITS_PLATE or MIN_HITS) and GetTime() - t.hit - t.paused >= MIN_TIME
end

-- on a boss the damage builds up over the first seconds (the tank alone, then everyone); other
-- enemies of a group pull die too fast to wait for that
local function Boss(unit)
  if next(encounters) then return true end
  return Plain(UnitLevel, unit) == -1 or Plain(UnitClassification, unit) == "worldboss"
end
-- a group of three or more (two deal damage as evenly as one: they count as solo)
local function Grouped()
  local n = Plain(GetNumGroupMembers)
  return type(n) == "number" and n > 2 and n or false
end
-- inside a dungeon ("party") or a raid ("raid"), else false
local function Dungeon()
  local ok, _, kind = pcall(IsInInstance)
  if not ok or IsSecret(kind) then return false end
  return (kind == "party" or kind == "raid") and kind
end
-- how much must be lost since the start before a number shows
local function LostNeeded(unit, full, T)
  if Boss(unit) then
    return T >= GROUP_TIME and (full and LOST_GROUP or LOST_HURT) or LOST_EARLY
  elseif Grouped() then
    return full and LOST_TRASH or LOST_TRASH_HURT
  end
  return full and LOST_SOLO or LOST_HURT
end

-- the target's own track: found again by its id where the game tells units apart
local useCount = 0
local function TargetChanged()
  cur = nil
  if not Hostile("target") then Log("T", "-") return end
  local guid = Plain(UnitGUID, "target")
  if type(guid) ~= "string" then guid = nil end
  local best
  for _, t in ipairs(targetSlots) do
    if guid and t.guid == guid then cur = t break end
    if not best or t.used < best.used then best = t end
  end
  -- found again, but never hit (whether it is fighting is asked anew), or not hit for so long
  -- that it may have reset meanwhile: counted anew
  if cur and (not cur.hit or GetTime() - cur.lastHit > STALE) then
    Clear(cur, "old")
    cur.guid = guid
  end
  if not cur then
    best.unit = "target"
    Clear(best, "slot")
    best.guid = guid
    cur = best
  end
  if cur.hit then cur.away = true end -- met again: its hits were not seen meanwhile
  useCount = useCount + 1
  cur.used = useCount
  Log("T", cur.id, cur.hit and "known" or "new")
end

local function FocusChanged()
  local guid = Plain(UnitGUID, "focus")
  if type(guid) ~= "string" then guid = nil end
  -- the same enemy made the focus again keeps its count
  if guid and focusTrack.guid == guid and focusTrack.hit and Hostile("focus") then return end
  Clear(focusTrack, "focus")
  focusTrack.guid = guid
  Log("F", Hostile("focus") and focusTrack.id or "-")
end

-- the track a frame shows. Target, focus and a nameplate can all be the same enemy: then the
-- count that began first (the longest) is used, in both frames alike, never two counts mixed
-- which of two counts is used: the one that began first; on a tie (one hit seen by target,
-- focus and nameplate at the same moment) always the same one, so every frame agrees
local function Earlier(a, b)
  if not (a and a.hit) then return b end
  if not (b and b.hit) then return a end
  if a.hit ~= b.hit then return a.hit < b.hit and a or b end
  return a.id < b.id and a or b
end

-- a nameplate track that is free again
local function Release(t)
  Clear(t, "plate")
  t.orphan = nil
  platePool[#platePool + 1] = t
end

-- which nameplate is the target and which the focus. When the game does not say whether two
-- units are the same, their nameplate frames tell. A count kept for a target or focus whose
-- nameplate went away (an "orphan") goes on in the nameplate when it comes back
local function FindPlates()
  for _, unit in ipairs({ "target", "focus" }) do
    local old = platesOf[unit]
    local found
    if db.plates and Bool(UnitExists, unit) == true then
      local frame
      for token, t in pairs(plateTracks) do
        local r = Bool(UnitIsUnit, unit, token)
        if r == nil then
          frame = frame or PlateFrame(unit) or false
          local f = frame and PlateFrame(token)
          if f and f == frame then r = true end
          plateStat.unknown = plateStat.unknown + 1
        end
        if r == true then plateStat.yes = plateStat.yes + 1 found = token break
        elseif r == false then plateStat.no = plateStat.no + 1 end
      end
    end
    if found then
      local t = plateTracks[found]
      if old and old.orphan and old ~= t and Earlier(old, t) == old then
        -- the nameplate is back: its count is the one kept meanwhile
        old.unit, old.orphan = found, nil
        plateTracks[found] = old
        for _, u in ipairs({ "target", "focus" }) do if platesOf[u] == t then platesOf[u] = old end end
        Release(t)
        t = old
      end
      platesOf[unit] = t
    elseif old and old.orphan then
      platesOf[unit] = old -- no nameplate now: the kept count stays
    else
      platesOf[unit] = nil
    end
  end
end

-- an orphan of a unit that changed (new target / focus) is free again
local function DropOrphan(unit)
  local t = platesOf[unit]
  if t and t.orphan then
    platesOf[unit] = nil
    local other = unit == "target" and "focus" or "target"
    if platesOf[other] == t then
      t.unit = other -- still the other one's count
    else
      Release(t)
    end
  end
end

local PlateRemoved
local platesSeen = {} -- [token]: every nameplate in view, attackable or not
local function PlateAdded(token)
  if type(token) == "string" then platesSeen[token] = true end
  if not db.plates or type(token) ~= "string" then return end
  if plateTracks[token] then PlateRemoved(token) end -- an ADDED without the REMOVED before it
  if not Hostile(token) then return end
  local t = table.remove(platePool)
  if not t then
    local n = 0
    for _ in pairs(plateTracks) do n = n + 1 end
    if n >= PLATES then return end
    t = NewTrack(token)
  end
  t.unit = token
  Clear(t, "plate")
  plateTracks[token] = t
  plateStat.seen = plateStat.seen + 1
  Log("P+", token, t.id)
  if ns.PlateView then ns.PlateView(token) end
end

PlateRemoved = function(token)
  local t = plateTracks[token]
  if not t then return end
  plateTracks[token] = nil
  if ns.PlateGone then ns.PlateGone(token) end
  -- still the target's or the focus's count: kept (it goes on with their own hits)
  local asT, asF = platesOf.target == t, platesOf.focus == t
  if (asT or asF) and t.hit and Bool(UnitExists, asT and "target" or "focus") == true then
    t.unit, t.orphan = asT and "target" or "focus", true
    plateStat.kept = plateStat.kept + 1
    Log("P-", token, t.id, "kept")
    return
  end
  if asT then platesOf.target = nil end
  if asF then platesOf.focus = nil end
  Log("P-", token, t.id)
  Release(t)
end

local function PlateHit(token)
  local t = plateTracks[token]
  if not t then return end
  plateStat.hits = plateStat.hits + 1
  Hit(t)
end

local function ForgetAll()
  for _, t in ipairs(targetSlots) do Clear(t, "all") t.used = 0 end
  for _, t in pairs(plateTracks) do Clear(t, "all") end
  for unit in pairs(platesOf) do DropOrphan(unit) end
  Clear(focusTrack, "all")
  useCount = 0
  cur = nil
end

-- the end of the player's fight (also Feign Death or Vanish): the counts of units that are no
-- longer fighting are forgotten, and those of remembered targets (they cannot be asked)
local function FightEnded()
  local function done(t)
    return t.hit and Bool(UnitAffectingCombat, t.unit) ~= true
  end
  for _, t in ipairs(targetSlots) do
    if t ~= cur then
      Clear(t, "end")
      t.used = 0
    elseif done(t) then
      local guid = t.guid -- still the target: found again by its id later
      Clear(t, "end")
      t.guid = guid
    end
  end
  for _, t in pairs(plateTracks) do if done(t) then Clear(t, "end") end end
  for unit, t in pairs(platesOf) do if t.orphan and done(t) then DropOrphan(unit) end end
  if done(focusTrack) then Clear(focusTrack, "end") end
end

-- an enemy that reset (evade) while the player fights on: out of combat and no hit for a while
local function Evaded(t, now)
  return t and t.hit and now - (t.lastHit or t.hit) > EVADE and Bool(UnitAffectingCombat, t.unit) == false
end
local function ForgetEvaded()
  local now = GetTime()
  if Evaded(cur, now) then
    local guid = cur.guid -- still the target: found again by its id later
    Clear(cur, "evade")
    cur.guid = guid
    plateStat.reset = plateStat.reset + 1
  end
  if Evaded(focusTrack, now) then Clear(focusTrack, "evade") end
  for _, t in pairs(plateTracks) do if Evaded(t, now) then Clear(t, "evade") end end
  -- a count kept for the target or focus while its nameplate is away: evaded, it is let go too
  for unit, t in pairs(platesOf) do
    if t.orphan and Evaded(t, now) then DropOrphan(unit) end
  end
end

-- is `a` the same unit as `b`? true / false, or nil when the game does not say
local same = { yes = 0, no = 0, unknown = 0 } -- counted for /lbf check
local function Same(a, b)
  if Bool(UnitExists, b) ~= true then return false end
  local r = Bool(UnitIsUnit, a, b)
  if r == true then same.yes = same.yes + 1 elseif r == false then same.no = same.no + 1
  else same.unknown = same.unknown + 1 end
  return r
end

-- one count per enemy, picked once per update: target, focus and their nameplates read it
-- from here, so the same enemy shows the same number everywhere by construction
local chosen = {}
local function Pick(a, b)
  if (a and a.hit) or (b and b.hit) then return Earlier(a, b) end
  return a or b
end
local function SameTargetFocus()
  if Bool(UnitExists, "focus") ~= true or Bool(UnitExists, "target") ~= true then return false end
  local r = Same("target", "focus")
  if r ~= nil then return r end
  if platesOf.target and platesOf.target == platesOf.focus then return true end
  local a = PlateFrame("target")
  return a ~= nil and a == PlateFrame("focus")
end
local function Resolve()
  local t = Pick(cur, platesOf.target)
  local f = Pick(focusTrack, platesOf.focus)
  chosen.same = SameTargetFocus()
  if chosen.same then
    local x = Pick(t, f)
    t, f = x, x
  end
  chosen.target, chosen.focus = t, f
end
local function TrackFor(unit)
  if unit == "target" or unit == "focus" then return chosen[unit] end
  local plate = plateTracks[unit]
  if plate and plate == platesOf.target then return chosen.target end
  if plate and plate == platesOf.focus then return chosen.focus end
  return plate
end

------------------------------------------------------------------------
-- views: the frames on screen (target, focus)
------------------------------------------------------------------------
local views = {}
local lockBtn, setBtn

-- text with letters ("s", "с", "초"): only the game's own font objects keep every alphabet
local function BigFont(fs)
  for _, name in ipairs({ "GameFontNormalHugeOutline", "GameFontNormalLargeOutline",
                          "GameFontHighlightOutline", "GameFontHighlightLarge" }) do
    if _G[name] then fs:SetFontObject(name) return end
  end
end

-- the settings a frame goes by: the focus frame has its own or follows the target's
local function Cfg(v)
  if v.plateView then return db.plateSame and db or db.p end
  if v.unit == "focus" and not db.focusSame then return db.f end
  return db
end
ns.Cfg = Cfg


-- the point of the seconds and the point of the nameplate they are fixed to
local PLATE_POINTS = { TOP = { "BOTTOM", "TOP" }, RIGHT = { "LEFT", "RIGHT" }, LEFT = { "RIGHT", "LEFT" } }

-- a text format with or without the "~" in front (every format starts with it)
local function Fmt(fmt, cfg)
  if cfg.units == false and fmt == L.fmtSec then fmt = "~%.0f" end
  if cfg.tilde then return fmt end
  return (fmt:gsub("^~", ""))
end
ns.Fmt = Fmt

-- "Time to execute": the share (0-1) for target and focus; by class: warriors (Execute) and
-- paladins (Hammer of Wrath) at 20 %
local function ExecutePercent(e)
  if e == -1 then
    local ok, _, class = pcall(UnitClass, "player")
    if not ok or IsSecret(class) then return 0 end
    return (class == "WARRIOR" or class == "PALADIN") and 20 or 0
  end
  return e or 0
end
ns.ExecutePercent = ExecutePercent
-- "to 20 %: ~12 s" as a format for the seconds
local function ExeFmt(pct, cfg)
  local head = string.format(L.fmtExe, pct):gsub("%%", "%%%%")
  return head .. Fmt(L.fmtSec, cfg)
end

local function Place(v)
  local hud = v.hud
  local scale = Cfg(v).scale
  hud:SetScale(scale)
  hud:ClearAllPoints()
  local p = db[v.pointKey]
  -- at its unit's nameplate (above, right or left of it); its own place without one
  local plate = v.plateView and PlateFrame(v.unit) or nil
  v.anchor = plate
  local at = PLATE_POINTS[db.plateAt] or PLATE_POINTS.TOP
  if plate and pcall(hud.SetPoint, hud, at[1], plate, at[2], db.plateX / scale, db.plateY / scale) then
    return
  end
  v.anchor = nil
  hud:ClearAllPoints()
  if v.plateView then return end
  if p then
    -- the point is kept in screen units, so a new size leaves the frame where it is
    hud:SetPoint("CENTER", UIParent, "BOTTOMLEFT", p[1] / scale, p[2] / scale)
  else
    hud:SetPoint("CENTER", UIParent, "CENTER", 0, v.defaultY / scale)
  end
end

-- tipTitle and tipText are functions: the texts follow a change of language
local function HudButton(parent, text, tipTitle, tipText)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(80, 20)
  Skin.RedButton(b)
  b:SetNormalFontObject("GameFontNormalSmall")
  b:SetHighlightFontObject("GameFontHighlightSmall")
  b:SetText(text)
  local fs = b:GetFontString()
  if fs and fs.GetStringWidth then b:SetWidth(math.max(80, math.ceil(fs:GetStringWidth() or 0) + 20)) end
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(tipTitle(), 1, 1, 1)
    GameTooltip:AddLine(tipText(), 0.82, 0.82, 0.82, true)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  function b:SetLabel(t)
    self:SetText(t)
    local f = self:GetFontString()
    if f and f.GetStringWidth then self:SetWidth(math.max(80, math.ceil(f:GetStringWidth() or 0) + 20)) end
  end
  return b
end

local function HideCells(v)
  for _, c in ipairs(v.cells) do c.frame:Hide() end
  v.shows = nil -- the count whose seconds it shows
end

-- puts the view's seconds inside the frames of a track (or nowhere)
local function Attach(v, track)
  if v.track == track then return end
  v.track = track
  v.longAt = nil -- the minutes texts of the new unit are written at once
  if track then
    for k, c in ipairs(v.cells) do
      c.frame:SetParent(track.gates[k])
      c.frame:ClearAllPoints()
      c.frame:SetAllPoints(v.hud)
    end
  end
  HideCells(v)
end

local function BuildView(unit, pointKey, defaultY, label, plateView)
  local v = { unit = unit, pointKey = pointKey, defaultY = defaultY, cells = {} }
  local hud = CreateFrame("Frame", nil, UIParent)
  v.hud = hud
  hud:SetSize(150, 32)
  hud:SetMovable(true)
  hud:SetClampedToScreen(true)
  hud:RegisterForDrag("LeftButton")
  hud:SetScript("OnDragStart", function(self) if not db.locked then v.moving = true self:StartMoving() end end)
  -- the end of a drag, also when a fight locks the frame while it is dragged
  v.Drop = function()
    if not v.moving then return end
    v.moving = nil
    hud:StopMovingOrSizing()
    local x, y = hud:GetCenter()
    if x and y then
      local scale = Cfg(v).scale
      db[pointKey] = { x * scale, y * scale }
      Place(v)
    end
  end
  hud:SetScript("OnDragStop", function() v.moving = true v.Drop() end)
  -- while unlocked: a dark plate in the addon's colour with a sample
  v.plate = CreateFrame("Frame", nil, hud)
  v.plate:SetAllPoints()
  local bg = v.plate:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(Skin.BG[1], Skin.BG[2], Skin.BG[3], 0.85)
  -- the words and buttons around the unlocked frame keep their size whatever the frame's size:
  -- at 50 % they were too small to read or click
  v.chrome = CreateFrame("Frame", nil, UIParent)
  v.chrome:SetAllPoints(hud)
  -- the outline too: a 1 px line inside a frame at 50-90 % got thinner than a pixel and was
  -- drawn uneven or not at all
  for _, t in ipairs(Skin.Edge(v.chrome, Skin.ACCENT, 0.9)) do
    if t.SetSnapToPixelGrid then pcall(t.SetSnapToPixelGrid, t, true) end
    if t.SetTexelSnappingBias then pcall(t.SetTexelSnappingBias, t, 0) end
  end
  v.drag = v.chrome:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  v.drag:SetPoint("BOTTOM", hud, "TOP", 0, 4)
  v.drag:SetText(label)
  v.sample = v.plate:CreateFontString(nil, "OVERLAY")
  BigFont(v.sample)
  v.sampleIcon = v.plate:CreateTexture(nil, "ARTWORK")
  v.sampleIcon:SetSize(26, 26)
  v.sampleIcon:SetPoint("LEFT", hud, "LEFT", 3, 0)
  v.sampleIcon:SetTexture(Skin.LOGO)
  if not plateView then
    -- where the execute line will stand, while it is switched on for this frame
    v.sampleE = v.plate:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    v.sampleE:SetTextColor(1, 0.82, 0.55)
  end
  -- the seconds of each band; the opacity of a cell follows "Show from", set anew by the
  -- game on every update
  for k = 1, #BANDS do
    local c = {}
    c.frame = CreateFrame("Frame", nil, root)
    c.frame:SetAllPoints(hud)
    -- the number (its opacity: "Show from" and enough lost) and, while it waits, a dim icon
    -- (or a dim "...") that says "counting"
    c.num = CreateFrame("Frame", nil, c.frame)
    c.num:SetAllPoints(hud)
    c.wait = CreateFrame("Frame", nil, c.frame)
    c.wait:SetAllPoints(hud)
    c.waitIcon = c.wait:CreateTexture(nil, "ARTWORK")
    c.waitIcon:SetSize(26, 26)
    c.waitIcon:SetPoint("LEFT", hud, "LEFT", 3, 0)
    c.waitIcon:SetTexture(Skin.LOGO)
    c.waitIcon:SetAlpha(0.55)
    c.waitText = c.wait:CreateFontString(nil, "OVERLAY")
    BigFont(c.waitText)
    c.waitText:SetText("...")
    c.waitText:SetAlpha(0.55)
    c.icon = c.num:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(26, 26)
    c.icon:SetPoint("LEFT", hud, "LEFT", 3, 0)
    c.icon:SetTexture(Skin.LOGO)
    -- three ways to write the time, each in its own frame that the game shows or hides:
    -- seconds (white, or red at the end), "~2:30", "~12 min"
    c.sec = CreateFrame("Frame", nil, c.num)
    c.sec:SetAllPoints(hud)
    c.mss = CreateFrame("Frame", nil, c.num)
    c.mss:SetAllPoints(hud)
    c.mins = CreateFrame("Frame", nil, c.num)
    c.mins:SetAllPoints(hud)
    c.textL = c.mss:CreateFontString(nil, "OVERLAY")
    BigFont(c.textL)
    c.textL:SetTextColor(1, 1, 1)
    c.textM = c.mins:CreateFontString(nil, "OVERLAY")
    BigFont(c.textM)
    c.textM:SetTextColor(1, 1, 1)
    c.textN = c.sec:CreateFontString(nil, "OVERLAY")
    BigFont(c.textN)
    c.textN:SetTextColor(1, 1, 1)
    c.textU = c.sec:CreateFontString(nil, "OVERLAY")
    BigFont(c.textU)
    c.textU:SetTextColor(1, 0.25, 0.30)
    c.textU:SetAlpha(0)
    -- the last seconds also stand out by size, not only by colour (the font object stays: a
    -- font file of its own has no letters of other alphabets)
    if c.textU.SetTextScale then pcall(c.textU.SetTextScale, c.textU, 1.25) end
    c.textW = c.sec:CreateFontString(nil, "OVERLAY")
    BigFont(c.textW)
    c.textW:SetTextColor(1, 0.65, 0.1)
    c.textW:SetAlpha(0)
    if not plateView then
      -- under the seconds: how long until the enemy is down to the execute share
      c.exe = CreateFrame("Frame", nil, c.num)
      c.exe:SetAllPoints(hud)
      c.exe:SetAlpha(0)
      c.textE = c.exe:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      c.textE:SetTextColor(1, 0.82, 0.55)
    end
    if unit == "focus" then
      -- a small word over the seconds tells the second frame from the first
      c.tag = c.num:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
      c.tag:SetPoint("BOTTOM", hud, "TOP", 0, 1)
      c.tag:SetText(label)
    end
    c.frame:Hide()
    v.cells[k] = c
  end
  v.plateView = plateView
  if not plateView then views[#views + 1] = v end
  return v
end

-- the seconds above other enemies' nameplates: one small frame per nameplate, made when needed
local plateViews = {} -- [nameplate token] = view

-- "Show": alone, in a party, in a raid (looked up when the group changes); unknown: shown
local group = "showSolo"
local function CheckGroup()
  group = "showSolo"
  local okR, raid = pcall(IsInRaid)
  local okG, party = pcall(IsInGroup)
  if not okR or not okG or IsSecret(raid) or IsSecret(party) then group = nil return end
  if raid then group = "showRaid" elseif party then group = "showParty" end
end
ns.CheckGroup = CheckGroup

local function Enabled(v)
  -- unlocked frames always show, so they can be placed anywhere
  if db.locked and group and not Cfg(v)[group] then return false end
  if v.plateView then return db.plates and db.allPlates end
  -- the target's place holds the Lock and Settings buttons: while unlocked it shows even when
  -- the target's seconds are switched off
  if v.unit == "target" then return db.target or not db.locked end
  return db.focus
end

local ApplyView
local platesWere
function ns.Apply()
  CheckGroup()
  if not db.plates then
    for token in pairs(plateTracks) do PlateRemoved(token) end
  elseif platesWere == false then
    -- switched on again: the nameplates already in view are followed from now on
    for i = 1, 40 do
      local token = "nameplate" .. i
      if not plateTracks[token] and Bool(UnitExists, token) == true then PlateAdded(token) end
    end
    FindPlates()
  end
  platesWere = db.plates
  for _, v in ipairs(views) do ApplyView(v) end
  for _, v in pairs(plateViews) do ApplyView(v) end
  lockBtn:SetShown(not db.locked)
  setBtn:SetShown(not db.locked)
end

-- the look of one frame (size, icon, where the texts stand)
ApplyView = function(v)
    local unlocked = not db.locked
    local cfg = Cfg(v)
    local point, x = "CENTER", 0
    if cfg.icon then point, x = "LEFT", 34 end -- with the icon the seconds stand right of it
    Place(v)
    local on = Enabled(v)
    v.hud:SetShown(on and not (v.plateView and unlocked))
    v.hud:EnableMouse(unlocked and on)
    v.plate:SetShown(unlocked and on)
    v.chrome:SetShown(unlocked and on)
    v.sampleIcon:SetShown(cfg.icon)
    v.sample:ClearAllPoints()
    v.sample:SetPoint(point, v.hud, point, x, 0)
    v.sample:SetText(string.format(Fmt(L.fmtSec, cfg), 12))
    -- the execute line stands under the seconds: from their left edge beside the icon, else centred
    local function under(fs)
      fs:ClearAllPoints()
      if cfg.icon then fs:SetPoint("TOPLEFT", v.hud, "BOTTOMLEFT", x, -1)
      else fs:SetPoint("TOP", v.hud, "BOTTOM", 0, -1) end
    end
    if v.sampleE then
      under(v.sampleE)
      local pct = ExecutePercent(cfg.execute)
      v.sampleE:SetShown(pct > 0)
      if pct > 0 then v.sampleE:SetText(string.format(ExeFmt(pct, cfg), 8)) end
      if v.unit == "target" and lockBtn then
        -- the buttons under the target's place make room for the line
        local dy = pct > 0 and -(7 + 12 * (cfg.scale or 1)) or -5
        lockBtn:ClearAllPoints()
        lockBtn:SetPoint("TOPRIGHT", v.hud, "BOTTOM", -2, dy)
        setBtn:ClearAllPoints()
        setBtn:SetPoint("TOPLEFT", v.hud, "BOTTOM", 2, dy)
      end
    end
    for _, c in ipairs(v.cells) do
      -- the seconds sit inside a track's frames, not inside the frame on screen: they get
      -- the frame's size themselves
      c.frame:SetScale(cfg.scale)
      c.frame:ClearAllPoints()
      c.frame:SetAllPoints(v.hud)
      if c.textE then under(c.textE) end
      c.icon:SetShown(cfg.icon)
      c.waitIcon:SetShown(cfg.icon)
      c.waitText:SetShown(not cfg.icon)
      c.waitText:ClearAllPoints()
      c.waitText:SetPoint("CENTER", v.hud, "CENTER", 0, 0)
      c.textN:ClearAllPoints()
      c.textN:SetPoint(point, v.hud, point, x, 0)
      for _, fs in ipairs({ c.textU, c.textW }) do
        fs:ClearAllPoints()
        fs:SetPoint(point, v.hud, point, x, 0)
      end
      for _, fs in ipairs({ c.textL, c.textM }) do
        fs:ClearAllPoints()
        fs:SetPoint(point, v.hud, point, x, 0)
      end
    end
    -- hidden: the seconds leave the frame at once (a round still worked out writes nothing)
    if not on or unlocked then Attach(v, nil) HideCells(v) end
    if v.plateView then
      v.plate:Hide()
      v.chrome:Hide()
      v.hud:EnableMouse(false)
    end
end

function ns.SetLocked(locked, quiet)
  if locked then for _, v in ipairs(views) do if v.Drop then v.Drop() end end end
  db.locked = locked and true or false
  ns.Apply()
  if not quiet then Print("%s", db.locked and L.msgLocked or L.msgUnlocked) end
  if ns.RefreshOptions then ns.RefreshOptions() end
end

function ns.ResetPosition()
  db.point, db.focusPoint = nil, nil
  ns.Apply()
  Print("%s", L.msgReset)
end

-- the texts on screen after a change of language
function ns.OnLanguageChanged()
  for _, v in ipairs(views) do
    v.drag:SetText(v.unit == "target" and L.hudDrag or L.hudFocus)
    for _, c in ipairs(v.cells) do
      if c.tag then c.tag:SetText(L.hudFocus) end
      -- the seconds are written anew on the next update, in the new language
    end
  end
  lockBtn:SetLabel(L.optLock)
  setBtn:SetLabel(L.hudSettings)
  ns.Apply()
end

-- frames above nameplates are reused: at most PLATES are ever made, a few of them before a fight
local freeViews, builtPlates = {}, 0
local PREBUILT = 8
function ns.PlateView(token)
  if plateViews[token] then return end
  local v = table.remove(freeViews)
  if not v then
    if builtPlates >= PLATES then return end
    builtPlates = builtPlates + 1
    v = BuildView(token, nil, 0, nil, true)
  end
  v.unit, v.anchor, v.longAt = token, nil, nil
  plateViews[token] = v
  ApplyView(v)
end
function ns.PlateGone(token)
  local v = plateViews[token]
  if not v then return end
  Attach(v, nil)
  v.anchor = nil
  v.hud:ClearAllPoints()
  v.hud:Hide()
  plateViews[token] = nil
  freeViews[#freeViews + 1] = v
end
local function Prebuild()
  if not (db.plates and db.allPlates) then return end
  while builtPlates < PREBUILT do
    builtPlates = builtPlates + 1
    local v = BuildView("nameplate0", nil, 0, nil, true)
    v.hud:Hide()
    freeViews[#freeViews + 1] = v
  end
end
ns.Prebuild = Prebuild
function ns.PlateViewsBuilt() return builtPlates end

local function BuildAll()
  root = CreateFrame("Frame", nil, UIParent)
  root:SetSize(1, 1)
  root:SetPoint("CENTER")
  for i = 1, SLOTS do targetSlots[i] = NewTrack("target") end
  focusTrack = NewTrack("focus")
  local main = BuildView("target", "point", 140, L.hudDrag)
  BuildView("focus", "focusPoint", 100, L.hudFocus)
  lockBtn = HudButton(main.chrome, L.optLock, function() return L.optLock end, function() return L.tipHudLock end)
  lockBtn:SetPoint("TOPRIGHT", main.hud, "BOTTOM", -2, -5)
  lockBtn:SetScript("OnClick", function() ns.SetLocked(true) end)
  setBtn = HudButton(main.chrome, L.hudSettings, function() return L.hudSettings end, function() return L.tipHudSettings end)
  setBtn:SetPoint("TOPLEFT", main.hud, "BOTTOM", 2, -5)
  setBtn:SetScript("OnClick", function() if ns.ToggleOptions then ns.ToggleOptions(true) end end)
  ns.views, ns.hud, ns.cells = views, main.hud, main.cells
  ns.lockBtn = lockBtn
  ns.targetSlots, ns.focusTrack, ns.plateTracks, ns.plateViews = targetSlots, focusTrack, plateTracks, plateViews
end

------------------------------------------------------------------------
-- update
------------------------------------------------------------------------
-- the cells of one band in all frames of a job, and the opacity / text the game gave, set on all
local cs, ncs = {}, 0
-- what a cycle works out is written at its end, all at once: the target's frame, the focus's
-- and their nameplates then change in the same frame and always show the same seconds
local pending, np = {}, 0
local cycleN = 0 -- which cycle the answers belong to
local function Later(region, method, value, view, track, hit)
  np = np + 1
  local p = pending[np]
  if not p then p = {} pending[np] = p end
  p[1], p[2], p[3], p[4], p[5], p[6] = region, method, value, view, track, hit
end
local function Flush()
  local bad, ids, last = false, logOn and "" or nil, nil
  for i = 1, np do
    local p = pending[i]
    local r, v = p[1], p[4]
    if v then
      if ids and p[5].id ~= last then last = p[5].id ids = ids .. tostring(last) .. "," end
      -- a frame is shown only while its view still shows the count it was worked out for
      local t = p[5]
      if v.track == t and t.hit == p[6] then r:Show() v.shows = t.hit end
    elseif not pcall(r[p[2]], r, p[3]) then
      bad = true
    end
    for k = 1, 6 do p[k] = nil end
  end
  if np > 0 then Log("w", np, ids) end -- the numbers of this round are on screen
  np = 0
  if bad then Broken() end
end
local function Alpha(field, a)
  for i = 1, ncs do Later(cs[i][field], "SetAlpha", a) end
  return true
end
local function Op(field, unit, curve)
  local ok, colour = Percent(unit, curve)
  if not ok or type(colour) ~= "table" then return false end
  local okA, _, _, _, a = pcall(colour.GetRGBA, colour)
  return okA and Alpha(field, a)
end
local function Text(field, text)
  for i = 1, ncs do Later(cs[i][field], "SetText", text) end
end

-- the share of SECONDS[i] for the current T is start * fac[i]
local fac = {}

-- the seconds of one band: text, "Show from", red or white. plate: the frames above nameplates
-- (seconds only, no "counting" sign)
local function ShowBand(t, k, T, cfg, long, plate)
  local b, unit = BANDS[k], t.unit
  if b.low then return Alpha("num", 0) and Alpha("wait", plate and 0 or 1) end
  local start = b.start
  local limit = cfg.limit > 0 and cfg.limit or CAP
  if plate and limit > LONG then limit = LONG end
  -- the seconds: points up to the first one past what can be shown
  -- always up to LONG: every frame of the enemy (whatever its own "Show from") reads one answer
  local upTo = LONG
  cv.ttdCurve:ClearPoints()
  cv.ttdCurve:AddPoint(0, 1) -- never "~0 s" over an enemy that is alive
  for i = 1, #SECONDS do
    if fac[i] > 0 then cv.ttdCurve:AddPoint(start * fac[i], SECONDS[i]) end
    if SECONDS[i] > upTo then break end
  end
  cv.ttdCurve:AddPoint(1, CAP)
  -- one answer per enemy and band in a cycle: the target's frame, the focus's and their
  -- nameplates use the same seconds (asked again only if this frame can show more of them)
  t.sec = t.sec or {}
  local got = t.sec[k]
  local seconds
  if got and got.n == cycleN and got.up >= upTo then
    seconds = got.s
  else
    local ok, s = Percent(unit, cv.ttdCurve)
    if not ok then return false end
    seconds = s
    if not got then got = {} t.sec[k] = got end
    got.n, got.up, got.s = cycleN, upTo, s
  end
  local okT, text = pcall(string.format, Fmt(L.fmtSec, cfg), seconds)
  if not okT then return false end
  Text("textN", text)
  Text("textU", text)
  Text("textW", text)
  -- "Show from": hidden while more than the limit is left, and until the unit has lost
  -- enough for an estimate; while it waits for that, the dim "counting" sign
  local top = start - LostNeeded(unit, b.full, t.since or T)
  Band(cv.limitCurve, math.min(ShareAt(limit, T, start), top), true)
  if not Op("num", unit, cv.limitCurve) then return false end
  if plate then
    if not Alpha("wait", 0) then return false end
  else
    -- the sign also while more than "Show from" is left: the frame is never empty in a fight
    Band(cv.waitCurve, math.min(ShareAt(limit, T, start), top), false)
    if not Op("wait", unit, cv.waitCurve) then return false end
  end
  -- which text: seconds below LONG, "~2:30" up to MINUTES, "~12 min" above
  if limit > LONG then
    local hLong, hMin = ShareAt(LONG, T, start), ShareAt(MINUTES, T, start)
    Band(cv.formCurve, hLong, true)
    if not Op("sec", unit, cv.formCurve) then return false end
    cv.formCurve:ClearPoints()
    cv.formCurve:AddPoint(0, OFF)
    cv.formCurve:AddPoint(hLong, ON)
    cv.formCurve:AddPoint(math.min(hMin, 1), OFF)
    if not Op("mss", unit, cv.formCurve) then return false end
    if limit > MINUTES then
      Band(cv.formCurve, hMin, false)
      if not Op("mins", unit, cv.formCurve) then return false end
    elseif not Alpha("mins", 0) then
      return false
    end
    -- the minutes texts change at most every 10 s: written once a second
    if long then
      -- "~2:30": rounded to 10 s. D = 100, 110, ... starts at D - 5 s
      cv.minCurve:ClearPoints()
      cv.tenCurve:ClearPoints()
      cv.minCurve:AddPoint(0, 1)
      cv.tenCurve:AddPoint(0, 3)
      for D = 100, math.min(MINUTES - 10, limit + 10), 10 do
        local h = ShareAt(D - 5, T, start)
        cv.minCurve:AddPoint(h, math.floor(D / 60))
        cv.tenCurve:AddPoint(h, (D % 60) / 10)
      end
      local okM, m = Percent(unit, cv.minCurve)
      local okD, d = Percent(unit, cv.tenCurve)
      if not (okM and okD) then return false end
      local okL, txt = pcall(string.format, Fmt(L.fmtMss, cfg), m, d)
      if not okL then return false end
      Text("textL", txt)
      if limit > MINUTES then
        -- "~12 min": rounded to the minute
        cv.minCurve:ClearPoints()
        cv.minCurve:AddPoint(0, MINUTES / 60)
        for M = MINUTES / 60 + 1, math.min(CAP / 60, math.floor(limit / 60) + 1) do
          cv.minCurve:AddPoint(ShareAt(M * 60 - 30, T, start), M)
        end
        local okN, n = Percent(unit, cv.minCurve)
        if not okN then return false end
        local okT2, txt2 = pcall(string.format, Fmt(L.fmtMin, cfg), n)
        if not okT2 then return false end
        Text("textM", txt2)
      end
    end
  elseif not (Alpha("sec", 1) and Alpha("mss", 0) and Alpha("mins", 0)) then
    return false
  end
  -- white, then yellow, then red at the end: one of the three texts
  local red = cfg.urgent > 0 and ShareAt(cfg.urgent, T, start) or 0
  local warn = cfg.warn or 0
  local yellow = (warn > cfg.urgent) and ShareAt(warn, T, start) or red
  if cfg.urgent > 0 then
    Band(cv.urgentCurve, red, true)
    if not Op("textU", unit, cv.urgentCurve) then return false end
  elseif not Alpha("textU", 0) then
    return false
  end
  if yellow > red then
    cv.warnCurve:ClearPoints()
    if red > 0 then cv.warnCurve:AddPoint(0, OFF) end
    cv.warnCurve:AddPoint(red, ON)
    cv.warnCurve:AddPoint(math.min(yellow, 1), OFF)
    if not Op("textW", unit, cv.warnCurve) then return false end
  elseif not Alpha("textW", 0) then
    return false
  end
  if yellow > 0 then
    Band(cv.normalCurve, yellow, false)
    if not Op("textN", unit, cv.normalCurve) then return false end
  elseif not Alpha("textN", 1) then
    return false
  end
  if plate then return true end
  -- target and focus: the seconds until the enemy is down to the execute share (hidden below it,
  -- and for an enemy first hit at or below it)
  local pct = ExecutePercent(cfg.execute)
  local share = pct / 100
  if share > 0 and share < start - 0.001 then
    cv.exeCurve:ClearPoints()
    cv.exeCurve:AddPoint(0, 0)
    cv.exeCurve:AddPoint(share, 0)
    local last = share
    for i = 1, #SECONDS do
      local x = SECONDS[i] + shift
      if x > 0 then
        local h = start - (start - share) * (T / (T + x)) ^ bend
        if h >= 1 then break end
        if h > last + 1e-6 then cv.exeCurve:AddPoint(h, SECONDS[i]) last = h end
      end
    end
    cv.exeCurve:AddPoint(1, CAP)
    local ok, s = Percent(unit, cv.exeCurve)
    if not ok then return false end
    local okE, txt = pcall(string.format, ExeFmt(pct, cfg), s)
    if not okE then return false end
    Text("textE", txt)
    Band(cv.exeGate, share, false)
    if not Op("exe", unit, cv.exeGate) then return false end
  elseif not Alpha("exe", 0) then
    return false
  end
  return true
end

-- a job: one count shown in all frames that have the same settings. The game is asked once per
-- job, so the same enemy costs the same however many frames show it, and shows the same number
local jobs, nJobs = {}, 0
local collecting = false -- jobs are gathered only when a new cycle starts
local function AddJob(v, t)
  Attach(v, t)
  if not collecting then return end
  local cfg, plate = Cfg(v), v.plateView and true or false
  for i = 1, nJobs do
    local j = jobs[i]
    if j.t == t and j.cfg == cfg and j.plate == plate then
      j.n = j.n + 1
      j.views[j.n] = v
      return
    end
  end
  nJobs = nJobs + 1
  local j = jobs[nJobs]
  if not j then j = { views = {} } jobs[nJobs] = j end
  j.t, j.cfg, j.plate, j.n, j.isTarget = t, cfg, plate, 1, nil
  j.views[1] = v
end

local function HideJob(j)
  for i = 1, j.n do HideCells(j.views[i]) end
end

-- the work of one update cycle, spread over the next frames: at most WORK_MS per frame, so a
-- big pull never stalls a frame. A new cycle starts once the last one is done, every CYCLE s
local CYCLE, WORK_MS = 0.4, 2
local qi = 1          -- the job being worked on
local qk = 0          -- its last band done
local cycleAt, forceCycle = -1, true
local cycleForced = false -- this cycle was asked for (a new target, new settings): nothing is kept
local workViews = {}
local stats = { asked = 0, failed = 0 } -- the target frame's, for /lbf check

-- what a job needs before its bands: hidden, the "counting" sign, or the seconds (true)
local function Prepare(j)
  local t, cfg = j.t, j.cfg
  if not Counting(t, cfg) then HideJob(j) return false end
  -- enemies that are neither target nor focus wait for a few more hits
  local own = j.plate and t ~= chosen.target and t ~= chosen.focus
  -- no one has hit it for a while (crowd control, kiting, everyone on another mob): no number
  -- that pretends to know when it dies, the dim sign until it is hit again
  local idle = t.lastHit and GetTime() - t.lastHit > IDLE_VIEW
  if idle or not Ready(t, own) then
    if j.plate then HideJob(j) return false end
    -- a few hits or seconds still missing: only the "counting" sign
    for i = 1, j.n do
      j.views[i].shows = nil
      for _, c in ipairs(j.views[i].cells) do c.num:SetAlpha(0) c.wait:SetAlpha(1) c.frame:Show() end
    end
    return false
  end
  local now = GetTime()
  -- solo: the health the game shows follows a hit by up to HOLD seconds, and for some hits the
  -- health moves first and the hit comes later; meanwhile new hits with old health or new health
  -- with old hits would make the seconds jump, so the frames keep what they show. Not when a
  -- frame shows nothing of this count yet, and not for longer than HOLD_MOST: hits that come
  -- quicker than that still move the number
  local moved = (t.lastHit and now - t.lastHit < HOLD) or (t.healthAt and now - t.healthAt < HOLD)
  if not cycleForced and moved and t.workedAt and now - t.workedAt < HOLD_MOST
      and not Grouped() then
    local all = true
    for i = 1, j.n do if j.views[i].shows ~= t.hit then all = false break end end
    if all then
      if logOn and not j.plate then Log("k", t.id) end -- a cycle that kept the number
      return false
    end
  end
  j.long = false
  for i = 1, j.n do
    local v = j.views[i]
    if now - (v.longAt or 0) >= 1 then j.long = true end
    if v == views[1] then j.isTarget = true end
  end
  if j.long then for i = 1, j.n do j.views[i].longAt = now end end
  t.asked = t.asked + 1
  if j.isTarget then stats.asked = stats.asked + 1 end
  j.hit = t.hit -- the count this job is for; a count that ends or starts anew meanwhile is skipped
  return true
end

-- the seconds of the job's bands, from band `from` on, until the time of this frame is used up
local function Work(clock, t0)
  while qi <= nJobs do
    local j = jobs[qi]
    local t = j.t
    -- only frames that still show this count (the target may have changed meanwhile), and only
    -- while the count is the one the job was made for
    ncs = 0
    if t.hit and t.hit == j.hit and t.hits >= 2 then
      for i = 1, j.n do
        if j.views[i].track == t then ncs = ncs + 1 cs[ncs] = j.views[i] end
      end
    end
    if ncs > 0 and qk == 0 then
      -- the first hit already took its share of health but no time: count one average gap
      -- between hits before it. Pauses are no part of the time
      local now = GetTime()
      local unit = t.unit
      local group, inside = Grouped(), Dungeon()
      local solo = not group
      local last, hits, paused = t.lastHit, t.hits, t.paused
      j.bend = 1
      t.workedAt = cycleAt -- the cycle's start: every job of this enemy in it counts the same
      local gap = (last - t.hit - paused) / (hits - 1)
      local u = now - last
      local T = last - t.hit - paused + gap -- at the last hit
      if solo and last - t.hit - paused >= MIN_TIME then
        -- solo: hits come slowly and the health only moves on a hit, so count from the last
        -- hit and go on counting down between hits (instead of going up until the next one);
        -- when the next hit is late the seconds stand still
        j.T, j.shift = T, math.min(u, gap) - gap / 2
        t.since = T
      else
        -- the time runs on between hits, but stands still in a pause
        T = T + math.min(u, math.max(PAUSE, 4 * gap))
        t.since = T -- the time the fight on it has lasted: how much must be lost goes by this
        if solo then
          j.T, j.shift = T, 0
        elseif inside == "party" then
          -- a dungeon group: bosses and trash lose their health faster and faster
          j.T, j.shift, j.bend = T, 0, Boss(unit) and GROUP.bossBend or GROUP.bend
        elseif inside and not Boss(unit) then
          -- trash in a raid dies faster at its end than at its start (the group turns to it)
          j.T, j.shift = GROUP.share * T, 0
        else
          -- the first seconds of a pull (the tank alone) say too little
          j.T, j.shift = math.max(T - GROUP.early, GROUP.share * T), 0
        end
      end
      if j.T < 0.5 then j.T = 0.5 end -- (never needed while a count shows only after MIN_TIME)
      if logOn and not j.plate then
        -- what the seconds of the target's and the focus's frame are worked out from
        pcall(function()
          local who = ""
          for i = 1, ncs do who = who .. (cs[i] == views[1] and "t" or cs[i] == views[2] and "f" or "p") end
          Log("c", t.id, who, string.format("T=%.2f shift=%.2f gap=%.3f hits=%d paused=%.2f p=%.1f", j.T, j.shift, gap, hits, paused, j.bend),
            solo and "solo" or (inside and not Boss(unit)) and "dungeon" or Boss(unit) and "boss" or "group", tostring(Plain(GetNumGroupMembers) or 0))
        end)
      end
      shift, bend = j.shift, j.bend
      for i = 1, #SECONDS do
        local x = math.max(SECONDS[i] + shift, 0)
        fac[i] = 1 - (j.T / (x + j.T)) ^ bend
      end
    end
    local bands = t.bands
    local failed = false
    if ncs > 0 then
      local vs = workViews
      for i = 1, ncs do vs[i] = cs[i] end
      while qk < #bands do
        qk = qk + 1
        local k = bands[qk]
        for i = 1, ncs do cs[i] = vs[i].cells[k] end
        shift, bend = j.shift or 0, j.bend or 1
        if not ShowBand(t, k, j.T, j.cfg, j.long, j.plate) then failed = true break end
        if clock and qk < #bands and clock() - t0 > WORK_MS then
          return false -- go on in the next frame
        end
      end
      if failed then
        t.failed = t.failed + 1
        if j.isTarget then stats.failed = stats.failed + 1 end
        for i = 1, ncs do HideCells(vs[i]) end
        Broken()
      else
        for i = 1, ncs do
          for _, c in ipairs(vs[i].cells) do Later(c.frame, "Show", nil, vs[i], t, j.hit) end
        end
      end
    end
    qi, qk = qi + 1, 0
  end
  return true
end

local plateTurn = 0
local PLATES_PER_TICK = 2
local list = {}
local recheckAt = 0
-- the target met again has a nameplate whose count went on while the target's own stood still:
-- the nameplate's count is the one to use
local function Missed()
  if not (cur and cur.hit and cur.away) then return end
  -- a count that heard the hits while the target was away: its nameplate's, or the focus's when
  -- the focus is the same enemy; it must have begun before the target's last hit
  local w = platesOf.target
  if not (w and w.hit) and focusTrack.hit and Bool(UnitIsUnit, "target", "focus") == true then w = focusTrack end
  local size = Plain(GetNumGroupMembers)
  if w and w.hit and w.lastHit > cur.lastHit then
    -- it was hit meanwhile: the witness's count is used when it knows the fight about as long as
    -- the target's does; a younger one only says that the gap was no pause (away stays)
    if w.hit <= cur.hit + PAUSE then
      local guid = cur.guid
      Clear(cur, "missed")
      cur.guid = guid
    end
  elseif w and w.hit and w.hit <= cur.lastHit then
    cur.away = nil -- no one hit it: a pause like any other
  elseif type(size) ~= "number" or size < 2 then
    cur.away = nil -- nothing heard it, and alone no one else hits it: a pause
  end
end

local function Update()
  ForgetEvaded()
  -- an enemy that could not be attacked when it was taken into the target, or when its
  -- nameplate came into view, and can be now
  if not cur and Hostile("target") then TargetChanged() FindPlates() Missed() end
  local now0 = GetTime()
  if now0 - recheckAt >= 1 then
    recheckAt = now0
    local added = false
    for token in pairs(platesSeen) do
      if not plateTracks[token] and Hostile(token) then PlateAdded(token) added = true end
    end
    if added then FindPlates() end
  end
  Resolve()
  local now = GetTime()
  local cycle = ns.CYCLE or CYCLE
  collecting = qi > nJobs and (forceCycle or cycle <= 0 or now - cycleAt >= cycle)
  if forceCycle and not collecting then
    -- a new target or focus: the cycle running is dropped, its numbers would come late
    qi, qk, collecting = nJobs + 1, 0, true
    -- what it would have written is gone: the next cycle writes the minutes texts again
    for i = 1, nJobs do for k = 1, jobs[i].n do jobs[i].views[k].longAt = nil end end
  end
  if collecting then
    cycleForced = forceCycle
    nJobs, qi, qk, cycleAt, forceCycle = 0, 1, 0, now, false
    np = 0 -- a cycle dropped half way writes nothing
    cycleN = cycleN + 1
  end
  -- target and focus: each in its own frame
  for _, v in ipairs(views) do
    local t = nil
    if logOn then
      -- the log: the target or the focus died
      local own = v == views[1] and cur or v == views[2] and focusTrack
      if own and own.hit and not own.dead and Bool(UnitIsDeadOrGhost, v.unit) == true then
        own.dead = true
        Log("d", own.id)
      end
    end
    if db.locked and Enabled(v) and Hostile(v.unit) then t = TrackFor(v.unit) end
    if t and not Counting(t, Cfg(v)) then t = nil end
    if t then AddJob(v, t) else Attach(v, nil) HideCells(v) end
  end
  -- the seconds above nameplates. The target's and the focus's on every update (the same
  -- number as their frames at all times); the others, to keep a big pull cheap, at most
  -- PLATES_PER_TICK per update in turn, keeping their last numbers meanwhile. Enemies that died,
  -- went away or have not been hit for a while show nothing, at once
  local n = 0
  for token, v in pairs(plateViews) do
    local t = plateTracks[token] and TrackFor(token)
    local f = t and db.locked and Enabled(v) and PlateFrame(token)
    if not f or not Counting(t, Cfg(v)) then
      Attach(v, nil)
    else
      if f ~= v.anchor then Place(v) end
      if t == chosen.target or t == chosen.focus then
        AddJob(v, t)
      elseif now - (t.lastHit or 0) > IDLE_PLATE or not Ready(t, true) then
        -- (an enemy without enough hits yet takes no turn from those that show seconds)
        Attach(v, nil)
      else
        n = n + 1
        list[n] = token
      end
    end
  end
  for i = n + 1, #list do list[i] = nil end
  table.sort(list)
  if collecting then
    for _ = 1, math.min(n, PLATES_PER_TICK) do
      plateTurn = plateTurn % n + 1
      local token = list[plateTurn]
      AddJob(plateViews[token], TrackFor(token))
    end
    -- the cheap part at once; jobs with seconds to work out stay in the list for Work
    local m = 0
    for i = 1, nJobs do
      local j = jobs[i]
      if Prepare(j) then
        m = m + 1
        jobs[i], jobs[m] = jobs[m], j
      end
    end
    nJobs = m
  end
  local shown = 0
  for _, v in pairs(plateViews) do if v.track then shown = shown + 1 end end
  if shown > plateStat.shown then plateStat.shown = shown end
end
ns.Update = Update
ns.ForceCycle = function() forceCycle = true end
-- a new target or focus: the cycle running is dropped at once with all it has not written yet
-- (it would read the new unit through the old count), the old seconds are hidden
-- (only the frame whose unit changed is emptied; the other one keeps what it shows)
local function DropCycle(view)
  for i = 1, nJobs do for k = 1, jobs[i].n do jobs[i].views[k].longAt = nil end end
  qi, qk, np = nJobs + 1, 0, 0
  forceCycle = true
  for _, v in ipairs(views) do v.longAt = nil end
  if view then HideCells(view) end
end

------------------------------------------------------------------------
-- what the game answered (for bug reports): /lbf check
------------------------------------------------------------------------
local function Yn(v) if v == true then return "y" elseif v == false then return "n" end return "?" end

-- for /lbf check: hits on the target per 3 s in boss fights (does the hit rate show the group
-- arriving, adds, phases?); at most 3 minutes per line
local rate = { n = 0, at = nil, hits = 0, list = {} }
local function RateStep()
  local now = GetTime()
  local t = cur
  if not (inCombat and t and t.hit and Boss("target")) then rate.at = nil return end
  if not rate.at or rate.track ~= t then rate.at, rate.track, rate.hits = now, t, t.hits return end
  if now - rate.at >= 3 and #rate.list < 60 then
    rate.list[#rate.list + 1] = t.hits - rate.hits
    rate.at, rate.hits = now, t.hits
  end
end
ns.RateStep = RateStep
ns.InCombat = function() return inCombat end

-- false only when the game says its enemy nameplates are off
function ns.EnemyPlatesOff()
  local get = (C_CVar and C_CVar.GetCVarBool) or GetCVarBool
  if type(get) ~= "function" then return false end
  local ok, on = pcall(get, "nameplateShowEnemies")
  return ok and on == false
end

local function CheckLine(why, id)
  local parts = { date("%H:%M:%S"), why, "enc=" .. tostring(id or next(encounters) or "-") }
  local function add(name, t)
    parts[#parts + 1] = string.format("%s[hits=%d asked=%d failed=%d]", name, t.maxHits, t.asked, t.failed)
    t.maxHits, t.asked, t.failed = 0, 0, 0
  end
  local best = targetSlots[1]
  for _, t in ipairs(targetSlots) do if t.maxHits > best.maxHits then best = t end end
  best.asked, best.failed = stats.asked, stats.failed
  stats.asked, stats.failed = 0, 0
  add("target", best)
  for _, t in ipairs(targetSlots) do t.maxHits, t.asked, t.failed = 0, 0, 0 end
  add("focus", focusTrack)
  -- nameplates: how many enemies were followed, hits on them, did the game say which is the target
  parts[#parts + 1] = string.format("plates[seen=%d hits=%d target y=%d n=%d ?=%d frame=%s shown=%d kept=%d reset=%d]",
    plateStat.seen, plateStat.hits, plateStat.yes, plateStat.no, plateStat.unknown, TargetPlateFrame() and "y" or "n",
    plateStat.shown, plateStat.kept, plateStat.reset)
  if cost.n > 0 then
    parts[#parts + 1] = string.format("ms[avg=%.2f max=%.2f n=%d]", cost.sum / cost.n, cost.max, cost.n)
  end
  cost.n, cost.sum, cost.max = 0, 0, 0
  if errs.n > 0 then
    parts[#parts + 1] = string.format("err[n=%d at=%s]", errs.n, errs.last or "?")
    errs.n, errs.last = 0, nil
  end
  for k in pairs(plateStat) do plateStat[k] = 0 end
  parts[#parts + 1] = string.format("same[y=%d n=%d ?=%d]", same.yes, same.no, same.unknown)
  same.yes, same.no, same.unknown = 0, 0, 0
  -- did the game say whether a unit was already fighting when its count began?
  parts[#parts + 1] = string.format("fighting[y=%d n=%d ?=%d]", fights.yes, fights.no, fights.unknown)
  fights.yes, fights.no, fights.unknown = 0, 0, 0
  local n = Plain(GetNumGroupMembers)
  parts[#parts + 1] = string.format("now[focus=%s guid=%s group=%s]", Yn(Bool(UnitExists, "focus")),
    type(Plain(UnitGUID, "target")) == "string" and "plain" or "hidden", tostring(n or "?"))
  if #rate.list > 0 then
    parts[#parts + 1] = "rate3s[" .. table.concat(rate.list, " ") .. "]"
    rate.list, rate.at = {}, nil
  end
  local list = db.checks
  list[#list + 1] = table.concat(parts, " ")
  while #list > 30 do table.remove(list, 1) end
end
ns.CheckLine = CheckLine

------------------------------------------------------------------------
-- events
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local acc = 0
local ready = false
ns.Ready = function() return ready end
ns.Asked = function() return stats.asked end -- how often the target's seconds were worked out
ev:SetScript("OnUpdate", function(_, elapsed)
  if not ready then return end
  acc = acc + elapsed
  local clock = type(debugprofilestop) == "function" and debugprofilestop or nil
  local t0 = clock and clock()
  -- an error in here hides the seconds: no number is better than a wrong one
  local ok, err = true, nil
  if acc >= TICK then
    acc = 0
    ok, err = pcall(Update)
    pcall(RateStep)
    Log() -- the hits of this tick, as one line
    LogSettings()
  end
  if ok and qi <= nJobs then
    ok, err = pcall(Work, clock, t0)
    if ok and err then ok, err = pcall(Flush) end
    -- an error half way: the rest of this cycle and its writes are dropped, the next one starts anew
    if not ok then qi, qk, np = nJobs + 1, 0, 0 end
  end
  if not ok then
    if ns.selfTestNote then ns.selfTestNote(tostring(err)) end
    -- for /lbf check: where it went wrong (file and line only)
    errs.n = errs.n + 1
    errs.last = tostring(err):match("([%w_]+%.lua:%d+)") or "?"
    Log("X", errs.last)
  end
  if t0 and inCombat then
    local ms = clock() - t0
    if ms > 0.05 then
      cost.n, cost.sum = cost.n + 1, cost.sum + ms
      if ms > cost.max then cost.max = ms end
    end
  end
  if acc ~= 0 and ok then return end
  if not ok then
    for _, v in ipairs(views) do HideCells(v) end
    for _, v in pairs(plateViews) do HideCells(v) end
    Broken(tostring(err))
  end
end)

-- hits: one listener per followed unit, so each track counts the hits on its own unit
local function Listen(unit, onHit)
  local f = CreateFrame("Frame")
  f:SetScript("OnEvent", function(_, _, u, action)
    if ready and u == unit and not IsSecret(action) and action == "WOUND" then onHit() end
  end)
  if not pcall(f.RegisterUnitEvent, f, "UNIT_COMBAT", unit) then pcall(f.RegisterEvent, f, "UNIT_COMBAT") end
end

local function OnEvent(_, event, a1)
  if event == "ADDON_LOADED" then
    if a1 ~= ADDON then return end
    InitDB()
    -- once: where the addon is and how to reach it (the seconds only show in a fight)
    if not db.welcomed then
      db.welcomed = true
      Print("%s", L.msgWelcome)
    end
    BuildAll()
    ready = InitCurves()
    if not ready then Broken() end
    ns.Apply()
    -- a count kept while the nameplate is away goes on with the target's or focus's own hits
    Listen("target", function()
      Hit(cur)
      local o = platesOf.target
      if o and o.orphan and o ~= cur then Hit(o) end
    end)
    Listen("focus", function()
      Hit(focusTrack)
      local o = platesOf.focus
      if o and o.orphan and o ~= focusTrack and o ~= platesOf.target then Hit(o) end
    end)
    -- hits on enemies with a nameplate
    local pf = CreateFrame("Frame")
    pf:SetScript("OnEvent", function(_, _, u, action)
      if ready and db.plates and type(u) == "string" and u:find("^nameplate%d") and not IsSecret(action)
          and action == "WOUND" then PlateHit(u) end
    end)
    pcall(pf.RegisterEvent, pf, "UNIT_COMBAT")
    -- when the game says the target's or the focus's health changed: the unit's own count and its
    -- nameplate's (the frame may show either) note the time (for the hold), and the log the time only
    local hf = CreateFrame("Frame")
    hf:SetScript("OnEvent", function(_, e, u)
      if e == "UNIT_HEALTH" and (u == "target" or u == "focus") then
        local now = GetTime()
        local own = focusTrack
        if u == "target" then own = cur end -- nil while the target is a friend
        local plate = platesOf[u]
        if own and own.hit then own.healthAt = now end
        if plate and plate.hit then plate.healthAt = now end
        -- (logged only for a unit that is counted: not the health of friends)
        if logOn and own and own.hit then LogHit(u == "target" and "ut" or "uf", now) end
      end
    end)
    if not pcall(hf.RegisterUnitEvent, hf, "UNIT_HEALTH", "target", "focus") then pcall(hf.RegisterEvent, hf, "UNIT_HEALTH") end
    if ns.InitOptions then ns.InitOptions() end
  elseif not ready then
    return
  elseif event == "PLAYER_REGEN_DISABLED" then
    inCombat = true
    Log("C+")
    if ns.RefreshOptions then ns.RefreshOptions() end
    -- a fight never starts with the frames unlocked under the cursor
    if not db.locked then ns.SetLocked(true, true) end
    if not cur then TargetChanged() end
  elseif event == "PLAYER_REGEN_ENABLED" then
    inCombat = false
    Log("C-")
    -- a boss encounter whose end was missed is over too, when the game says that none is running
    if Bool(IsEncounterInProgress) == false then encounters = {} end
    if ns.RefreshOptions then ns.RefreshOptions() end
    CheckLine("fight")
    FightEnded()
    if not cur then TargetChanged() end
    Prebuild()
  elseif event == "PLAYER_TARGET_CHANGED" then
    DropOrphan("target")
    TargetChanged()
    DropCycle(views[1])
    acc = TICK
    FindPlates()
    Missed()
    if views[1] then Place(views[1]) end
    if views[2] then Place(views[2]) end
  elseif event == "NAME_PLATE_UNIT_ADDED" then
    PlateAdded(a1)
    FindPlates()
  elseif event == "NAME_PLATE_UNIT_REMOVED" then
    if type(a1) == "string" then platesSeen[a1] = nil end
    PlateRemoved(a1)
  elseif event == "PLAYER_FOCUS_CHANGED" then
    DropOrphan("focus")
    FocusChanged()
    DropCycle(views[2])
    acc = TICK
    FindPlates()
  elseif event == "ENCOUNTER_START" then
    local id = Plain(function() return a1 end) or 0
    encounters[id] = true
    Log("E+", id)
  elseif event == "ENCOUNTER_END" then
    -- only this fight is over: another boss may still be fought. An end without a readable id
    -- ends all; one whose start was not seen ends the fight without an id (0)
    local id = Plain(function() return a1 end)
    CheckLine("boss", id)
    if id == nil then encounters = {} else encounters[encounters[id] and id or 0] = nil end
    Log("E-", id or 0)
  elseif event == "GROUP_ROSTER_UPDATE" then
    local was = group
    CheckGroup()
    if group ~= was then ns.Apply() end
    Log("G", tostring(Plain(GetNumGroupMembers)))
  elseif event == "SCREENSHOT_SUCCEEDED" then
    Log("S")
  elseif event == "PLAYER_ENTERING_WORLD" then
    -- a loading screen ends an encounter whose end was missed; a reload in one keeps it
    if Bool(IsEncounterInProgress) ~= true then encounters = {} elseif not next(encounters) then encounters[0] = true end
    inCombat = Bool(InCombatLockdown) == true
    if inCombat and not db.locked then ns.SetLocked(true, true) end
    ForgetAll()
    TargetChanged()
    ns.Apply()
    LogHeader("world")
    if not inCombat then Prebuild() end
  end
end
ev:SetScript("OnEvent", OnEvent)
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED",
                     "PLAYER_FOCUS_CHANGED", "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_ENTERING_WORLD",
                     "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "GROUP_ROSTER_UPDATE", "SCREENSHOT_SUCCEEDED" }) do
  pcall(ev.RegisterEvent, ev, e)
end

------------------------------------------------------------------------
-- commands and the addon menu at the minimap
------------------------------------------------------------------------
SLASH_LASTBREATHFOREVER1 = "/lbf"
SLASH_LASTBREATHFOREVER2 = "/lastbreath"
SlashCmdList.LASTBREATHFOREVER = function(msg)
  msg = string.lower((msg or ""):match("^%s*(.-)%s*$")):gsub("%s+", " ")
  if msg == "lock" then
    ns.SetLocked(true)
  elseif msg == "unlock" then
    if inCombat then Print("%s", L.msgNoCombat) else ns.SetLocked(false) end
  elseif msg == "reset" then
    ns.ResetPosition()
  elseif msg == "selftest" or msg == "selftest stop" then
    if ns.SelfTest then ns.SelfTest(msg == "selftest stop") end
  elseif msg == "log" or msg == "log on" or msg == "log off" or msg == "log clear" then
    if msg == "log on" and not logOn then
      logOn, db.log = true, true
      LogHeader("on")
    elseif msg == "log off" and logOn then
      Log("off")
      logOn, db.log = false, nil
    elseif msg == "log clear" then
      db.logLines, db.logOld = {}, nil
      LogHit()
      Print("%s", L.msgLogClear)
      if logOn then LogHeader("clear") end
    end
    if msg ~= "log clear" then Print(logOn and L.msgLogOn or L.msgLogOff, #db.logLines + (db.logOld and #db.logOld or 0)) end
  elseif msg == "check" then
    Print("v%s, %d lines:", ns.VERSION_TEXT, #db.checks)
    for i = math.max(1, #db.checks - 7), #db.checks do DEFAULT_CHAT_FRAME:AddMessage(db.checks[i]) end
    BugLink()
  elseif msg == "" or msg == "config" or msg == "options" or msg == "settings" then
    if ns.ToggleOptions then ns.ToggleOptions() end
  else
    -- "help", "?" and every word that is no command: the list of commands
    for _, k in ipairs({ "help1", "help2", "help3", "help4", "help5", "help6", "help7" }) do Print("%s", L[k]) end
    BugLink()
  end
end

function LastBreathForever_OnCompartmentClick()
  if ns.ToggleOptions then ns.ToggleOptions() end
end

function LastBreathForever_OnCompartmentEnter(_, frame)
  GameTooltip:SetOwner(frame or UIParent, "ANCHOR_LEFT")
  GameTooltip:AddDoubleLine("Last Breath Forever", "v" .. ns.VERSION_TEXT, 0.84, 0.31, 0.94, 1, 0.82, 0)
  GameTooltip:AddDoubleLine(L.cmpLeft, L.cmpSettings, 1, 0.82, 0, 1, 1, 1)
  GameTooltip:Show()
end

function LastBreathForever_OnCompartmentLeave()
  GameTooltip:Hide()
end
