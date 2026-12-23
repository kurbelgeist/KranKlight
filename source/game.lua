-- game.lua: the controller. Plain Lua: Game.tick(G, input, dt) -> events.
--
-- States: title (attract: a real town lights up lamp by lamp), select (tabs:
-- Daily, five districts, Feats), play, solved (the town-lights ceremony).
-- input = { crank = degrees this frame, up/down/left/right = held,
--           upP/downP/leftP/rightP/a/b/any = pressed this frame,
--           hint/restart/leave = system-menu requests }
-- main.lua owns sound and motion: every event here has exactly one owner there.

Game = {}

local TABS <const> = { "daily", 1, 2, 3, 4, 5, "feats" }
Game.TABS = TABS
local DISTRICT_IDS <const> = { "harbour", "market", "oldtown", "hillside", "castle" }

local function ev(evs, kind, t)
	t = t or {}
	t.kind = kind
	evs[#evs + 1] = t
	return t
end

local function key(d, i) return d .. ":" .. i end

function Game.new(opts)
	opts = opts or {}
	local save = opts.save or {}
	save.solved = save.solved or {}
	save.daily = save.daily or { last = -1, streak = 0, best = 0 }
	save.feats = save.feats or {}
	save.slides = save.slides or 0
	save.wip = save.wip or {}
	local G = {
		state = "title", t = 0, save = save, day = opts.day or 0,
		preset = Const.PRESETS[opts.preset] and opts.preset or Const.PRESET_DEFAULT,
		tab = 2, focus = "lots", lots = { 1, 1, 1, 1, 1 }, featCursor = 1, selAcc = 0,
		demoIdx = 0, rep = {},
	}
	for d, D in ipairs(Districts) do
		for i = 1, #D.puzzles do if not save.solved[key(d, i)] then G.lots[d] = i break end end
	end
	Game.newDemo(G)
	return G
end

function Game.setPreset(G, name) if Const.PRESETS[name] then G.preset = name end end
function Game.setDay(G, day) G.day = day end

-- ---------------------------------------------------------------- progress

function Game.record(G, d, i) return G.save.solved[key(d, i)] end

function Game.solvedIn(G, d)
	local k = 0
	for i = 1, #Districts[d].puzzles do if G.save.solved[key(d, i)] then k = k + 1 end end
	return k
end

function Game.isOpen(G, d, i) return i <= Game.solvedIn(G, d) + Const.UNLOCK_AHEAD end

function Game.totalSolved(G)
	local k = 0
	for _ in pairs(G.save.solved) do k = k + 1 end
	return k
end

-- the daily pool is sorted by grade; the weekday picks a band (Monday easiest,
-- Sunday hardest) and the week number walks through it. 1970-01-01 was a Thursday.
function Game.weekday(day) return (day + 3) % 7 end -- 0 = Monday
function Game.dailyIndex(day)
	local per = #Daily // 7
	return Game.weekday(day) * per + (day // 7) % per + 1
end
function Game.dailyPuzzle(G) return Daily[Game.dailyIndex(G.day)] end

-- progress toward a feat, for the Feats tab: current, goal (nil if all-or-nothing)
function Game.featProgress(G, id)
	local s = G.save
	for d, name in ipairs(DISTRICT_IDS) do
		if id == name then return Game.solvedIn(G, d), #Districts[d].puzzles end
	end
	if id == "slides" then return math.min(1000, s.slides), 1000 end
	if id == "towns_100" then return math.min(100, Game.totalSolved(G)), 100 end
	if id == "streak_7" then
		-- (a lapsed streak is no streak)
		local live = (s.daily.last == G.day or s.daily.last == G.day - 1) and (s.daily.streak or 0) or 0
		return math.min(7, live), 7
	end
	if id == "stars_10" then
		local k = 0
		for _, r in pairs(s.solved) do if r.s >= 3 then k = k + 1 end end
		return math.min(10, k), 10
	end
	return nil
end

-- every unfinished town keeps its own slot in the save (save.wip, keyed by
-- town), so a quit, a sleep, a flat battery or a peek at another lot never
-- costs a long Castle Hill. At most Game.WIP_MAX slots; the oldest goes first.
Game.WIP_MAX = 24

local function wipKey(d, i, day)
	if d == "daily" then return "daily:" .. tostring(day) end
	return tostring(d) .. ":" .. tostring(i)
end
Game.wipKey = wipKey

function Game.snapshot(G)
	local P = G.play
	if G.state ~= "play" or not P then return end
	local B = P.B
	local lamps, dots = {}, {}
	for i = 1, B.n * B.n do
		if B.lamp[i] then lamps[#lamps + 1] = i end
		if B.dot[i] then dots[#dots + 1] = i end
	end
	local wip = G.save.wip
	local key = wipKey(P.d, P.i, P.day or G.day)
	if #lamps == 0 and #dots == 0 then wip[key] = nil return end
	G.save.wipSeq = (G.save.wipSeq or 0) + 1
	wip[key] = { lamps = table.concat(lamps, ","), dots = table.concat(dots, ","), time = P.time,
		hints = P.hints, seq = G.save.wipSeq }
	-- keep the newest slots only
	local keys = {}
	for k in pairs(wip) do keys[#keys + 1] = k end
	if #keys > Game.WIP_MAX then
		table.sort(keys, function(a, b) return (wip[a].seq or 0) < (wip[b].seq or 0) end)
		for j = 1, #keys - Game.WIP_MAX do wip[keys[j]] = nil end
	end
end

local function restore(G, P)
	local c = G.save.wip[wipKey(P.d, P.i, P.day or G.day)]
	if not c then return false end
	local B = P.B
	local N = B.n * B.n
	local function cells(str)
		local out = {}
		if type(str) ~= "string" then return out end
		for v in string.gmatch(str, "[^,]+") do
			local i = tonumber(v)
			if i and i >= 1 and i <= N and i == math.floor(i) and B.street[i] then out[#out + 1] = i end
		end
		return out
	end
	-- lamps go up one by one; one that would light another is not ours: dropped
	for _, i in ipairs(cells(c.lamps)) do
		if B.lit[i] == 0 then Board.setLamp(B, i, true) end
	end
	for _, i in ipairs(cells(c.dots)) do
		if not B.lamp[i] then B.dot[i] = true end
	end
	P.time = tonumber(c.time) or 0
	P.hints = tonumber(c.hints) or 0
	return true
end

function Game.inProgress(G, d, i)
	return G.save.wip[wipKey(d, i, G.day)] ~= nil
end
function Game.dailyDone(G) return G.save.daily.last == G.day end

-- ---------------------------------------------------------------- demo

-- the attract title lights real towns, lamp by lamp, in proof order
function Game.newDemo(G)
	G.demoIdx = G.demoIdx % 12 + 1
	local d = 2 + (G.demoIdx % 2)                 -- Market and Old Town
	local p = Districts[d].puzzles[(G.demoIdx * 7) % #Districts[d].puzzles + 1]
	G.demo = { B = Board.new(p), k = 0, t = -0.8, hold = 0, sweepCell = nil, sweepT = 0 }
end

local function tickDemo(G, dt)
	local D = G.demo
	D.t = D.t + dt
	D.sweepT = D.sweepT + dt
	if D.k < #D.B.order then
		if D.t > 0.7 then
			D.t = 0
			D.k = D.k + 1
			local c = D.B.order[D.k]
			Board.setLamp(D.B, c, true)
			D.sweepCell, D.sweepT = c, 0
		end
	else
		D.hold = D.hold + dt
		if D.hold > 4.5 then Game.newDemo(G) end
	end
end

-- ---------------------------------------------------------------- play

-- the house the first coach plate rings: the one whose number is easiest to
-- read (as many lamps owed as it has streets beside it, or the biggest number)
function Game.teachingHouse(B)
	local best, score = nil, -1
	for _, h in ipairs(B.houses) do
		local streets = 0
		for _, j in ipairs(Board.adj(B, h)) do if B.street[j] then streets = streets + 1 end end
		local s = B.num[h] * 2 + ((B.num[h] == streets and B.num[h] > 0) and 10 or 0)
		if s > score then best, score = h, s end
	end
	return best
end

function Game.start(G, evs, d, i)
	local p
	if d == "daily" then p = Game.dailyPuzzle(G) else p = Districts[d].puzzles[i] end
	local B = Board.new(p)
	local c = (B.n + 1) // 2
	G.play = {
		B = B, d = d, i = i, r = c, c = c, axis = "row", acc = 0, day = (d == "daily") and G.day or nil,
		time = 0, hints = 0, flash = {}, block = {}, slides = 0, sweepCell = nil, sweepT = 9,
	}
	local P = G.play
	P.resumed = restore(G, P)
	-- start on a street, never on a house
	if not B.street[Board.cell(B, P.r, P.c)] then
		local best, bd = B.streets[1], 99
		for _, s in ipairs(B.streets) do
			local r, cc = Board.rc(B, s)
			local dd = math.abs(r - P.r) + math.abs(cc - P.c)
			if dd < bd then best, bd = s, dd end
		end
		P.r, P.c = Board.rc(B, best)
	end
	-- the first Harbour towns teach: three short coach plates, and on the first
	-- town the easiest house is ringed with the cursor beside it
	if d == 1 and i <= 2 then
		if not P.resumed then P.coach, P.coachT = (i == 1) and 1 or 2, 0 end
		if i == 1 then
			local h = Game.teachingHouse(B)
			if h and Board.houseState(B, h) ~= "ok" then
				P.coach, P.coachT, P.coachHouse = 1, 0, h
				if not P.resumed then
					for _, j in ipairs(Board.adj(B, h)) do
						if B.street[j] then P.r, P.c = Board.rc(B, j) break end
					end
				end
			end
		end
	end
	P.S = Board.states(B)
	G.state, G.t = "play", 0
	ev(evs, "state", { state = "play" })
	ev(evs, "start", { n = B.n })
end

local function dirs(G, inp, dt)
	-- pressed edges plus held auto-repeat, one move per frame at most
	local out = {}
	for _, d in ipairs({ "up", "down", "left", "right" }) do
		if inp[d .. "P"] then
			out[d] = true
			G.rep[d] = -Const.REPEAT_DELAY
		elseif inp[d] then
			G.rep[d] = (G.rep[d] or 0) + dt
			if G.rep[d] >= Const.REPEAT_EVERY then
				G.rep[d] = 0
				out[d] = true
			end
		else
			G.rep[d] = nil
		end
	end
	return out
end

Game.SETTLE = 0.6

-- has the board been still long enough to call a mistake a mistake?
function Game.settled(P) return (P.settle or 9) >= Game.SETTLE end

-- re-read every house after a change. Right and wrong are only called once
-- the board has settled (Game.SETTLE with the crank at rest between detents):
-- a lamp sliding past a house must neither chime nor buzz on the way.
local function checkUnits(G, evs)
	local P = G.play
	P.S = Board.states(P.B)
	P.settle = 0
	P.changes = (P.changes or 0) + 1
end

-- the board came to rest: chime for houses newly met, buzz once if it holds
-- more mistakes than before
local function settleNow(G, evs)
	local P = G.play
	local B = P.B
	P.okAck = P.okAck or {}
	local met = 0
	for _, h in ipairs(B.houses) do
		if P.S.house[h] == "ok" and B.num[h] > 0 then
			if not P.okAck[h] then
				P.okAck[h] = true
				met = met + 1
				if P.coach == 1 and h == P.coachHouse then P.coach, P.coachT = 2, 0 end
			end
		else
			P.okAck[h] = nil
		end
	end
	if met > 0 then ev(evs, "house_ok", { n = met, tier = 2 }) end
	-- buzz once for any mistake that was not there at the last rest
	local ack = P.badAck or {}
	for k in pairs(P.S.badSet) do
		if not ack[k] then ev(evs, "unit_bad") break end
	end
	P.badAck = P.S.badSet
end

-- re-read the units after a change made outside the dial (tests)
function Game.recheck(G, evs) checkUnits(G, evs) end

local function award(G, evs, id)
	if G.save.feats[id] then return end
	G.save.feats[id] = true
	for _, f in ipairs(Const.FEATS) do
		if f.id == id then ev(evs, "feat", { id = id, name = f.name }) end
	end
end

local function finish(G, evs)
	local P = G.play
	local stars = 1
	if P.hints == 0 then
		stars = 2
		if P.time <= P.B.p.par then stars = 3 end
	end
	P.stars = stars
	P.coach = nil
	local s = G.save
	s.wip[wipKey(P.d, P.i, P.day or G.day)] = nil
	local secs = math.floor(P.time + 0.5)
	P.secs = secs
	if P.d == "daily" then
		-- the day the town was drawn for, not today: a daily left open across
		-- midnight counts for the day it belongs to
		local D, day = s.daily, P.day or G.day
		-- only the first, unaided solve of a day can set the best
		local first = D.last ~= day
		if D.last < day or D.last > day + 1 then
			D.streak = (D.last == day - 1) and D.streak + 1 or 1
			D.last = day
		end
		P.newBest = first and P.hints == 0 and (D.best == 0 or secs < D.best)
		if P.newBest then D.best = secs end
		award(G, evs, "daily")
		if D.streak >= 7 then award(G, evs, "streak_7") end
	else
		local k = key(P.d, P.i)
		local old = s.solved[k]
		P.newBest = not old or secs < old.t
		s.solved[k] = { t = old and math.min(old.t, secs) or secs, s = math.max(old and old.s or 0, stars) }
		if Game.solvedIn(G, P.d) == #Districts[P.d].puzzles then award(G, evs, DISTRICT_IDS[P.d]) end
		if P.d == 5 then
			award(G, evs, "first_castle")
			if P.hints == 0 then award(G, evs, "no_hint_castle") end
		end
		if P.d == 3 and secs <= 90 and P.hints == 0 then award(G, evs, "fast_oldtown") end
		local three = 0
		for _, r in pairs(s.solved) do if r.s >= 3 then three = three + 1 end end
		if three >= 10 then award(G, evs, "stars_10") end
		if Game.totalSolved(G) >= 100 then award(G, evs, "towns_100") end
	end
	award(G, evs, "first_light")
	G.state, G.t = "solved", 0
	ev(evs, "solved", { tier = 3, stars = stars, n = P.B.n })
	P.ceremony = {}
	for _, c in ipairs(P.B.order) do P.ceremony[#P.ceremony + 1] = c end
	ev(evs, "state", { state = "solved" })
	ev(evs, "save")
end

local function afterChange(G, evs)
	checkUnits(G, evs)
	if Board.solved(G.play.B) then finish(G, evs) end
end

local function blink(P, cells) for _, o in ipairs(cells) do P.block[o] = 0.7 end end

local function tickPlay(G, inp, dt, evs)
	local P = G.play
	local B = P.B
	for _, t in ipairs({ P.flash, P.block }) do
		for k, v in pairs(t) do
			t[k] = v - dt
			if t[k] <= 0 then t[k] = nil end
		end
	end
	P.sweepT = P.sweepT + dt
	local was = P.settle or 9
	-- the clock of rest runs while the crank is still, wherever it stopped
	if math.abs(inp.crank or 0) < 1 then P.settle = was + dt end   -- (a hand rarely stops on a detent)
	if was < Game.SETTLE and (P.settle or 9) >= Game.SETTLE then settleNow(G, evs) end

	if inp.leave then
		Game.snapshot(G)
		G.state, G.focus, G.t = "select", "lots", 0
		ev(evs, "state", { state = "select" })
		ev(evs, "save")
		return
	end
	if inp.restart then
		P.confirm = true
		ev(evs, "ask")
		return
	end
	if P.confirm then
		-- restart waits for a yes: A puts every lamp out, B keeps the town
		if inp.a then
			Board.reset(B)
			P.S = Board.states(B)
			P.time, P.acc, P.confirm = 0, 0, nil
			P.badAck, P.settle, P.sweepCell, P.okAck = {}, nil, nil, {}
			P.flash, P.block = {}, {}
			ev(evs, "restart")
		elseif inp.b then
			P.confirm = nil
			ev(evs, "keep")
		end
		return
	end
	-- the clock waits while a coach plate is up: reading is not playing
	if not P.coach or (P.changes or 0) > 0 then P.time = P.time + dt end
	if P.coach then
		P.coachT = P.coachT + dt
		P.coachChanges0 = P.coachChanges0 or (P.changes or 0)
		local did = (P.changes or 0) - P.coachChanges0
		if P.coach == 1 and not P.coachHouse and (Board.lamps(B) >= 2 or P.coachT > 20) then P.coach, P.coachT = 2, 0; P.coachChanges0 = P.changes or 0
		elseif P.coach == 2 and P.coachT > 3 and (did >= 3 or P.coachT > 14) then P.coach, P.coachT = 3, 0; P.coachChanges0 = P.changes or 0
		elseif P.coach == 3 and P.coachT > 10 then P.coach = nil end
	end
	if inp.hint then
		local c = Board.hintCell(B)
		if c then
			local cleared, up = Board.applyHint(B, c)
			P.hints = P.hints + 1
			P.flash[c] = 1.2
			P.r, P.c = Board.rc(B, c)
			P.acc = 0
			if up then P.sweepCell, P.sweepT = c, 0 end
			ev(evs, "hint", { cell = c, cleared = #cleared })
			afterChange(G, evs)
			if G.state ~= "play" then return end
		end
	end

	-- the d-pad moves the cursor (over houses too) and picks the crank's street:
	-- left/right works the row, up/down the column. Moving spends any
	-- half-turned residue (SKILL §10).
	local mv = dirs(G, inp, dt)
	local n = B.n
	local moved = false
	if mv.up or mv.down then P.axis = "col" end
	if mv.left or mv.right then P.axis = "row" end
	if mv.up and P.r > 1 then P.r, moved = P.r - 1, true end
	if mv.down and P.r < n then P.r, moved = P.r + 1, true end
	if mv.left and P.c > 1 then P.c, moved = P.c - 1, true end
	if mv.right and P.c < n then P.c, moved = P.c + 1, true end
	if moved then
		P.acc = 0
		P.offRun = nil
		ev(evs, "move", { r = P.r, c = P.c })
	elseif mv.up or mv.down or mv.left or mv.right then
		ev(evs, "edge")
	end

	local cell = Board.cell(B, P.r, P.c)

	-- B: a dot, the player's "no lamp here"; the dial skips dotted cells
	if inp.b then
		local on = Board.toggleDot(B, cell)
		if on == nil then ev(evs, "refuse", { cell = cell }) else ev(evs, "dot", { on = on }) end
	end

	-- the crank slides the lamp of the cursor's street along it, one cell per
	-- detent; it skips cells another lamp already lights, and dotted cells.
	-- Turning back past the first cell takes the lamp down.
	local step = Const.PRESETS[G.preset]
	P.acc = P.acc + (inp.crank or 0)
	local run = Board.run(B, cell, P.axis)
	while P.acc >= step or P.acc <= -step do
		local dir = P.acc > 0 and 1 or -1
		P.acc = P.acc - dir * step
		if not run then
			-- the cursor stands on a house: nothing to slide
			P.acc = 0
			ev(evs, "refuse", { cell = cell })
			break
		end
		local old = Board.runLamp(B, run)
		local to
		if not old then
			-- an empty street: the first detent, either way, puts the lamp under
			-- the cursor, or on the nearest open cell in the crank's direction.
			-- Turning on back after taking the lamp down does not bring it back.
			if dir < 0 and P.offRun == run then to = nil else to = Board.enter(B, run, cell, dir) end
		else
			to = Board.step(B, run, dir)
		end
		if to then
			local op, np = old and Board.pos(run, old) or Board.pos(run, cell), to > 0 and Board.pos(run, to) or 0
			if to > 0 then blink(P, Board.blockers(B, run, math.min(op, np), math.max(op, np), old)) end
			P.offRun = (to == 0) and run or nil
			Board.slide(B, run, to)
			if to > 0 then
				P.r, P.c = Board.rc(B, to)
				P.sweepCell, P.sweepT = to, 0
			end
			P.slides = P.slides + 1
			G.save.slides = G.save.slides + 1
			if G.save.slides >= 1000 then award(G, evs, "slides") end
			ev(evs, "slide", { cell = to, pos = np, dir = dir, tier = 1 })
			afterChange(G, evs)
			if G.state ~= "play" then return end
		else
			P.acc = 0
			-- a refusal explains itself: the lamps that close the rest of the street blink
			local op = old and Board.pos(run, old) or Board.pos(run, cell)
			if dir > 0 then blink(P, Board.blockers(B, run, op, #run + 1, old))
			elseif old or P.offRun ~= run then blink(P, Board.blockers(B, run, 0, op, old)) end
			ev(evs, "refuse", { cell = cell })
			break
		end
	end

	-- A (for docked play): a lamp here, or take it down. The crank may have
	-- moved the cursor this frame: act on the cell drawn under it.
	cell = Board.cell(B, P.r, P.c)
	if inp.a then
		if not B.street[cell] then
			ev(evs, "refuse", { cell = cell })
		elseif B.lamp[cell] then
			Board.setLamp(B, cell, false)
			ev(evs, "slide", { cell = 0, pos = 0, dir = -1, tier = 1 })
			afterChange(G, evs)
		elseif B.lit[cell] > 0 then
			blink(P, Board.seers(B, cell))
			ev(evs, "refuse", { cell = cell })
		else
			Board.setLamp(B, cell, true)
			P.sweepCell, P.sweepT = cell, 0
			local run2 = Board.run(B, cell, P.axis)
			ev(evs, "slide", { cell = cell, pos = Board.pos(run2, cell), dir = 1, tier = 1 })
			afterChange(G, evs)
		end
	end
end

-- the fraction of a detent the crank has travelled, for the sliding animation
function Game.dialFraction(G)
	local P = G.play
	if not P then return 0 end
	return P.acc / Const.PRESETS[G.preset]
end

-- ---------------------------------------------------------------- select

local function tickSelect(G, inp, dt, evs)
	local mv = dirs(G, inp, dt)
	local tab = TABS[G.tab]
	if G.focus == "tabs" then
		G.selAcc = G.selAcc + (inp.crank or 0)
		local turn = 0
		if mv.left or G.selAcc <= -Const.SELECT_STEP * 2 then turn = -1 end
		if mv.right or G.selAcc >= Const.SELECT_STEP * 2 then turn = 1 end
		if turn ~= 0 then
			G.selAcc = 0
			local t = G.tab + turn
			if t >= 1 and t <= #TABS then G.tab = t; ev(evs, "tab", { tab = t }) else ev(evs, "edge") end
		end
		if inp.a or mv.down then
			if TABS[G.tab] == "daily" and inp.a then
				Game.start(G, evs, "daily", 0)
			else
				G.focus = "lots"
				G.selAcc = 0
				ev(evs, "focus")
			end
		elseif inp.b then
			G.state = "title"
			ev(evs, "state", { state = "title" })
		end
		return
	end
	if inp.b or (mv.up and (tab == "daily" or (type(tab) == "number" and G.lots[tab] <= 6) or (tab == "feats" and G.featCursor <= 5))) then
		G.focus = "tabs"
		G.selAcc = 0
		ev(evs, "focus")
		return
	end
	if tab == "daily" then
		if inp.a then Game.start(G, evs, "daily", 0) end
		return
	end
	if tab == "feats" then
		local n = #Const.FEATS
		local f = G.featCursor
		G.selAcc = G.selAcc + (inp.crank or 0)
		if mv.right or G.selAcc >= Const.SELECT_STEP then f = f + 1; G.selAcc = 0 end
		if mv.left or G.selAcc <= -Const.SELECT_STEP then f = f - 1; G.selAcc = 0 end
		if mv.down then f = f + 5 end
		if mv.up then f = f - 5 end
		f = math.max(1, math.min(n, f))
		if f ~= G.featCursor then G.featCursor = f; ev(evs, "lot") end
		return
	end
	local d = tab
	local count = #Districts[d].puzzles
	local i = G.lots[d]
	G.selAcc = G.selAcc + (inp.crank or 0)
	if mv.right or G.selAcc >= Const.SELECT_STEP then i = i + 1; G.selAcc = 0 end
	if mv.left or G.selAcc <= -Const.SELECT_STEP then i = i - 1; G.selAcc = 0 end
	if mv.down then i = i + 6 end
	if mv.up then i = i - 6 end
	i = math.max(1, math.min(count, i))
	if i ~= G.lots[d] then G.lots[d] = i; ev(evs, "lot") end
	if inp.a then
		if Game.isOpen(G, d, i) then Game.start(G, evs, d, i) else ev(evs, "locked") end
	end
end

-- ---------------------------------------------------------------- solved

function Game.ceremonyEnd(G)
	return #G.play.B.order * Const.BEAT_LAMP + Const.BEAT_WINDOWS + Const.BEAT_STAMP
end

local function tickSolved(G, inp, dt, evs)
	local endT = Game.ceremonyEnd(G)
	local k = #G.play.B.order
	local before = G.t - dt
	-- beats: the lamps flare in proof order, the windows light, the stamp lands
	local lit = math.min(k, math.floor(G.t / Const.BEAT_LAMP) + 1)
	local was = math.min(k, math.max(0, math.floor(before / Const.BEAT_LAMP) + 1))
	if before <= 0 then was = 0 end
	if lit > was then ev(evs, "light", { k = lit, of = k }) end
	local win = k * Const.BEAT_LAMP + Const.BEAT_WINDOWS * 0.2
	if before < win and G.t >= win then ev(evs, "windows") end
	local stamp = k * Const.BEAT_LAMP + Const.BEAT_WINDOWS
	if before < stamp and G.t >= stamp then ev(evs, "stamp", { stars = G.play.stars }) end
	if inp.a or inp.b then
		if G.t < endT then
			if G.t > Const.CEREMONY_MIN or inp.b then
				-- a skip still lights the windows and lands the stamp, with their sounds
				if G.t < win then ev(evs, "windows") end
				if G.t < stamp then ev(evs, "stamp", { stars = G.play.stars }) end
				G.t = endT
			end
			return
		end
		local P = G.play
		if inp.a and P.d ~= "daily" and P.i < #Districts[P.d].puzzles then
			G.lots[P.d] = P.i + 1
			Game.start(G, evs, P.d, P.i + 1)
		else
			G.state, G.focus = "select", "lots"
			if P.d ~= "daily" then G.lots[P.d] = math.min(#Districts[P.d].puzzles, P.i + 1) end
			ev(evs, "state", { state = "select" })
		end
	end
end

-- ---------------------------------------------------------------- tick

function Game.tick(G, inp, dt)
	local evs = {}
	G.t = G.t + dt
	if G.state == "title" then
		tickDemo(G, dt)
		G.titleCrank = (G.titleCrank or 0) + math.abs(inp.crank or 0)
		if inp.any or G.titleCrank > 60 then
			G.titleCrank = 0
			G.state, G.t, G.focus = "select", 0, "lots"
			local w = -Const.REPEAT_DELAY
			G.rep = { up = w, down = w, left = w, right = w } -- the start press is not a move
			ev(evs, "state", { state = "select" })
		end
	elseif G.state == "select" then
		tickSelect(G, inp, dt, evs)
	elseif G.state == "play" then
		tickPlay(G, inp, dt, evs)
	elseif G.state == "solved" then
		tickSolved(G, inp, dt, evs)
	end
	return evs
end
