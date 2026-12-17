-- art.lua: drawing the lamplit town. Dark streets are black, lit streets are
-- near-white cobbles, houses are grey blocks with a white number plate, and a
-- lamp is a black lantern standing in its own light. A new lamp's light runs
-- down the street a cell at a time. Board geometry lives in Art.layout and
-- nowhere else.

local pd <const> = playdate
local gfx <const> = pd.graphics

Art = {}

local W <const>, B <const> = gfx.kColorWhite, gfx.kColorBlack
-- 1 bits are white
local GREY <const> = { 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55 }
local DARK <const> = { 0x88, 0x00, 0x22, 0x00, 0x88, 0x00, 0x22, 0x00 }
local SPECK <const> = { 0x00, 0x00, 0x00, 0x10, 0x00, 0x00, 0x00, 0x01 }   -- dark cobbles
local LIT <const> = { 0xFF, 0xDD, 0xFF, 0x77, 0xFF, 0xDD, 0xFF, 0x77 }     -- lit cobbles
local ROOF <const> = { 0x55, 0x00, 0xAA, 0x00, 0x55, 0x00, 0xAA, 0x00 }    -- a house's roof
local HATCH <const> = { 0x88, 0x44, 0x22, 0x11, 0x88, 0x44, 0x22, 0x11 }
local HATCH2 <const> = { 0x11, 0x22, 0x44, 0x88, 0x11, 0x22, 0x44, 0x88 }
Art.GREY, Art.DARK, Art.LIT, Art.SPECK, Art.ROOF = GREY, DARK, LIT, SPECK, ROOF

Art.fonts = {}
function Art.init()
	Art.fonts.big = gfx.font.new("fonts/Roobert-24-Medium")
	Art.fonts.mid = gfx.font.new("fonts/Roobert-20-Medium")
	Art.fonts.bold = gfx.font.new("fonts/Roobert-11-Bold")
	Art.fonts.small = gfx.font.new("fonts/Roobert-10-Bold")
	Art.fonts.tiny = gfx.font.new("fonts/Nontendo-Bold")
	Art.titleImg = gfx.image.new("images/title")
end

-- white text, left/center/right aligned (black = true for black)
function Art.text(s, x, y, font, align, black)
	font = font or Art.fonts.bold
	gfx.setImageDrawMode(black and gfx.kDrawModeFillBlack or gfx.kDrawModeFillWhite)
	local w = font:getTextWidth(s)
	if align == "center" then x = x - w // 2 elseif align == "right" then x = x - w end
	font:drawText(s, x, y)
	gfx.setImageDrawMode(gfx.kDrawModeCopy)
	return w
end

