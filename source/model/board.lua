-- model/board.lua: the rules of one town. Plain Lua, no playdate.
--
-- Cells are row-major, 1-based: cell = (r - 1) * n + c. A cell is a street
-- (B.street[i]) or a house; a house may carry a number (B.num[i], -1 if
-- none): exactly that many lamps stand next to it. A lamp lights its own cell
-- and every street along its row and column up to the next house. The goal:
-- every street lit, no lamp lighting another, every number met.
--
-- A run is a straight street between houses (or the edge). A run holds at
-- most one lamp: two would light each other. The crank slides the lamp of
-- the cursor's run along it, one legal cell per detent.

Board = {}

function Board.new(p)
	local n = p.n
	local N = n * n
	local B = {
		n = n, p = p, street = {}, num = {}, lamp = {}, dot = {}, sol = {}, order = {},
		lit = {}, rowrun = {}, colrun = {}, reach = {}, houses = {}, streets = {},
	}
	for i = 1, N do
		local ch = p.cells:sub(i, i)
		B.street[i] = ch == "."
		B.num[i] = tonumber(ch) or -1
		B.lamp[i], B.dot[i], B.sol[i], B.lit[i] = false, false, false, 0
		if B.street[i] then B.streets[#B.streets + 1] = i
		elseif B.num[i] >= 0 then B.houses[#B.houses + 1] = i end
	end
	for k, c in ipairs(p.order) do B.order[k] = c; B.sol[c] = true end
	-- runs: row runs left to right, column runs top to bottom
	for r = 1, n do
		local c = 1
		while c <= n do
			if B.street[(r - 1) * n + c] then
				local run = {}
				while c <= n and B.street[(r - 1) * n + c] do run[#run + 1] = (r - 1) * n + c; c = c + 1 end
				for _, j in ipairs(run) do B.rowrun[j] = run end
			else
				c = c + 1
			end
		end
	end
	for c = 1, n do
		local r = 1
		while r <= n do
			if B.street[(r - 1) * n + c] then
				local run = {}
				while r <= n and B.street[(r - 1) * n + c] do run[#run + 1] = (r - 1) * n + c; r = r + 1 end
				for _, j in ipairs(run) do B.colrun[j] = run end
			else
				r = r + 1
			end
		end
	end
	for _, i in ipairs(B.streets) do
		local seen, out = {}, {}
		for _, run in ipairs({ B.rowrun[i], B.colrun[i] }) do
			for _, j in ipairs(run) do if not seen[j] then seen[j] = true; out[#out + 1] = j end end
		end
		B.reach[i] = out -- every cell that could light i, i itself included
	end
	return B
end

function Board.rc(B, cell) return (cell - 1) // B.n + 1, (cell - 1) % B.n + 1 end
function Board.cell(B, r, c) return (r - 1) * B.n + c end

-- the orthogonal neighbours of a cell
function Board.adj(B, i)
	local n = B.n
	local r, c = Board.rc(B, i)
	local out = {}
	if r > 1 then out[#out + 1] = i - n end
	if r < n then out[#out + 1] = i + n end
	if c > 1 then out[#out + 1] = i - 1 end
	if c < n then out[#out + 1] = i + 1 end
	return out
end

-- recount the light on every street (a lamp counts once for its own cell)
function Board.relight(B)
	for _, i in ipairs(B.streets) do B.lit[i] = 0 end
	for _, i in ipairs(B.streets) do
		if B.lamp[i] then
			for _, j in ipairs(B.reach[i]) do B.lit[j] = B.lit[j] + 1 end
		end
	end
end

function Board.run(B, i, axis)
	if not B.street[i] then return nil end
	return axis == "col" and B.colrun[i] or B.rowrun[i]
end

-- the lamp standing in a run, or nil
function Board.runLamp(B, run)
	for _, j in ipairs(run) do if B.lamp[j] then return j end end
	return nil
end

-- the lamps (other than `except`) that light cell i
function Board.seers(B, i, except)
	local out = {}
	if not B.street[i] then return out end
	for _, j in ipairs(B.reach[i]) do
		if j ~= except and j ~= i and B.lamp[j] then out[#out + 1] = j end
	end
	return out
end

-- may a lamp stand on cell i once `moving` (a lamp in i's run, or nil) is
-- lifted? Not lit by any other lamp, not dotted. Numbers are not checked:
-- they are the puzzle.
function Board.open(B, i, moving)
	if not B.street[i] or B.dot[i] then return false end
	local l = B.lit[i]
	if moving and B.lamp[moving] then l = l - 1 end -- the moving lamp lights its whole run
	if B.lamp[i] and i ~= moving then return false end
	return l == 0
end

-- the dial: "no lamp" (0) at the start of the run, then every open cell in
-- run order. Returns the next cell in direction dir, 0 for "no lamp", or nil
-- at an end.
function Board.step(B, run, dir)
	local cur = Board.runLamp(B, run)
	local pos = 0
	if cur then for k, j in ipairs(run) do if j == cur then pos = k end end end
	if dir > 0 then
		for k = pos + 1, #run do
			if Board.open(B, run[k], cur) then return run[k] end
		end
		return nil
	end
	if pos == 0 then return nil end
	for k = pos - 1, 1, -1 do
		if Board.open(B, run[k], cur) then return run[k] end
	end
	return 0
end

-- an empty street's first detent: the cursor's cell if it is open, else the
-- nearest open cell from it in direction dir. nil if there is none.
function Board.enter(B, run, cursor, dir)
	local k = Board.pos(run, cursor)
	if k == 0 then k = dir > 0 and 1 or #run end
	if Board.open(B, run[k], nil) then return run[k] end
	local j = k + dir
	while j >= 1 and j <= #run do
		if Board.open(B, run[j], nil) then return run[j] end
		j = j + dir
	end
	return nil
end

-- the lamps that made the dial skip cells of the run between positions lo and hi
function Board.blockers(B, run, lo, hi, moving)
	local seen, out = {}, {}
	for k = lo + 1, hi - 1 do
		local j = run[k]
		if j then
			for _, s in ipairs(Board.seers(B, j, moving)) do
				-- lamps in the run itself light everything in it; only cross lamps block
				local inRun = false
				for _, x in ipairs(run) do if x == s then inRun = true end end
				if not inRun and not seen[s] then seen[s] = true; out[#out + 1] = s end
			end
		end
	end
	return out
end

function Board.pos(run, cell)
	for k, j in ipairs(run) do if j == cell then return k end end
	return 0
end

function Board.setLamp(B, i, on)
	B.lamp[i] = on
	if on then B.dot[i] = false end
	Board.relight(B)
end

-- move the run's lamp to cell `to` (0 = take it down)
function Board.slide(B, run, to)
	local cur = Board.runLamp(B, run)
	if cur then B.lamp[cur] = false end
	if to and to > 0 then B.lamp[to] = true; B.dot[to] = false end
	Board.relight(B)
end

function Board.toggleDot(B, i)
	if not B.street[i] or B.lamp[i] then return nil end
	B.dot[i] = not B.dot[i]
	return B.dot[i]
end

-- lamps next to a house
function Board.lampsAt(B, h)
	local k = 0
	for _, j in ipairs(Board.adj(B, h)) do if B.lamp[j] then k = k + 1 end end
	return k
end

local function full(B, h) return B.num[h] >= 0 and Board.lampsAt(B, h) >= B.num[h] end

-- could cell j still take a lamp? a dark street with no full house beside it
function Board.canTake(B, j)
	if not B.street[j] or B.lamp[j] or B.lit[j] > 0 then return false end
	for _, h in ipairs(Board.adj(B, j)) do
		if full(B, h) then return false end
	end
	return true
end

-- "ok" (met), "over" (too many lamps), "open" (short, room left) or "dead"
-- (short, and not enough cells left beside it that could take a lamp)
function Board.houseState(B, h)
	local lamps, room = 0, 0
	for _, j in ipairs(Board.adj(B, h)) do
		if B.lamp[j] then lamps = lamps + 1
		elseif B.street[j] and B.lit[j] == 0 then
			local blocked = false
			for _, h2 in ipairs(Board.adj(B, j)) do
				if h2 ~= h and full(B, h2) then blocked = true end
			end
			if not blocked then room = room + 1 end
		end
	end
	if lamps > B.num[h] then return "over" end
	if lamps == B.num[h] then return "ok" end
	return (lamps + room >= B.num[h]) and "open" or "dead"
end

-- a dark street nothing can light any more
function Board.darkDead(B, i)
	if not B.street[i] or B.lit[i] > 0 then return false end
	for _, j in ipairs(B.reach[i]) do
		if Board.canTake(B, j) then return false end
	end
	return true
end

-- two lamps lighting each other (never made by the controls; a mangled save could)
function Board.clashing(B, i) return B.lamp[i] and B.lit[i] > 1 end

function Board.states(B)
	-- badSet names every mistake ("over:12", "short:12", "dark:30") so a new
	-- mistake can be told from an old one
	local S = { house = {}, dead = {}, bad = 0, badSet = {} }
	for _, h in ipairs(B.houses) do
		local st = Board.houseState(B, h)
		S.house[h] = st
		if st == "over" or st == "dead" then S.bad = S.bad + 1; S.badSet[st .. ":" .. h] = true end
	end
	for _, i in ipairs(B.streets) do
		if Board.darkDead(B, i) then S.dead[i] = true; S.bad = S.bad + 1; S.badSet["dark:" .. i] = true end
	end
	return S
end

function Board.dark(B)
	local k = 0
	for _, i in ipairs(B.streets) do if B.lit[i] == 0 then k = k + 1 end end
	return k
end

function Board.lamps(B)
	local k = 0
	for _, i in ipairs(B.streets) do if B.lamp[i] then k = k + 1 end end
	return k
end

-- solved = every street lit, no two lamps lighting each other, every number met.
-- Checked by the rules; it agrees with the stored answer (proved unique).
function Board.solved(B)
	for _, i in ipairs(B.streets) do
		if B.lit[i] == 0 then return false end
		if B.lamp[i] and B.lit[i] > 1 then return false end
	end
	for _, h in ipairs(B.houses) do
		if Board.lampsAt(B, h) ~= B.num[h] then return false end
	end
	return true
end

-- the next lamp of the proof not yet standing
function Board.hintCell(B)
	for _, c in ipairs(B.order) do
		if not B.lamp[c] then return c end
	end
	-- every answer lamp stands: a wrong lamp is left; the first one
	for _, i in ipairs(B.streets) do
		if B.lamp[i] and not B.sol[i] then return i end
	end
	return nil
end

-- apply the hint: the proof's next lamp goes up, and wrong lamps that would
-- light it (or stand next to it on a number it overfills) come down first.
-- If every answer lamp stands, the hint takes a wrong lamp down instead.
function Board.applyHint(B, c)
	local cleared = {}
	if B.lamp[c] and not B.sol[c] then
		B.lamp[c] = false
		Board.relight(B)
		return cleared, false
	end
	for _, j in ipairs(B.reach[c]) do
		if j ~= c and B.lamp[j] then B.lamp[j] = false; cleared[#cleared + 1] = j end
	end
	B.dot[c] = false
	B.lamp[c] = true
	-- a numbered house beside it that now has too many loses a wrong one
	for _, h in ipairs(Board.adj(B, c)) do
		for _, j in ipairs(Board.adj(B, h)) do
			if B.num[h] >= 0 and Board.lampsAt(B, h) > B.num[h] and B.lamp[j] and not B.sol[j] then
				B.lamp[j] = false; cleared[#cleared + 1] = j
			end
		end
	end
	Board.relight(B)
	return cleared, true
end

function Board.reset(B)
	for i = 1, B.n * B.n do B.lamp[i] = false; B.dot[i] = false end
	Board.relight(B)
end
