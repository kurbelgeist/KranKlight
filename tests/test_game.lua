-- test_game.lua: the real controller, driven through Game.tick. No stub.
--   lua tests/test_game.lua
dofile("tests/load.lua")
local passes, fails = 0, 0
local function ok(c, m) if c then passes = passes + 1 else fails = fails + 1; print("FAIL: " .. m) end end
local DT = 1 / 30
local function tick(G, inp) return Game.tick(G, inp or { crank = 0 }, DT) end
local function has(evs, kind) for _, e in ipairs(evs) do if e.kind == kind then return e end end end

-- title -> select -> play
local G = Game.new({ day = 20799 })
ok(G.state == "title", "boots to the title")
for _ = 1, 120 do tick(G) end
ok(G.demo.k > 0 and Board.lamps(G.demo.B) > 0, "the attract title lights lamps by itself")
tick(G, { crank = 0, a = true, any = true })
ok(G.state == "select" and Game.TABS[G.tab] == 1, "A leaves the title for the Harbour lots")
G.tab = 3
tick(G, { crank = 0, a = true })
ok(G.state == "play" and G.play.d == 2 and G.play.i == 1, "A opens Market 1")

local P = G.play
local B = P.B
ok(B.street[Board.cell(B, P.r, P.c)], "play starts with the cursor on a street")

-- find a row run of at least 3 cells with no house next to its first cells
local run
for _, i in ipairs(B.streets) do
	local r = Board.run(B, i, "row")
	if #r >= 3 then run = r break end
end
ok(run ~= nil, "Market 1 has a street of 3 or more")
P.r, P.c = Board.rc(B, run[1])
P.axis = "row"
local step = Const.PRESETS[G.preset]
local evs = tick(G, { crank = step })
local first = Board.runLamp(B, run)
ok(first and has(evs, "slide"), "one detent puts a lamp in the street")
local fr, fc = Board.rc(B, first)
ok(P.r == fr and P.c == fc, "the cursor rides with the lamp")
evs = tick(G, { crank = step })
local second = Board.runLamp(B, run)
ok(second and second ~= first and Board.pos(run, second) > Board.pos(run, first), "the next detent slides it on")
ok(B.lit[first] == 1 and not B.lamp[first], "the old cell is lit by the moved lamp, no lamp left behind")
-- back down to none
for _ = 1, #run + 1 do tick(G, { crank = -step }) end
ok(Board.runLamp(B, run) == nil, "turning back past the first cell takes the lamp down")
evs = tick(G, { crank = -step })
ok(has(evs, "refuse"), "the dial refuses below an empty street")
-- an empty street: the first detent puts the lamp under the cursor
for _, i in ipairs(B.streets) do
	local r = Board.run(B, i, "row")
	if #r >= 3 and Board.open(B, r[3], nil) and not Board.runLamp(B, r) then
		P.r, P.c = Board.rc(B, r[3]); P.axis = "row"; P.acc = 0; P.offRun = nil
		tick(G, { crank = -step })
		ok(B.lamp[r[3]], "the first detent (even backwards) lights the cursor's cell")
		tick(G, { crank = -step }); tick(G, { crank = -step }); tick(G, { crank = -step })
		ok(not Board.runLamp(B, r), "cranking back takes it down")
		evs = tick(G, { crank = -step })
		ok(not Board.runLamp(B, r) and has(evs, "refuse"), "and turning on back does not bring it back")
		break
	end
end
Board.reset(B); P.S = Board.states(B)
-- half a detent then a move: the residue is spent (SKILL §10)
tick(G, { crank = step * 0.6 })
tick(G, { crank = 0, rightP = true })
ok(P.acc == 0, "moving the cursor spends the half-turned residue")

-- the axis follows the last d-pad direction
tick(G, { crank = 0, downP = true })
ok(P.axis == "col", "up/down sets the crank to the column")
tick(G, { crank = 0, leftP = true })
ok(P.axis == "row", "left/right sets it back to the row")

-- on a house the crank refuses and A refuses
Board.reset(B); P.S = Board.states(B)
local h = B.houses[1]
P.r, P.c = Board.rc(B, h)
evs = tick(G, { crank = step })
ok(has(evs, "refuse") and Board.lamps(B) == 0, "cranking on a house refuses")
evs = tick(G, { crank = 0, a = true })
ok(has(evs, "refuse") and Board.lamps(B) == 0, "A on a house refuses")

-- A places and takes down; A refuses a cell another lamp lights and blinks it
local a1 = B.streets[1]
P.r, P.c = Board.rc(B, a1)
tick(G, { crank = 0, a = true })
ok(B.lamp[a1], "A puts a lamp under the cursor")
local seen = B.reach[a1][2] ~= a1 and B.reach[a1][2] or B.reach[a1][1]
if seen ~= a1 then
	P.r, P.c = Board.rc(B, seen)
	evs = tick(G, { crank = 0, a = true })
	ok(not B.lamp[seen] and has(evs, "refuse") and P.block[a1], "A refuses a lit cell and blinks the lamp that lights it")