function Art.clock(secs)
	secs = math.floor(secs)
	return string.format("%d:%02d", secs // 60, secs % 60)
end

-- ------------------------------------------------------------------ layout

function Art.layout(n, cs, left, top, width, height)
	cs = cs or Const.CELL[n]
	local size = n * cs
	local x0 = (left or 0) + ((width or 240) - size) // 2
	local y0 = (top or 0) + ((height or 240) - size) // 2
	return { n = n, cs = cs, x0 = x0, y0 = y0, size = size }
end

function Art.cellXY(L, r, c) return L.x0 + (c - 1) * L.cs, L.y0 + (r - 1) * L.cs end

-- ------------------------------------------------------------------ shapes

-- a lantern on a short post, centred on (x, y), h tall; black on light,
-- or white when white = true
function Art.lantern(x, y, h, white, glow)
	local ink, paper = white and W or B, white and B or W
	local s = h / 24
	local function R(a, b, w, hh) gfx.fillRect(math.floor(x + a * s), math.floor(y + b * s), math.max(1, math.floor(w * s + 0.5)), math.max(1, math.floor(hh * s + 0.5))) end
	gfx.setColor(ink)
	-- cap and finial
	R(-1, -12, 2, 2)
	gfx.fillTriangle(math.floor(x - 6 * s), math.floor(y - 8 * s), math.floor(x + 6 * s), math.floor(y - 8 * s), math.floor(x), math.floor(y - 11 * s))
	-- the glass: a frame with a bright core
	R(-5, -8, 10, 10)
	gfx.setColor(paper)
	R(-3, -6, 6, 6)
	if glow then
		gfx.setColor(ink)
		R(-1, -5, 2, 4)
	end
	gfx.setColor(ink)
	-- base, post and foot
	R(-4, 2, 8, 2)
	R(-1, 4, 2, 6)
	R(-4, 10, 8, 2)
	gfx.setColor(W)
end

-- four short rays around a lamp
function Art.rays(x, y, r, t, color)
	gfx.setColor(color or B)
	local a0 = (t or 0) * 0.8
	for k = 0, 7 do
		local a = a0 + k * math.pi / 4
		local ca, sa = math.cos(a), math.sin(a)
		gfx.drawLine(math.floor(x + ca * r + 0.5), math.floor(y + sa * r + 0.5),
			math.floor(x + ca * (r + 3) + 0.5), math.floor(y + sa * (r + 3) + 0.5))
	end
	gfx.setColor(W)
end

function Art.cross(x, y, s, color)
	gfx.setColor(color or W)
	gfx.setLineWidth(2)
	gfx.drawLine(x - s, y - s, x + s, y + s)
	gfx.drawLine(x + s, y - s, x - s, y + s)
	gfx.setLineWidth(1)
	gfx.setColor(W)
end

-- a lamp standing in a cell: a black disc cut into its light, a white
-- lantern with a lit core inside it. Big and bold: the focal mark.
function Art.lamp(cx, cy, cs, inverse)
	local r = math.floor(cs * 0.44)
	gfx.setColor(inverse and W or B)
	gfx.fillCircleAtPoint(cx, cy, r)
	Art.lantern(cx, cy + 1, math.floor(cs * 0.72), not inverse, true)
end

-- ------------------------------------------------------------------ light

-- is cell i drawn lit? A new lamp's light runs down its streets one cell per
-- Const.SWEEP seconds; cells only that lamp lights wait their turn.
function Art.litNow(Bd, i, sweepCell, sweepT)
	if Bd.lit[i] == 0 then return false end
	if not sweepCell or Bd.lit[i] > 1 or not Bd.lamp[sweepCell] then return true end
	local r1, c1 = Board.rc(Bd, sweepCell)
	local r2, c2 = Board.rc(Bd, i)
	if r1 ~= r2 and c1 ~= c2 then return true end
	local d = math.abs(r1 - r2) + math.abs(c1 - c2)
	return sweepT >= d * Const.SWEEP
end

-- ------------------------------------------------------------------ houses

-- a house block: grey roof, a black outline; a white number plate if numbered.
-- state: nil (unnumbered), "open", "ok", "over" or "dead"
function Art.house(x, y, cs, num, state, t, windows)
	gfx.setColor(B)
	gfx.fillRect(x, y, cs, cs)
	gfx.setPattern(ROOF)
	gfx.fillRect(x + 2, y + 2, cs - 4, cs - 4)
	gfx.setColor(W)
	gfx.drawRect(x + 2, y + 2, cs - 4, cs - 4)
	if windows then
		-- the ceremony: the house's windows are lit
		local w = math.max(2, cs // 7)
		gfx.setColor(W)
		for _, o in ipairs({ { 0.3, 0.3 }, { 0.7, 0.3 }, { 0.3, 0.7 }, { 0.7, 0.7 } }) do
			gfx.fillRect(math.floor(x + cs * o[1] - w / 2), math.floor(y + cs * o[2] - w / 2), w, w)
		end
	end
	if num and num >= 0 then
		local pr = math.floor(cs * 0.34)
		local cx, cy = x + cs // 2, y + cs // 2
		local font = cs >= 30 and Art.fonts.bold or Art.fonts.small
		local s = tostring(num)
		local th = font:getHeight()
		if state == "ok" then
			-- met: a calm black plate, white number
			gfx.setColor(B)
			gfx.fillCircleAtPoint(cx, cy, pr + 1)
			gfx.setColor(W)
			gfx.drawCircleAtPoint(cx, cy, pr)
			Art.text(s, cx + 1, cy - th // 2 + 1, font, "center")
		else
			local flash = (state == "over" or state == "dead") and ((t or 0) * 6) % 2 < 1 and not Art.quiet
			gfx.setColor(B)
			gfx.fillCircleAtPoint(cx, cy, pr + 2)
			gfx.setColor(W)
			gfx.fillCircleAtPoint(cx, cy, pr + 1)
			if flash then
				gfx.setPattern(HATCH)
				gfx.fillCircleAtPoint(cx, cy, pr + 1)
				gfx.setColor(B)
				gfx.fillRect(cx - pr // 2, cy - th // 2, pr, th)
			end
			Art.text(s, cx + 1, cy - th // 2 + 1, font, "center", true)
		end
	end
	gfx.setColor(W)
end

-- ------------------------------------------------------------------ the board

-- the street cells only, dark or lit (with the light sweep), plus houses
function Art.town(Bd, L, t, sweepCell, sweepT, S, opts)
	opts = opts or {}
	local n, cs = Bd.n, L.cs
	gfx.setColor(B)
	gfx.fillRect(L.x0 - 3, L.y0 - 3, L.size + 6, L.size + 6)
	gfx.setColor(W)
	gfx.drawRect(L.x0 - 3, L.y0 - 3, L.size + 6, L.size + 6)
	for i = 1, n * n do
		local r, c = Board.rc(Bd, i)
		local x, y = Art.cellXY(L, r, c)
		if Bd.street[i] then
			if opts.allLit or Art.litNow(Bd, i, sweepCell, sweepT) then
				gfx.setPattern(LIT)
				gfx.fillRect(x + 1, y + 1, cs - 1, cs - 1)
			else
				gfx.setPattern(SPECK)
				gfx.fillRect(x + 1, y + 1, cs - 1, cs - 1)
			end
		else
			local st = nil
			if Bd.num[i] >= 0 then st = S and S.house[i] or "open" end
			Art.house(x, y, cs, Bd.num[i] >= 0 and Bd.num[i] or nil, st, t, opts.windows)
		end
	end
	gfx.setColor(W)
end

-- the lamps, dots and dead-street hatches on top of the town
function Art.marks(Bd, L, t, P)
	local cs = L.cs
	for _, i in ipairs(Bd.streets) do
		local r, c = Board.rc(Bd, i)
		local x, y = Art.cellXY(L, r, c)
		local cx, cy = x + cs // 2, y + cs // 2
		if Bd.lamp[i] then
			if P and P.flash[i] and (t * 8) % 2 < 1 then
				Art.lamp(cx, cy, cs, true)
			else
				Art.lamp(cx, cy, cs)
				if Bd.lit[i] > 1 then
					-- two lamps lighting each other (only a mangled save): hatch
					gfx.setPattern(HATCH)
					gfx.fillRect(x + 1, y + 1, cs - 1, cs - 1)
				end
			end
		elseif Bd.dot[i] then
			local d = math.max(3, cs // 8)
			if Bd.lit[i] > 0 then gfx.setColor(B) else gfx.setColor(W) end
			gfx.drawCircleAtPoint(cx, cy, d)
			gfx.drawCircleAtPoint(cx, cy, d - 1)
		elseif P and P.S.dead[i] and not Art.quiet then
			gfx.setPattern(((t * 3) % 2 < 1) and HATCH or HATCH2)
			gfx.fillRect(x + 1, y + 1, cs - 1, cs - 1)
		end
	end
	gfx.setColor(W)
end

function Art.board(P, t, frac)
	local Bd = P.B
	local n = Bd.n
	local L = Art.layout(n)
	local cs = L.cs
	Art.town(Bd, L, t, P.sweepCell, P.sweepT, P.S)
	Art.marks(Bd, L, t, P)

	-- the coach rings its house with a pulsing frame
	if P.coach == 1 and P.coachHouse and (t * 2) % 2 < 1.4 then
		local r, c = Board.rc(Bd, P.coachHouse)
		local x, y = Art.cellXY(L, r, c)
		local pr = math.floor(cs * 0.34) + 5 + math.floor((t * 4) % 4)
		gfx.setColor(B)
		gfx.setLineWidth(4)
		gfx.drawCircleAtPoint(x + cs // 2, y + cs // 2, pr)
		gfx.setColor(W)
		gfx.setLineWidth(2)
		gfx.drawCircleAtPoint(x + cs // 2, y + cs // 2, pr)
		gfx.setLineWidth(1)
	end

	local cell = Board.cell(Bd, P.r, P.c)
	local run = Board.run(Bd, cell, P.axis)

	-- the crank's street: a bold frame round the whole run, black outside and
	-- white inside, so it reads on dark and lit cells alike, over the lamps
	if run then
		local ra, ca = Board.rc(Bd, run[1])
		local rb, cb = Board.rc(Bd, run[#run])
		local xa, ya = Art.cellXY(L, ra, ca)
		local xb, yb = Art.cellXY(L, rb, cb)
		local x0, y0, x1, y1 = xa, ya, xb + cs, yb + cs
		-- black 1, white 2, black 1: one of the three always contrasts
		gfx.setColor(B)
		gfx.drawRect(x0 - 1, y0 - 1, x1 - x0 + 3, y1 - y0 + 3)
		gfx.setColor(W)
		gfx.drawRect(x0, y0, x1 - x0 + 1, y1 - y0 + 1)
		gfx.drawRect(x0 + 1, y0 + 1, x1 - x0 - 1, y1 - y0 - 1)
		gfx.setColor(B)
		gfx.drawRect(x0 + 2, y0 + 2, x1 - x0 - 3, y1 - y0 - 3)
		-- small arrows at both ends point along it
		local m = math.max(3, cs // 7)
		gfx.setColor(B)
		if P.axis == "row" then
			local cy = ya + cs // 2
			gfx.fillTriangle(x0 - 1, cy, x0 + m + 1, cy - m - 1, x0 + m + 1, cy + m + 1)
			gfx.fillTriangle(x1 + 1, cy, x1 - m - 1, cy - m - 1, x1 - m - 1, cy + m + 1)
			gfx.setColor(W)
			gfx.fillTriangle(x0 + 1, cy, x0 + m, cy - m + 1, x0 + m, cy + m - 1)
			gfx.fillTriangle(x1 - 1, cy, x1 - m, cy - m + 1, x1 - m, cy + m - 1)
		else
			local cx = xa + cs // 2
			gfx.fillTriangle(cx, y0 - 1, cx - m - 1, y0 + m + 1, cx + m + 1, y0 + m + 1)
			gfx.fillTriangle(cx, y1 + 1, cx - m - 1, y1 - m - 1, cx + m + 1, y1 - m - 1)
			gfx.setColor(W)
			gfx.fillTriangle(cx, y0 + 1, cx - m + 1, y0 + m, cx + m - 1, y0 + m)
			gfx.fillTriangle(cx, y1 - 1, cx - m + 1, y1 - m, cx + m - 1, y1 - m)
		end
		gfx.setColor(W)

		-- the crank mid-turn: a ghost lantern grows on the lamp's next cell
		if math.abs(frac) > 0.05 then
			local nc
			if Board.runLamp(Bd, run) then nc = Board.step(Bd, run, frac > 0 and 1 or -1)
			elseif not (frac < 0 and P.offRun == run) then nc = Board.enter(Bd, run, cell, frac > 0 and 1 or -1) end
			if nc and nc > 0 then
				local r, c = Board.rc(Bd, nc)
				local x, y = Art.cellXY(L, r, c)
				local g = math.floor(cs * 0.72 * math.min(1, math.abs(frac)) + 0.5)
				if g >= 6 then
					Art.lantern(x + cs // 2, y + cs // 2 + 1, g, not Art.litNow(Bd, nc, P.sweepCell, P.sweepT), false)
				end
			end
		end
	end

	-- lamps that made the dial skip or refuse blink a ring
	if (t * 10) % 2 < 1.2 then
		gfx.setLineWidth(2)
		for i in pairs(P.block) do
			local r, c = Board.rc(Bd, i)
			local x, y = Art.cellXY(L, r, c)
			gfx.setColor(B)
			gfx.drawCircleAtPoint(x + cs // 2, y + cs // 2, cs // 2 - 1)
			gfx.setColor(W)
			gfx.drawCircleAtPoint(x + cs // 2, y + cs // 2, cs // 2 + 1)
		end
		gfx.setLineWidth(1)
	end

	-- the cursor: a thick black frame, a white one inside it, and a black hair
	-- line inside that: it reads on dark streets, lit streets and houses alike
	local x, y = Art.cellXY(L, P.r, P.c)
	local p = math.floor((math.sin(t * 6) + 1) * 0.75)
	gfx.setColor(B)
	gfx.fillRect(x - 3 - p, y - 3 - p, cs + 7 + 2 * p, 3)
	gfx.fillRect(x - 3 - p, y + cs + 1 + p, cs + 7 + 2 * p, 3)
	gfx.fillRect(x - 3 - p, y - 3 - p, 3, cs + 7 + 2 * p)
	gfx.fillRect(x + cs + 1 + p, y - 3 - p, 3, cs + 7 + 2 * p)
	gfx.setColor(W)
	gfx.setLineWidth(2)
	gfx.drawRect(x - 1 - p, y - 1 - p, cs + 3 + 2 * p, cs + 3 + 2 * p)
	gfx.setLineWidth(1)
	gfx.setColor(B)
	gfx.drawRect(x + 1 - p, y + 1 - p, cs - 1 + 2 * p, cs - 1 + 2 * p)
	gfx.setColor(W)
	return L
end

-- the crank's axis as a big double arrow: along the row or the column
function Art.axisGlyph(x, y, axis)
	gfx.setColor(W)
	if axis == "row" then
		gfx.fillRect(x - 12, y - 1, 24, 3)
		gfx.fillTriangle(x - 17, y, x - 10, y - 6, x - 10, y + 6)
		gfx.fillTriangle(x + 17, y, x + 10, y - 6, x + 10, y + 6)
	else
		gfx.fillRect(x - 1, y - 12, 3, 24)
		gfx.fillTriangle(x, y - 17, x - 6, y - 10, x + 6, y - 10)
		gfx.fillTriangle(x, y + 17, x - 6, y + 10, x + 6, y + 10)
	end
end

-- ------------------------------------------------------------------ the panel lamp

-- a big street lamp: the glass fills with light from the bottom as the town
-- lights up (frac 0..1); at 1 it throws rays
function Art.bigLamp(x, y, frac, t)
	-- post
	gfx.setColor(W)
	gfx.fillRect(x - 3, y + 44, 6, 150 - 44)
	gfx.fillRect(x - 12, y + 146, 24, 6)
	gfx.fillRect(x - 8, y + 140, 16, 6)
	-- arm and cap
	gfx.fillTriangle(x - 26, y - 30, x + 26, y - 30, x, y - 46)
	gfx.fillRect(x - 2, y - 52, 4, 7)
	gfx.fillRect(x - 24, y - 30, 48, 5)
	gfx.fillRect(x - 16, y + 32, 32, 5)
	gfx.fillTriangle(x - 12, y + 37, x + 12, y + 37, x, y + 46)
	-- the glass: a frame, dark inside, light rising from the bottom
	local gx, gy, gw, gh = x - 20, y - 25, 40, 57
	gfx.drawRect(gx, gy, gw, gh)
	gfx.setColor(B)
	gfx.fillRect(gx + 2, gy + 2, gw - 4, gh - 4)
	local h = math.floor((gh - 4) * math.max(0, math.min(1, frac)) + 0.5)
	if h > 0 then
		gfx.setPattern(LIT)
		gfx.fillRect(gx + 2, gy + 2 + (gh - 4 - h), gw - 4, h)
	end
	-- the mullions
	gfx.setColor(W)
	gfx.fillRect(x - 1, gy, 2, gh)
	if frac >= 1 then
		local a0 = (t or 0) * 0.5
		for k = 0, 11 do
			local a = a0 + k * math.pi / 6
			local ca, sa = math.cos(a), math.sin(a)
			gfx.drawLine(math.floor(x + ca * 38), math.floor(y + sa * 38 + 3), math.floor(x + ca * 48), math.floor(y + sa * 48 + 3))
		end
	end
	gfx.setColor(W)
end

-- ------------------------------------------------------------------ sky and icons

local SKY = {}
for i = 1, 50 do SKY[i] = { (i * 97) % 400, (i * 53) % 240, i % 3 } end
function Art.sky(t, count, maxY)
	gfx.setColor(W)
	for i = 1, count or 50 do
		local s = SKY[i]
		if s[2] <= (maxY or 240) and (s[3] > 0 or (t * 2 + i) % 5 > 1) then
			gfx.fillRect(s[1], s[2], 1, 1)
		end
	end
end

-- tab icons: a calendar, the five districts, a medal
function Art.tabIcon(kind, x, y, on)
	gfx.setColor(W)
	if on then
		gfx.fillCircleAtPoint(x, y + 1, 13)
		gfx.setColor(B)
	end
	if kind == "daily" then
		gfx.drawRect(x - 8, y - 6, 16, 15)
		gfx.fillRect(x - 8, y - 6, 16, 4)
		gfx.fillRect(x - 3, y + 1, 6, 5)
		gfx.fillRect(x - 5, y - 9, 2, 4); gfx.fillRect(x + 3, y - 9, 2, 4)
	elseif kind == "feats" then
		gfx.drawCircleAtPoint(x, y + 2, 7)
		gfx.fillTriangle(x - 5, y - 9, x - 1, y - 9, x - 3, y - 3)
		gfx.fillTriangle(x + 1, y - 9, x + 5, y - 9, x + 3, y - 3)
		gfx.fillCircleAtPoint(x, y + 2, 3)
	elseif kind == 1 then
		-- Harbour: a boat on a wave
		gfx.fillTriangle(x - 9, y + 2, x + 9, y + 2, x + 6, y + 7)
		gfx.fillRect(x - 9, y + 2, 4, 5)
		gfx.fillRect(x, y - 9, 2, 11)
		gfx.fillTriangle(x + 2, y - 8, x + 2, y, x + 8, y)
	elseif kind == 2 then
		-- Market: a striped awning over a stall
		gfx.fillTriangle(x - 10, y - 2, x + 10, y - 2, x, y - 9)
		for k = 0, 4 do gfx.fillRect(x - 10 + k * 4, y - 2, 2, 4) end
		gfx.fillRect(x - 8, y + 2, 2, 7); gfx.fillRect(x + 6, y + 2, 2, 7)
		gfx.fillRect(x - 8, y + 5, 16, 2)
	elseif kind == 3 then
		-- Old Town: two gabled houses
		gfx.fillTriangle(x - 10, y - 1, x - 1, y - 1, x - 5, y - 8)
		gfx.fillRect(x - 9, y - 1, 7, 9)
		gfx.fillTriangle(x, y - 3, x + 10, y - 3, x + 5, y - 10)
		gfx.fillRect(x + 1, y - 3, 8, 11)
	elseif kind == 4 then
		-- Hillside: a hill with a small house on top
		gfx.fillTriangle(x - 11, y + 8, x + 11, y + 8, x, y - 2)
		gfx.fillRect(x - 3, y - 7, 6, 5)
		gfx.fillTriangle(x - 4, y - 7, x + 4, y - 7, x, y - 10)
	elseif kind == 5 then
		-- Castle Hill: a crenellated tower
		gfx.fillRect(x - 6, y - 4, 12, 13)
		for k = 0, 2 do gfx.fillRect(x - 7 + k * 5, y - 8, 3, 4) end
		gfx.setColor(on and W or B)
		gfx.fillRect(x - 2, y + 3, 4, 6)
	end
	gfx.setColor(W)
end

-- a town drawn small: houses, numbers left out below 12 px; lit when solved
function Art.miniTown(p, x0, y0, cs, solved)
	local Bd = Board.new(p)
	if solved then for _, c in ipairs(Bd.order) do Bd.lamp[c] = true end Board.relight(Bd) end
	local L = { n = Bd.n, cs = cs, x0 = x0, y0 = y0, size = Bd.n * cs }
	gfx.setColor(W)
	gfx.drawRect(x0 - 2, y0 - 2, L.size + 4, L.size + 4)
	for i = 1, Bd.n * Bd.n do
		local r, c = Board.rc(Bd, i)
		local x, y = Art.cellXY(L, r, c)
		if Bd.street[i] then
			if Bd.lit[i] > 0 then
				gfx.setPattern(LIT)
				gfx.fillRect(x, y, cs, cs)
				if Bd.lamp[i] then gfx.setColor(B); gfx.fillRect(x + cs // 2 - 1, y + 1, 2, cs - 2) end
			end
		else
			gfx.setPattern(GREY)
			gfx.fillRect(x + 1, y + 1, cs - 2, cs - 2)
			if Bd.num[i] >= 0 then
				gfx.setColor(W)
				gfx.fillRect(x + cs // 2 - 1, y + cs // 2 - 1, 3, 3)
			end
		end
	end
	gfx.setColor(W)
	return L
end

-- every town gets a street name, the same one every time
local ADJ <const> = { "Lantern", "Kettle", "Candle", "Ferry", "Copper", "Willow", "Baker's",
	"Tinker's", "Rope", "Owl", "Chapel", "Weaver's", "Mill", "Salt", "Clock", "Fiddler's", "Glass" }
local NOUN <const> = { "Row", "Lane", "Yard", "Close", "Steps", "Alley", "Square", "Walk",
	"Court", "Hill", "Wynd", "Passage", "Gate", "Quay" }
function Art.streetName(p, salt)
	local h = (p.grade * 31 + #p.order * 7 + (salt or 0) * 13 + (p.order[1] or 0) * 17)
	for k = 1, #p.cells, 5 do h = (h * 33 + p.cells:byte(k)) % 1000003 end
	return ADJ[h % #ADJ + 1] .. " " .. NOUN[(h // #ADJ) % #NOUN + 1]
end
