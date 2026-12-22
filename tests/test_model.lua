-- test_model.lua: the rules of a town (model/board.lua). No stub.
--   lua tests/test_model.lua
dofile("tests/load.lua")
local passes, fails = 0, 0
local function ok(c, m) if c then passes = passes + 1 else fails = fails + 1; print("FAIL: " .. m) end end

local function all()
	local out = {}
	for d, D in ipairs(Districts) do for i, p in ipairs(D.puzzles) do out[#out + 1] = { p = p, name = D.name .. " " .. i } end end
	for i, p in ipairs(Daily) do out[#out + 1] = { p = p, name = "daily " .. i } end
	return out
end

-- every stored answer is a valid answer by the Lua rules, and building it in
-- proof order never reads wrong: no house over or short, no street stuck dark
local count, falseAlarm = 0, 0
for _, e in ipairs(all()) do
	local B = Board.new(e.p)
	ok(#B.order > 0 and #B.houses > 0, e.name .. ": has lamps and numbers")
	for _, c in ipairs(B.order) do
		ok(B.street[c], e.name .. ": answer lamp on a street")
		ok(B.lit[c] == 0, e.name .. ": answer lamp never already lit when placed")
		Board.setLamp(B, c, true)
		local S = Board.states(B)
		if S.bad > 0 then falseAlarm = falseAlarm + 1 end
	end
	ok(Board.solved(B), e.name .. ": the answer solves it")
	ok(Board.dark(B) == 0, e.name .. ": every street lit")
	count = count + 1
end
ok(falseAlarm == 0, "building answers in proof order never shows a wrong house or street (" .. falseAlarm .. ")")
ok(count == 263, "263 towns checked (" .. count .. ")")

-- a hand-made town for the dial
--   . . . # .
--   . 1 . . .
--   . . . . .
--   # . . 0 .
--   . . . . .
local T = Board.new({ n = 5, cells = "...#." .. ".1..." .. "....." .. "#..0." .. ".....", order = { 1 } })
ok(#T.streets == 21 and #T.houses == 2, "streets and numbered houses parsed")
local row1 = Board.run(T, 1, "row")
ok(#row1 == 3 and row1[1] == 1 and row1[3] == 3, "row 1's first street runs to the house")
ok(#Board.run(T, 5, "row") == 1, "a one-cell run past the house")
local col1 = Board.run(T, 1, "col")
ok(#col1 == 3, "column 1 runs down to the house at row 4")
ok(Board.step(T, row1, 1) == 1, "from no lamp the dial goes to the first cell")
ok(Board.step(T, row1, -1) == nil, "and refuses below no lamp")
Board.slide(T, row1, 1)
ok(T.lamp[1] and T.lit[2] == 1 and T.lit[11] == 1 and T.lit[16] == 0, "a lamp lights its row and column up to the houses")
ok(Board.step(T, row1, 1) == 2, "the dial slides on along the street")
ok(Board.step(T, row1, -1) == 0, "back past the first cell takes it down")
-- a cross lamp closes cells of the run: the dial skips them, and names the lamp
Board.slide(T, row1, 0)
Board.setLamp(T, 12, true)  -- (3,2): lights column 2 up to the "1" at (2,2)? no: (2,2) is the house, so rows 3..5 of col 2
Board.setLamp(T, 12, false)
Board.setLamp(T, 7, false)
Board.setLamp(T, 22, true)  -- (5,2): lights column 2 from row 3 down, and row 5
local row3 = Board.run(T, 11, "row")
ok(#row3 == 5, "row 3 is a full street")
ok(Board.step(T, row3, 1) == 11, "the dial starts at (3,1)")
Board.slide(T, row3, 11)
ok(Board.step(T, row3, 1) == 13, "and skips (3,2), which the lamp at (5,2) lights")
local bl = Board.blockers(T, row3, 1, 3, 11)
ok(#bl == 1 and bl[1] == 22, "the skipped cell names the lamp that closed it")
-- dots are skipped too
T.dot[13] = true
ok(Board.step(T, row3, 1) == 14, "the dial skips a dotted cell")
T.dot[13] = false
Board.reset(T)
-- the houses
Board.setLamp(T, 2, true)   -- above the "1"
ok(Board.houseState(T, 7) == "ok", "a 1 with one lamp beside it is met")
Board.setLamp(T, 8, true)   -- right of the "1"? (2,3) is lit by (1,2)? no: column 3 vs 2; row 2 run from col 3
ok(Board.houseState(T, 7) == "over", "a second lamp overfills it")
ok(Board.states(T).bad >= 1, "and counts as a wrong house")
Board.reset(T)
-- a "0" next to lamps that hem in a dark street
local Z = Board.new({ n = 3, cells = ".0..#....", order = { 1 } })
--  . 0 .
--  . # .
--  . . .
Board.setLamp(Z, 3, false)
ok(Board.houseState(Z, 2) == "ok", "a 0 with no lamps is met")
ok(not Board.canTake(Z, 1), "a cell beside a met 0 cannot take a lamp")
ok(Board.darkDead(Z, 1) == false, "(1,1) can still be lit from the column")

-- hints finish every town from empty, and from a town strewn with wrong lamps
for _, e in ipairs(all()) do
	local B = Board.new(e.p)
	-- strew legal wrong lamps
	for _, i in ipairs(B.streets) do
		if not B.sol[i] and B.lit[i] == 0 and (i * 7) % 5 == 0 then Board.setLamp(B, i, true) end
	end
	local k, over = 0, 0
	while not Board.solved(B) and k < 200 do
		local c = Board.hintCell(B)
		if not c then break end
		Board.applyHint(B, c)
		for _, h in ipairs(Board.adj(B, c)) do
			if B.num[h] >= 0 and Board.lampsAt(B, h) > B.num[h] then over = over + 1 end
		end
		k = k + 1
	end
	ok(Board.solved(B), e.name .. ": hints finish it from a wrong start")
	ok(over == 0, e.name .. ": no hint overfills a house beside it")
end

-- the solver never sees two lamps share a run
for _, e in ipairs(all()) do
	local B = Board.new(e.p)
	for _, c in ipairs(B.order) do B.lamp[c] = true end
	Board.relight(B)
	for _, c in ipairs(B.order) do ok(B.lit[c] == 1, e.name .. ": answer lamps never light each other") end
end

print(passes .. " passed, " .. fails .. " failed")
os.exit(fails == 0 and 0 or 1)
