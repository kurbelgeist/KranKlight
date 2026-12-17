-- model/pilot.lua: a bot that plays a town through the real input path.
-- Plain Lua. It walks the cursor to the proof's next lamp and cranks that
-- street's lamp along to it, a detent at a time, like a person. Used by the
-- probe (every shipped town solvable through Game.tick) and by the attract
-- and poser builds.

Pilot = {}

-- speed: degrees of crank per frame; pause: seconds between cursor moves;
-- think: seconds spent looking before each new lamp (a person deducing)
function Pilot.new(speed, pause, think)
	return { speed = speed or 15, pause = pause or 0.1, think = think or 0, wait = 0, frames = 0 }
end

function Pilot.input(P, G, dt)
	local inp = { crank = 0 }
	P.frames = P.frames + 1
	if G.state ~= "play" then return inp end
	local S = G.play
	local B = S.B
	local want = Board.hintCell(B)
	if not want then return inp end
	P.wait = P.wait - dt
	if want ~= P.want then P.want = want; P.wait = math.max(P.wait, P.think) end
	local cur = Board.cell(B, S.r, S.c)
	local run = Board.run(B, cur, S.axis)
	local inRun = run and Board.pos(run, want) > 0
	if not inRun then
		if P.wait > 0 then return inp end
		P.wait = P.pause
		local wr, wc = Board.rc(B, want)
		if S.r ~= wr then
			if S.r < wr then inp.downP = true else inp.upP = true end
		elseif S.c < wc then inp.rightP = true
		else inp.leftP = true end
		return inp
	end
	if B.lamp[want] then return inp end
	if not B.sol[want] then inp.hint = true; return inp end -- a wrong lamp left: ask the proof
	-- the wanted cell is closed (a wrong lamp lights it, or a dot): ask the proof
	if not Board.open(B, want, Board.runLamp(B, run)) then inp.hint = true; return inp end
	local lamp = Board.runLamp(B, run)
	-- an empty street: the first detent puts a lamp at the cursor (or the next
	-- open cell that way), so crank from the cursor towards the wanted cell
	local lp = lamp and Board.pos(run, lamp) or Board.pos(run, cur)
	local wp = Board.pos(run, want)
	if lp == wp and not lamp then inp.crank = P.speed return inp end
	inp.crank = (lp < wp) and P.speed or -P.speed
	return inp
end
