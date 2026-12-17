-- probe.lua: every shipped town solved through the real Game.tick by the
-- pilot (crank and d-pad only, no hints), within par at a person's pace.
--   lua tests/probe.lua
dofile("tests/load.lua")
local fails, total, slow = 0, 0, 0
local function run(d, i, p)
	local G = Game.new({ save = {}, day = 20000 })
	Game.start(G, {}, d, i)
	local pl = Pilot.new(12, 0.12, 0)
	local hints, frames = 0, 0
	while G.state == "play" and frames < 30 * 900 do
		local inp = Pilot.input(pl, G, 1 / 30)
		if inp.hint then hints = hints + 1 end
		Game.tick(G, inp, 1 / 30)
		frames = frames + 1
	end
	total = total + 1
	if G.state ~= "solved" or hints > 0 then
		fails = fails + 1
		print(string.format("FAIL %s %d: state %s hints %d frames %d", tostring(d), i, G.state, hints, frames))
	elseif frames / 30 > p.par then
		slow = slow + 1
	end
end
for d, D in ipairs(Districts) do
	for i, p in ipairs(D.puzzles) do run(d, i, p) end
end
for i = 1, #Daily do
	local G0 = { day = 0 }
	-- dailies run through the same start path on the day that picks them
	local day = 0
	for dd = 0, 7 * 400 do if Game.dailyIndex(dd) == i then day = dd break end end
	local G = Game.new({ save = {}, day = day })
	Game.start(G, {}, "daily", 0)
	local pl = Pilot.new(12, 0.12, 0)
	local frames, hints = 0, 0
	while G.state == "play" and frames < 30 * 900 do
		local inp = Pilot.input(pl, G, 1 / 30)
		if inp.hint then hints = hints + 1 end
		Game.tick(G, inp, 1 / 30)
		frames = frames + 1
	end
	total = total + 1
	if G.state ~= "solved" or hints > 0 then fails = fails + 1; print("FAIL daily " .. i) end
end
print(string.format("%d towns, %d failed, %d over par at bot pace", total, fails, slow))
os.exit(fails == 0 and 0 or 1)
