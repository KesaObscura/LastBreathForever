-- Run from the addon folder: lua5.1 tests/run.lua
local dir = arg[0]:match("^(.*)run%.lua$") or "./"
local root = dir .. "../"
local tests, failed = {}, 0
local function test(name, fn) tests[#tests + 1] = { name = name, fn = fn } end

local M
-- every addon loaded by the test running; an error swallowed in its update fails the test
local loaded = {}
local function fresh(opts)
  LastBreathForeverDB = opts and opts.db or nil
  -- the one-time welcome line is tested on its own; other tests start after it
  if not (opts and opts.welcome) then
    LastBreathForeverDB = LastBreathForeverDB or {}
    if LastBreathForeverDB.welcomed == nil then LastBreathForeverDB.welcomed = true end
  end
  M = dofile(dir .. "mock_wow.lua")
  if opts and opts.setup then opts.setup(M) end
  local ns = M.load(root)
  loaded[#loaded + 1] = ns
  if not (opts and opts.cycle) then ns.CYCLE = 0 end -- every update a full cycle (the game: 0.4 s)
  M.fire("ADDON_LOADED", "LastBreathForever")
  M.fire("PLAYER_ENTERING_WORLD")
  return ns
end
-- the cell on screen (any of its texts visible); two at once would be a bug
local function anyText(c)
  for _, fs in ipairs({ c.textN, c.textW, c.textU, c.textL, c.textM }) do
    if M.visible(fs) then return fs end
  end
end
local function cell(ns)
  local found
  for _, c in ipairs(ns.cells) do
    if anyText(c) then
      assert(not found, "two estimates on screen at once")
      found = c
    end
  end
  return found
end
-- the seconds on screen, whatever the form ("~12 s", "~2:30", "~12 min")
local function seconds(ns)
  local c = cell(ns)
  local t = c and M.reveal(anyText(c):GetText())
  if not t then return nil end
  local m, d = t:match("^~(%d+):(%d)0$")
  if m then return tonumber(m) * 60 + tonumber(d) * 10 end
  local n = t:match("^~(%d+) min$")
  if n then return tonumber(n) * 60 end
  return tonumber(t:match("~(%d+)"))
end
local function shown(ns) return cell(ns) ~= nil end
local function white(ns) local c = cell(ns) return c and not M.visible(c.textU) end
local function red(ns) local c = cell(ns) return c and M.visible(c.textU) and not M.visible(c.textN) end
local function near(a, b, tol, msg)
  if not a or math.abs(a - b) > tol then error(string.format("%s: expected %s, got %s", msg or "", b, tostring(a)), 2) end
end
-- a fight: pull, then `hits` hits one second apart, losing `rate` of the health per second
local function fight(n, rate)
  M.combat = true
  M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, n do
    M.hp = M.hp - rate
    M.hit()
    M.tick(1, 0)
  end
end

test("every text exists in all 9 languages with the same placeholders", function()
  local ns = fresh()
  local T = ns.LOCALES
  local n = 0
  for loc, t in pairs(T) do
    n = n + 1
    for k, en in pairs(T.enUS) do
      local v = t[k]
      assert(type(v) == "string" and v ~= "", loc .. " lacks " .. k)
      local a, b = {}, {}
      for p in en:gmatch("%%[%d%.]*[dsf]") do a[#a + 1] = p end
      for p in v:gmatch("%%[%d%.]*[dsf]") do b[#b + 1] = p end
      assert(table.concat(a, " ") == table.concat(b, " "), loc .. "." .. k .. ": placeholders differ")
    end
    for k in pairs(t) do assert(T.enUS[k], loc .. " has the unknown key " .. k) end
  end
  assert(n == 10, "9 languages and esMX expected, got " .. n)
  assert(T.esMX == T.esES)
end)

test("Core.lua keeps room below the limit of 200 local variables", function()
  -- the game refuses a file whose main part has more than 200 local variables at once
  local f = assert(io.open(dir .. "../Core.lua"))
  local src = f:read("*a")
  f:close()
  -- (spare ones at the top of the file: there every later line counts, also loops near the end)
  local extra = {}
  for i = 1, 8 do extra[i] = "local spare" .. i end
  local ok, err = loadstring(table.concat(extra, " ") .. " " .. src)
  assert(ok, "fewer than 8 local variables left: " .. tostring(err))
  for i = 9, 200 do extra[i] = "local spare" .. i end
  assert(not loadstring(table.concat(extra, " ") .. " " .. src), "the check itself works")
end)

test("the version in the TOC is the version in the code", function()
  local ns = fresh()
  local toc = io.open(root .. "LastBreathForever.toc"):read("*a")
  assert(toc:match("## Version: ([%d%.]+)") == ns.VERSION)
  -- a checkout has no build commit; a packaged build shows "0.2.0 (abc1234)"
  assert(ns.BUILD == nil and ns.VERSION_TEXT == ns.VERSION)
end)

test("TOC: live client and the 1.60.2 test server, the name in the addon's colour", function()
  local toc = io.open(root .. "LastBreathForever.toc"):read("*a")
  local iface = toc:match("\n## Interface: ([^\r\n]+)") or toc:match("^## Interface: ([^\r\n]+)")
  assert(iface == "16001, 16002", "Interface: " .. tostring(iface))
  assert(select(2, toc:gsub("## Interface:", "")) == 1, "one Interface line")
  assert(select(2, toc:gsub("\n## Title:", "")) == 1, "one Title line")
  local title = toc:match("\n## Title: ([^\r\n]+)")
  assert(title == "|cffd650f0Last Breath Forever|r", "Title: " .. tostring(title))
  -- the colour is the chat prefix's, and no localized title is left white
  local src = io.open(root .. "Core.lua"):read("*a")
  assert(src:find("|cffd650f0Last Breath Forever|r", 1, true), "chat prefix colour")
  for loc, t in toc:gmatch("\n## Title%-(%a%a%a%a): ([^\r\n]+)") do
    assert(t:find("^|cffd650f0") and t:find("|r$"), "Title-" .. loc .. " coloured")
  end
end)

test("nothing shows before three hits and two seconds", function()
  local ns = fresh()
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  M.tick(1, 0)
  assert(not shown(ns), "no hit yet")
  M.hp = 0.95 M.hit() M.tick(0.4, 0)
  M.hp = 0.90 M.hit() M.tick(3, 0)
  assert(not shown(ns), "two hits are not enough")
  M.hp = 0.85 M.hit() M.tick(0.2, 0)
  assert(shown(ns), "three hits, more than two seconds: show")
end)

test("the seconds are right for steady damage (5 % per second)", function()
  local ns = fresh()
  fight(8, 0.05)                 -- 60 % left, 12 more hits to go
  M.now = M.now - 1 M.tick(0.2, 0)
  near(seconds(ns), 12, 1, "seconds")
  assert(shown(ns))
end)

test("a boss joined at 50 %: seconds show once it has lost enough, and they are about right", function()
  local ns = fresh()
  M.hp = 0.52
  fight(3, 0.02)                                  -- 46 %: its band is 50-55 %, too little lost yet
  assert(not shown(ns), "only a few percent lost since joining: nothing yet")
  for _ = 1, 8 do M.hp = M.hp - 0.02 M.hit() M.tick(1, 0) end   -- 30 %, 2 % per second
  M.now = M.now - 1 M.tick(0.2, 0)
  assert(shown(ns), "22 % lost since joining: show")
  near(seconds(ns), 15, 3, "30 % left at 2 % per second")
end)

test("joined at every share from 100 % to 20 %: one estimate, within a quarter at half way", function()
  for start = 100, 21, -1 do
    local ns = fresh()
    M.hp = start / 100
    local rate = M.hp / 40                        -- dies 40 s after joining
    M.combat = true M.fire("PLAYER_REGEN_DISABLED")
    for _ = 1, 20 do M.hp = M.hp - rate M.hit() M.tick(1, 0) end
    M.now = M.now - 1 M.tick(0.2, 0)
    local sec = seconds(ns)
    assert(sec, "joined at " .. start .. " %: nothing on screen at half way")
    assert(math.abs(sec - 20) <= 5, "joined at " .. start .. " %: " .. sec .. " s shown, 20 s left")
  end
end)

test("solo: between slow hits the seconds count down, they never go up", function()
  local ns = fresh({ db = { limit = 0 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  -- a hit every 3 s, 4 % each: the health moves only on a hit
  local last
  for i = 1, 12 do
    M.hp = M.hp - 0.04 M.hit()
    for _ = 1, 15 do
      M.tick(0.2, 0)
      local s = seconds(ns)
      if s and last and i > 5 then
        assert(s <= last, "went up between hits: " .. last .. " -> " .. s)
      end
      last = s or last
    end
  end
  assert(last, "seconds shown")
end)

test("group trash: the first seconds of the pull count less, later the steady rate", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = 5 end })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  -- the tank alone for 4 s (0.25 %/s), then the group (2 %/s)
  for _ = 1, 4 do M.hp = M.hp - 0.0025 M.hit() M.tick(1, 0) end
  for _ = 1, 10 do M.hp = M.hp - 0.02 M.hit() M.tick(1, 0) end
  local truth = M.hp / 0.02
  local T = 14 + 1
  local old = T * M.hp / (1 - M.hp)
  local s = seconds(ns)
  assert(s, "shown")
  assert(math.abs(s - truth) < math.abs(old - truth), "closer to the truth than the old count: " .. s .. " vs " .. old .. ", truth " .. truth)
end)

test("/lbf check: hits on a boss per 3 s, for checking how the hit rate follows the fight", function()
  local ns = fresh({ setup = function(m) m.group = 5 end })
  M.fire("ENCOUNTER_START", 600)
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  -- 2 hits per second for 9 s, then 6 per second for 9 s
  for i = 1, 90 do
    if (i <= 45 and i % 5 == 0) or (i > 45 and i % 5 < 3) then M.hp = M.hp - 0.003 M.hit() end
    M.tick(0.2, 0)
  end
  M.fire("ENCOUNTER_END")
  local line = ns.db.checks[#ns.db.checks]
  local list = line:match("rate3s%[([%d ]+)%]")
  assert(list, line)
  local n = {}
  for x in list:gmatch("%d+") do n[#n + 1] = tonumber(x) end
  assert(#n >= 4, list)
  assert(n[#n] >= 2 * n[1], "the step shows: " .. list)
  -- trash: nothing logged
  M.combat = false M.fire("PLAYER_REGEN_ENABLED")
  local ns2 = fresh({ setup = function(m) m.group = 5 end })
  fight(10, 0.02)
  M.combat = false M.fire("PLAYER_REGEN_ENABLED")
  assert(not ns2.db.checks[#ns2.db.checks]:find("rate3s"), "no boss: no rate")
end)

test("first login: one welcome line, never again", function()
  fresh({ welcome = true })
  local n = 0
  for _, l in ipairs(M.chat) do if l:find("/lbf unlock", 1, true) then n = n + 1 end end
  assert(n == 1, "welcome lines: " .. n)
  local saved = LastBreathForeverDB
  fresh({ db = saved, welcome = true })
  for _, l in ipairs(M.chat) do assert(not l:find("/lbf unlock", 1, true), "welcomed again: " .. l) end
end)

test("unlock is refused in a fight: the button is greyed, /lbf unlock says why", function()
  local ns = fresh()
  ns.ToggleOptions()
  local lock = ns.optionsWindow.widgets.lock
  assert(lock:IsEnabled(), "out of combat: enabled")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  assert(not lock:IsEnabled(), "in combat: greyed")
  assert(lock.motionWhileDisabled, "tooltip also while greyed")
  SlashCmdList.LASTBREATHFOREVER("unlock")
  assert(ns.db.locked, "still locked")
  assert(M.chat[#M.chat]:find(ns.L.msgNoCombat, 1, true), M.chat[#M.chat])
  -- the button's own guard, should a click get through
  local n = #M.chat
  lock.scripts.OnClick(lock)
  assert(ns.db.locked and ns.optionsWindow:IsShown(), "a click in a fight: still locked, window open")
  assert(#M.chat == n + 1 and M.chat[#M.chat]:find(ns.L.msgNoCombat, 1, true), "and says why")
  M.combat = false M.fire("PLAYER_REGEN_ENABLED")
  assert(lock:IsEnabled(), "after the fight: enabled")
end)

test("settings: a warning while the game's enemy nameplates are off; the mouse wheel steps", function()
  local off = false
  local ns = fresh({ setup = function(m) GetCVarBool = function(k) if k == "nameplateShowEnemies" then return not off end end end })
  ns.ToggleOptions()
  local found
  for _, f in ipairs(M.frames) do
    if f.kind == "FontString" and f.GetText and f:GetText() == ns.L.warnNoPlates then found = f end
  end
  assert(found and not M.visible(found), "nameplates on: no warning")
  off = true
  ns.optionsWindow.scripts.OnUpdate(ns.optionsWindow, 0.6)
  assert(M.visible(found), "nameplates switched off while the window is open: the warning shows")
  off = false
  ns.optionsWindow.scripts.OnUpdate(ns.optionsWindow, 0.6)
  assert(not M.visible(found), "switched on again: gone")
  off = true ns.RefreshOptions()
  GetCVarBool = nil
  -- mouse wheel over a value: one step
  local w = ns.optionsWindow.widgets
  local before = ns.db.plateX
  w.plateX.field.scripts.OnMouseWheel(w.plateX.field, 1)
  assert(ns.db.plateX == before + 2, "wheel up: one step")
  w.plateX.field.scripts.OnMouseWheel(w.plateX.field, -1)
  assert(ns.db.plateX == before, "wheel down: back")
end)

test("nameplates following the target show what applies there: at most 1:30", function()
  local ns = fresh({ db = { limit = 300, plateSame = true } })
  ns.ToggleOptions()
  local seen = {}
  for _, f in ipairs(M.frames) do
    if f.kind == "FontString" and f.GetText and f:GetText() then seen[M.reveal(f:GetText())] = (seen[M.reveal(f:GetText())] or 0) + 1 end
  end
  assert(seen["1:30"], "the nameplates column shows 1:30")
end)

test("white, then yellow (one mark for all frames), then red and bigger at the end", function()
  local ns = fresh({ db = { limit = 0, urgent = 10, warn = 20 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  -- 2 % per second from full: about 50 s at the start
  local seen = {}
  for _ = 1, 48 do
    M.hp = M.hp - 0.02 M.hit() M.tick(1, 0)
    local c = cell(ns)
    local s = seconds(ns)
    if c and s then
      local w, y, r = M.visible(c.textN), M.visible(c.textW), M.visible(c.textU)
      assert((w and 1 or 0) + (y and 1 or 0) + (r and 1 or 0) == 1, "one colour at a time at " .. s)
      if s > 22 then assert(w, "white at " .. s) end
      if s >= 12 and s <= 18 then assert(y, "yellow at " .. s) seen.y = true end
      if s <= 8 then assert(r, "red at " .. s) seen.r = true end
    end
  end
  assert(seen.y and seen.r, "yellow and red both seen")
  -- off: white straight to red
  ns.db.warn = 0
  local ns2 = fresh({ db = { limit = 0, urgent = 10, warn = 0 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 48 do
    M.hp = M.hp - 0.02 M.hit() M.tick(1, 0)
    local c = cell(ns2)
    if c then assert(not M.visible(c.textW), "no yellow when off") end
  end
end)

test("solo: an enemy no longer hit, or a burst at the start, never shows a false ~1 s in red", function()
  -- a burst: three hits at once take 15 %, then a long cast
  local ns = fresh({ db = { limit = 0 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 3 do M.hp = M.hp - 0.05 M.hit() end
  for _ = 1, 14 do
    M.tick(0.2, 0)
    local c = cell(ns)
    if c then assert(not M.visible(c.textU), "red right after a burst at 85 %: " .. tostring(seconds(ns))) end
  end
  -- the target is no longer hit (cast, fear, focus): the number does not run down to 1 s
  local ns2 = fresh({ db = { limit = 0 } })
  fight(9, 0.05)
  -- (a few seconds at the hits' pace may still count down; after that the number stops falling)
  for i = 1, 20 do
    M.tick(1, 0)
    local c = cell(ns2)
    if c and i > 4 then assert(not M.visible(c.textU), "red while no one hits a mob at 55 %: " .. tostring(seconds(ns2))) end
  end
end)

test("nameplates: a 0.2.0-0.2.2 save (no place saved, height 6) moves to the new default too", function()
  local ns = fresh({ db = { plateY = 6, plates = true } })
  assert(ns.db.plateAt == "LEFT" and ns.db.plateY == 24 and ns.db.plateX == 60)
end)

test("a target first hit below 20 % gets no seconds, only the dim sign", function()
  local ns = fresh()
  M.hp = 0.18
  fight(6, 0.02)
  assert(not shown(ns), "no seconds")
  local sign = false
  for _, c in ipairs(ns.cells) do if M.visible(c.waitIcon) or M.visible(c.waitText) then sign = true end end
  assert(sign, "the sign that it is followed")
end)

test("a boss the group hit first (98 %) still shows", function()
  local ns = fresh()
  M.hp = 0.98
  fight(6, 0.03)
  assert(shown(ns))
end)

test("open world: a target met again in the same fight keeps its count", function()
  local ns = fresh()
  fight(6, 0.05)                                  -- mob-1 at 70 %
  local hp1 = M.hp
  M.target.guid, M.hp = "mob-2", 1
  M.fire("PLAYER_TARGET_CHANGED")
  M.tick(1, 0)
  assert(not shown(ns), "new target: nothing yet")
  M.target.guid, M.hp = "mob-1", hp1
  M.fire("PLAYER_TARGET_CHANGED")
  M.tick(0.2, 0)
  assert(shown(ns), "back on the first target: its seconds are back at once")
  -- solo: counted from the last hit (6 s after the first); the next hit is late, so the
  -- seconds stand still one gap after the last hit, half a gap added
  near(seconds(ns), 6 * 0.7 / 0.3 - 1 + 0.5, 1.5, "seconds from the old count")
end)

test("dungeon: targets cannot be told apart, so a target met again starts anew", function()
  local ns = fresh({ setup = function(m) m.secretGuid = true end })
  fight(6, 0.05)
  local hp1 = M.hp
  M.hp = 1 M.fire("PLAYER_TARGET_CHANGED") M.tick(1, 0)
  M.hp = hp1 M.fire("PLAYER_TARGET_CHANGED") M.tick(1, 0)
  assert(not shown(ns))
  for _ = 1, 3 do M.hit() M.tick(1, 0.005) end
  assert(not shown(ns), "it starts anew at 70 %: nothing until it has lost enough again")
end)

test("after the fight everything is forgotten", function()
  local ns = fresh()
  fight(6, 0.05)
  M.combat = false M.fire("PLAYER_REGEN_ENABLED")
  M.tick(0.4, 0)
  assert(not shown(ns))
  for _, s in ipairs(ns.targetSlots) do assert(s.hits == 0 and s.hit == nil) end
end)

-- damage over time with a hit every second (as in the game: every loss of health comes with a hit)
local function hitFor(seconds, rate)
  for _ = 1, seconds do M.hp = M.hp - rate M.hit() M.tick(1, 0) end
end

-- the execute line of the cell on screen ("to 20%: ~12 s"), or nil
local function exe(ns)
  local c = cell(ns)
  if c and c.textE and M.visible(c.textE) then return M.reveal(c.textE:GetText()) end
end
test("execute line: warriors see the time to 20 % by class; hidden below it", function()
  local ns = fresh({ setup = function(m) m.playerClass = "WARRIOR" end })
  fight(20, 0.02)                                 -- 60 % after 20 s: 20 s to 20 %, 30 s to death
  local e = exe(ns)
  assert(e and e:find("^to 20%%: ~"), "line: " .. tostring(e))
  near(tonumber(e:match("~(%d+)")), 20, 3, "seconds to 20 %")
  near(seconds(ns), 30, 3, "seconds to death")
  hitFor(23, 0.02)                                -- 14 %: below the share
  assert(shown(ns) and not exe(ns), "gone below the share")
end)

test("execute line: off by class for others; a chosen share for everyone", function()
  local ns = fresh()
  fight(20, 0.02)
  assert(shown(ns) and not exe(ns), "priest: off by class")
  ns.db.execute = 30
  hitFor(1, 0.02)
  local e = exe(ns)
  assert(e and e:find("^to 30%%: ~"), "chosen 30 %: " .. tostring(e))
  near(tonumber(e:match("~(%d+)")), 14, 3, "seconds to 30 %")
  ns.db.execute = 0
  hitFor(1, 0.02)
  assert(not exe(ns), "off")
end)

test("execute line: an enemy already hurt and fighting is counted from its own band", function()
  local ns = fresh({ db = { execute = 20 } })
  M.target.fighting, M.hp = true, 0.7
  M.fire("PLAYER_TARGET_CHANGED")
  fight(20, 0.01)                                 -- 50 % after 20 s: 30 s to 20 %, 50 s to death
  local e = exe(ns)
  assert(e, "line shown")
  near(tonumber(e:match("~(%d+)")), 30, 4, "seconds to 20 %")
  near(seconds(ns), 50, 5, "seconds to death")
end)

test("execute line: an enemy first hit below the share gets none", function()
  local ns = fresh({ db = { execute = 30 } })
  M.hp = 0.25
  fight(10, 0.01)
  assert(not exe(ns), "first hit at 25 %, share 30 %")
end)

test("show: target only in a raid, focus everywhere; joining a group shows it, unlocked shows all", function()
  local ns = fresh({ db = { showSolo = false, showParty = false } })
  fight(20, 0.02)
  assert(not shown(ns), "alone: hidden")
  M.group = 4 M.fire("GROUP_ROSTER_UPDATE") M.tick(1, 0)
  assert(not M.visible(ns.hud), "party: still hidden")
  M.raid = true M.fire("GROUP_ROSTER_UPDATE")
  hitFor(4, 0.02)
  assert(shown(ns), "raid: shown")
  ns.db.showParty = true M.raid = false M.fire("GROUP_ROSTER_UPDATE")
  hitFor(2, 0.02)
  assert(shown(ns), "party ticked: shown in a party")
  M.group = 0 M.fire("GROUP_ROSTER_UPDATE")
  assert(not M.visible(ns.hud), "alone again: hidden")
  ns.SetLocked(false, true)
  assert(M.visible(ns.hud), "unlocked: shown to be placed")
end)

test("show: an old key is dropped, the new boxes start ticked", function()
  local ns = fresh({ db = { where = "raid" } })
  assert(ns.db.where == nil and ns.db.showSolo and ns.db.f.showRaid and ns.db.p.showParty)
end)

test("plain numbers: '6' without the unit, also on the execute line; minutes keep theirs", function()
  local ns = fresh({ db = { units = false, execute = 20 } })
  fight(20, 0.02)                                 -- 60 %: 30 s left, 20 s to 20 %
  local c = cell(ns)
  local txt = M.reveal(anyText(c):GetText())
  assert(txt:match("^~%d+$"), "no unit: " .. txt)
  assert(exe(ns):match("^to 20%%: ~%d+$"), "execute line: " .. exe(ns))
  ns.db.tilde = false ns.Apply() hitFor(1, 0.02)
  assert(M.reveal(anyText(cell(ns)):GetText()):match("^%d+$"), "no tilde, no unit")
end)

test("execute setting: a stray value goes back to 'by class'", function()
  local ns = fresh({ db = { execute = 42 } })
  assert(ns.db.execute == -1)
end)

test("'Show from': hidden while more than the limit is left", function()
  local ns = fresh({ db = { limit = 30 } })
  fight(5, 0.01)                                  -- 95 % after 5 s: about 100 s left
  assert(not shown(ns), "100 s left, limit 30 s")
  local sign = false
  for _, c in ipairs(ns.cells) do if M.visible(c.waitIcon) or M.visible(c.waitText) then sign = true end end
  assert(sign, "the dim sign meanwhile: the frame is not empty in a fight")
  hitFor(20, 0.04)                                -- 15 % left
  assert(shown(ns), "a few seconds left")
end)

test("'Show from: Always' still hides a target that has lost next to nothing", function()
  local ns = fresh({ db = { limit = 0 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  M.hp = 0.999
  for _ = 1, 4 do M.hit() M.tick(1, 0) end
  assert(not shown(ns))
  M.hp = 0.9 M.tick(0.2, 0)
  assert(shown(ns))
end)

test("'Last seconds in red': white above the mark, red below", function()
  local ns = fresh({ db = { urgent = 5, limit = 0 } })
  fight(8, 0.05)                                  -- about 12 s left
  assert(white(ns), "white at 12 s")
  hitFor(9, 0.05)                                 -- about 3 s left
  assert(red(ns), "red at 3 s")
  ns.db.urgent = 0
  M.tick(0.2, 0)
  assert(white(ns), "switched off: white")
end)

test("'Last seconds in red' goes up to 60 s (cooldowns kept for the end)", function()
  local ns = fresh({ db = { urgent = 60, limit = 0 } })
  assert(ns.db.urgent == 60, "60 is a valid choice")
  fight(10, 0.006)                                -- 94 %: about 157 s left
  assert(white(ns), "white at 157 s")
  hitFor(30, 0.02)                                -- 35 % after 40 s: about 20 s left
  assert(red(ns), "red below 60 s")
end)

test("'Only elites and bosses'", function()
  local ns = fresh({ db = { elite = true } })
  fight(6, 0.05)
  assert(not shown(ns), "a normal mob")
  M.target.class = "elite"
  M.tick(0.2, 0)
  assert(shown(ns), "an elite")
end)

test("friendly, dead or no target: nothing", function()
  local ns = fresh()
  fight(6, 0.05)
  M.target.dead = true M.tick(0.2, 0)
  assert(not shown(ns), "dead")
  M.target.dead, M.target.hostile = false, false
  M.fire("PLAYER_TARGET_CHANGED") M.tick(0.2, 0)
  assert(not shown(ns), "friendly")
end)

test("misses and heals on the target do not count as hits", function()
  local ns = fresh()
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _, a in ipairs({ "MISS", "HEAL", "DODGE", "WOUND", "MISS" }) do
    M.fire("UNIT_COMBAT", "target", a) M.tick(1, 0.02)
  end
  assert(not shown(ns))
  M.fire("UNIT_COMBAT", "target", M.secret("WOUND")) M.tick(1, 0)
  assert(not shown(ns), "a secret action is not read")
end)

test("no secret is touched and no warning is printed in a whole fight", function()
  local ns = fresh()
  fight(8, 0.05)
  M.tick(8, 0.05)
  M.target.dead = true M.tick(0.4, 0)
  M.combat = false M.fire("PLAYER_REGEN_ENABLED")
  for _, m in ipairs(M.chat) do error("unexpected chat line: " .. m) end
  local _ = ns
end)

test("a client without the curve API: one warning, nothing shown, no error", function()
  local ns = fresh({ setup = function(m) m.noCurves = true end })
  fight(6, 0.05)
  assert(not shown(ns))
  assert(#M.chat == 2, "one warning and the bug link expected, got " .. #M.chat)
  assert(M.chat[2]:find("LastBreathForever/issues", 1, true))
end)

test("broken saved settings are replaced by the defaults", function()
  local ns = fresh({ db = { scale = "big", limit = 77, urgent = -1, icon = 5, point = "x", shots = "yes" } })
  local d = ns.db
  assert(d.scale == 1 and d.limit == 300 and d.urgent == 10 and d.icon == true and d.point == nil)
  assert(d.shots == nil, "a broken test switch is dropped")
end)

test("unlocked: a sample shows, a fight locks the frame again", function()
  local ns = fresh()
  SlashCmdList.LASTBREATHFOREVER("unlock")
  assert(ns.db.locked == false)
  M.hp = 0.5 M.hit() M.hit() M.hit() M.tick(3, 0)
  assert(not shown(ns), "the real seconds are hidden while unlocked")
  M.hp = 1
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  assert(ns.db.locked == true, "auto-lock at the pull")
  SlashCmdList.LASTBREATHFOREVER("unlock")
  assert(ns.db.locked == true, "no unlocking in a fight")
end)

test("dragging keeps the place when the size changes", function()
  local ns = fresh()
  ns.db.scale = 2
  ns.Apply()
  M.center = { 300, 200 }                          -- in the frame's own (doubled) units
  ns.hud.scripts.OnDragStop(ns.hud)
  assert(ns.db.point[1] == 600 and ns.db.point[2] == 400, "kept in screen units")
  ns.db.scale = 1
  ns.Apply()
  assert(ns.hud.point[4] == 600 and ns.hud.point[5] == 400)
  SlashCmdList.LASTBREATHFOREVER("reset")
  assert(ns.db.point == nil)
end)

test("settings: every control has a tooltip, also the greyed-out ones", function()
  local ns = fresh()
  ns.ToggleOptions()
  local win = ns.optionsWindow
  assert(win and win:IsShown())
  assert(#win.controls == 86, "controls: " .. #win.controls)
  local py = win.widgets.plateY
  py.plus.scripts.OnClick(py.plus)
  assert(ns.db.plateY == 26, "height: steps of 2")
  for _ = 1, 40 do py.plus.scripts.OnClick(py.plus) end
  assert(ns.db.plateY == 60 and not py.plus:IsEnabled(), "height: up to 60")
  for i, c in ipairs(win.controls) do
    assert(c.scripts.OnEnter and c.tipTitle and c.tipText and c.tipText ~= "", "control " .. i .. " has no tooltip")
    c.scripts.OnEnter(c)
    assert(#GameTooltip.lines == 2)
    if c.kind == "Button" or c.kind == "CheckButton" then
      assert(c.motionWhileDisabled, "control " .. i .. ": no tooltip while greyed out")
    end
  end
  ns.ToggleOptions()
  assert(not win:IsShown())
end)

test("settings: steppers walk their lists and stop at the ends", function()
  local ns = fresh()
  ns.ToggleOptions()
  local rows = ns.optionsWindow.widgets.leftRows
  -- 2/3 size, 5/6 limit, 8/9 urgent (minus, plus), counted from 2 as before
  local c = { false }
  for i, x in ipairs(rows) do c[i + 1] = x end
  for _ = 1, 10 do c[6].scripts.OnClick(c[6]) end
  assert(ns.db.limit == 600 and not c[6]:IsEnabled())
  for _ = 1, 10 do c[5].scripts.OnClick(c[5]) end
  assert(ns.db.limit == 0 and not c[5]:IsEnabled())
  for _ = 1, 40 do c[3].scripts.OnClick(c[3]) end
  assert(ns.db.scale == 3 and ns.hud:GetScale() == 3)
  for _ = 1, 40 do c[2].scripts.OnClick(c[2]) end
  assert(ns.db.scale == 0.5)
  for _ = 1, 9 do c[8].scripts.OnClick(c[8]) end
  assert(ns.db.urgent == 0)
  c[9].scripts.OnClick(c[9])
  assert(ns.db.urgent == 5, "no 3 s step any more")
  for _ = 1, 9 do c[9].scripts.OnClick(c[9]) end
  assert(ns.db.urgent == 60)
end)

test("the addon menu at the minimap opens the settings and has a tooltip", function()
  local ns = fresh()
  LastBreathForever_OnCompartmentEnter(nil, UIParent)
  assert(#GameTooltip.lines == 2 and GameTooltip.lines[1]:find("Last Breath Forever v" .. ns.VERSION, 1, true))
  LastBreathForever_OnCompartmentClick()
  assert(ns.optionsWindow:IsShown())
end)

test("it works in every language (seconds text keeps its number)", function()
  for _, loc in ipairs({ "deDE", "ruRU", "esES", "esMX", "frFR", "ptBR", "koKR", "zhCN", "zhTW" }) do
    local ns = fresh({ setup = function(m) m.locale = loc end })
    fight(8, 0.05)
    M.now = M.now - 1 M.tick(0.2, 0)
    near(seconds(ns), 12, 1, loc)
    ns.ToggleOptions()
  end
end)

-- the cell of the focus frame that is on screen
local function focusSeconds(ns)
  for _, c in ipairs(ns.views[2].cells) do
    local fs = anyText(c)
    if fs then
      local t = M.reveal(fs:GetText())
      local m, d = t:match("^~(%d+):(%d)0$")
      if m then return tonumber(m) * 60 + tonumber(d) * 10 end
      return tonumber(t:match("~(%d+)"))
    end
  end
end
local ALLY = { exists = true, hostile = false, guid = "ally" }
local function boss() return { exists = true, hostile = true, guid = "boss", class = "elite", level = 30, hp = 1 } end

test("the game does not say whether target and boss are the same: the target still works", function()
  local ns = fresh({ setup = function(m) m.secretSame = true end })
  local b = boss()
  M.bosses[1] = b
  M.target, M.hp = b, 1
  M.fire("ENCOUNTER_START", 592)
  M.fire("PLAYER_TARGET_CHANGED")
  fight(8, 0.05)
  M.now = M.now - 1 M.tick(0.2, 0)
  near(seconds(ns), 12, 1, "from the target's own count")
  assert(#M.chat == 0)
end)

test("focus frame: off by default; on: the focus' seconds while something else is the target", function()
  local ns = fresh()
  local f = boss()
  M.focus = f
  M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 10 do f.hp = f.hp - 0.04 M.hit(f) M.tick(1, 0) end     -- 60 % after 10 s
  assert(not focusSeconds(ns), "switched off: no second frame")
  assert(not M.visible(ns.views[2].hud))
  ns.db.focus = true
  ns.Apply()
  M.tick(0.2, 0)
  near(focusSeconds(ns), 15, 2, "focus: 60 % left at 4 % per second")
  assert(not shown(ns), "the target (a fresh mob) shows nothing yet")
end)

test("target and focus are the same mob: both frames show the same seconds, from the longer count", function()
  local ns = fresh({ db = { focus = true } })
  local f = boss()
  M.focus = f
  M.fire("PLAYER_FOCUS_CHANGED")
  M.target = ALLY
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  M.fire("PLAYER_TARGET_CHANGED")
  for _ = 1, 10 do f.hp = f.hp - 0.04 M.hit(f) M.tick(1, 0) end
  M.target, M.hp = f, f.hp
  M.fire("PLAYER_TARGET_CHANGED")
  M.tick(0.2, 0)
  assert(shown(ns), "the focus becomes the target: seconds at once, not after three new hits")
  assert(seconds(ns) == focusSeconds(ns), "both frames agree")
  -- and it stays one count: hits are not doubled
  local hits = ns.focusTrack.hits
  M.hit(f)
  assert(ns.focusTrack.hits == hits + 1)
end)

test("a new focus starts anew", function()
  local ns = fresh({ db = { focus = true } })
  local f = boss()
  M.focus = f
  M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 10 do f.hp = f.hp - 0.04 M.hit(f) M.tick(1, 0) end
  assert(focusSeconds(ns))
  M.focus = boss()
  M.fire("PLAYER_FOCUS_CHANGED")
  M.tick(0.4, 0)
  assert(not focusSeconds(ns))
end)

test("unlocked with the focus frame: two plates, each keeps its own place", function()
  local ns = fresh({ db = { focus = true } })
  SlashCmdList.LASTBREATHFOREVER("unlock")
  local v1, v2 = ns.views[1], ns.views[2]
  assert(M.visible(v1.plate) and M.visible(v2.plate))
  M.center = { 500, 300 }
  v2.hud.scripts.OnDragStop(v2.hud)
  assert(ns.db.focusPoint[1] == 500 and ns.db.point == nil)
  ns.db.focus = false
  ns.Apply()
  assert(not M.visible(v2.plate), "switched off: no second plate")
end)

test("release: no screenshots, an old switch is cleared", function()
  local ns = fresh({ db = { shots = true } })
  assert(ns.db.shots == nil, "cleared at login")
  local n = 0
  Screenshot = function() n = n + 1 end
  SlashCmdList.LASTBREATHFOREVER("shots")
  assert(ns.db.shots == nil, "no such command")
  M.fire("ENCOUNTER_START", 592)
  M.target, M.hp = boss(), 1 M.fire("PLAYER_TARGET_CHANGED")
  fight(25, 0.01)
  assert(n == 0, "no screenshots, got " .. n)
  Screenshot = nil
end)

test("/lbf log: off by default; on, it writes hits, counts and rounds, no names; off and clear", function()
  local ns = fresh()
  local function run(guid)
    local b = boss()
    b.guid = guid
    M.target, M.hp = b, 1 M.fire("PLAYER_TARGET_CHANGED")
    M.combat = true M.fire("PLAYER_REGEN_DISABLED")
    fight(12, 0.01)
  end
  run("Creature-0-1-2-3-4567-00000AAAAA")
  assert(#ns.db.logLines == 0 and ns.db.log == nil, "off by default: nothing written")
  M.group = M.secret(5) -- a group size the game keeps to itself: "?" in the header
  local n = #M.chat
  SlashCmdList.LASTBREATHFOREVER("log on")
  assert(ns.db.log == true and #M.chat == n + 1 and M.chat[#M.chat]:find(ns.L.msgLogOn:format(2), 1, true), "on, said so")
  assert(ns.db.logLines[1]:find("^[%d.]+ on on v=" .. ns.VERSION:gsub("%.", "%%.") .. " "), "header: " .. ns.db.logLines[1])
  assert(ns.db.logLines[1]:find("class=" .. tostring(M.playerClass), 1, true) and ns.db.logLines[1]:find(" group=?", 1, true), "class in the header, a hidden group size as ?")
  assert(ns.db.logLines[2]:find("^[%d.]+ set target=") and ns.db.logLines[2]:find("t.execute=", 1, true), "settings: " .. ns.db.logLines[2])
  M.group = 0
  run("Creature-0-1-2-3-4567-00000BBBBB")
  -- a changed setting is written again
  local before = #ns.db.logLines
  ns.db.urgent = ns.db.urgent == 10 and 15 or 10
  M.tick(1, 0)
  local again
  for i = before + 1, #ns.db.logLines do if ns.db.logLines[i]:find(" set target=", 1, true) then again = ns.db.logLines[i] end end
  assert(again and again:find("t.urgent=" .. ns.db.urgent, 1, true), "a changed setting is written")
  local seen = {}
  for _, l in ipairs(ns.db.logLines) do
    local code = l:match("^[%d.]+ (%S+)")
    assert(code, "a line without time and letter: " .. l)
    seen[code] = (seen[code] or 0) + 1
    for _, bad in ipairs({ "Namebearer", "Creature", "AAAAA", "BBBBB", "secret", "table:", "userdata", "nil" }) do
      assert(not l:find(bad, 1, true), "a name or a hidden value (" .. bad .. "): " .. l)
    end
  end
  for _, c in ipairs({ "T", "f", "h", "c", "w", "C+" }) do assert(seen[c], "no line " .. c) end
  local cline
  for _, l in ipairs(ns.db.logLines) do if l:find(" c ", 1, true) then cline = l end end
  assert(cline:find("^[%d.]+ c %d+ t T=[%d.]+ shift=[%-%d.]+ gap=[%d.]+ hits=%d+ paused=[%d.]+ p=[%d.]+ %a+ %d+$"), "round line: " .. cline)
  -- a new target ends the old count
  local z = boss()
  z.guid = "z"
  M.target = z M.fire("PLAYER_TARGET_CHANGED")
  M.fire("PLAYER_ENTERING_WORLD") -- a loading screen ends every count
  local fline, xline, wline
  for _, l in ipairs(ns.db.logLines) do
    if l:find(" f ", 1, true) then fline = l end
    if l:find(" x ", 1, true) then xline = l end
    if l:find(" w ", 1, true) then wline = l end
  end
  assert(fline:find(" f %d+ target %a+ ok$"), "first hit line: " .. fline)
  assert(xline and xline:find(" x %d+ %a+$"), "an ended count says why: " .. tostring(xline))
  assert(wline:find(" w %d+ [%d,]+$"), "written line names the counts: " .. wline)
  SlashCmdList.LASTBREATHFOREVER("log off")
  local kept = #ns.db.logLines
  assert(ns.db.log == nil and ns.db.logLines[kept]:find(" off$") and M.chat[#M.chat]:find(ns.L.msgLogOff:format(kept), 1, true), "off, said so")
  run("Creature-0-1-2-3-4567-00000CCCCC")
  assert(#ns.db.logLines == kept, "off: nothing more")
  SlashCmdList.LASTBREATHFOREVER("log")
  assert(M.chat[#M.chat]:find(ns.L.msgLogOff:format(kept), 1, true), "/lbf log alone says the state")
  SlashCmdList.LASTBREATHFOREVER("log clear")
  assert(#ns.db.logLines == 0 and M.chat[#M.chat]:find(ns.L.msgLogClear, 1, true), "emptied")
end)

test("/lbf log: goes on after a reload; when full the newest lines are kept", function()
  local lines = {}
  for i = 1, 14900 do lines[i] = "0.00 h" end
  local ns = fresh({ db = { log = true, logLines = lines, logOld = { "older" } } })
  M.fire("PLAYER_ENTERING_WORLD")
  local head = false
  for i = 14901, #ns.db.logLines do if ns.db.logLines[i]:find(" on world ", 1, true) then head = true end end
  assert(ns.db.log == true and head, "a header after the loading screen")
  M.target, M.hp = boss(), 1 M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  fight(40, 0.01)
  assert(ns.db.log == true, "full: it goes on")
  assert(#ns.db.logOld == 15000 and ns.db.logOld[1] == "0.00 h", "the full half is kept as the old one")
  assert(#ns.db.logLines > 10 and #ns.db.logLines < 15000, "a new half: " .. #ns.db.logLines)
  assert(ns.db.logLines[1]:find(" on turn ", 1, true), "it begins with a header: " .. ns.db.logLines[1])
  -- the round line names each count once
  for _, l in ipairs(ns.db.logLines) do
    local ids = l:match(" w %d+ (.+)$")
    if ids then assert(not ids:find("^(%d+),%1,"), "a count twice in a row: " .. l) end
  end
  -- its death is written, once
  M.hp = 0 M.target.dead = true M.tick(2, 0)
  local d = 0
  for _, l in ipairs(ns.db.logLines) do if l:find(" d %d+$") then d = d + 1 end end
  assert(d == 1, "one line for the death: " .. d)
  SlashCmdList.LASTBREATHFOREVER("log clear")
  assert(#ns.db.logLines <= 3 and ns.db.logOld == nil, "clear empties both halves")
  local ns2 = fresh({ db = { log = "yes", logLines = "x", logOld = 5 } })
  assert(ns2.db.log == nil and type(ns2.db.logLines) == "table" and ns2.db.logOld == nil, "broken values are dropped")
end)

test("/lbf check: one line per fight, no names, no secrets", function()
  local ns = fresh()
  local b = boss()
  M.bosses[1] = b
  M.target, M.hp = b, 1
  M.fire("ENCOUNTER_START", 592)
  M.fire("PLAYER_TARGET_CHANGED")
  fight(8, 0.05)
  M.fire("ENCOUNTER_END", 592)
  M.combat = false M.fire("PLAYER_REGEN_ENABLED")
  local list = ns.db.checks
  assert(#list == 2, "boss line and fight line, got " .. #list)
  assert(list[1]:find("boss enc=592", 1, true) and list[1]:find("target[hits=8", 1, true), list[1])
  assert(list[1]:find("fighting%[y=%d+ n=%d+ %?=0%]"), list[1])
  assert(list[1]:find("same%[y=%d+ n=0 %?=0%]"), list[1])
  assert(list[1]:find("plates%[.* shown=%d+ kept=%d+ reset=%d+%]"), list[1])
  for _, l in ipairs(list) do assert(type(l) == "string" and not issecretvalue(l) and not l:find("boss\"")) end
  SlashCmdList.LASTBREATHFOREVER("check")
  assert(#M.chat == 4, "title, two lines, the bug link")
  for _ = 1, 40 do ns.CheckLine("x") end
  assert(#ns.db.checks == 30, "the list stays short")
end)

test("focus frame follows the target's settings until it gets its own", function()
  local ns = fresh({ db = { focus = true, limit = 0, scale = 1.5 } })
  local v2 = ns.views[2]
  assert(ns.db.focusSame == true and ns.Cfg(v2) == ns.db, "same as the target by default")
  assert(v2.hud:GetScale() == 1.5)
  local f = boss()
  M.focus = f
  M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 5 do f.hp = f.hp - 0.012 M.hit(f) M.tick(1, 0) end      -- about 80 s left
  assert(focusSeconds(ns), "target's rule 'always': shown")
  ns.db.focusSame = false
  ns.db.f.limit, ns.db.f.scale = 30, 0.8
  ns.Apply()
  M.tick(0.2, 0)
  assert(not focusSeconds(ns), "its own rule '30 s': hidden at 80 s")
  assert(v2.hud:GetScale() == 0.8 and ns.views[1].hud:GetScale() == 1.5, "each frame its own size")
  assert(v2.cells[1].frame:GetScale() == 0.8, "the seconds take the frame's size")
end)

test("settings: the focus column is greyed out while it follows the target", function()
  local ns = fresh()
  ns.ToggleOptions()
  local w = ns.optionsWindow.widgets
  local focusRows = w.rightRows
  local function anyEnabled()
    for _, x in ipairs(focusRows) do
      if (x.kind == "Button" or x.kind == "CheckButton") and x:IsEnabled() then return true end
    end
  end
  assert(not w.sameAs:IsEnabled(), "no focus frame: 'same settings' is greyed out")
  assert(not anyEnabled(), "no focus frame: its rows are greyed out")
  w.show.checked = true w.show.scripts.OnClick(w.show)
  assert(ns.db.focus and w.sameAs:IsEnabled() and not anyEnabled(), "follows the target: rows greyed out")
  w.sameAs.checked = false w.sameAs.scripts.OnClick(w.sameAs)
  assert(anyEnabled(), "its own settings: rows can be used")
  -- its size stepper changes only the focus frame
  local plus = focusRows[2]
  plus.scripts.OnClick(plus)
  assert(ns.db.f.scale == 1.1 and ns.db.scale == 1)
end)

test("no estimate until the target has lost 5 % (the first seconds are too unsure)", function()
  local ns = fresh({ db = { limit = 0 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 6 do M.hp = M.hp - 0.007 M.hit() M.tick(1, 0) end   -- 95.8 %
  assert(not shown(ns), "4 % lost: nothing")
  M.hp = 0.94 M.tick(0.2, 0)
  assert(shown(ns), "6 % lost: shown")
end)

test("language: chosen in the settings, the window and the frames switch at once", function()
  local ns = fresh()
  ns.ToggleOptions()
  local w = ns.optionsWindow.widgets
  assert(M.reveal(w.lang:GetText()) == "Game language")
  w.lang.Select("ruRU")
  assert(ns.db.language == "ruRU")
  local win = ns.optionsWindow
  assert(win:IsShown(), "the window stays open, built anew")
  assert(win.widgets.lang:GetText() == "Русский")
  assert(win.widgets.lock:GetText() == "Разблокировать")
  assert(ns.views[1].drag:GetText() == "Перетащи меня")
  ns.views[1].hud.scripts.OnDragStop(ns.views[1].hud) -- nothing breaks with the new texts
  win.widgets.lang.Select("auto")
  assert(ns.db.language == "auto" and ns.optionsWindow.widgets.lock:GetText() == "Unlock")
  -- the choice is kept: the next login starts in it
  ns.db.language = "deDE"
  local db = ns.db
  local ns2 = fresh({ db = db })
  ns2.ToggleOptions()
  assert(ns2.optionsWindow.widgets.lock:GetText() == "Entsperren")
  local ns3 = fresh({ db = { language = "xxXX" } })
  assert(ns3.db.language == "auto", "an unknown language falls back to the game's")
end)

test("the settings window keeps its place", function()
  local ns = fresh()
  ns.ToggleOptions()
  M.lt = { 300, 700 }
  ns.optionsWindow.scripts.OnDragStop(ns.optionsWindow)
  assert(ns.db.optPoint[1] == 300 and ns.db.optPoint[2] == 700)
  local ns2 = fresh({ db = ns.db })
  ns2.ToggleOptions()
  local p = ns2.optionsWindow.point
  assert(p[1] == "TOPLEFT" and p[4] == 300 and p[5] == 700, "opens where it was left")
end)

test("unlocked: the words and buttons around the frame keep their size at any frame size", function()
  local ns = fresh({ db = { scale = 0.5 } })
  SlashCmdList.LASTBREATHFOREVER("unlock")
  local v = ns.views[1]
  assert(v.hud:GetScale() == 0.5)
  assert(v.chrome.parent == UIParent and v.chrome:GetScale() == 1, "not scaled with the frame")
  assert(M.visible(v.drag) and v.drag.parent == v.chrome)
  local edges = 0
  for _, f in ipairs(M.frames) do
    if f.kind == "Texture" and f.parent == v.chrome then edges = edges + 1 end
  end
  assert(edges == 4, "the outline is drawn at full size, got " .. edges)
  SlashCmdList.LASTBREATHFOREVER("lock")
  assert(not M.visible(v.drag), "gone when locked")
end)

local function waiting(ns)
  for _, c in ipairs(ns.cells) do
    if M.visible(c.waitIcon) or M.visible(c.waitText) then return true end
  end
  return false
end

test("while counting without a number: a dim icon, then the number", function()
  local ns = fresh({ db = { limit = 0 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  M.tick(1, 0)
  assert(not waiting(ns) and not shown(ns), "no hit yet: nothing")
  M.hp = 0.99 M.hit() M.tick(0.4, 0)
  assert(waiting(ns) and not shown(ns), "first hit: the dim icon")
  M.hp = 0.98 M.hit() M.tick(1, 0)
  M.hp = 0.97 M.hit() M.tick(1.4, 0)
  assert(waiting(ns) and not shown(ns), "3 % lost: still the dim icon")
  M.hp = 0.94 M.tick(0.2, 0)
  assert(shown(ns) and not waiting(ns), "6 % lost: the number, no dim icon")
  ns.db.icon = false ns.Apply()
  M.target.dead = true M.tick(0.2, 0)
  assert(not waiting(ns) and not shown(ns), "dead: nothing")
end)

test("target no longer hit for a while: the dim sign instead of the number, back with the next hit", function()
  local ns = fresh({ db = { limit = 0 } })
  fight(9, 0.05)
  assert(shown(ns), "seconds while it is hit")
  M.tick(11, 0)
  assert(not shown(ns) and waiting(ns), "11 s without a hit: dim sign, no number")
  M.hp = M.hp - 0.05 M.hit() M.tick(0.4, 0)
  assert(shown(ns), "hit again: the number is back")
end)

test("group: the number waits for 10 s and 3 %, or 20 % lost", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = 5 m.instance = "party" end })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 6 do M.hp = M.hp - 0.01 M.hit() M.tick(1, 0) end     -- 94 % after 6 s
  assert(not shown(ns) and waiting(ns), "group, 6 % lost after 6 s: wait")
  for _ = 1, 5 do M.hp = M.hp - 0.01 M.hit() M.tick(1, 0) end     -- 89 % after 11 s
  assert(shown(ns), "after 10 s and 3 %: shown")
  -- a dungeon group's damage grows: the health lost goes with time ^ 1.5. T = 11 s + one gap,
  -- 12 * ((1 / 0.11) ^ (2 / 3) - 1) = 40 (an even rate would give 97)
  near(seconds(ns), 40, 3, "1 % per second, group trash")
  -- a quick boss: 20 % in 5 s shows at once
  local ns2 = fresh({ db = { limit = 0 }, setup = function(m) m.group = 5 end })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 5 do M.hp = M.hp - 0.045 M.hit() M.tick(1, 0) end    -- 77.5 % after 5 s
  assert(shown(ns2), "22.5 % lost: shown before 10 s")
end)

test("a target already fighting at 91 % is not taken for full (no halved number)", function()
  local ns = fresh({ db = { limit = 0 } })
  -- a new mob, already in the fight (the tank's AoE took it to 91 %)
  M.target = { exists = true, hostile = true, guid = "mob-2", fighting = true }
  M.hp = 0.91
  M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 10 do M.hp = M.hp - 0.01 M.hit() M.tick(1, 0) end    -- 81 %, 1 % per second
  M.now = M.now - 1 M.tick(0.2, 0)
  near(seconds(ns), 81, 12, "about 81 s left (taken for full: about 40)")
end)

test("a target taken out of combat counts as full; the game not saying: narrow bands, still right", function()
  local ns = fresh({ db = { limit = 0 } })
  fight(10, 0.01)                                                 -- 90 %
  M.now = M.now - 1 M.tick(0.2, 0)
  near(seconds(ns), 90, 6, "full")
  local ns2 = fresh({ db = { limit = 0 }, setup = function(m) m.noCombatInfo = true end })
  fight(10, 0.01)
  M.now = M.now - 1 M.tick(0.2, 0)
  near(seconds(ns2), 99, 15, "the game did not say: from the 97.5-100 % band, about 12 % high")
end)

-- the text on screen, whichever of the three forms it is in
local function text(ns)
  for _, c in ipairs(ns.cells) do
    for _, fs in ipairs({ c.textN, c.textW, c.textU, c.textL, c.textM }) do
      if M.visible(fs) then return M.reveal(fs:GetText()) end
    end
  end
end

test("long times read as minutes: ~2:30 above 90 s, ~12 min above 10 min", function()
  local ns = fresh({ db = { limit = 0 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  -- 0.25 % per second: from 90 % after 40 s, 360 s are left
  for _ = 1, 40 do M.hp = M.hp - 0.0025 M.hit() M.tick(1, 0) end
  M.tick(1.2, 0)
  local t = text(ns)
  assert(t and t:match("^~%d:%d0$"), "m:ss expected, got " .. tostring(t))
  local m, d = t:match("^~(%d):(%d)0$")
  near(tonumber(m) * 60 + tonumber(d) * 10, 360, 45, "about 6 minutes")
  -- slower: 6 % in 60 s, about 15-16 minutes left
  local ns2 = fresh({ db = { limit = 0 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 60 do M.hp = M.hp - 0.001 M.hit() M.tick(1, 0) end
  M.tick(1.2, 0)
  local t2 = text(ns2)
  assert(t2 and t2:match("^~%d+ min$"), "minutes expected, got " .. tostring(t2))
  near(tonumber(t2:match("%d+")), 16, 2, "about 16 minutes")
  -- and below 90 s plain seconds again
  local ns3 = fresh({ db = { limit = 0 } })
  fight(8, 0.05)
  M.now = M.now - 1 M.tick(0.2, 0)
  assert(text(ns3):match("^~%d+ s$"), text(ns3))
end)

test("'Show from' 1 min: never minutes", function()
  local ns = fresh({ db = { limit = 60 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 40 do M.hp = M.hp - 0.0025 M.hit() M.tick(1, 0) end
  M.tick(1.2, 0)
  assert(text(ns) == nil, "6 min left, shown from 1 min: nothing")
end)

-- a mob of a dungeon pull (the game hides who is who there)
local function mob(guid) return { exists = true, hostile = true, guid = guid, class = "elite", level = 30, hp = 1 } end

test("nameplates: the boss is counted while an add is the target; its seconds at once", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.secretGuid = true m.group = 5 m.instance = "party" end })
  local b, add = mob("boss"), mob("add")
  M.showPlate(1, b) M.showPlate(2, add)
  M.target, M.hp = add, 1
  M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 20 do b.hp = b.hp - 0.02 M.hit(b) add.hp = add.hp - 0.04 M.hp = add.hp M.hit(add) M.tick(1, 0) end
  -- boss 60 % after 20 s: about 30 s left; take it into the target
  M.target, M.hp = b, b.hp
  M.fire("PLAYER_TARGET_CHANGED")
  M.tick(0.2, 0)
  assert(shown(ns), "the boss's seconds at once, from its nameplate's count")
  near(seconds(ns), 19, 3, "boss") -- no encounter: group trash, 21 * ((1 / 0.4) ^ (2 / 3) - 1)
  -- and back to the add (20 % left): its seconds at once too, also in a dungeon
  M.target, M.hp = add, add.hp
  M.fire("PLAYER_TARGET_CHANGED")
  M.tick(0.2, 0)
  near(seconds(ns), 5, 2, "add")
end)

test("target, focus and nameplate are one mob: one count, the same seconds in both frames", function()
  local ns = fresh({ db = { limit = 0, focus = true, onPlate = false }, setup = function(m) m.secretGuid = true end })
  local b = mob("boss")
  M.showPlate(1, b)
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 10 do b.hp = b.hp - 0.03 M.hit(b) M.tick(1, 0) end   -- counted by its nameplate only
  M.focus = b M.fire("PLAYER_FOCUS_CHANGED")
  M.target, M.hp = b, b.hp M.fire("PLAYER_TARGET_CHANGED")
  for _ = 1, 3 do b.hp = b.hp - 0.03 M.hp = b.hp M.hit(b) M.tick(1, 0) end
  M.tick(0.2, 0)
  local a, f = seconds(ns), focusSeconds(ns)
  assert(a and f and a == f, "both frames the same: " .. tostring(a) .. " / " .. tostring(f))
  near(a, 61 / 3, 3, "from the nameplate's count of 13 s, not the 3 s of the target and focus")
  assert(ns.views[1].track == ns.views[2].track and ns.views[1].track == ns.plateTracks.nameplate1,
    "one track for both frames")
end)

test("nameplates off, or no hits for them: the target and focus work as before", function()
  local ns = fresh({ db = { limit = 0, plates = false } })
  local b = mob("boss") M.showPlate(1, b)
  M.target, M.hp = b, 1 M.fire("PLAYER_TARGET_CHANGED")
  fight(8, 0.05)
  M.now = M.now - 1 M.tick(0.2, 0)
  near(seconds(ns), 12, 1, "plates off")
  assert(next(ns.plateTracks) == nil)
  local ns2 = fresh({ db = { limit = 0 }, setup = function(m) m.noPlateHits = true end })
  local b2 = mob("boss2") M.showPlate(1, b2)
  M.target, M.hp = b2, 1 M.fire("PLAYER_TARGET_CHANGED")
  fight(8, 0.05)
  M.now = M.now - 1 M.tick(0.2, 0)
  near(seconds(ns2), 12, 1, "no hits for plates")
end)

test("a nameplate that goes away forgets its count; a fight's end forgets them all", function()
  local ns = fresh({ db = { limit = 0 } })
  local b = mob("x") M.showPlate(1, b)
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 5 do b.hp = b.hp - 0.05 M.hit(b) M.tick(1, 0) end
  assert(ns.plateTracks.nameplate1.hits == 5)
  M.hidePlate(1)
  assert(ns.plateTracks.nameplate1 == nil)
  M.showPlate(1, b)
  assert(ns.plateTracks.nameplate1.hits == 0, "seen again: a new count")
  M.hit(b)
  M.combat = false M.fire("PLAYER_REGEN_ENABLED")
  assert(ns.plateTracks.nameplate1.hits == 0)
end)

test("/lbf check counts the nameplates", function()
  local ns = fresh()
  local b = mob("x") M.showPlate(1, b)
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  M.hit(b) M.hit(b)
  M.target, M.hp = b, 1 M.fire("PLAYER_TARGET_CHANGED")
  M.combat = false M.fire("PLAYER_REGEN_ENABLED")
  local l = ns.db.checks[#ns.db.checks]
  assert(l:find("plates%[seen=1 hits=2 target y=1"), l)
end)

test("a nameplate seen later than the target's own count does not replace it", function()
  local ns = fresh({ db = { limit = 0 } })
  local b = mob("x")
  M.target, M.hp = b, 1 M.fire("PLAYER_TARGET_CHANGED")
  fight(8, 0.05)                                  -- the target's own count: 8 s
  b.hp = M.hp
  M.showPlate(1, b)                               -- its nameplate comes into view only now
  b.hp = b.hp - 0.05 M.hp = b.hp M.hit(b)
  M.tick(0.2, 0)
  assert(shown(ns), "the longer count stays")
  near(seconds(ns), 11, 2, "from the target's own count")
end)

local function plateText(ns, token)
  local v = ns.plateViews[token]
  if not v then return nil end
  for _, c in ipairs(v.cells) do
    local fs = anyText(c)
    if fs then return M.reveal(fs:GetText()) end
  end
end

test("target frame off: nothing in the middle, the target's nameplate still shows its seconds", function()
  local ns = fresh({ db = { target = false, limit = 0 } })
  local a = mob("a")
  M.showPlate(1, a)
  M.target, M.hp = a, 1
  M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 20 do a.hp = a.hp - 0.02 M.hp = a.hp M.hit(a) M.tick(1, 0) end
  assert(not shown(ns), "no target frame")
  assert(plateText(ns, "nameplate1"), "the nameplate shows the seconds")
  ns.db.target = true ns.Apply() M.tick(1, 0)
  assert(shown(ns), "target frame back")
end)

test("nameplates switched off and on again: the ones in view are followed again", function()
  local ns = fresh({ db = { limit = 0 } })
  local a, b = mob("a"), mob("b")
  M.showPlate(1, a) M.showPlate(2, b)
  ns.db.plates = false ns.Apply()
  ns.db.plates = true ns.Apply()
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  b.fighting = true
  for _ = 1, 10 do b.hp = b.hp - 0.03 M.hit(b) M.tick(1, 0) end
  assert(plateText(ns, "nameplate2"), "the second nameplate shows its seconds again")
end)

test("target, focus and nameplates all on: seconds everywhere, the same mob shows the same number", function()
  local ns = fresh({ db = { limit = 0, focus = true, plateSame = true }, setup = function(m) m.secretGuid = true m.group = 5 end })
  local b, a1, a2 = mob("boss"), mob("add1"), mob("add2")
  M.showPlate(1, b) M.showPlate(2, a1) M.showPlate(3, a2)
  M.target, M.hp = a1, 1 M.fire("PLAYER_TARGET_CHANGED")
  M.focus = b M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 12 do
    b.hp = b.hp - 0.02 M.hit(b)
    a1.hp = a1.hp - 0.04 M.hp = a1.hp M.hit(a1)
    a2.hp = a2.hp - 0.05 M.hit(a2)
    M.tick(1, 0)
  end
  M.tick(0.4, 0)
  local function num(t) return t and tonumber(t:match("%d+")) end
  local tgt, foc = seconds(ns), focusSeconds(ns)
  local p1, p2, p3 = num(plateText(ns, "nameplate1")), num(plateText(ns, "nameplate2")), num(plateText(ns, "nameplate3"))
  assert(tgt and foc and p1 and p2 and p3, "all five numbers on screen: " .. table.concat({ tostring(tgt), tostring(foc), tostring(p1), tostring(p2), tostring(p3) }, " "))
  assert(p2 == tgt, "the target's nameplate shows the target's number: " .. p2 .. " / " .. tgt)
  assert(p1 == foc, "the focus's nameplate shows the focus's number: " .. p1 .. " / " .. foc)
  assert(ns.plateViews.nameplate2.track == ns.views[1].track, "one count for the target")
  assert(ns.plateViews.nameplate1.track == ns.views[2].track, "one count for the focus")
  -- the focus becomes the target too: three places, one number
  M.target, M.hp = b, b.hp M.fire("PLAYER_TARGET_CHANGED")
  M.tick(0.4, 0)
  assert(seconds(ns) == focusSeconds(ns) and seconds(ns) == num(plateText(ns, "nameplate1")))
  assert(ns.views[1].track == ns.views[2].track and ns.views[2].track == ns.plateViews.nameplate1.track)
  -- switched off
  ns.db.allPlates = false ns.Apply() M.tick(0.4, 0)
  assert(not plateText(ns, "nameplate2") and not plateText(ns, "nameplate3"))
end)

test("a hit seen at the same moment by target, focus and nameplate: every frame picks the same count", function()
  local ns = fresh({ db = { limit = 0, focus = true }, setup = function(m) m.secretGuid = true end })
  local b = mob("boss")
  M.showPlate(1, b)
  M.target, M.hp = b, 1 M.fire("PLAYER_TARGET_CHANGED")
  M.focus = b M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 8 do b.hp = b.hp - 0.05 M.hp = b.hp M.hit(b) M.tick(1, 0) end
  M.tick(0.4, 0)
  local t1, t2, t3 = ns.views[1].track, ns.views[2].track, ns.plateViews.nameplate1.track
  assert(t1 == t2 and t2 == t3, "one track")
end)

test("nameplates with their own settings", function()
  local ns = fresh({ db = { limit = 0 } })
  assert(ns.db.plateSame == false and ns.db.p.scale == 0.8 and ns.db.p.limit == 30 and ns.db.p.urgent == 10
    and ns.db.p.icon == false and ns.db.p.tilde == false and ns.db.plateAt == "LEFT" and ns.db.plateY == 24 and ns.db.plateX == 60,
    "own settings by default: 80 %, no icon, no ~, from 30 s, red from 10 s like the target, over the left end of the plate")
  local b = mob("x") M.showPlate(1, b)
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 6 do b.hp = b.hp - 0.012 M.hit(b) M.tick(1, 0) end
  M.tick(0.4, 0)
  assert(not plateText(ns, "nameplate1"), "own rule 30 s: hidden at about 80 s")
  assert(ns.plateViews.nameplate1.cells[1].frame:GetScale() == 0.8)
  ns.db.plateSame = true ns.Apply()
  b.hp = b.hp - 0.03 M.hit(b) M.tick(0.4, 0)               -- about 65 s left
  assert(plateText(ns, "nameplate1"), "the target's rule (always): shown")
end)

test("settings: the nameplates column greys out while it follows the target or is off", function()
  local ns = fresh()
  ns.ToggleOptions()
  local w = ns.optionsWindow.widgets
  local function anyEnabled()
    for _, x in ipairs(w.plateRows) do
      if (x.kind == "Button" or x.kind == "CheckButton") and x:IsEnabled() then return true end
    end
  end
  assert(w.allPlates:IsEnabled() and anyEnabled(), "own settings by default: rows usable")
  w.plateSame.checked = true w.plateSame.scripts.OnClick(w.plateSame)
  assert(not anyEnabled(), "same as the target: rows greyed")
  w.plates.checked = false w.plates.scripts.OnClick(w.plates)
  assert(not w.allPlates:IsEnabled() and not w.plateSame:IsEnabled() and not anyEnabled(), "not following: all greyed")
end)

test("the game keeps 'same unit' to itself: target and its nameplate still show one number", function()
  local ns = fresh({ db = { limit = 0, plateSame = true }, setup = function(m) m.secretGuid = true m.secretSame = true end })
  local b, x = mob("boss"), mob("other")
  M.showPlate(1, x) M.showPlate(2, b)
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 4 do b.hp = b.hp - 0.03 M.hit(b) M.tick(1, 0) end   -- counted by its nameplate first
  M.target, M.hp = b, b.hp M.fire("PLAYER_TARGET_CHANGED")
  for _ = 1, 4 do b.hp = b.hp - 0.03 M.hp = b.hp M.hit(b) M.tick(1, 0) end
  M.tick(0.4, 0)
  local function num(t) return t and tonumber(t:match("%d+")) end
  assert(ns.views[1].track == ns.plateViews.nameplate2.track, "one count")
  assert(seconds(ns) and seconds(ns) == num(plateText(ns, "nameplate2")), "the same number")
end)

test("the game keeps 'same unit' to itself: target and focus on one enemy share one count by its nameplate, two enemies do not", function()
  for _, case in ipairs({ { "one enemy", true }, { "two enemies", false } }) do
    local ns = fresh({ db = { limit = 0, focus = true }, setup = function(m) m.secretGuid = true m.secretSame = true end })
    local a, b = mob("a"), mob("b")
    M.showPlate(1, a) M.showPlate(2, b)
    M.target, M.hp = b, b.hp
    M.focus = case[2] and b or a
    M.fire("PLAYER_TARGET_CHANGED") M.fire("PLAYER_FOCUS_CHANGED")
    M.combat = true M.fire("PLAYER_REGEN_DISABLED")
    for _ = 1, 8 do
      b.hp = b.hp - 0.03 M.hp = b.hp M.hit(b)
      if not case[2] then a.hp = a.hp - 0.05 M.hit(a) end
      M.tick(1, 0)
    end
    local same = ns.views[1].track == ns.views[2].track
    assert(same == case[2], case[1] .. ": one count is " .. tostring(same))
    assert(seconds(ns) and focusSeconds(ns), case[1] .. ": both frames show a number")
    if not case[2] then assert(seconds(ns) ~= focusSeconds(ns), "two enemies: two numbers") end
  end
end)

test("the game keeps the nameplate frames of target and focus to itself: two enemies, two counts, no error", function()
  local ns = fresh({ db = { limit = 0, focus = true }, setup = function(m)
    m.secretGuid, m.secretSame, m.secretPlateFrame = true, true, true
  end })
  local a, b = mob("a"), mob("b")
  M.showPlate(1, a) M.showPlate(2, b)
  M.target, M.hp = b, b.hp M.focus = a
  M.fire("PLAYER_TARGET_CHANGED") M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 8 do b.hp = b.hp - 0.03 M.hp = b.hp M.hit(b) a.hp = a.hp - 0.05 M.hit(a) M.tick(1, 0) end
  assert(ns.views[1].track ~= ns.views[2].track, "two counts")
  assert(seconds(ns) and focusSeconds(ns) and seconds(ns) ~= focusSeconds(ns), "two numbers")
end)

test("target and focus on one enemy whose nameplate went away: a new target leaves the focus its count", function()
  local ns = fresh({ db = { limit = 0, focus = true }, setup = function(m) m.secretGuid = true end })
  local a, b = mob("a"), mob("b")
  M.showPlate(1, a)
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 4 do a.hp = a.hp - 0.03 M.hit(a) M.tick(1, 0) end     -- counted by its nameplate
  M.target, M.hp = a, a.hp M.focus = a
  M.fire("PLAYER_TARGET_CHANGED") M.fire("PLAYER_FOCUS_CHANGED")
  for _ = 1, 4 do a.hp = a.hp - 0.03 M.hp = a.hp M.hit(a) M.tick(1, 0) end
  M.hidePlate(1)
  for _ = 1, 4 do a.hp = a.hp - 0.03 M.hp = a.hp M.hit(a) M.tick(1, 0) end
  local before = focusSeconds(ns)
  local track = ns.views[2].track
  M.target, M.hp = b, 1 M.fire("PLAYER_TARGET_CHANGED")
  M.tick(0.4, 0)
  assert(ns.views[2].track == track, "the focus keeps the count")
  near(focusSeconds(ns), before - 0.4, 1, "the focus's seconds go on")
  local hits = track.hits
  for _ = 1, 3 do a.hp = a.hp - 0.03 M.hit(a) M.tick(1, 0) end
  assert(ns.views[2].track == track and track.hits == hits + 3, "the focus's hits go on in the kept count")
end)

test("the target's nameplate goes away and comes back: its count goes on, no jump", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.secretGuid = true end })
  local b = mob("boss")
  M.showPlate(1, b)
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 6 do b.hp = b.hp - 0.02 M.hit(b) M.tick(1, 0) end     -- its nameplate counts first
  M.target, M.hp = b, b.hp M.fire("PLAYER_TARGET_CHANGED")
  for _ = 1, 4 do b.hp = b.hp - 0.02 M.hp = b.hp M.hit(b) M.tick(1, 0) end
  M.tick(0.2, 0)
  local before = seconds(ns)
  local kept = ns.views[1].track
  M.hidePlate(1)                                                   -- the camera turned away
  for _ = 1, 3 do b.hp = b.hp - 0.02 M.hp = b.hp M.hit(b) M.tick(1, 0) end
  M.tick(0.2, 0)
  assert(ns.views[1].track == kept, "the same count without the nameplate")
  near(seconds(ns), before - 3, 3, "no jump")
  M.showPlate(1, b)
  b.hp = b.hp - 0.02 M.hp = b.hp M.hit(b) M.tick(0.4, 0)
  assert(ns.views[1].track == kept and ns.plateViews.nameplate1.track == kept, "the nameplate takes the kept count")
  -- a new target: the kept count is let go
  M.target = mob("new") M.hp = 1 M.fire("PLAYER_TARGET_CHANGED")
  M.tick(0.2, 0)
end)

test("an enemy that resets (evade) starts its count anew", function()
  local ns = fresh({ db = { limit = 0 } })
  fight(8, 0.03)
  assert(shown(ns))
  M.target.evaded = true M.hp = 1
  M.tick(4, 0)                                                     -- no hits, out of combat
  assert(not shown(ns), "nothing after the reset")
  M.target.evaded = nil
  for _ = 1, 2 do M.hp = M.hp - 0.03 M.hit() M.tick(1, 0) end
  assert(not shown(ns), "a new count waits again")
end)

test("group: other enemies need 8 % lost before a number", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = 5 end })
  M.target = mob("trash") M.target.class = "normal" M.hp = 1 M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 6 do M.hp = M.hp - 0.01 M.hit() M.tick(1, 0) end     -- 94 %
  assert(not shown(ns), "6 % lost: not yet")
  for _ = 1, 4 do M.hp = M.hp - 0.01 M.hit() M.tick(1, 0) end     -- 90 %
  assert(shown(ns), "10 % lost: shown")
end)

test("nameplates: frames are reused, never more than 20; dead and idle enemies show nothing", function()
  local ns = fresh({ db = { limit = 0, plateSame = true } })
  assert(ns.PlateViewsBuilt() == 8, "a few made before the fight")
  local ms = {}
  for i = 1, 20 do ms[i] = mob("m" .. i) M.showPlate(i, ms[i]) end
  for _ = 1, 3 do
    for i = 1, 20 do M.hidePlate(i) end
    for i = 1, 20 do M.showPlate(i, ms[i]) end
  end
  assert(ns.PlateViewsBuilt() == 20, "reused: " .. ns.PlateViewsBuilt())
  for i = 21, 25 do M.showPlate(i, mob("m" .. i)) end
  assert(ns.PlateViewsBuilt() == 20 and not ns.plateViews.nameplate21, "never more than 20")
  local a, d = ms[1], ms[2]
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 8 do
    a.hp = a.hp - 0.03 M.hit(a) d.hp = d.hp - 0.03 M.hit(d) M.tick(1, 0)
  end
  M.tick(2, 0)
  assert(plateText(ns, "nameplate1") and plateText(ns, "nameplate2"), "both shown")
  d.dead = true M.tick(0.2, 0)
  assert(not plateText(ns, "nameplate2"), "dead: hidden at once")
  M.tick(4, 0)
  assert(not plateText(ns, "nameplate1"), "no hit for a while: hidden")
end)

test("nameplates: the seconds stand at the chosen height above the nameplate", function()
  local ns = fresh({ db = { plateY = 20, plateAt = "TOP" } })
  M.showPlate(1, mob("x"))
  local v = ns.plateViews.nameplate1
  ns.Apply()
  local p = v.hud.point
  assert(p and p[1] == "BOTTOM" and p[3] == "TOP" and math.abs(p[5] * ns.db.p.scale - 20) < 1e-6, "20 above")
end)

test("nameplates: the seconds stand above, right or left of the nameplate, moved by both offsets", function()
  local ns = fresh({ db = { plateAt = "RIGHT", plateX = 10, plateY = -4 } })
  M.showPlate(1, mob("x"))
  local v = ns.plateViews.nameplate1
  ns.Apply()
  local s = ns.db.p.scale
  local p = v.hud.point
  assert(p[1] == "LEFT" and p[3] == "RIGHT", "right of the nameplate")
  assert(math.abs(p[4] * s - 10) < 1e-6 and math.abs(p[5] * s + 4) < 1e-6, "moved 10 right, 4 down")
  ns.db.plateAt = "LEFT" ns.Apply()
  p = v.hud.point
  assert(p[1] == "RIGHT" and p[3] == "LEFT", "left of the nameplate")
  ns.db.plateAt = "TOP" ns.Apply()
  p = v.hud.point
  assert(p[1] == "BOTTOM" and p[3] == "TOP", "above the nameplate")
  -- the settings window: every place in turn, both offsets to their ends
  ns.ToggleOptions()
  local w = ns.optionsWindow.widgets
  local seen = {}
  for _ = 1, 3 do seen[ns.db.plateAt] = true w.plateAt.plus.scripts.OnClick(w.plateAt.plus) end
  assert(seen.TOP and seen.RIGHT and seen.LEFT, "three places")
  for _ = 1, 80 do w.plateX.plus.scripts.OnClick(w.plateX.plus) end
  assert(ns.db.plateX == 100 and not w.plateX.plus:IsEnabled(), "right up to 100")
  for _ = 1, 120 do w.plateX.minus.scripts.OnClick(w.plateX.minus) end
  assert(ns.db.plateX == -100, "left down to -100")
  for _ = 1, 80 do w.plateY.minus.scripts.OnClick(w.plateY.minus) end
  assert(ns.db.plateY == -60 and not w.plateY.minus:IsEnabled(), "down to -60")
end)

test("nameplates: a place kept from an earlier default moves to the new one, once; own choices stay", function()
  for _, old in ipairs({ { "TOP", 6, 0 }, { "RIGHT", 6, 0 }, { "TOP", 6, nil } }) do
    local ns = fresh({ db = { plateAt = old[1], plateY = old[2], plateX = old[3] } })
    assert(ns.db.plateAt == "LEFT" and ns.db.plateY == 24 and ns.db.plateX == 60, "moved from " .. old[1])
  end
  local ns = fresh({ db = { plateAt = "RIGHT", plateY = 10, plateX = 0 } })
  assert(ns.db.plateAt == "RIGHT" and ns.db.plateY == 10, "own height kept")
  -- after the move, choosing the old place again is kept
  ns = fresh({ db = { platePlace2 = true, plateAt = "RIGHT", plateY = 6, plateX = 0 } })
  assert(ns.db.plateAt == "RIGHT" and ns.db.plateY == 6 and ns.db.plateX == 0, "a later own choice is kept")
end)

test("nameplates: a broken saved place or offset goes back to the default", function()
  local ns = fresh({ db = { plateAt = "MIDDLE", plateX = 500, plateY = -61 } })
  assert(ns.db.plateAt == "LEFT" and ns.db.plateX == 60 and ns.db.plateY == 24)
  ns = fresh({ db = { plateAt = "LEFT", plateX = -100, plateY = 60 } })
  assert(ns.db.plateAt == "LEFT" and ns.db.plateX == -100 and ns.db.plateY == 60, "the ends are kept")
end)

test('"~" before the seconds can be switched off, for each frame on its own', function()
  local ns = fresh({ db = { limit = 0 } })
  assert(ns.db.tilde == true and ns.db.f.tilde == true and ns.db.p.tilde == false,
    "on by default for target and focus, off on the nameplates (small numbers, many at once)")
  assert(ns.Fmt(ns.L.fmtSec, { tilde = true }) == "~%.0f s")
  assert(ns.Fmt(ns.L.fmtSec, { tilde = false }) == "%.0f s")
  assert(ns.Fmt(ns.L.fmtMss, { tilde = false }) == "%d:%d0" and ns.Fmt(ns.L.fmtMin, { tilde = false }) == "%d min")
  -- a fight: the target's seconds without "~"
  ns.db.tilde = false
  local b = mob("b")
  M.target, M.hp = b, 1 M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  b.fighting = true
  for _ = 1, 12 do b.hp = b.hp - 0.02 M.hp = b.hp M.hit(b) M.tick(1, 0) end
  local seen
  for _, f in ipairs(M.frames) do
    if f.kind == "FontString" and f.GetText and f:GetText() and M.visible(f) then
      local t = M.reveal(f:GetText())
      if type(t) == "string" and t:find("%d+ s$") then seen = t end
    end
  end
  assert(seen and not seen:find("~"), "seconds without ~: " .. tostring(seen))
end)

test("a big pull never stalls a frame: the work is spread over frames, a cycle every 0.4 s", function()
  local ns = fresh({ db = { limit = 0, plateSame = true }, cycle = true })
  local ms = 0
  debugprofilestop = function() return ms end
  local real = UnitHealthPercent
  UnitHealthPercent = function(...) ms = ms + 0.05 return real(...) end -- each answer costs time
  local ms_ = {}
  for i = 1, 8 do ms_[i] = mob("m" .. i) M.showPlate(i, ms_[i]) end
  M.target, M.hp = ms_[1], 1 M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _, m in ipairs(ms_) do m.fighting = true end
  local worst, frames = 0, 0
  local function frame()
    M.now = M.now + 0.02
    local before = ms
    M.ev.scripts.OnUpdate(M.ev, 0.02)
    if ms - before > worst then worst = ms - before end
    frames = frames + 1
  end
  for _ = 1, 10 do
    for _, m in ipairs(ms_) do m.hp = m.hp - 0.03 M.hit(m) end
    M.hp = ms_[1].hp
    for _ = 1, 50 do frame() end
  end
  assert(worst < 3, "the most one frame took: " .. worst)
  assert(shown(ns), "the target's seconds show")
  UnitHealthPercent, debugprofilestop = real, nil
end)

test("nameplates: 'Show from' only 30 s, 1 min or 1:30; old saved values are moved into it", function()
  local ns = fresh({ db = { p = { limit = 0, scale = 0.7, icon = true, urgent = 30, elite = false } } })
  assert(ns.db.p.limit == 30, "Always is no choice for the nameplates")
  ns.ToggleOptions()
  local lim
  for _, x in ipairs(ns.optionsWindow.widgets.plateRows) do
    if x.tipText == ns.L.tipPlateLimit and x.kind == "Button" and not lim then lim = x end
  end
  assert(lim, "the nameplates' own tooltip")
end)

test("settings show times as 30 s, 1 min, 1:30, 5 min", function()
  local ns = fresh({ db = { limit = 300, urgent = 60 } })
  local want = { [10] = "10 s", [30] = "30 s", [60] = "1 min", [90] = "1:30", [120] = "2 min",
    [300] = "5 min", [600] = "10 min" }
  for v, s in pairs(want) do assert(ns.Dur(v) == s, v .. " -> " .. ns.Dur(v)) end
  ns.ToggleOptions()
  local seen = {}
  for _, f in ipairs(M.frames) do
    if f.kind == "FontString" and f.GetText and f:GetText() then seen[M.reveal(f:GetText())] = true end
  end
  assert(seen["5 min"] and seen["1 min"], "the window shows 5 min and 1 min")
  assert(not seen["300 s"] and not seen["60 s"], "no 300 s / 60 s left")
end)

test("the target frame and its nameplate show the same seconds, also while the work is spread over frames", function()
  local ns = fresh({ db = { limit = 0, p = { scale = 0.6, icon = false, tilde = true, limit = 90, urgent = 5, elite = false } }, cycle = true })
  local ms = 0
  debugprofilestop = function() return ms end
  local real = UnitHealthPercent
  UnitHealthPercent = function(...) ms = ms + 0.3 return real(...) end -- slow: one cycle takes several frames
  local a, o = mob("a"), mob("o")
  M.showPlate(1, a) M.showPlate(2, o)
  M.target, M.hp = a, 1 M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  a.fighting, o.fighting = true, true
  local compared, differ = 0, 0
  for i = 1, 1500 do
    -- steady damage every frame, a hit every few frames
    a.hp = math.max(0.01, a.hp - 0.0004) M.hp = a.hp
    o.hp = math.max(0.01, o.hp - 0.0004)
    if i % 5 == 0 then M.hit(a) M.hit(o) end
    M.now = M.now + 0.02 M.ev.scripts.OnUpdate(M.ev, 0.02)
    local c = cell(ns)
    local tf = c and M.reveal(anyText(c):GetText())
    local pl = plateText(ns, "nameplate1")
    if type(tf) == "string" and type(pl) == "string" and tf:match("^~%d+ s$") then
      compared = compared + 1
      if tf ~= pl then differ = differ + 1 end
    end
  end
  UnitHealthPercent, debugprofilestop = real, nil
  assert(compared > 50, "compared " .. compared)
  assert(differ == 0, differ .. " of " .. compared .. " frames show different seconds")
end)

test("a count that ends while its seconds are still being worked out: no warning, nothing wrong shown", function()
  local ns = fresh({ db = { limit = 0, plateSame = true, focus = true }, cycle = true })
  local ms = 0
  debugprofilestop = function() return ms end
  local real = UnitHealthPercent
  UnitHealthPercent = function(...) ms = ms + 0.4 return real(...) end -- slow: a cycle takes many frames
  local a, b = mob("a"), mob("b")
  M.showPlate(1, a) M.showPlate(2, b)
  M.target, M.hp = a, 1 M.fire("PLAYER_TARGET_CHANGED")
  M.focus = b M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  a.fighting, b.fighting = true, true
  local function frame() M.now = M.now + 0.02 M.ev.scripts.OnUpdate(M.ev, 0.02) end
  for _ = 1, 8 do
    a.hp = a.hp - 0.04 M.hp = a.hp M.hit(a) b.hp = b.hp - 0.04 M.hit(b)
    for _ = 1, 50 do frame() end
  end
  -- the fight ends in the middle of a cycle: every count is let go, the cycle must not trip on them
  for _ = 1, 12 do frame() end
  a.fighting, b.fighting = false, false
  M.combat = false M.fire("PLAYER_REGEN_ENABLED")
  for _ = 1, 60 do frame() end
  -- and a new target in the middle of a cycle
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 6 do a.hp = a.hp - 0.04 M.hp = a.hp M.hit(a) for _ = 1, 50 do frame() end end
  for _ = 1, 7 do frame() end
  M.target = mob("c") M.hp = 1 M.fire("PLAYER_TARGET_CHANGED")
  M.plates[1] = nil M.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
  for _ = 1, 60 do frame() end
  ns.CheckLine("x")
  assert(not ns.db.checks[#ns.db.checks]:find("err%["), ns.db.checks[#ns.db.checks])
  for _, line in ipairs(M.chat) do assert(not line:find(ns.L.warnBroken, 1, true), "warned: " .. line) end
  UnitHealthPercent, debugprofilestop = real, nil
end)

-- not settings: what the addon writes down while it runs
local RUNTIME = { selftestBackup = true, checks = true, log = true, logLines = true, logOld = true }
local function settingsOf(db)
  -- every value of the settings, tables too (the frames' places, the focus's and the nameplates'
  -- own look), as "key.key = value"
  local t = {}
  local function walk(x, path)
    for k, v in pairs(x) do
      local name = path .. tostring(k)
      if type(v) == "table" then walk(v, name .. ".") else t[name] = tostring(v) end
    end
  end
  for k, v in pairs(db) do
    if not RUNTIME[k] then
      if type(v) == "table" then walk(v, k .. ".") else t[k] = tostring(v) end
    end
  end
  return t
end
-- the same settings both ways: nothing changed, nothing lost, nothing added
local function sameSettings(a, b)
  for k, v in pairs(a) do if b[k] ~= v then return false, k .. ": " .. v .. " -> " .. tostring(b[k]) end end
  for k, v in pairs(b) do if a[k] == nil then return false, k .. ": added, " .. v end end
  return true
end
local function chatHas(text)
  for _, l in ipairs(M.chat) do if l:find(text, 1, true) then return l end end
end
-- a fight going on, so every setting meets real seconds on the target, focus and a nameplate
local function selfTestFight(ns)
  local b = mob("boss")
  M.showPlate(1, b)
  M.target, M.hp = b, 1 M.fire("PLAYER_TARGET_CHANGED")
  M.focus = b M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  b.fighting = true
  for _ = 1, 6 do b.hp = b.hp - 0.01 M.hp = b.hp M.hit(b) M.tick(1, 0) end
  return b
end

test("/lbf selftest: every setting in turn, no errors, the player's settings come back", function()
  local ns = fresh({ db = { scale = 1.3, limit = 120, urgent = 15, focus = true, language = "deDE" } })
  local before = settingsOf(ns.db)
  local b = selfTestFight(ns)
  SlashCmdList.LASTBREATHFOREVER("selftest")
  assert(ns.db.selftestBackup, "kept aside")
  for _ = 1, 110 do b.hp = math.max(0.05, b.hp - 0.003) M.hp = b.hp M.hit(b) M.tick(1, 0) end
  local done = chatHas("self-test done")
  assert(done and done:find("No errors", 1, true) and done:find("in combat", 1, true), tostring(done))
  assert(done:find("worked out in %d+ of %d+ steps"), "it says in how many steps seconds were tested: " .. done)
  local n = tonumber(done:match("(%d+) of %d+ settings"))
  assert(n and n > 60, "steps: " .. tostring(n))
  assert(ns.db.selftestBackup == nil)
  assert(sameSettings(before, settingsOf(ns.db)))
  assert(ns.lang == "deDE", "the language is back")
end)

test("/lbf selftest does not say \"No errors\" when nothing was on screen, and refuses when the addon is not running", function()
  local ns = fresh()
  SlashCmdList.LASTBREATHFOREVER("selftest")
  for _ = 1, 110 do M.tick(1, 0) end
  local done
  for _, m in ipairs(M.chat) do if m:find("self-test done", 1, true) then done = m end end
  assert(done and done:find("Nothing was tested", 1, true) and not done:find("No errors", 1, true), tostring(done))
  local ns2 = fresh({ setup = function(m) m.noCurves = true end })
  SlashCmdList.LASTBREATHFOREVER("selftest")
  assert(ns2.db.selftestBackup == nil and M.chat[#M.chat]:find("not running", 1, true), tostring(M.chat[#M.chat]))
end)

test("/lbf selftest: an error is found and named after the setting it came from", function()
  local ns = fresh({ db = { limit = 300 } })
  local b = selfTestFight(ns)
  local real = UnitHealthPercent
  UnitHealthPercent = function(...) if ns.db.limit == 600 then error("boom") end return real(...) end
  local apply = ns.Apply
  ns.Apply = function(...) if ns.db.p.scale == 3 then error("bang") end return apply(...) end
  SlashCmdList.LASTBREATHFOREVER("selftest")
  for _ = 1, 110 do b.hp = math.max(0.05, b.hp - 0.003) M.hp = b.hp M.hit(b) M.tick(1, 0) end
  UnitHealthPercent, ns.Apply = real, apply
  assert(chatHas("self-test done"))
  -- the game refusing an answer is named too (here: the seconds of the target with "10 min")
  assert(chatHas("target.limit=600: "), "the update error, named: " .. table.concat(M.chat, " | "):sub(-600))
  assert(chatHas("plates.scale=3: ") and chatHas("plates.scale=3: "):find("bang"), "the settings error, named")
  assert(not chatHas(ns.L.warnBroken), "no warning in the chat meanwhile")
  assert(ns.db.limit == 300)
end)

test("/lbf selftest cut off by a reload: the settings come back at the next login; stop works", function()
  local ns = fresh({ db = { scale = 1.4, urgent = 20 } })
  local before = settingsOf(ns.db)
  SlashCmdList.LASTBREATHFOREVER("selftest")
  M.tick(3, 0)
  assert(ns.db.selftestBackup, "in the middle: the settings are kept aside")
  local saved = LastBreathForeverDB
  ns = fresh({ db = saved })
  assert(chatHas("self-test was cut off"))
  assert(ns.db.selftestBackup == nil and sameSettings(before, settingsOf(ns.db)))
  SlashCmdList.LASTBREATHFOREVER("selftest")
  M.tick(4, 0)
  SlashCmdList.LASTBREATHFOREVER("selftest stop")
  assert(chatHas("self-test stopped"))
  assert(ns.db.selftestBackup == nil and sameSettings(before, settingsOf(ns.db)))
end)

test("/lbf selftest keeps only this addon's errors; other addons' go on to their handler", function()
  local ns = fresh()
  local seen = {}
  seterrorhandler(function(e) seen[#seen + 1] = e end)
  SlashCmdList.LASTBREATHFOREVER("selftest")
  local h = geterrorhandler()
  h("Interface/AddOns/OtherAddon/Main.lua:5: attempt to call a nil value")
  h("Interface/AddOns/LastBreathForever/Core.lua:7: something broke")
  assert(#seen == 1 and seen[1]:find("OtherAddon"), "the other addon's error reached BugSack's handler")
  -- another addon puts in its own handler during the test: it stays after the end
  local mine = function() end
  seterrorhandler(mine)
  SlashCmdList.LASTBREATHFOREVER("selftest stop")
  assert(geterrorhandler() == mine, "another addon's new handler kept")
  local listed = false
  for _, l in ipairs(M.chat) do if l:find("Core.lua:7", 1, true) then listed = true end end
  assert(listed, "this addon's error is listed")
  for _, l in ipairs(M.chat) do assert(not l:find("OtherAddon", 1, true), "listed another addon's error: " .. l) end
end)

test("/lbf selftest covers every setting: a new setting needs its steps (or a reason to skip it)", function()
  local ns = fresh()
  local keys = {}
  for _, k in ipairs(ns.SELFTEST_KEYS) do keys[k] = true end
  for k in pairs(ns.DEFAULTS) do
    assert(keys[k] or ns.SELFTEST_SKIP[k], "setting '" .. k .. "' is not in /lbf selftest: add steps for it")
  end
  for _, k in ipairs(ns.LOOK) do assert(keys[k], "look '" .. k .. "' is not in /lbf selftest") end
  -- what the steps really change: each step on a fresh copy of the settings
  local function copy(t)
    local c = {}
    for k, v in pairs(t) do c[k] = type(v) == "table" and copy(v) or v end
    return c
  end
  local base, changed = copy(ns.db), {}
  for _, st in ipairs(ns.SelfTestSteps()) do
    local d = copy(base)
    st.fn(d)
    for k, v in pairs(d) do if type(v) ~= "table" and base[k] ~= v then changed[k] = true end end
    for _, g in ipairs({ "f", "p" }) do
      for k, v in pairs(d[g]) do if base[g][k] ~= v then changed[g .. "." .. k] = true end end
    end
  end
  for _, k in ipairs(ns.SELFTEST_KEYS) do assert(changed[k], "no step changes '" .. k .. "'") end
  for _, g in ipairs({ "f.", "p." }) do
    for _, k in ipairs(ns.LOOK) do
      -- the nameplates have no execute line
      assert(changed[g .. k] or g .. k == "p.execute", "no step changes " .. g .. k)
    end
  end
end)

test("/lbf selftest walks every setting fully: both sides of a switch, every choice of a list, both ends of a range", function()
  local ns = fresh()
  local langs = { "auto" }
  for _, l in ipairs(ns.LANGUAGES) do langs[#langs + 1] = l.code end
  -- what kind each setting is; a new setting must be named here
  local KIND = {
    scale = { range = { 0.5, 3 } }, limit = { list = ns.LIMITS }, urgent = { list = ns.URGENTS },
    warn = { list = ns.WARNS }, execute = { list = ns.EXECUTES }, plateAt = { list = ns.PLATE_AT },
    plateY = { range = { -ns.PLATE_Y, ns.PLATE_Y } }, plateX = { range = { -ns.PLATE_X, ns.PLATE_X } },
    language = { list = langs },
  }
  for _, k in ipairs({ "icon", "tilde", "units", "target", "showSolo", "showParty", "showRaid", "elite", "focus",
                       "focusSame", "plates", "allPlates", "plateSame" }) do KIND[k] = { list = { true, false } } end
  for k in pairs(ns.DEFAULTS) do
    assert(KIND[k] or ns.SELFTEST_SKIP[k], "setting '" .. k .. "': say in this test whether it is a switch, a list or a range")
  end
  local function copy(x)
    if type(x) ~= "table" then return x end
    local c = {}
    for k, v in pairs(x) do c[k] = copy(v) end
    return c
  end
  -- every value a step leaves each setting at (the start values count too)
  local base, seen = copy(ns.db), {}
  local function note(name, v)
    seen[name] = seen[name] or {}
    seen[name][type(v) .. ":" .. tostring(v)] = true
  end
  for _, st in ipairs(ns.SelfTestSteps()) do
    local d = copy(base)
    st.fn(d)
    for k, v in pairs(d) do if type(v) ~= "table" then note(k, v) end end
    for _, g in ipairs({ "f", "p" }) do for k, v in pairs(d[g]) do note(g .. "." .. k, v) end end
  end
  local function check(name, kind)
    local s = seen[name] or {}
    local want = kind.list or kind.range
    for _, v in ipairs(want) do
      assert(s[type(v) .. ":" .. tostring(v)], "no step sets " .. name .. " to " .. tostring(v))
    end
  end
  for k, kind in pairs(KIND) do
    if not ns.SELFTEST_SKIP[k] then check(k, kind) end
  end
  for _, g in ipairs({ "f", "p" }) do
    for _, k in ipairs(ns.LOOK) do
      if not (g == "p" and k == "execute") then
        local kind = (g == "p" and k == "limit") and { list = ns.PLATE_LIMITS } or KIND[k]
        check(g .. "." .. k, kind)
      end
    end
  end
end)

test("/lbf selftest: a second start changes nothing; unlocking ends it; its steps show the target and walk the execute list", function()
  local ns = fresh({ db = { target = false, scale = 2 } })
  local names = {}
  for _, st in ipairs(ns.SelfTestSteps()) do
    names[st.name] = true
    local d = { target = false, f = {}, p = {} }
    if st.name:find("^target%.") or st.name:find("^target%.execute=%-?%d+$") or st.name:find("^all frames") then
      st.fn(d)
      assert(d.target == true, st.name .. " leaves the target's seconds off")
    end
  end
  for _, v in ipairs(ns.EXECUTES) do assert(names["target.execute=" .. v] and names["focus.execute=" .. v], "no step execute=" .. v) end
  for _, v in ipairs(ns.WARNS) do
    assert(names["target.warn=" .. v] and names["focus.warn=" .. v] and names["plates.warn=" .. v], "no step warn=" .. v)
  end
  SlashCmdList.LASTBREATHFOREVER("selftest")
  M.tick(2, 0)
  SlashCmdList.LASTBREATHFOREVER("selftest")
  assert(M.chat[#M.chat]:find("already running", 1, true), M.chat[#M.chat])
  assert(ns.db.selftestBackup.scale == 2 and ns.db.selftestBackup.target == false, "the player's settings stay kept aside")
  ns.SetLocked(false, true)
  M.tick(1, 0)
  assert(ns.db.selftestBackup == nil and ns.db.scale == 2 and ns.db.target == false, "ended, settings back")
  local said
  for _, l in ipairs(M.chat) do if l:find("frames were unlocked", 1, true) then said = true end end
  assert(said, "says why")
end)

test("show: the game not saying whether you are in a group shows everywhere", function()
  -- no answer at all, or answers kept to itself
  for _, case in ipairs({ "error", "secret" }) do
    local ns = fresh({ db = { showSolo = false, showParty = false, showRaid = false } })
    if case == "error" then
      IsInRaid = function() error("no answer") end
    else
      IsInRaid = function() return M.secret(false) end
      IsInGroup = function() return M.secret(false) end
    end
    ns.CheckGroup() ns.Apply()
    fight(20, 0.02)
    assert(shown(ns), case .. ": unknown group: shown")
  end
end)

test("/lbf selftest: not while the frames are unlocked; stop and start at once keeps one pace", function()
  local ns = fresh()
  ns.SetLocked(false, true)
  SlashCmdList.LASTBREATHFOREVER("selftest")
  assert(ns.db.selftestBackup == nil and M.chat[#M.chat]:find("lock the frames first", 1, true), M.chat[#M.chat])
  ns.SetLocked(true, true)
  SlashCmdList.LASTBREATHFOREVER("selftest")
  M.tick(1, 0)
  SlashCmdList.LASTBREATHFOREVER("selftest stop")
  SlashCmdList.LASTBREATHFOREVER("selftest")
  local t0 = M.now
  for _ = 1, 400 do
    if not ns.db.selftestBackup then break end
    M.tick(1, 0)
  end
  assert(ns.db.selftestBackup == nil, "finished")
  assert(M.now - t0 > #ns.SelfTestSteps() * 0.45, "one chain: " .. (M.now - t0) .. " s")
end)

test("1.1.0, focus and classes: execute line on the focus; paladins by class, mages not", function()
  local ns = fresh({ db = { focus = true, execute = 20 } })
  local f = mob("f")
  M.focus = f
  M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 20 do f.hp = f.hp - 0.02 M.hit(f) M.tick(1, 0) end
  local line
  for _, c in ipairs(ns.views[2].cells) do
    if c.textE and M.visible(c.textE) then line = M.reveal(c.textE:GetText()) end
  end
  assert(line and line:match("^to 20%%: ~%d+ s$"), "focus execute line: " .. tostring(line))
  ns = fresh({ setup = function(m) m.playerClass = "PALADIN" end })
  assert(ns.ExecutePercent(-1) == 20, "paladin")
  ns = fresh({ setup = function(m) m.playerClass = "MAGE" end })
  assert(ns.ExecutePercent(-1) == 0, "mage")
end)

test("1.1.0, yellow and execute per frame: old one-for-all values carry over; the focus has its own line", function()
  -- settings of 1.0.x: one yellow and one execute value, frames with their own tables
  local ns = fresh({ db = { warn = 45, execute = 30, f = { scale = 2 }, p = { scale = 0.8 } } })
  assert(ns.db.f.warn == 45 and ns.db.p.warn == 45, "yellow carried over")
  assert(ns.db.f.execute == 30, "execute carried over")
  ns = fresh({ db = { f = { warn = 7, execute = 42 } } })
  assert(ns.db.f.warn == ns.DEFAULTS.warn and ns.db.f.execute == -1, "stray values go back")
  -- the focus on its own settings: its own share, the target's off
  ns = fresh({ db = { focus = true, focusSame = false, execute = 0 } })
  ns.db.f.execute, ns.db.f.limit = 25, 0
  ns.Apply()
  local f = mob("f")
  M.target, M.focus, M.hp = f, f, 1
  M.fire("PLAYER_TARGET_CHANGED") M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 20 do f.hp = f.hp - 0.02 M.hp = f.hp M.hit(f) M.tick(1, 0) end
  local function line(view)
    for _, c in ipairs(view.cells) do
      if c.textE and M.visible(c.textE) then return M.reveal(c.textE:GetText()) end
    end
  end
  assert((line(ns.views[1])) == nil, "target: off, no line")
  assert((line(ns.views[2]) or ""):match("^to 25%%: ~%d+ s$"), "focus: " .. tostring(line(ns.views[2])))
  -- the window: each column steps its own value; the nameplates have yellow but no execute row
  ns.ToggleOptions()
  local w = ns.optionsWindow.widgets
  assert(#w.leftRows == 23 and #w.rightRows == 23 and #w.plateRows == 20, "rows")
  local plus = w.rightRows[19]
  plus.scripts.OnClick(plus)
  assert(ns.db.f.warn == 30 and ns.db.warn == 20 and ns.db.p.warn == 20, "focus yellow alone")
  plus = w.plateRows[19]
  plus.scripts.OnClick(plus)
  assert(ns.db.p.warn == 30 and ns.db.warn == 20, "nameplate yellow alone")
  plus = w.rightRows[22]
  plus.scripts.OnClick(plus)
  assert(ns.db.f.execute == 30 and ns.db.execute == 0, "focus execute alone")
  -- the same setting on the same line in all three columns (the nameplates skip the execute row)
  for i = 1, 20 do
    local a, b, c = w.leftRows[i].point, w.rightRows[i].point, w.plateRows[i].point
    if a and b and c and type(a[5]) == "number" and type(b[5]) == "number" and type(c[5]) == "number"
      and a[2] == ns.optionsWindow then
      assert(a[5] == b[5] and a[5] == c[5], "row " .. i .. " not level: " .. a[5] .. " " .. b[5] .. " " .. c[5])
    end
  end
  assert(w.leftRows[10].point[5] == w.plateRows[10].point[5], "the icon row is level")
  -- only the nameplates follow the target: its execute row is greyed, the yellow one live
  ns.db.target, ns.db.focus, ns.db.plates, ns.db.allPlates, ns.db.plateSame = false, false, true, true, true
  ns.RefreshOptions()
  assert(w.leftRows[19]:IsEnabled() and not w.leftRows[22]:IsEnabled(), "execute greyed, yellow live")
  ns.db.target, ns.db.plateSame = true, false
  ns.RefreshOptions()
  -- the "Show:" label greys with its boxes; every value field has one width
  local gold, grey = w.leftRows[14].label.textColor, w.rightRows[14].label.textColor
  assert(w.leftRows[15]:IsEnabled() and not w.rightRows[15]:IsEnabled(), "target live, focus follows")
  assert(gold and grey and gold[1] ~= grey[1], "the label of a greyed column is grey")
  assert(w.leftRows[1].point[4] == w.leftRows[22 - 1].point[4], "one place for the arrows")
  assert(w.warn.field.w == w.execute.field.w and w.warn.field.w == w.plateY.field.w
    and w.warn.field.w == w.plateAt.field.w, "one width for every value field")
  -- every row ends before its column does (the third: where the rows of the last build ended)
  assert(194 + 22 + 4 + w.warn.field.w + 4 + 22 <= 338, "the rows got longer")
  assert(w.note.w <= 2 * 370 - 2 * 18 - 4, "the note stays beside the nameplate column")
  -- counting off: its box stays live under the greyed column
  w.plates.checked = false w.plates.scripts.OnClick(w.plates)
  assert(w.plates:IsEnabled() and not w.plateRows[19]:IsEnabled(), "the box stays live")
end)

test("1.1.0, yellow per frame: the target yellow, the focus and the nameplate with theirs off stay white", function()
  local ns = fresh({ db = { focus = true, focusSame = false, limit = 0, warn = 30 } })
  ns.db.f.warn, ns.db.f.limit, ns.db.p.warn, ns.db.p.limit = 0, 0, 0, 90
  ns.Apply()
  local a = mob("a")
  M.showPlate(1, a)
  M.target, M.focus, M.hp = a, a, 1
  M.fire("PLAYER_TARGET_CHANGED") M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 35 do a.hp = a.hp - 0.02 M.hp = a.hp M.hit(a) M.tick(1, 0) end -- about 15 s left
  local function yellow(view)
    local seen, any = false, false
    for _, c in ipairs(view.cells) do
      if M.visible(c.textW) then seen = true end
      if M.visible(c.textN) or M.visible(c.textW) or M.visible(c.textU) then any = true end
    end
    return seen, any
  end
  local y1, s1 = yellow(ns.views[1])
  local y2, s2 = yellow(ns.views[2])
  assert(s1 and y1, "target: yellow")
  assert(s2 and not y2, "focus: white")
  local y3, s3 = yellow(ns.plateViews.nameplate1)
  assert(s3 and not y3, "nameplate: white")
end)

test("settings tooltips stand beside the window, on the side with room, level with the control", function()
  local ns = fresh()
  ns.ToggleOptions(true)
  local win = ns.optionsWindow
  local w = win.widgets.warn.plus
  local function at(left, right, ui, winScale)
    UIParent.w, UIParent.effScale = 1920, ui or 1
    win.rect, win.effScale = { left = left, right = right, top = 900 }, winScale or ui or 1
    w.rect, w.effScale = { left = left + 20, right = left + 40, top = 700 }, winScale or ui or 1
    w.scripts.OnEnter(w)
    return GameTooltip.anchor, GameTooltip.point
  end
  local a, p = at(400, 800)
  assert(a == "ANCHOR_NONE" and p[1] == "TOPLEFT" and p[4] == 804 and p[5] == 700, "room on the right: right of the window")
  a, p = at(1000, 1500)
  assert(a == "ANCHOR_NONE" and p[1] == "TOPLEFT" and p[4] == 1504, "420 on the right, more on the left: still right")
  a, p = at(1300, 1800)
  assert(a == "ANCHOR_NONE" and p[1] == "TOPRIGHT" and p[4] == 1296 and p[5] == 700, "little room on the right: left of the window")
  a, p = at(1300, 1650)
  assert(a == "ANCHOR_NONE" and p[1] == "TOPRIGHT" and p[4] == 1296, "270 on the right, more on the left: left")
  a, p = at(250, 1700)
  assert(a == "ANCHOR_NONE" and p[1] == "TOPRIGHT" and p[4] == 246, "250 on the left is room enough")
  a, p = at(100, 1850)
  assert(a == "ANCHOR_RIGHT" and not p, "no room on either side: at the control")
  -- the window drawn at twice the size of the screen's units; a screen scale other than 1
  a, p = at(200, 400, 1, 2)
  assert(p and p[1] == "TOPLEFT" and p[4] == 804 and p[5] == 1400, "scaled window: " .. tostring(p and p[4]))
  a, p = at(400, 800, 0.64)
  assert(p and p[1] == "TOPLEFT" and p[4] == 804 and p[5] == 700, "screen scale 0.64: " .. tostring(p and p[4]))
  -- the game not saying where the window is: at the control
  at(400, 800)
  win.rect = nil
  w.scripts.OnEnter(w)
  assert(GameTooltip.anchor == "ANCHOR_RIGHT" and not GameTooltip.point, "window place unknown: at the control")
  -- a control straight on the screen, not in a window: at the control
  at(400, 800)
  local parent = w.parent
  w.parent = UIParent
  w.scripts.OnEnter(w)
  w.parent = parent
  assert(GameTooltip.anchor == "ANCHOR_RIGHT" and not GameTooltip.point, "no window: at the control")
end)

test("settings: a yellow that is not above the red is greyed and its tip says why", function()
  local ns = fresh({ db = { urgent = 30, warn = 20 } })
  ns.ToggleOptions(true)
  local w = ns.optionsWindow.widgets.warn
  local function tip(f)
    f.scripts.OnEnter(f)
    return GameTooltip.lines[#GameTooltip.lines]
  end
  local function grey() return w.value.textColor[1] < 0.9 end
  assert(w.dead and grey(), "20 under 30: greyed")
  for _, f in ipairs({ w.minus, w.plus, w.tipArea }) do
    assert(tip(f) == ns.L.tipWarnDead, "the tip names the reason")
  end
  ns.db.warn = 30 ns.RefreshOptions()
  assert(w.dead and grey(), "equal: still no yellow")
  w.plus.scripts.OnClick(w.plus)
  assert(ns.db.warn == 45 and not w.dead and not grey(), "45 over 30: live")
  assert(tip(w.plus) == ns.L.tipWarn, "no extra line")
  ns.db.warn = 0 ns.RefreshOptions()
  assert(not w.dead and tip(w.tipArea) == ns.L.tipWarn, "off: nothing to explain")
  ns.db.urgent, ns.db.warn = 0, 15 ns.RefreshOptions()
  assert(not w.dead, "red off: the yellow works")
end)

test("settings: the lines between the columns are held by their left edge", function()
  local ns = fresh({})
  ns.ToggleOptions(true)
  local w = ns.optionsWindow.widgets
  for _, k in ipairs({ "sep", "sep2" }) do
    local pts = w[k].points or { w[k].point }
    for _, p in ipairs(pts) do
      assert(p[1] == "TOPLEFT" or p[1] == "BOTTOMLEFT", k .. ": " .. tostring(p[1]))
    end
  end
end)

test("/lbf selftest: a backup of an older version comes back with every setting the frames need", function()
  local old = { scale = 2, icon = true, tilde = true, limit = 300, urgent = 10, elite = false }
  local ns = fresh({ db = { warn = 45, execute = 30,
    selftestBackup = { warn = 45, execute = 30, f = old, p = { scale = 0.8, icon = false, tilde = false, limit = 30, urgent = 10, elite = false } } } })
  if ns.db.selftestBackup then ns.SelfTestRecover() end
  assert(ns.db.selftestBackup == nil, "restored")
  assert(ns.db.f.warn == 45 and ns.db.p.warn == 45 and ns.db.f.execute == 30, "filled from the target's")
  ns.ToggleOptions()
  assert(ns.optionsWindow:IsShown(), "the window opens")
end)

test("1.1.0, unlocked: the sample shows where the execute line will stand; the buttons make room", function()
  local ns = fresh({ db = { focus = true, focusSame = false, execute = 20 } })
  ns.db.f.execute = 0
  ns.SetLocked(false)
  local t, f = ns.views[1], ns.views[2]
  assert(M.visible(t.sampleE) and M.reveal(t.sampleE:GetText()) == "to 20%: ~8 s", "target sample: " .. tostring(t.sampleE:GetText()))
  assert(not M.visible(f.sampleE), "focus: off, no sample line")
  local low = ns.lockBtn.point[5]
  assert(low < -5, "the buttons stand under the line: " .. low)
  ns.db.execute = 0
  ns.Apply()
  assert(not M.visible(t.sampleE) and ns.lockBtn.point[5] == -5, "off: no line, the buttons back up")
  -- stepping the setting in the window moves the sample at once
  ns.ToggleOptions(true)
  local plus = ns.optionsWindow.widgets.execute.plus
  plus.scripts.OnClick(plus)
  assert(ns.db.execute == 10 and M.visible(t.sampleE) and M.reveal(t.sampleE:GetText()) == "to 10%: ~8 s", "follows the stepper")
  ns.SetLocked(true)
  assert(not M.visible(t.sampleE), "locked: no sample")
  -- the line stands under the seconds: from their left edge beside the icon, centred without it
  local e = t.cells[1].textE
  assert(e.point[1] == "TOPLEFT" and e.point[4] == 34 and t.sampleE.point[4] == 34, "beside the icon: under the seconds")
  ns.db.icon = false
  ns.Apply()
  assert(e.point[1] == "TOP" and e.point[4] == 0 and t.sampleE.point[1] == "TOP", "no icon: centred")
end)

test("the red seconds are bigger and keep the game's font object: letters of every alphabet stay readable", function()
  local ns = fresh()
  local n = 0
  for _, v in ipairs(ns.views) do
    for _, c in ipairs(v.cells) do
      n = n + 1
      assert(c.textU.textScale == 1.25, "bigger")
      for _, k in ipairs({ "textU", "textN", "textW", "textL", "textM" }) do
        assert(not c[k].ownFontFile, k .. " got a font file of its own")
      end
    end
  end
  assert(n > 0)
end)

test("1.1.0, show boxes of the focus and the nameplates are their own", function()
  local ns = fresh({ db = { focus = true, focusSame = false, limit = 0 } })
  ns.db.f.showSolo, ns.db.f.limit = false, 0
  ns.db.p.showParty = false
  ns.Apply()
  local a = mob("a")
  M.showPlate(1, a)
  M.target, M.focus, M.hp = a, a, 1
  M.fire("PLAYER_TARGET_CHANGED") M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 20 do a.hp = a.hp - 0.02 M.hp = a.hp M.hit(a) M.tick(1, 0) end
  assert(shown(ns) and plateText(ns, "nameplate1"), "alone: target and nameplate")
  assert(not M.visible(ns.views[2].hud), "alone: no focus")
  M.group = 4 M.fire("GROUP_ROSTER_UPDATE")
  for _ = 1, 3 do a.hp = a.hp - 0.02 M.hp = a.hp M.hit(a) M.tick(1, 0) end
  assert(M.visible(ns.views[2].hud), "party: focus")
  assert(not plateText(ns, "nameplate1"), "party: no nameplate seconds")
  assert(shown(ns), "party: target")
end)

test("1.1.0, settings window: the new controls write their settings; the target column stays live for a focus that follows it", function()
  local ns = fresh({ db = { focus = true } })
  ns.ToggleOptions()
  local w = ns.optionsWindow.widgets
  local function click(cb, v) cb:SetChecked(v) cb.scripts.OnClick(cb) end
  local rows = w.leftRows
  click(rows[12], false) assert(ns.db.units == false, "units box")
  click(rows[15], false) assert(ns.db.showSolo == false, "solo box")
  click(rows[16], false) assert(ns.db.showParty == false, "party box")
  click(rows[17], false) assert(ns.db.showRaid == false, "raid box")
  w.execute.plus.scripts.OnClick(w.execute.plus)
  assert(ns.db.execute == 0, "execute: by class -> off")
  for _ = 1, 10 do w.execute.plus.scripts.OnClick(w.execute.plus) end
  assert(ns.db.execute == 35 and not w.execute.plus:IsEnabled(), "execute: up to 35 %")
  -- the same boxes of the focus and of the nameplates write their own settings
  click(w.sameAs, false)
  click(w.rightRows[12], false) click(w.rightRows[15], false)
  assert(ns.db.f.units == false and ns.db.f.showSolo == false, "focus boxes")
  click(w.plateRows[12], true) click(w.plateRows[17], false)
  assert(ns.db.p.units == true and ns.db.p.showRaid == false, "nameplate boxes")
  ns.db.units, ns.db.showSolo, ns.db.showRaid = true, true, true
  click(w.rightRows[12], true) click(w.plateRows[17], true)
  assert(ns.db.f.units == true and ns.db.p.showRaid == true and ns.db.units == true, "each its own table")
  click(w.sameAs, true)
  click(w.showTarget, false)
  assert(ns.db.target == false and not M.visible(ns.hud), "target's seconds off")
  assert(rows[12]:IsEnabled(), "the focus follows the target: its column stays live")
  click(w.sameAs, false)
  assert(not rows[12]:IsEnabled(), "nothing follows: greyed")
  click(w.plates, false)
  assert(ns.db.plates == false and not w.allPlates:IsEnabled(), "counting off: the nameplate column greys")
  assert(M.visible(w.platesOff) and w.platesOff:GetText() == ns.L.warnNoCount, "the column says what switched it off")
end)

test("1.1.0, unlock: the window's button closes the window; the buttons to lock show also with the target's seconds off", function()
  local ns = fresh({ db = { target = false } })
  ns.ToggleOptions()
  local win, lock = ns.optionsWindow, ns.optionsWindow.widgets.lock
  assert(lock.tipTitle == ns.L.optUnlock)
  lock.scripts.OnClick(lock)
  assert(not ns.db.locked and not win:IsShown(), "unlocked, window out of the way")
  assert(M.visible(ns.hud) and M.visible(ns.lockBtn), "the target's place and the Lock button show")
  assert(lock.tipTitle == ns.L.optLock, "the tooltip follows the label")
  ns.SetLocked(true, true)
  assert(not M.visible(ns.hud), "locked: the target's seconds are off again")
end)

test("1.1.0, /lbf: a word that is no command lists the commands; old keys are dropped", function()
  local ns = fresh({ db = { probeLog = { "x" }, probeBar = { statusBarOk = 1 } } })
  assert(ns.db.probeLog == nil and ns.db.probeBar == nil)
  local n = #M.chat
  SlashCmdList.LASTBREATHFOREVER("unlok")
  assert(#M.chat > n and not ns.optionsWindow, "help, no window")
  assert(ns.db.locked)
  SlashCmdList.LASTBREATHFOREVER("selftest   stop")
  assert(M.chat[#M.chat]:find("not running", 1, true), M.chat[#M.chat])
  SlashCmdList.LASTBREATHFOREVER("")
  assert(ns.optionsWindow and ns.optionsWindow:IsShown(), "/lbf alone opens the settings")
end)

test("a pause in the hits is no part of the time: the seconds stand still in it and are right after it", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = 5 end })
  M.fire("ENCOUNTER_START", 600)
  fight(10, 0.04)                                  -- 60 % after 10 s
  local before = seconds(ns)
  assert(before, "seconds while it is hit")
  M.tick(6, 0)                                     -- out of reach: no hit for 6 s
  local s = seconds(ns)
  -- of a long gap 4 s count, no more: 10 s + a gap + 4 s, less the 3 s of the pull, at 60 %
  near(s, (10 + 1 + 4 - 3) * 0.6 / 0.4, 2, "4 s of the gap count")
  M.tick(2, 0)
  near(seconds(ns), s, 1, "no climbing after that")
  M.tick(22, 0)                                    -- half a minute in all
  for _ = 1, 5 do M.hp = M.hp - 0.04 M.hit() M.tick(1, 0) end   -- 40 %: 10 s left
  near(seconds(ns), 10, 3, "after the pause (with the pause in the time it would be ~27)")
end)

test("a pause: an enemy tagged at the pull and killed later is counted from when the hits came back", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = 5 end })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  M.hp = M.hp - 0.01 M.hit() M.tick(0.4, 0)
  M.hp = M.hp - 0.01 M.hit() M.tick(15, 0)         -- two stray hits, then 15 s on other enemies
  for _ = 1, 8 do M.hp = M.hp - 0.06 M.hit() M.tick(1, 0) end   -- 50 % left at 6 % per second: 8 s
  local sec = seconds(ns)
  assert(sec and sec <= 12, "not the 20 s and more of a count that keeps the pause: " .. tostring(sec))
end)

test("open world: a target looked at before the pull and met again hurt is not taken for full", function()
  local ns = fresh({ db = { limit = 0 } })
  local a, b = mob("A"), mob("B")
  M.target, M.hp = a, 1
  M.fire("PLAYER_TARGET_CHANGED")                  -- looked at while it idles
  M.target, M.hp = b, 1
  M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  a.fighting = true                                -- others brought it to 91 % meanwhile
  M.target, M.hp = a, 0.91
  M.fire("PLAYER_TARGET_CHANGED")
  for _ = 1, 8 do M.hp = M.hp - 0.02 M.hit() M.tick(1, 0) end   -- 75 % at 2 % per second: 37 s
  near(seconds(ns), 37, 8, "counted from 91 %, not from 100 % (that would read ~23)")
end)

test("open world: a target met again after half a minute without a hit is counted anew", function()
  local ns = fresh({ db = { limit = 0 } })
  fight(6, 0.05)
  local hp1 = M.hp
  M.target.guid, M.hp = "mob-2", 1
  M.fire("PLAYER_TARGET_CHANGED")
  M.tick(31, 0)                                    -- it may have reset meanwhile
  M.target.guid, M.hp = "mob-1", hp1
  M.fire("PLAYER_TARGET_CHANGED")
  M.hp = M.hp - 0.05 M.hit() M.tick(0.4, 0)
  assert(not shown(ns), "no number from the old count")
end)

test("an enemy that can be attacked only later is followed from then on", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = 5 end })
  local b = mob("B")
  b.hostile = false                                -- talking: not attackable yet
  M.showPlate(1, b)
  M.target, M.hp = b, 1
  M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  M.tick(1, 0)
  assert(not ns.plateTracks.nameplate1, "not followed while it cannot be attacked")
  b.hostile = true
  M.tick(1.4, 0)
  assert(ns.plateTracks.nameplate1, "its nameplate is followed once it can be attacked")
  for _ = 1, 10 do b.hp = b.hp - 0.04 M.hp = b.hp M.hit(b) M.tick(1, 0) end
  assert(shown(ns), "and the target's seconds show, without targeting it again")
end)

test("the same enemy made the focus again keeps its count", function()
  local ns = fresh({ db = { focus = true } })
  local f = boss()
  M.focus = f
  M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 10 do f.hp = f.hp - 0.04 M.hit(f) M.tick(1, 0) end
  local s = focusSeconds(ns)
  assert(s, "focus seconds")
  M.fire("PLAYER_FOCUS_CHANGED")                   -- the focus key pressed again on the same enemy
  M.tick(0.4, 0)
  assert(focusSeconds(ns), "the count is kept")
end)

test("open world: a target that reset is still found again by its id", function()
  local ns = fresh()
  fight(6, 0.05)
  M.target.evaded = true
  M.tick(4, 0)
  local slot
  for _, t in ipairs(ns.targetSlots) do if t.guid == "mob-1" then slot = t end end
  assert(slot and not slot.hit, "counted anew, in the same place")
end)

test("a fight that starts while a frame is dragged ends the drag and keeps the place", function()
  local ns = fresh()
  SlashCmdList.LASTBREATHFOREVER("unlock")
  ns.hud.scripts.OnDragStart(ns.hud)
  M.center = { 300, 200 }
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  assert(ns.db.locked == true and ns.views[1].moving == nil, "locked, the drag is over")
  assert(ns.db.point and ns.db.point[1] == 300 and ns.db.point[2] == 200, "the place is kept")
end)

test("the game refuses the first question about an enemy: the next hit asks again", function()
  local n = 0
  local ns = fresh({ db = { limit = 0 }, setup = function()
    local real = UnitHealthPercent
    UnitHealthPercent = function(...) n = n + 1 if n == 1 then error("refused") end return real(...) end
  end })
  fight(10, 0.04)
  assert(n > 1 and shown(ns), "seconds although the first answer was refused")
end)

test("a frame switched off loses its seconds at once", function()
  local ns = fresh()
  fight(8, 0.05)
  assert(shown(ns))
  ns.db.target = false
  ns.Apply()
  assert(ns.views[1].track == nil and not shown(ns), "nothing left of the round being worked out")
end)

test("a pause right after the first hit: no false ~1 s when the next hits come together", function()
  local ns = fresh({ db = { limit = 0 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  M.hp = 0.80 M.hit() M.tick(5, 0)
  M.hp = 0.74 M.hit() M.hp = 0.68 M.hit()
  for _ = 1, 10 do
    M.tick(0.2, 0)
    local sec = seconds(ns)
    assert(not sec or sec >= 8, "a mob at 68 % a few seconds from death: " .. tostring(sec))
  end
end)

test("solo: a hit counts once its damage shows in the health, the seconds do not jump up at the hit", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.lag = 0.3 end })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 8 do M.hp = M.hp - 0.04 M.hit() M.tick(2, 0) end
  local before = seconds(ns)
  M.hp = M.hp - 0.04 M.hit()
  M.tick(0.2, 0)                                   -- the hit is known, its damage not yet
  local at = seconds(ns)
  assert(before and at and at <= before, "no jump up at the hit: " .. tostring(before) .. " -> " .. tostring(at))
end)

-- a fight in frames of 1/60 s with the real update cycle: a hit every 2 s (uneven: gaps from
-- 0.5 s to 3.3 s in no order), 4 % each; the seconds on screen in every frame from the 6th hit
-- on (uneven: the 3rd), by hit.
-- focus: the enemy is the focus, the target another enemy nobody hits
local UNEVEN = { 1.0, 3.0, 0.5, 2.5, 1.5, 1.0, 3.3, 0.7, 2.0, 1.2, 2.7, 0.8 }
local function framesOf(lag, healthEvent, group, uneven, focus)
  local ns = fresh({ db = { limit = 0, focus = focus or nil }, cycle = true, setup = function(m)
    m.lag, m.noHealthEvent, m.group, m.step = lag, not healthEvent, group or 0, 1 / 60
  end })
  local e = M.target
  if focus then
    e = mob("f")
    M.focus = e M.fire("PLAYER_FOCUS_CHANGED")
  end
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  local byHit = {}
  for i = 1, 12 do
    if e == M.target then M.hp = M.hp - 0.04 else e.hp = e.hp - 0.04 end
    M.hit(e)
    local list = {}
    for f = 1, uneven and math.floor(UNEVEN[i] * 60 + 0.5) or 120 do
      M.tick(1 / 60, 0)
      list[f] = focus and focusSeconds(ns) or seconds(ns)
    end
    if i >= (uneven and 3 or 6) then byHit[#byHit + 1] = list end
  end
  return byHit
end
-- the biggest step up and down between two frames
local function steps(byHit)
  local up, down, prev = 0, 0, nil
  for _, list in ipairs(byHit) do
    for f = 1, #list do
      local s = list[f]
      assert(s, "a number in every frame")
      if prev then up, down = math.max(up, s - prev), math.max(down, prev - s) end
      prev = s
    end
  end
  return up, down
end

test("solo: the health shows in the frame of the hit or up to 0.35 s later: the seconds go only down, step by step", function()
  for _, lag in ipairs({ 0, 0.1, 0.3, 0.35 }) do
    local up, down = steps(framesOf(lag, true))
    assert(up == 0, "health after " .. lag .. " s: no step up, got +" .. up)
    assert(down <= 1, "health after " .. lag .. " s: no dip, got -" .. down)
  end
  -- the focus, another enemy than the target
  local up, down = steps(framesOf(0.3, true, 0, false, true))
  assert(up == 0 and down <= 1, "the focus: +" .. up .. " / -" .. down)
end)

test("solo: the game's word on the health changes nothing (in the game it comes with the hit, the health later)", function()
  for _, lag in ipairs({ 0, 0.3 }) do
    local with, without = framesOf(lag, true), framesOf(lag, false)
    for h = 1, #with do
      for f = 1, 120 do
        assert(without[h][f] == with[h][f], string.format("health after %s s, hit %d, %.2f s after it: %s, with the word %s",
          lag, h + 5, f / 60, tostring(without[h][f]), tostring(with[h][f])))
      end
    end
  end
end)

test("solo: health later than 0.4 s after the hit: the seconds rise for about one update (0.5 s at most), 1.1 s after the hit they are right", function()
  -- known cost, accepted: the number waits for the health 0.4 s at most
  local with = framesOf(0.6, true)
  local ref = framesOf(0.1, true)
  for h = 1, #with do
    local high = 0
    for f = 1, 120 do
      if with[h][f] > ref[h][f] + 1 then high = high + 1 end
      if f >= 66 then assert(math.abs(with[h][f] - ref[h][f]) <= 1, "1.1 s after hit " .. (h + 5) .. ": right again") end
    end
    assert(high <= 30, "hit " .. (h + 5) .. ": too high for " .. high .. " frames")
  end
end)

-- wand shots: the health moves and the game says so `lead` s before the hit's event (in the game
-- 0.02-0.37 s, median 0.26); the health read follows the word after `lag`; a hit every 2 s, 4 %
-- each; every second shot a spell instead (its word comes with the hit) when `mixed`; the seconds
-- in every frame from the 6th shot on, the frames between the word and the hit included.
-- plateFirst: the enemy's nameplate counted its first 3 shots before it became the target, so
-- the target frame shows the nameplate's count
local function wandFrames(lead, lag, mixed, plateFirst)
  local ns = fresh({ db = { limit = 0 }, cycle = true, setup = function(m) m.lag, m.step = lag, 1 / 60 end })
  local e = M.target
  if plateFirst then e = mob("a") M.showPlate(1, e) end
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  local byHit = {}
  for i = 1, 12 do
    local list = {}
    if plateFirst and i == 4 then M.target, M.hp = e, e.hp M.fire("PLAYER_TARGET_CHANGED") end
    if e == M.target then M.hp = M.hp - 0.04 e.hp = M.hp else e.hp = e.hp - 0.04 end
    local n = 0
    if mixed and i % 2 == 0 then
      M.hit(e)
    else
      if e.wasHit and e.seenHp then e.lagHp, e.lagUntil = e.seenHp, M.now + M.lag end
      e.seenHp, e.wasHit = e.hp, true
      M.healthWord(e)
      n = math.floor(lead * 60 + 0.5)
      for f = 1, n do M.tick(1 / 60, 0) list[f] = seconds(ns) end
      M.combatWord(e)
    end
    -- the shot's moment drifts against the 0.4 s cycle
    for f = n + 1, 120 + (i % 5) do M.tick(1 / 60, 0) list[f] = seconds(ns) end
    if i >= 6 then byHit[#byHit + 1] = list end
  end
  return byHit
end

test("solo, wand: the health moves before the hit's event: no dip, no jump up", function()
  for _, lead in ipairs({ 0.05, 0.15, 0.26, 0.37 }) do
    for _, lag in ipairs({ 0, 0.2 }) do
      local up, down = steps(wandFrames(lead, lag))
      assert(up == 0 and down <= 1, string.format("health %.2f s before the hit, read %.1f s after: +%d / -%d", lead, lag, up, down))
    end
  end
  -- the target frame shows the count its nameplate began
  local up, down = steps(wandFrames(0.26, 0.2, false, true))
  assert(up == 0 and down <= 1, "the nameplate's count in the target frame: +" .. up .. " / -" .. down)
  -- wand and spells by turns: never up, so no dip that comes back (a spell after a wand shot
  -- may step down by a few seconds: the wand's hit is counted later than its health)
  local up, down = steps(wandFrames(0.35, 0.2, true))
  assert(up == 0 and down <= 3, "wand and spells by turns: +" .. up .. " / -" .. down)
end)

test("solo, wand: health more than 0.4 s before the hit (not seen in the game, 0.37 s at most): a dip of 1 s at most", function()
  -- known cost, accepted: the hold after the word on the health ends after 0.4 s
  local ref = wandFrames(0.05, 0)
  for _, lead in ipairs({ 0.42, 0.45 }) do
    local with = wandFrames(lead, 0)
    for h = 1, #with do
      local low = 0
      for f = 1, 120 do if with[h][f] < ref[h][f] - 1 then low = low + 1 end end
      assert(low <= 60, string.format("health %.2f s before shot %d: too low for %d frames", lead, h + 5, low))
    end
  end
end)

-- the log lines of one fight: does any update keep the number (log code "k")?
local function kept(group)
  local ns = fresh({ db = { limit = 0 }, cycle = true, setup = function(m) m.lag, m.group, m.step = 0.3, group, 1 / 60 end })
  SlashCmdList.LASTBREATHFOREVER("log on")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 12 do
    M.hp = M.hp - 0.04 M.hit()
    for _ = 1, 120 do M.tick(1 / 60, 0) end
  end
  local n = 0
  for _, l in ipairs(ns.db.logLines) do if l:find("^[%d.]+ k ") then n = n + 1 end end
  return n
end

test("solo the number waits for the health after a hit (written in the log); in a group it never waits", function()
  assert(kept(0) > 0, "solo: updates right after a hit keep the number")
  assert(kept(5) == 0, "a group: no update keeps it")
end)

test("solo, hits quicker than the health follows: the number does not stand still (at most 2 s on one value)", function()
  local ns = fresh({ db = { limit = 0 }, cycle = true, setup = function(m) m.lag, m.step = 0.3, 1 / 60 end })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  local last, since, most = nil, 0, 0
  for i = 1, 160 do                                 -- a hit every 0.25 s, 0.5 % each
    M.hp = M.hp - 0.005 M.hit()
    for _ = 1, 15 do
      M.tick(1 / 60, 0)
      local s = seconds(ns)
      if i > 40 and s then
        if s ~= last then since = 0 else since = since + 1 / 60 end
        most = math.max(most, since)
      end
      last = s
    end
  end
  assert(last, "a number at the end")
  -- (without waiting for the health it stands up to 1.3 s here: whole seconds)
  assert(most <= 2, string.format("the number stood for %.2f s", most))
end)

test("solo, quick hits, work spread over frames: target and focus are worked out again at least every 0.95 s", function()
  local ns = fresh({ db = { limit = 0, focus = true, plates = true, allPlates = true, plateSame = true }, cycle = true,
    setup = function(m) m.lag, m.step = 0.3, 1 / 60 end })
  SlashCmdList.LASTBREATHFOREVER("log on")
  local ms = 0
  debugprofilestop = function() return ms end
  local real = UnitHealthPercent
  UnitHealthPercent = function(...) ms = ms + 0.12 return real(...) end  -- each answer costs time
  local a, f = mob("a"), mob("f")
  M.target, M.hp = a, 1 M.fire("PLAYER_TARGET_CHANGED")
  M.focus = f M.fire("PLAYER_FOCUS_CHANGED")
  M.showPlate(1, a) M.showPlate(2, f)
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 200 do
    a.hp = a.hp - 0.001 M.hp = a.hp M.hit(a)
    f.hp = f.hp - 0.001 M.hit(f)
    for _ = 1, 15 do M.tick(1 / 60, 0) end                    -- a hit on each every 0.25 s
  end
  UnitHealthPercent, debugprofilestop = real, nil
  local last, most, n = {}, {}, 0
  for _, l in ipairs(ns.db.logLines) do
    local t, id = l:match("^([%d.]+) c (%d+) ")
    if t then
      t, n = tonumber(t), n + 1
      if last[id] then most[id] = math.max(most[id] or 0, t - last[id]) end
      last[id] = t
    end
  end
  assert(n > 20, "worked-out updates in the log")
  for id, gap in pairs(most) do
    assert(gap <= 0.95, string.format("count %s: %.2f s between two worked-out updates", id, gap))
  end
end)

test("solo: right after a hit a new nameplate of the target and a forced update show at once", function()
  local ns = fresh({ db = { limit = 0, plateSame = true }, cycle = true, setup = function(m) m.lag, m.step = 0.3, 1 / 60 end })
  local a = mob("a")
  M.target, M.hp = a, 1
  M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 8 do a.hp = a.hp - 0.04 M.hp = a.hp M.hit(a) for _ = 1, 120 do M.tick(1 / 60, 0) end end
  -- its nameplate comes into view just after a hit: a number above it with the next update
  a.hp = a.hp - 0.04 M.hp = a.hp M.hit(a)
  M.tick(1 / 60, 0)
  M.showPlate(1, a)
  for _ = 1, 10 do M.tick(1 / 60, 0) end
  assert(plateText(ns, "nameplate1"), "the nameplate shows the seconds at once, not after the wait")
  for _ = 1, 120 do M.tick(1 / 60, 0) end
  -- a forced update (as /lbf selftest does after a setting) is never kept
  local before = M.reveal(anyText(cell(ns)):GetText())
  assert(before:find("~", 1, true), "with the tilde: " .. before)
  a.hp = a.hp - 0.04 M.hp = a.hp M.hit(a)
  M.tick(1 / 60, 0)
  ns.db.tilde = false
  ns.ForceCycle()
  for _ = 1, 20 do M.tick(1 / 60, 0) end
  local after = M.reveal(anyText(cell(ns)):GetText())
  assert(not after:find("~", 1, true), "the forced update writes the new look at once: " .. after)
end)

test("in a group the game's word on the health changes nothing", function()
  for _, lag in ipairs({ 0.1, 0.3 }) do
    local with, without = framesOf(lag, true, 5, true), framesOf(lag, false, 5, true)
    for h = 1, #with do
      for f = 1, #with[h] do
        assert(with[h][f] == without[h][f], "a party, health after " .. lag .. " s, hit " .. (h + 2) .. ", frame " .. f)
      end
    end
  end
end)

test("a boss fight left through a loading screen is over; a reload during one keeps it", function()
  -- a raid, trash pulled after the loading screen: counted as trash unless the game says
  -- the boss fight goes on
  local function after(loading, still)
    local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group, m.instance, m.raid = 20, "raid", true end })
    if loading then
      M.fire("ENCOUNTER_START", 600)
      M.encounter = still
      M.fire("PLAYER_ENTERING_WORLD")
    end
    fight(20, 0.01)
    return seconds(ns)
  end
  local trash = after(false)
  local boss = (function()
    local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group, m.instance, m.raid = 20, "raid", true end })
    M.fire("ENCOUNTER_START", 600)
    fight(20, 0.01)
    return seconds(ns)
  end)()
  assert(trash and boss and boss > trash + 5, "the two rules differ: " .. tostring(trash) .. " / " .. tostring(boss))
  near(after(true, false), trash, 1, "loading screen, no boss fight any more")
  near(after(true, true), boss, 1, "reload in a boss fight")
end)

test("ERRORS: an error while the seconds are worked out hides them, warns once, is counted for /lbf check, and they come back", function()
  local ns = fresh({ db = { limit = 0 } })
  fight(12, 0.02)
  assert(shown(ns), "a number before")
  M.chat = {}
  M.breakCurves = true
  M.tick(1, 0)
  assert(not shown(ns), "no number while the game breaks it")
  assert(ns.errs.n > 0, "the error is counted")
  M.tick(2, 0)
  local warned = 0
  for _, line in ipairs(M.chat) do if line:find(ns.L.warnBroken, 1, true) then warned = warned + 1 end end
  assert(warned == 1, "one warning in the chat, got " .. warned)
  M.breakCurves = false
  M.hp = M.hp - 0.02 M.hit() M.tick(1, 0)
  assert(shown(ns), "the number is back once the game answers again")
  M.combat = false M.fire("PLAYER_REGEN_ENABLED")
  SlashCmdList.LASTBREATHFOREVER("check")
  local found
  for _, line in ipairs(M.chat) do if line:find("err%[n=%d+ at=[%w_]+%.lua:%d+%]") then found = true end end
  assert(found, "/lbf check names the place of the error: " .. table.concat(M.chat, " | "))
end)

test("a boss in a group: the first seconds of the pull count less, and the number shows after 10 s of the fight", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = 5 end })
  M.fire("ENCOUNTER_START", 600)
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 8 do M.hp = M.hp - 0.01 M.hit() M.tick(1, 0) end
  assert(not shown(ns), "8 % lost after 9 s: wait")
  for _ = 1, 2 do M.hp = M.hp - 0.01 M.hit() M.tick(1, 0) end
  assert(shown(ns), "after 10 s of the fight (not 10 s of the shortened time)")
  -- 11 s of fight; (11 - 3) * 0.90 / 0.10 = 72 (an even rate from the first hit: 99)
  near(seconds(ns), 72, 4, "boss, the pull counted less")
end)

test("a target that can be attacked only later is counted without targeting it again", function()
  local ns = fresh({ db = { limit = 0, plates = false } })
  local b = mob("B")
  b.hostile = false
  M.target, M.hp = b, 1
  M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  b.hostile = true
  M.tick(0.4, 0)
  for _ = 1, 10 do M.hp = M.hp - 0.04 M.hit(b) M.tick(1, 0) end
  assert(shown(ns), "the target's seconds")
end)

test("solo: the seconds above a nameplate that is neither target nor focus do not dip at each hit", function()
  local ns = fresh({ db = { limit = 0 } })
  ns.db.p.limit = 90
  ns.Apply()
  local a, b = mob("A"), mob("B")
  M.showPlate(1, a) M.showPlate(2, b)
  M.target, M.hp = b, 1
  M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  local last, n = nil, 0
  for i = 1, 14 do
    a.hp = a.hp - 0.03 M.hit(a)
    for _ = 1, 8 do
      M.tick(0.2, 0)
      local s = tonumber((plateText(ns, "nameplate1") or ""):match("(%d+)"))
      if s and last and i > 8 then
        n = n + 1
        assert(math.abs(s - last) < 2, "a jump at a hit: " .. last .. " -> " .. s)
      end
      last = s or last
    end
  end
  assert(n > 10, "seconds above the nameplate were read: " .. n)
end)

test("a wait after the very first hit: 4 s of it count, the time never comes down to nothing", function()
  local ns = fresh({ db = { limit = 0 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  M.hp = 0.95 M.hit() M.tick(6, 0)
  M.hp = 0.90 M.hit()
  near(ns.views[1].track.paused, 2, 0.01, "taken out of a wait of 6 s")
end)

-- steady damage: `rate` per second for `n` seconds; the seconds left at that rate
local function steady(n, rate)
  for _ = 1, n do M.hp = M.hp - rate M.hit() M.tick(1, 0) end
  return M.hp / rate
end

test("in a party outside a dungeon the even damage of one or two players is not counted down", function()
  for _, size in ipairs({ 2, 5 }) do
    local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = size end })
    M.combat = true M.fire("PLAYER_REGEN_DISABLED")
    local left = steady(25, 0.02)
    local sec = seconds(ns)
    -- two count as solo (exact), more by the milder group rule
    local tol = size == 2 and 0.1 or 0.25
    assert(sec and math.abs(sec - left) <= tol * left, "party of " .. size .. ", open world: " .. tostring(sec) .. " for " .. left)
  end
  -- two in a dungeon count as solo too
  local duo = fresh({ db = { limit = 0 }, setup = function(m) m.group = 2 m.instance = "party" end })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  local l2 = steady(25, 0.02)
  near(seconds(duo), l2, 0.1 * l2, "two in a dungeon")
  -- a raid is a dungeon as well
  local raid = fresh({ db = { limit = 0 }, setup = function(m) m.group = 20 m.raid = true m.instance = "raid" end })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  steady(25, 0.02)
  near(seconds(raid), 0.6 * 26 * 0.5 / 0.5, 2, "raid trash")
  -- in the dungeon the trash rule holds
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = 5 m.instance = "party" end })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  local left = steady(25, 0.02)
  near(seconds(ns), 26 * (2 ^ (2 / 3) - 1), 2, "dungeon trash")
end)

test("open world: a target left while the group goes on hitting it reads right when it is met again", function()
  for _, size in ipairs({ 5 }) do
    local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = size end })
    M.combat = true M.fire("PLAYER_REGEN_DISABLED")
    steady(10, 0.01)                               -- 90 %
    local hp1 = M.hp
    for _ = 1, 3 do                                -- three times away for 6 s; it loses 1 % per second
      M.target.guid, M.hp = "other", 1
      M.fire("PLAYER_TARGET_CHANGED") M.tick(6, 0)
      hp1 = hp1 - 0.06
      M.target.guid, M.hp = "boss", hp1
      M.fire("PLAYER_TARGET_CHANGED")
      M.hp = M.hp + 0.01
      hp1 = steady(4, 0.01) * 0.01
    end
    local left, sec = hp1 / 0.01, seconds(ns)
    assert(sec and math.abs(sec - left) <= 0.25 * left, "group " .. size .. ": " .. tostring(sec) .. " for " .. left)
  end
end)

test("open world: the target met again uses its nameplate's count when that one saw the hits", function()
  local ns = fresh({ db = { limit = 0 } })
  local a, b = mob("a"), mob("b")
  M.showPlate(1, a) M.showPlate(2, b)
  M.target, M.hp = a, 1
  M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 10 do a.hp = a.hp - 0.01 M.hp = a.hp M.hit(a) M.tick(1, 0) end
  M.target, M.hp = b, 1
  M.fire("PLAYER_TARGET_CHANGED")
  for _ = 1, 12 do a.hp = a.hp - 0.01 M.hit(a) M.tick(1, 0) end   -- a pet goes on: 78 %
  M.target, M.hp = a, a.hp
  M.fire("PLAYER_TARGET_CHANGED")
  M.tick(0.4, 0)
  near(seconds(ns), 78, 78 * 0.15, "at once, from the nameplate's count")
  for _ = 1, 4 do a.hp = a.hp - 0.01 M.hp = a.hp M.hit(a) M.tick(1, 0) end
  near(seconds(ns), 74, 74 * 0.15, "and after more hits")
end)

test("a quick burst and then no hit: no small red number on a healthy enemy, no error", function()
  for _, size in ipairs({ 0, 5 }) do
    local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = size end })
    M.combat = true M.fire("PLAYER_REGEN_DISABLED")
    local chat = #M.chat
    for _ = 1, 3 do M.hp = M.hp - 0.03 M.hit() M.tick(0.2, 0) end   -- 91 % in 0.4 s
    for _ = 1, 40 do
      M.tick(0.2, 0)
      local sec = seconds(ns)
      -- (9 % in 2 s is all that is known at first: 12 s in a group; never the red of the last 10 s)
      assert(not sec or sec >= 11, "group " .. size .. ", 91 % and no one hits: " .. tostring(sec))
      assert(not red(ns), "red")
    end
    local left = steady(12, 0.015)                 -- 73 % at 1.5 % per second: 49 s
    local sec = seconds(ns)
    assert(sec and sec >= 0.6 * left, "after the wait: " .. tostring(sec) .. " for " .. left)
    assert(#M.chat == chat, "nothing in the chat")
  end
  -- three hits in the same moment
  local ns = fresh({ db = { limit = 0 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  local chat = #M.chat
  for _ = 1, 3 do M.hp = M.hp - 0.03 M.hit() end
  M.tick(9, 0)
  M.hp = M.hp - 0.03 M.hit() M.tick(6, 0)
  assert(#M.chat == chat, "hits in one moment: " .. tostring(M.chat[#M.chat]))
end)

test("slow hits after a quick opener are no pauses: the time goes on", function()
  local ns = fresh({ db = { limit = 0 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 4 do M.hp = M.hp - 0.01 M.hit() M.tick(0.2, 0) end
  for _ = 1, 10 do
    M.tick(4.2, 0) M.hp = M.hp - 0.044 M.hit() M.tick(0.2, 0)   -- 1 % per second
    local sec, left = seconds(ns), M.hp / 0.01
    assert(not sec or sec >= 0.6 * left, "after " .. _ .. " slow hits: " .. tostring(sec) .. " for " .. left)
  end
  assert(seconds(ns), "a number at the end")
end)

test("solo: no jump at a hit when the target's count began on its nameplate", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.lag = 0.3 end })
  local a = mob("a")
  M.showPlate(1, a)
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  a.hp = a.hp - 0.02 M.hit(a) M.tick(1, 0)         -- hit before it is the target
  M.target, M.hp = a, a.hp
  M.fire("PLAYER_TARGET_CHANGED")
  local lo, hi
  for i = 1, 10 do
    a.hp = a.hp - 0.04 M.hp = a.hp M.hit(a)
    for _ = 1, 10 do
      M.tick(0.2, 0)
      local sec = seconds(ns)
      if i == 10 and sec then lo, hi = math.min(lo or sec, sec), math.max(hi or sec, sec) end
    end
  end
  assert(lo and hi - lo <= 3, "within one gap the seconds only count down: " .. tostring(lo) .. " to " .. tostring(hi))
end)

test("open world: a target left that no one hit meanwhile: the time away is a pause", function()
  -- alone without nameplates, alone with its nameplate in view, in a group with its nameplate
  for _, case in ipairs({ { 0, false }, { 0, true }, { 5, true } }) do
    local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = case[1] end })
    local a, b = mob("a"), mob("b")
    if case[2] then M.showPlate(1, a) M.showPlate(2, b) end
    M.target, M.hp = a, 1
    M.fire("PLAYER_TARGET_CHANGED")
    M.combat = true M.fire("PLAYER_REGEN_DISABLED")
    for _ = 1, 5 do a.hp = a.hp - 0.02 M.hp = a.hp M.hit(a) M.tick(1, 0) end
    M.target, M.hp = b, 1
    M.fire("PLAYER_TARGET_CHANGED")
    M.tick(20, 0)                                  -- 20 s on the other one; no one hits a
    M.target, M.hp = a, a.hp
    M.fire("PLAYER_TARGET_CHANGED")
    for _ = 1, 8 do a.hp = a.hp - 0.02 M.hp = a.hp M.hit(a) M.tick(1, 0) end
    local left, sec = a.hp / 0.02, seconds(ns)
    assert(sec and sec <= 1.5 * left and sec >= 0.6 * left,
      "group " .. case[1] .. (case[2] and ", nameplate" or "") .. ": " .. tostring(sec) .. " for " .. left)
  end
end)

test("open world: a nameplate that came into view while the target was away does not replace the older count", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = 5 end })
  local a, b = mob("a"), mob("b")
  M.target, M.hp = a, 1
  M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 20 do a.hp = a.hp - 0.01 M.hp = a.hp M.hit(a) M.tick(1, 0) end
  M.target, M.hp = b, 1
  M.fire("PLAYER_TARGET_CHANGED")
  M.tick(7, 0)
  M.showPlate(1, a)
  for _ = 1, 5 do a.hp = a.hp - 0.01 M.hit(a) M.tick(1, 0) end
  M.target, M.hp = a, a.hp
  M.fire("PLAYER_TARGET_CHANGED")
  a.hp = a.hp - 0.01 M.hp = a.hp M.hit(a) M.tick(0.6, 0)
  assert(seconds(ns), "the old count shows at the first hit, not the sign of a new one")
end)

test("a new target leaves the focus frame as it is, a new focus the target frame", function()
  local ns = fresh({ db = { limit = 0, focus = true } })
  local a, b, c = mob("a"), mob("b"), mob("c")
  M.target, M.hp, M.focus = a, 1, b
  M.fire("PLAYER_TARGET_CHANGED") M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 10 do
    a.hp = a.hp - 0.02 M.hp = a.hp M.hit(a)
    b.hp = b.hp - 0.01 M.hit(b) M.tick(1, 0)
  end
  local function has(v) for _, cl in ipairs(v.cells) do if cl.frame:IsShown() then return true end end return false end
  assert(has(ns.views[1]) and has(ns.views[2]), "both frames show seconds")
  M.target, M.hp = c, 1
  M.fire("PLAYER_TARGET_CHANGED")
  assert(has(ns.views[2]), "the focus frame keeps its seconds at a change of target")
  assert(not has(ns.views[1]), "the target frame is emptied")
  M.target, M.hp = a, a.hp
  M.fire("PLAYER_TARGET_CHANGED")
  a.hp = a.hp - 0.02 M.hp = a.hp M.hit(a) M.tick(1, 0)
  assert(has(ns.views[1]), "the target's seconds are back")
  M.focus = c
  M.fire("PLAYER_FOCUS_CHANGED")
  assert(has(ns.views[1]), "the target frame keeps its seconds at a change of focus")
  assert(not has(ns.views[2]), "the focus frame is emptied")
end)

-- a is fought for `n` s at 1 % per second, left for `away` s (hit meanwhile or not), met again and
-- fought for 4 s more: the seconds shown, and the seconds really left at that rate
local function leftAndBack(a, n, away, hitMeanwhile, onAway)
  local b = mob("other")
  M.target, M.hp = a, a.hp
  M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, n do a.hp = a.hp - 0.01 M.hp = a.hp M.hit(a) M.tick(1, 0) end
  M.target, M.hp = b, 1
  M.fire("PLAYER_TARGET_CHANGED")
  for i = 1, away do
    if onAway then onAway(i) end
    if hitMeanwhile then a.hp = a.hp - 0.01 M.hit(a) end
    M.tick(1, 0)
  end
  M.target, M.hp = a, a.hp
  M.fire("PLAYER_TARGET_CHANGED")
  for _ = 1, 4 do a.hp = a.hp - 0.01 M.hp = a.hp M.hit(a) M.tick(1, 0) end
  return a.hp / 0.01
end
local function within(ns, left, tol, msg)
  local sec = seconds(ns)
  assert(sec and math.abs(sec - left) <= tol * left, msg .. ": " .. tostring(sec) .. " for " .. left)
end

test("open world, two players, no nameplate: the partner went on hitting the target that was left", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = 2 end })
  local a = mob("a")
  within(ns, leftAndBack(a, 20, 12, true), 0.15, "a duo")
  -- three players are a group: the milder group rule
  local ns3 = fresh({ db = { limit = 0 }, setup = function(m) m.group = 3 end })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  local left = steady(25, 0.02)
  near(seconds(ns3), (26 - 3) * 0.5 / 0.5, 2, "three players")
end)

test("open world, alone: a nameplate that came into view while the target was away says that it was hit", function()
  local ns = fresh({ db = { limit = 0 } })
  local a = mob("a")
  within(ns, leftAndBack(a, 20, 12, true, function(i) if i == 7 then M.showPlate(1, a) end end), 0.15, "alone")
end)

test("the focus's count says whether the target that was left was hit meanwhile", function()
  for _, hit in ipairs({ true, false }) do
    local ns = fresh({ db = { limit = 0, focus = true }, setup = function(m) m.group = 5 end })
    local a = mob("a")
    M.focus = a
    M.fire("PLAYER_FOCUS_CHANGED")
    local left = leftAndBack(a, 20, 12, hit)
    -- (the milder group rule: 3 s of the pull are not counted)
    local sec = seconds(ns)
    assert(sec and sec <= 1.15 * left and sec >= 0.7 * left, (hit and "hit" or "not hit") .. ": " .. tostring(sec) .. " for " .. left)
  end
  -- a focus that is another enemy is no witness: in a group the target counts as hit meanwhile
  local ns = fresh({ db = { limit = 0, focus = true }, setup = function(m) m.group = 5 end })
  local a = mob("a")
  M.focus = mob("else")
  M.fire("PLAYER_FOCUS_CHANGED")
  local left = leftAndBack(a, 20, 12, false)
  local sec = seconds(ns)
  assert(sec and sec > 1.15 * left, "no witness in a group: the time away stays in: " .. tostring(sec) .. " for " .. left)
end)

-- rules and controls that no test above holds
local function waitSign(cells) for _, c in ipairs(cells) do if M.visible(c.waitIcon) or M.visible(c.waitText) then return true end end return false end
test("a boss fight that ended: the enemies pulled after it follow the other enemies' rule again", function()
  local function run(enc)
    local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group, m.instance = 5, "party" end })
    if enc then M.fire("ENCOUNTER_START", 600) M.fire("ENCOUNTER_END", 600) end
    fight(20, 0.01) return seconds(ns)
  end
  near(run(true), run(false), 1, "after the end")
end)
test("focus and nameplates: a reset or the end of the fight forgets their counts", function()
  local ns = fresh({ db = { limit = 0, focus = true } })
  local a, f = mob("a"), mob("f")
  M.showPlate(1, a) M.focus = f M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 6 do a.hp = a.hp - 0.02 M.hit(a) f.hp = f.hp - .02 M.hit(f) M.tick(1, 0) end
  a.evaded, f.evaded = true, true
  M.tick(4, 0)
  assert(not ns.focusTrack.hit, "focus evaded") assert(not ns.plateTracks.nameplate1.hit, "plate evaded")
  a.evaded, f.evaded = nil, nil
  M.hit(a) M.hit(f)
  M.combat = false M.fire("PLAYER_REGEN_ENABLED")
  assert(not ns.focusTrack.hit, "focus end")
end)
test("a loading screen forgets every count; the end of the player's fight keeps those still fighting", function()
  local ns = fresh({ db = { limit = 0, focus = true } })
  local a, f = mob("a"), mob("f") a.fighting, f.fighting = true, true
  M.showPlate(1, a) M.focus = f M.fire("PLAYER_FOCUS_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 6 do M.hit(a) M.hit(f) M.tick(1, 0) end
  M.combat = false M.fire("PLAYER_REGEN_ENABLED")
  assert(ns.focusTrack.hit and ns.plateTracks.nameplate1.hit, "feign: still fighting, kept")
  M.fire("PLAYER_ENTERING_WORLD")
  assert(not ns.focusTrack.hit, "focus world") assert(not ns.plateTracks.nameplate1.hit, "plate world")
end)
test("a boss known by its level or class alone waits like a boss", function()
  for _, x in ipairs({ { -1, "elite" }, { 60, "worldboss" } }) do
    local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group = 5 end })
    M.target.level, M.target.class = x[1], x[2]
    M.combat = true M.fire("PLAYER_REGEN_DISABLED")
    for _ = 1, 8 do M.hp = M.hp - 0.01 M.hit() M.tick(1, 0) end
    assert(not shown(ns), "9 % in 8 s: wait")
    for _ = 1, 4 do M.hp = M.hp - 0.01 M.hit() M.tick(1, 0) end
    assert(shown(ns), "12 s: shown")
  end
end)
test("'Only elites and bosses' lets rares, world bosses and skulls through", function()
  for _, x in ipairs({ { 20, "rare" }, { 20, "rareelite" }, { 20, "worldboss" }, { -1, "normal" } }) do
    local ns = fresh({ db = { elite = true } })
    M.target.level, M.target.class = x[1], x[2]
    fight(6, 0.05) assert(shown(ns), x[1] .. x[2])
  end
end)
test("dungeon: an enemy already hurt needs 10 % lost before a number", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group, m.instance = 5, "party" end })
  M.target.fighting, M.hp = true, 0.6
  M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 6 do M.hp = M.hp - 0.01 M.hit() M.tick(1, 0) end
  assert(not shown(ns), "6 % lost")
  for _ = 1, 8 do M.hp = M.hp - 0.01 M.hit() M.tick(1, 0) end
  assert(shown(ns), "14 % lost")
end)
test("a nameplate never shows the counting sign; heals are no hits", function()
  local ns = fresh({ db = { limit = 0, plateSame = true } })
  local a = mob("a") M.showPlate(1, a) M.showPlate(2, mob("z"))
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 8 do a.hp = a.hp - 0.004 M.hit(a) M.tick(1, 0) assert(not waitSign(ns.plateViews.nameplate1.cells), "sign") end
  for _ = 1, 8 do M.fire("UNIT_COMBAT", "nameplate2", "HEAL") end
  assert(ns.plateTracks.nameplate2.hits == 0, "heal counted")
end)
test("a nameplate of an enemy first hit below 20 % shows no sign", function()
  local ns = fresh({ db = { limit = 0, plateSame = true } })
  local a = mob("a") a.hp = .15 a.fighting = true M.showPlate(1, a)
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 8 do a.hp = a.hp - 0.004 M.hit(a) M.tick(1, 0) assert(not waitSign(ns.plateViews.nameplate1.cells), "sign") end
end)
test("nameplates off: counts and frames are let go; a nameplate added twice is one", function()
  local ns = fresh({ db = { limit = 0 } })
  M.showPlate(1, mob("a")) M.showPlate(1, mob("b"))
  local n = 0 for _ in pairs(ns.plateViews) do n = n + 1 end assert(n == 1)
  ns.db.plates = false ns.Apply()
  assert(next(ns.plateTracks) == nil and next(ns.plateViews) == nil, "still followed")
end)
test("the game not saying whether the target fights: it is not taken for full", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.noCombatInfo = true end })
  fight(3, 0.02)
  assert(not M.visible(ns.targetSlots[1].gates[1]) , "full band used")
  for _, t in ipairs(ns.targetSlots) do if t.hit then assert(M.reveal(t.gates[1].alpha) == 0, "full band") end end
end)
test("even damage, 180 s left: about ~3:00", function()
  local ns = fresh({ db = { limit = 0 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  -- group-free, even: T = n, left = n*h/(1-h)
  for _ = 1, 20 do M.hp = M.hp - 0.005 M.hit() M.tick(1, 0) end   -- 90 %: 180 s left
  M.now = M.now - 1 M.tick(1.2, 0)
  local s = seconds(ns) near(s, 180, 5, "~3:00")
end)
test("settings window: boxes, reset, language list, close, Esc and lock do what they say", function()
  local ns = fresh() ns.ToggleOptions() local win = ns.optionsWindow local w = win.widgets
  local function click(cb, v) cb:SetChecked(v) cb.scripts.OnClick(cb) end
  click(w.leftRows[13], true) assert(ns.db.elite == true, "elite") w.leftRows[13].Refresh() assert(w.leftRows[13]:GetChecked())
  click(w.leftRows[10], false) assert(ns.db.icon == false, "icon")
  click(w.allPlates, false) assert(ns.db.allPlates == false, "allPlates")
  ns.db.point, ns.db.focusPoint = { 1, 2 }, { 3, 4 }
  w.reset.scripts.OnClick(w.reset) assert(not ns.db.point and not ns.db.focusPoint, "reset")
  w.lang.scripts.OnClick(w.lang) assert(w.lang.list:IsShown(), "list opens")
  w.lang.rows[4].scripts.OnClick(w.lang.rows[4]) assert(ns.db.language == ns.LANGUAGES[3].code, "row picks")
  win = ns.optionsWindow
  win.close.scripts.OnClick(win.close) assert(not win:IsShown(), "close")
  local esc for _, n in ipairs(UISpecialFrames) do if _G[n] == win then esc = true end end assert(esc, "Esc")
  ns.SetLocked(false, true) win.widgets.lock.scripts.OnClick(win.widgets.lock) assert(ns.db.locked, "lock")
end)
test("eight targets of one fight are remembered", function()
  local ns = fresh({ db = { limit = 0 } })
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  local ms = {}
  for i = 1, 8 do local a = mob("g" .. i) ms[i] = a M.target, M.hp = a, 1 M.fire("PLAYER_TARGET_CHANGED")
    for _ = 1, 3 do a.hp = a.hp - .04 M.hp = a.hp M.hit(a) M.tick(1, 0) end end
  M.target, M.hp = ms[2], ms[2].hp M.fire("PLAYER_TARGET_CHANGED") M.tick(.2, 0)
  M.hit(ms[2]) M.tick(.4,0) assert(shown(ns), "second of eight still known")
end)
test("the text of the last seconds is red, the usual one white", function()
  local ns = fresh() local u, n = ns.cells[1].textU.textColor, ns.cells[1].textN.textColor
  assert(u[2] < .5 and n[2] == 1)
end)
test("/lbf check: the cost and the counters start anew with every line", function()
  local ms = 0 debugprofilestop = function() ms = ms + .5 return ms end
  local ns = fresh() fight(6, .05)
  M.combat = false M.fire("PLAYER_REGEN_ENABLED")
  local a = ns.db.checks[#ns.db.checks]
  assert(a:find("ms%[avg="), a)
  assert(a:match("target%[hits=6 asked=(%d+)") ~= "0", a)
  M.combat = true M.fire("PLAYER_REGEN_DISABLED") M.combat = false M.fire("PLAYER_REGEN_ENABLED")
  local b = ns.db.checks[#ns.db.checks]
  assert(not b:find("ms%["), b) debugprofilestop = nil
end)
test("a kept count shared by target and focus: a hit counts once", function()
  local ns = fresh({ db = { limit = 0, focus = true }, setup = function(m) m.secretGuid = true end })
  local a = mob("a") M.showPlate(1, a)
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 4 do a.hp = a.hp - .03 M.hit(a) M.tick(1, 0) end
  M.target, M.hp, M.focus = a, a.hp, a M.fire("PLAYER_TARGET_CHANGED") M.fire("PLAYER_FOCUS_CHANGED")
  M.hidePlate(1)
  local t = ns.views[1].track M.tick(.4, 0) t = ns.views[1].track
  local h = t.hits M.hp = M.hp - .03 a.hp = M.hp M.hit(a)
  assert(t.hits == h + 1, "hits " .. h .. " -> " .. t.hits)
end)
test("locked frames take no mouse", function()
  local ns = fresh({ db = { focus = true } }) M.showPlate(1, mob("a")) ns.Apply()
  assert(ns.hud.mouse == false, "hud " .. tostring(ns.hud.mouse)) assert(ns.plateViews.nameplate1.hud.mouse == false, "plate")
end)
test("a saved place broken inside and a size out of range go back to the default", function()
  local ns = fresh({ db = { scale = 40, point = { "a", 2 }, checks = "x" } })
  assert(ns.db.scale == 1 and ns.db.point == nil and type(ns.db.checks) == "table")
end)
-- 1.1.4: a group in a party dungeon; several boss fights at once
-- a dungeon or raid group on one enemy whose health lost goes with time ^ p, dead after `life` s
local function growing(p, life, at, where, boss, cfg)
  local ns = fresh({ db = cfg or { limit = 0 }, setup = function(m) m.group, m.instance, m.raid = 5, where, where == "raid" end })
  if boss then M.fire("ENCOUNTER_START", 600) end
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for i = 1, at do
    M.hp = 1 - (i / life) ^ p
    M.hit() M.tick(1, 0)
  end
  return ns, life - at
end
test("dungeon: damage that grows during the fight reads right, on trash and on bosses, all the way", function()
  for _, boss in ipairs({ false, true }) do
    for _, at in ipairs({ 14, 20, 25, 30, 36 }) do
      local ns, left = growing(boss and 1.4 or 1.5, 40, at, "party", boss)
      near(seconds(ns), left, 2, (boss and "boss" or "trash") .. " after " .. at .. " s")
    end
  end
end)
test("dungeon: the red comes with the seconds, also with growing damage", function()
  assert(white((growing(1.4, 40, 25, "party", true, { limit = 0, urgent = 10, warn = 0 }))), "15 s left: white")
  assert(red((growing(1.4, 40, 32, "party", true, { limit = 0, urgent = 10, warn = 0 }))), "8 s left: red")
end)
test("dungeon: the execute line follows the growing damage", function()
  local ns = growing(1.4, 40, 20, "party", true, { limit = 0, execute = 20 })
  -- 20 % left at 40 * 0.8 ^ (1 / 1.4) = 34.1 s
  local c = cell(ns)
  near(tonumber(M.reveal(c.textE:GetText()):match("~(%d+)")), 14.1, 1.5, "to 20 %")
end)
test("raids and the open world keep their rules: bosses less the pull, raid trash 0.6 of the time", function()
  near(seconds((growing(1, 60, 20, "raid", true))), (21 - 3) * 2, 2, "raid boss")
  near(seconds((growing(1, 60, 20, "raid", false))), 0.6 * 21 * 2, 2, "raid trash")
  near(seconds((growing(1, 60, 20, "none", true))), (21 - 3) * 2, 2, "world boss")
end)
test("two bosses at once: the end of one leaves the other a boss; the last end is the end", function()
  local function run(events, done)
    local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group, m.instance, m.raid = 20, "raid", true end })
    for _, e in ipairs(events) do M.fire(e[1] and "ENCOUNTER_START" or "ENCOUNTER_END", e[2]) end
    fight(20, 0.01)
    return seconds(ns)
  end
  local boss, trash = run({ { true, 1 } }), run({})
  assert(boss > trash + 5, "the rules differ: " .. boss .. " / " .. trash)
  near(run({ { true, 1 }, { true, 2 }, { false, 1 } }), boss, 1, "one of two is over")
  near(run({ { true, 1 }, { true, 2 }, { false, 2 } }), boss, 1, "the other of two is over")
  near(run({ { true, 1 }, { true, 2 }, { false, 2 }, { false, 1 } }), trash, 1, "both are over")
  near(run({ { true, 1 }, { false, 7 } }), boss, 1, "an end of a fight never seen")
  near(run({ { true, 1 }, { true, 2 }, { false, M.secret(1) } }), trash, 1, "an end without a readable id ends all")
  near(run({ { true, M.secret(1) }, { false, 1 } }), trash, 1, "a start without a readable id")
end)
test("a reload in a boss fight: its end is still its end; /lbf check names the fight that ended", function()
  local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group, m.instance, m.raid = 20, "raid", true end })
  M.encounter = true
  M.fire("PLAYER_ENTERING_WORLD")
  M.fire("ENCOUNTER_END", 600)
  assert(ns.db.checks[#ns.db.checks]:find("boss enc=600", 1, true), ns.db.checks[#ns.db.checks])
  fight(20, 0.01)
  near(seconds(ns), 0.6 * 21 * 4, 3, "trash after it")
  M.fire("ENCOUNTER_START", 1) M.fire("ENCOUNTER_START", 2) M.fire("ENCOUNTER_END", 2)
  assert(ns.db.checks[#ns.db.checks]:find("boss enc=2", 1, true), ns.db.checks[#ns.db.checks])
end)
test("the end of a boss fight that was missed: over with the player's fight, unless the game says it goes on", function()
  local function after(still)
    local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group, m.instance, m.raid = 20, "raid", true end })
    M.fire("ENCOUNTER_START", 1)
    M.encounter = still
    M.combat = true M.fire("PLAYER_REGEN_DISABLED") M.combat = false M.fire("PLAYER_REGEN_ENABLED")
    fight(20, 0.01)
    return seconds(ns)
  end
  near(after(false), 0.6 * 21 * 4, 3, "trash again")
  near(after(true), 18 * 4, 3, "still a boss fight (Feign Death)")
end)
test("a friend as the target: the friend's health is no news of the focus", function()
  local ns = fresh({ db = { limit = 0, focus = true } })
  local f = mob("f") M.focus = f M.fire("PLAYER_FOCUS_CHANGED")
  M.target.hostile = false M.fire("PLAYER_TARGET_CHANGED")
  M.combat = true M.fire("PLAYER_REGEN_DISABLED")
  for _ = 1, 4 do f.hp = f.hp - 0.04 M.hit(f) M.tick(1, 0) end
  local was = ns.focusTrack.healthAt
  M.tick(0.5, 0)
  M.fire("UNIT_HEALTH", "target")
  assert(ns.focusTrack.healthAt == was, "the friend's health was booked on the focus")
  M.fire("UNIT_HEALTH", "focus")
  assert(ns.focusTrack.healthAt == M.now, "its own health is")
end)
test("an enemy that is alive never shows ~0 s", function()
  local ns = fresh({ db = { limit = 0 } })
  fight(19, 0.05)
  M.hp = 0.001
  M.hit()
  for _ = 1, 12 do
    M.tick(0.2, 0)
    local s = seconds(ns)
    assert(not s or s >= 1, "shown: " .. tostring(s))
  end
  assert(seconds(ns) == 1, "about 1 s: " .. tostring(seconds(ns)))
end)
test("a big pull: enemies without enough hits take no turn from those that show seconds", function()
  local function most(extra)
    local ns = fresh({ db = { limit = 0 }, setup = function(m) m.group, m.instance = 5, "party" end })
    local ms = {}
    for i = 1, 2 + extra do ms[i] = mob("m" .. i) M.showPlate(i, ms[i]) end
    M.combat = true M.fire("PLAYER_REGEN_DISABLED")
    for i = 3, 2 + extra do M.hit(ms[i]) end
    local wait, last, longest = 0, nil, 0
    for n = 1, 60 do
      for i = 1, 2 do ms[i].hp = ms[i].hp - 0.012 M.hit(ms[i]) end
      if n % 10 == 0 then for i = 3, 2 + extra do if n <= 30 then M.hit(ms[i]) end end end
      M.tick(0.2, 0)
      local a = ns.plateTracks.nameplate1.asked
      if a ~= last then wait, last = 0, a else wait = wait + 0.2 end
      if n > 25 and n <= 40 and wait > longest then longest = wait end
    end
    return longest
  end
  assert(most(8) <= most(0) + 0.21, "waits " .. most(8) .. " s, alone " .. most(0) .. " s")
end)

for _, t in ipairs(tests) do
  loaded = {}
  local c0 = os.clock() local ok, err = pcall(t.fn)
  if ok and not t.name:find("ERRORS", 1, true) then
    for _, ns in ipairs(loaded) do
      if ns.errs and ns.errs.n > 0 then ok, err = false, "an error in the update was swallowed: " .. tostring(ns.errs.last or ns.errs.n) end
    end
  end
  if os.getenv("TIMES") then io.write(string.format("%6.2f ", os.clock() - c0)) end
  if ok then io.write("ok   ", t.name, "\n") else failed = failed + 1 io.write("FAIL ", t.name, "\n     ", tostring(err), "\n") end
end
io.write(string.format("\n%d tests, %d failed\n", #tests, failed))
os.exit(failed == 0 and 0 or 1)
