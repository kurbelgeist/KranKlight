-- model/store.lua: the one persistence module (datastore). Records per town,
-- the daily streak, feats, lamps slid, the towns in progress, the crank preset
-- and the music switch. Everything read back is checked: a partial or old
-- save must never reach the game as a nil it will index.
Store = {}

local function num(x, d) return tonumber(x) or d end

function Store.load()
	local d = playdate.datastore.read("kranklight")
	if type(d) ~= "table" then d = {} end
	local solved = {}
	if type(d.solved) == "table" then
		for k, r in pairs(d.solved) do
			if type(k) == "string" and type(r) == "table" and tonumber(r.t) and tonumber(r.s) then
				solved[k] = { t = tonumber(r.t), s = tonumber(r.s) }
			end
		end
	end
	local dl = type(d.daily) == "table" and d.daily or {}
	local feats = {}
	if type(d.feats) == "table" then for k, v in pairs(d.feats) do if v == true then feats[k] = true end end end
	-- unfinished towns: lamp and dot lists must be strings, numbers numbers
	local wip = {}
	if type(d.wip) == "table" then
		for k, c in pairs(d.wip) do
			if type(k) == "string" and type(c) == "table" then
				wip[k] = {
					lamps = type(c.lamps) == "string" and c.lamps or "",
					dots = type(c.dots) == "string" and c.dots or "",
					time = tonumber(c.time) or 0, hints = tonumber(c.hints) or 0, seq = tonumber(c.seq) or 0,
				}
			end
		end
	end
	return {
		solved = solved, feats = feats, slides = num(d.slides, 0), wip = wip, wipSeq = num(d.wipSeq, 0),
		daily = { last = num(dl.last, -1), streak = num(dl.streak, 0), best = num(dl.best, 0) },
		preset = Const.PRESETS[d.preset] and d.preset or Const.PRESET_DEFAULT,
		music = d.music ~= false,
	}
end

function Store.save(s)
	playdate.datastore.write({
		solved = s.solved, daily = s.daily, feats = s.feats, slides = s.slides, wip = s.wip, wipSeq = s.wipSeq,
		preset = s.preset, music = s.music,
	}, "kranklight")
end