end
P.r, P.c = Board.rc(B, a1)
tick(G, { crank = 0, a = true })
ok(not B.lamp[a1], "A on a lamp takes it down")
-- B dots, and A clears the dot by placing
tick(G, { crank = 0, b = true })
ok(B.dot[a1], "B dots the cursor cell")
tick(G, { crank = 0, b = true })
ok(not B.dot[a1], "B again clears the dot")

-- a house turning met chimes; an overfilled one buzzes
Board.reset(B); P.S = Board.states(B)
local target
for _, hh in ipairs(B.houses) do if B.num[hh] >= 1 then target = hh break end end
local chimed, buzzed = false, false
if target then
	local streets = {}
	for _, j in ipairs(Board.adj(B, target)) do if B.street[j] then streets[#streets + 1] = j end end
	for k = 1, B.num[target] do
		local j = streets[k]
		if j and B.lit[j] == 0 then
			P.r, P.c = Board.rc(B, j)
			evs = tick(G, { crank = 0, a = true })
		end
	end
	ok(not has(evs, "house_ok"), "no chime the instant a house is met (a lamp may be passing)")
	for _ = 1, 25 do if has(tick(G), "house_ok") then chimed = true end end
	ok(chimed or Board.houseState(B, target) ~= "ok", "a house that gets its lamps chimes")
	for _, j in ipairs(streets) do
		if not B.lamp[j] and B.lit[j] == 0 then
			P.r, P.c = Board.rc(B, j)
			evs = tick(G, { crank = 0, a = true })
			ok(not has(evs, "unit_bad"), "no buzz the instant a lamp goes wrong (it may be passing)")
			for _ = 1, 30 do if has(tick(G), "unit_bad") then buzzed = true end end
			break
		end
	end
end
ok(buzzed or B.num[target] == 4, "a lamp too many buzzes once the board settles")
-- sliding a lamp past houses never buzzes mid-slide
do
	Board.reset(B); P.S = Board.states(B); P.badAck = {}
	local buzz = 0
	for _, i in ipairs(B.streets) do
		local r = Board.run(B, i, "row")
		if #r >= 4 then
			P.r, P.c = Board.rc(B, r[1]); P.axis = "row"; P.acc = 0
			for _ = 1, #r do if has(tick(G, { crank = step }), "unit_bad") then buzz = buzz + 1 end end
			break
		end
	end
	ok(buzz == 0, "a lamp cranked along a street does not buzz on the way")
end

-- restart asks first; B keeps, A clears
local lamps = Board.lamps(B)
tick(G, { crank = 0, restart = true })
ok(P.confirm, "restart asks")
tick(G, { crank = 0, b = true })
ok(not P.confirm and Board.lamps(B) == lamps, "B keeps the town")
tick(G, { crank = 0, restart = true })
tick(G, { crank = 0, a = true })
ok(Board.lamps(B) == 0, "A puts every lamp out")

-- leave saves the town; reopening restores it, dots and all
Board.setLamp(B, B.order[1], true)
B.dot[B.streets[#B.streets]] = not B.lamp[B.streets[#B.streets]] and B.lit[B.streets[#B.streets]] == 0 or false
tick(G, { crank = 0, leave = true })
ok(G.state == "select" and G.save.wip["2:1"], "leave keeps the town in the save")
Game.start(G, {}, 2, 1)
ok(G.play.resumed and G.play.B.lamp[B.order[1]], "reopening restores the lamps")
-- a mangled snapshot: lamps that see each other are dropped
-- peeking at another town and leaving it empty must not touch this one
Game.start(G, {}, 2, 2)
tick(G, { crank = 0, leave = true })
ok(G.save.wip["2:1"] and not G.save.wip["2:2"], "an untouched town leaves no slot and keeps the other")
G.save.wip["2:1"].lamps = tostring(B.streets[1]) .. "," .. tostring(B.reach[B.streets[1]][2] or 1) .. ",999,x"
Game.start(G, {}, 2, 1)
local clash = false
for _, i in ipairs(G.play.B.streets) do if Board.clashing(G.play.B, i) then clash = true end end
ok(not clash, "a snapshot with lamps that see each other is cleaned")

-- hints finish a town; the ceremony beats fire; A goes to the next town
P = G.play
local k = 0
while G.state == "play" and k < 100 do tick(G, { crank = 0, hint = true }); k = k + 1 end
ok(G.state == "solved" and P.hints > 0 and P.stars == 1, "hints finish the town with one lamp")
local beats = {}
for _ = 1, 30 * 8 do for _, e in ipairs(tick(G)) do beats[e.kind] = (beats[e.kind] or 0) + 1 end end
ok((beats.light or 0) == #P.B.order, "every lamp flares once in the ceremony (" .. tostring(beats.light) .. ")")
ok(beats.windows == 1 and beats.stamp == 1, "the windows and the stamp each land once")
tick(G, { crank = 0, a = true })
ok(G.state == "play" and G.play.i == 2, "A after the ceremony opens the next town")

-- a clean solve by the pilot earns 2 or 3 lamps and records it
G.play.coach = nil
local pl = Pilot.new(15, 0.05, 0)
k = 0
while G.state == "play" and k < 30 * 300 do tick(G, Pilot.input(pl, G, DT)); k = k + 1 end
ok(G.state == "solved" and G.play.stars >= 2, "a hintless solve earns at least two lamps")
ok(G.save.solved["2:2"] and G.save.feats.first_light, "the record and First Light are saved")

-- the daily: streak counts consecutive days, the town is the day's own
local D = Game.new({ day = 20800, save = {} })
Game.start(D, {}, "daily", 0)
ok(D.play.B.p == Daily[Game.dailyIndex(20800)], "the daily town is picked by the day")
pl = Pilot.new(15, 0.05, 0)
while D.state == "play" do tick(D, Pilot.input(pl, D, DT)) end
ok(D.save.daily.streak == 1 and D.save.daily.last == 20800 and D.save.feats.daily, "a daily starts the streak")
Game.setDay(D, 20801)
Game.start(D, {}, "daily", 0)
while D.state == "play" do tick(D, Pilot.input(pl, D, DT)) end
ok(D.save.daily.streak == 2, "the next day continues it")
Game.setDay(D, 20805)
Game.start(D, {}, "daily", 0)
while D.state == "play" do tick(D, Pilot.input(pl, D, DT)) end
ok(D.save.daily.streak == 1, "a gap restarts it")
-- every weekday band in range
local seenIdx = {}
for day = 0, 7 * 40 do
	local i = Game.dailyIndex(day)
	ok(i >= 1 and i <= #Daily, "daily index in range") ; seenIdx[i] = true
end

-- the coach on Harbour 1 rings a house and the cursor starts beside it
local H = Game.new({ day = 20799, save = {} })
Game.start(H, {}, 1, 1)
ok(H.play.coach == 1 and H.play.coachHouse, "Harbour 1 opens with the coach ringing a house")
local adjacent = false
for _, j in ipairs(Board.adj(H.play.B, H.play.coachHouse)) do
	if j == Board.cell(H.play.B, H.play.r, H.play.c) then adjacent = true end
end
ok(adjacent, "the cursor starts beside the ringed house")

-- randomized input: no two lamps ever light each other, nothing crashes
math.randomseed(7)
local R = Game.new({ day = 20799, save = {} })
Game.start(R, {}, 4, 3)
local err
for f = 1, 20000 do
	local inp = { crank = (math.random() - 0.5) * 120 }
	for _, d in ipairs({ "up", "down", "left", "right" }) do
		inp[d .. "P"] = math.random() < 0.06
		inp[d] = math.random() < 0.1
	end
	inp.a = math.random() < 0.04
	inp.b = math.random() < 0.03
	inp.hint = math.random() < 0.001
	local good, e = pcall(tick, R, inp)
	if not good then err = e break end
	if R.state == "play" then
		for _, i in ipairs(R.play.B.streets) do
			if Board.clashing(R.play.B, i) then err = "two lamps light each other at frame " .. f break end
		end
	elseif R.state == "solved" then
		tick(R, { crank = 0, a = true })
	end
	if err then break end
end
ok(not err, "20000 random frames: " .. tostring(err))

-- the cursor opens on the first unsolved puzzle; only an unaided first solve sets the daily best
do
	local GF = Game.new({ day = 500, save = { solved = { ["1:1"] = { s = 1, t = 9 }, ["1:2"] = { s = 1, t = 9 } } } })
	ok(GF.lots[1] == 3 and GF.lots[2] == 1, "the first unsolved puzzle is preselected")
	local function daily(best, last)
		local GD = Game.new({ day = 500 })
		GD.save.daily.best, GD.save.daily.last = best, last
		Game.start(GD, {}, "daily", 0)
		for _ = 1, 400 do
			if GD.state ~= "play" then break end
			Game.tick(GD, { crank = 0, hint = true }, 1 / 30)
		end
		return GD
	end
	local GD = daily(300, 499)
	ok(GD.state == "solved" and GD.save.daily.best == 300 and not GD.play.newBest, "a hinted daily keeps the old best")
	ok(GD.save.daily.last == 500, "but counts for the streak")
end

print(passes .. " passed, " .. fails .. " failed")
os.exit(fails == 0 and 0 or 1)
