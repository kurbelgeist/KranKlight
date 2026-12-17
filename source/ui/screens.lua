-- ui/screens.lua: the screens around the board. Title, the select tabs,
-- the play panel, the town-lights ceremony, and the feat toast. Text budget
-- (SKILL §9c): gameplay <= 4, title <= 3, results <= 7, select <= 8.

local pd <const> = playdate
local gfx <const> = pd.graphics

Ui = {}

local W <const>, B <const> = gfx.kColorWhite, gfx.kColorBlack
local NAMES <const> = { "Harbour", "Market", "Old Town", "Hillside", "Castle Hill" }
local MONTHS <const> = { "JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC" }
Ui.NAMES = NAMES

local toasts = {}
local shakeT, shakeA = 0, 0

function Ui.init() end

function Ui.toast(text)
	toasts[#toasts + 1] = { text = text, t = 0 }
end

function Ui.shake(a)
	shakeA = math.max(shakeA, a)
	shakeT = 0.25
end

function Ui.effects(dt)
	if shakeT > 0 then
		shakeT = shakeT - dt
		local a = math.max(0, math.floor(shakeA * shakeT / 0.25 + 0.5))
		pd.display.setOffset(math.random(-a, a), math.random(-a, a))
		if shakeT <= 0 then shakeA = 0; pd.display.setOffset(0, 0) end
	end
end

function Ui.drawToasts(dt, top)
	local t = toasts[1]
	if not t then return end
	t.t = t.t + dt
	if top then
		-- the ceremony: the toast drops in over the board, clear of the stamp
		local y = 6
		if t.t < 0.25 then y = -28 + 34 * t.t / 0.25 end
		if t.t > 2.4 then y = 6 - (t.t - 2.4) * 120 end
		if y >= 0 then
			gfx.setColor(B)
			gfx.fillRoundRect(6, y - 2, 232, 28, 6)
			gfx.setColor(W)
			gfx.setLineWidth(2)
			gfx.drawRoundRect(6, y - 2, 232, 28, 6)
			gfx.setLineWidth(1)
			Art.lantern(22, y + 12, 20, true, true)
			Art.text(t.text, 36, y + 4, Art.fonts.bold)
		end
		if t.t > 2.7 then table.remove(toasts, 1) end
		return
	end
	local y = 240 - 30
	if t.t < 0.25 then y = 240 - 30 * t.t / 0.25 end
	if t.t > 2.4 then y = 210 + (t.t - 2.4) * 120 end
	if y < 222 then
		gfx.setColor(B)
		gfx.fillRoundRect(60, y - 2, 280, 28, 6)
		gfx.setColor(W)
		gfx.setLineWidth(2)
		gfx.drawRoundRect(60, y - 2, 280, 28, 6)
		gfx.setLineWidth(1)
		Art.lantern(78, y + 12, 20, true, true)
		Art.text(t.text, 92, y + 4, Art.fonts.bold)
	end
	if t.t > 2.7 then table.remove(toasts, 1) end
end


-- ------------------------------------------------------------------ title

function Ui.title(G)
	local t = G.t
	-- the baked night: rooftops, a moon, the title lettering
	Art.titleImg:draw(0, 0)
	-- the attract: a real town on the right lights up lamp by lamp
	local D = G.demo
	local Bd = D.B
	local cs = Bd.n <= 7 and 22 or 20
	local L = Art.layout(Bd.n, cs, 222, 16, 170, 208)
	Art.town(Bd, L, t, D.sweepCell, D.sweepT, Board.states(Bd), { windows = D.k >= #Bd.order and D.hold > 0.6 })
	Art.marks(Bd, L, t)
	Art.text("light up puzzles", 20, 92, Art.fonts.bold)
	if (t * 1.5) % 2 < 1.4 then
		gfx.setColor(B)
		gfx.fillRect(16, 204, 94, 22)
		Art.text("press A", 24, 207, Art.fonts.bold)
	end
end

-- ------------------------------------------------------------------ select

local function tabs(G)
	for k, kind in ipairs(Game.TABS) do
		local x = 28 + (k - 1) * 57
		local on = k == G.tab
		if on then
			gfx.setColor(W)
			if G.focus == "tabs" and (G.t * 3) % 2 < 1.5 then
				gfx.setLineWidth(2)
				gfx.drawRoundRect(x - 24, 1, 48, 33, 6)
				gfx.setLineWidth(1)
			else
				gfx.drawRoundRect(x - 24, 1, 48, 33, 6)
			end
		end
		Art.tabIcon(kind, x, 16, on)
	end
	gfx.setColor(W)
	gfx.drawLine(0, 37, 400, 37)
end

-- the district's lamps earned, as a bar
local function districtBar(G, d, x, y, w)
	local count = #Districts[d].puzzles
	local got = 0
	for i = 1, count do
		local r = Game.record(G, d, i)
		if r then got = got + r.s end
	end
	Art.lantern(x + 6, y + 8, 18, true, got > 0)
	gfx.setColor(W)
	gfx.drawRect(x + 18, y + 2, w - 18, 12)
	if got > 0 then gfx.setPattern(Art.LIT); gfx.fillRect(x + 20, y + 4, math.floor((w - 22) * got / (count * 3)), 8) end
	gfx.setColor(W)
end

local function lotsGrid(G, d)
	local count = #Districts[d].puzzles
	local sel = G.lots[d]
	for i = 1, count do
		local col, row = (i - 1) % 6, (i - 1) // 6
		local x, y = 12 + col * 34, 46 + row * 34
		local r = Game.record(G, d, i)
		gfx.setColor(W)
		local f = Art.fonts.bold
		if r then
			-- charted: a lit lot, its number in black, a pip per star along the top
			gfx.fillRect(x, y, 30, 30)
			Art.text(tostring(i), x + 15, y + 9, f, "center", true)
			gfx.setColor(B)
			for s = 1, r.s do gfx.fillRect(x + 6 + (s - 1) * 7, y + 3, 4, 4) end
			gfx.setColor(W)
		elseif Game.isOpen(G, d, i) then
			gfx.drawRect(x, y, 30, 30)
			gfx.drawRect(x + 1, y + 1, 28, 28)
			Art.text(tostring(i), x + 15, y + 8, f, "center")
		else
			gfx.setPattern(Art.DARK)
			gfx.fillRect(x, y, 30, 30)
			gfx.setColor(W)
		end
		if i == sel and G.focus == "lots" then
			gfx.setLineWidth(3)
			local p = math.floor((math.sin(G.t * 6) + 1))
			gfx.drawRect(x - 3 - p, y - 3 - p, 36 + 2 * p, 36 + 2 * p)
			gfx.setLineWidth(1)
		end
	end
end

local function lotPanel(G, d)
	local i = G.lots[d]
	local x = 226
	Art.text(NAMES[d], x, 44, Art.fonts.mid)
	Art.text(Game.solvedIn(G, d) .. "/" .. #Districts[d].puzzles .. " lit", 396, 156, Art.fonts.bold, "right")
	local p = Districts[d].puzzles[i]
	Art.text("No. " .. i, x, 76, Art.fonts.big)
	local r = Game.record(G, d, i)
	for s = 1, 3 do Ui.lampSlot(x + 10 + (s - 1) * 22, 122, r and r.s >= s) end
	if Game.inProgress(G, d, i) then
		Art.text("unfinished", x, 138, Art.fonts.bold)
	elseif r then
		Art.text("best " .. Art.clock(r.t), x, 138, Art.fonts.bold)
	elseif not Game.isOpen(G, d, i) then
		Art.text("locked", x, 138, Art.fonts.bold)
	end
	Art.text("par " .. Art.clock(p.par), x, 156, Art.fonts.bold)
	-- a small preview of the regions, right of the stats
	if Game.isOpen(G, d, i) then
		local cs = math.floor(66 / p.n)
		Art.miniTown(p, 396 - p.n * cs, 80, cs, r ~= nil)
	end
	districtBar(G, d, x, 196, 168)
end

local function dailyPanel(G)
	local p = Game.dailyPuzzle(G)
	local done = Game.dailyDone(G)
	local Dt = G.date
	local label = Dt and (Dt.day .. " " .. MONTHS[Dt.month]) or "TODAY"
	Art.text("Daily town", 20, 48, Art.fonts.mid)
	Art.text(label, 20, 78, Art.fonts.big)
	local s = G.save.daily
	local streak = (s.last == G.day or s.last == G.day - 1) and s.streak or 0
	Art.text("streak " .. streak, 20, 124, Art.fonts.bold)
	if s.best > 0 then Art.text("best " .. Art.clock(s.best), 20, 144, Art.fonts.bold) end
	if done then
		Art.text("lit today", 20, 200, Art.fonts.bold)
	elseif (G.t * 1.5) % 2 < 1.4 then
		Art.text("A to light it", 20, 200, Art.fonts.bold)
	end
	local cs = math.floor(150 / p.n)
	Art.miniTown(p, 300 - p.n * cs // 2, 136 - p.n * cs // 2, cs, done)
end

local function featsPanel(G)
	local got = 0
	for _, f in ipairs(Const.FEATS) do if G.save.feats[f.id] then got = got + 1 end end
	Art.text("Feats", 20, 44, Art.fonts.mid)
	Art.text(got .. "/" .. #Const.FEATS, 380, 50, Art.fonts.bold, "right")
	for k, f in ipairs(Const.FEATS) do
		local col, row = (k - 1) % 5, (k - 1) // 5
		local x, y = 40 + col * 44, 96 + row * 44
		local on = G.save.feats[f.id]
		gfx.setColor(W)
		if on then
			gfx.fillCircleAtPoint(x, y, 16)
			Art.lantern(x, y + 1, 22, false, true)
		else
			gfx.drawCircleAtPoint(x, y, 16)
			Art.lantern(x, y + 1, 22, true, false)
		end
		if k == G.featCursor and G.focus == "lots" then
			gfx.setLineWidth(2)
			gfx.drawCircleAtPoint(x, y, 20 + math.floor(math.sin(G.t * 6) + 1))
			gfx.setLineWidth(1)
		end
	end
	local f = Const.FEATS[G.featCursor]
	Art.text(f.name, 260, 96, Art.fonts.bold)
	Art.text(f.how, 260, 116, Art.fonts.small)
	if G.save.feats[f.id] then Art.text("earned", 260, 140, Art.fonts.small)
	else
		local cur, goal = Game.featProgress(G, f.id)
		if cur then
			Art.text(cur .. " / " .. goal, 260, 140, Art.fonts.small)
			gfx.setColor(W)
			gfx.drawRect(260, 158, 120, 8)
			gfx.fillRect(262, 160, math.floor(116 * cur / goal), 4)
		end
	end
end

function Ui.select(G)
	tabs(G)
	local tab = Game.TABS[G.tab]
	if tab == "daily" then dailyPanel(G)
	elseif tab == "feats" then featsPanel(G)
	else
		lotsGrid(G, tab)
		lotPanel(G, tab)
	end
end

-- ------------------------------------------------------------------ play

-- what is wrong, in words: houses first, then a street nothing can reach
function Ui.problem(Bd, S)
	for _, h in ipairs(Bd.houses) do
		if S.house[h] == "over" then return "too many lamps" end
	end
	for _, h in ipairs(Bd.houses) do
		if S.house[h] == "dead" then return "a house is short" end
	end
	if next(S.dead) then return "a street stays dark" end
	for _, i in ipairs(Bd.streets) do
		if Board.clashing(Bd, i) then return "lamps see each other" end
	end
	return nil
end

-- a lamp-shaped slot for the result: filled when earned
function Ui.lampSlot(x, y, on, size)
	size = size or 22
	if on then
		gfx.setColor(W)
		gfx.fillCircleAtPoint(x, y - 2, size // 2 - 1)
		Art.lantern(x, y, size - 4, false, true)
	else
		Art.lantern(x, y, size - 4, true, false)
	end
end

function Ui.play(G, dt)
	local P = G.play
	local Bd = P.B
	local t = G.t
	local dial = Game.dialFraction(G)
	-- mistakes show once the board has settled, never mid-slide
	Art.quiet = not Game.settled(P)
	Art.board(P, t, dial)
	Art.quiet = false

	local x = Const.PANEL_X
	-- the panel: a big street lamp whose glass fills as the town lights up,
	-- and the count of streets still dark beside it
	local streets = #Bd.streets
	local dark = Board.dark(Bd)
	-- the glass never shows full (rays) unless the town is really solved
	local frac = (streets - dark) / streets
	if dark == 0 then frac = 0.96 end
	Art.bigLamp(x + 44, 66, frac, t)
	Art.text(tostring(dark), x + 120, 52, Art.fonts.big, "center")
	Art.text("dark", x + 120, 82, Art.fonts.small, "center")
	-- which way the crank slides: along the row or down the column
	Art.axisGlyph(x + 120, 116, P.axis)
	-- a wrong house or street says why, on a white plate over the post
	local msg = Game.settled(P) and Ui.problem(Bd, P.S)
	if msg then
		local f = Art.fonts.small
		local w = math.min(158, f:getTextWidth(msg) + 12)
		gfx.setColor(B)
		gfx.fillRoundRect(x + 80 - w // 2 - 2, 138, w + 4, f:getHeight() + 10, 5)
		gfx.setColor(W)
		gfx.fillRoundRect(x + 80 - w // 2, 140, w, f:getHeight() + 6, 4)
		Art.text(msg, x + 80, 143, f, "center", true)
	end
	-- the foot: which town, and the clock
	local label = P.d == "daily" and "DAILY" or (string.upper(NAMES[P.d]) .. " " .. P.i)
	Art.text(label, 396, 194, Art.fonts.small, "right")
	Art.text(Art.clock(P.time), 396, 212, Art.fonts.bold, "right")
	-- the coach on the first towns covers the panel with its plate
	if P.coach then
		local lines = Ui.coachLines(P)
		gfx.setColor(B)
		gfx.fillRoundRect(x + 2, 4, 156, 132, 8)
		gfx.setColor(W)
		gfx.setLineWidth(2)
		gfx.drawRoundRect(x + 2, 4, 156, 132, 8)
		gfx.setLineWidth(1)
		for k, line in ipairs(lines) do Art.text(line, x + 10, 10 + (k - 1) * 20, Art.fonts.small) end
	end
	if P.confirm then
		gfx.setColor(B)
		gfx.fillRoundRect(100, 86, 200, 68, 8)
		gfx.setColor(W)
		gfx.setLineWidth(2)
		gfx.drawRoundRect(100, 86, 200, 68, 8)
		gfx.setLineWidth(1)
		Art.text("Put every lamp out?", 200, 96, Art.fonts.bold, "center")
		Art.text("A clear   B keep", 200, 124, Art.fonts.bold, "center")
	end
end

-- coach lines: short enough for the 160 px panel in the small font
Ui.COACH = {
	{ "Light every street.", "A lamp lights its", "row and column.", "", "", "Crank or A: a lamp." },
	{ "Lamps never light", "each other.", "Left/right: crank", "slides on the row.", "Up/down: on the", "column (framed)." },
	{ "B: dot, no lamp.", "Crank skips dots.", "A: lamp on / off.", "Menu: hint,", "restart, leave.", "" },
}

function Ui.coachLines(P)
	local lines = Ui.COACH[P.coach]
	if P.coach == 1 and P.coachHouse then
		local n = P.B.num[P.coachHouse]
		local out = { lines[1], lines[2], lines[3], "", "", lines[6] }
		out[4] = "Ringed house: " .. n
		out[5] = n == 1 and "lamp beside it." or "lamps beside it."
		return out
	end
	return lines
end

-- ------------------------------------------------------------------ solved

function Ui.solved(G)
	local P = G.play
	local Bd = P.B
	local t = G.t
	local beat = Const.BEAT_LAMP
	local k = #Bd.order
	local L = Art.layout(Bd.n)
	local winT = k * beat
	Art.town(Bd, L, t, nil, 9, P.S, { allLit = true, windows = t > winT + Const.BEAT_WINDOWS * 0.2 })
	-- the lamps flare in the order the proof lit them, a ring opening out
	for j, c in ipairs(Bd.order) do
		local r, cc = Board.rc(Bd, c)
		local x, y = Art.cellXY(L, r, cc)
		local cx, cy = x + L.cs // 2, y + L.cs // 2
		local at = (j - 1) * beat
		if t >= at then
			local f = math.min(1, (t - at) / (beat * 3))
			if f < 1 then
				gfx.setColor(B)
				gfx.drawCircleAtPoint(cx, cy, math.floor(L.cs * (0.4 + f * 0.9)))
			end
			Art.rays(cx, cy, math.floor(L.cs * 0.46), t, B)
		end
		if t >= at then Art.lamp(cx, cy, L.cs) else Art.lantern(cx, cy + 1, math.floor(L.cs * 0.72), false, false) end
	end

	-- the stamp: ALL LIT, the street's name, the time and lamps
	local st = t - winT - Const.BEAT_WINDOWS
	local x = 252
	if st > 0 then
		local drop = math.max(0, 1 - st / 0.2)
		Art.text("ALL LIT", x, 22 - math.floor(drop * 20), Art.fonts.mid)
		gfx.setColor(W)
		gfx.fillRect(x, 48, 140, 2)
		Art.text(Art.streetName(Bd.p, P.i), x, 54, Art.fonts.small)
	end
	if st > 0.25 then
		Art.text(Art.clock(P.secs or P.time), x, 80, Art.fonts.big)
		Art.text("par " .. Art.clock(Bd.p.par), x, 114, Art.fonts.bold)
	end
	for s = 1, 3 do
		local at = 0.45 + (s - 1) * 0.18
		if st > at then Ui.lampSlot(x + 12 + (s - 1) * 30, 150, s <= P.stars, 24) end
	end
	-- what the three lamps mean, said once, small
	if st > 1 then Art.text("lit   no hint   par", x, 166, Art.fonts.tiny) end
	if st > 1 then
		if P.newBest then Art.text("new best", x, 180, Art.fonts.bold) end
		if (t * 1.5) % 2 < 1.4 then
			local more = P.d ~= "daily" and P.i < #Districts[P.d].puzzles
			Art.text(more and "A next town" or "A done", x, 214, Art.fonts.bold)
		end
	end
end
