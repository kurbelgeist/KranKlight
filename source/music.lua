-- music.lua: one loop per state (SKILL §8), all in G major at Const.BPM, a
-- lamplighter's waltz in 3/4 on playdate.sound.sequence. Patterns are plain
-- tables of {step, midi, length} in 16ths (12 steps a bar), built below from
-- chord lists. The play loop is quiet, sparse and long, so a person can think
-- over it for twenty minutes.

local snd <const> = playdate.sound

Music = {}

local STEPS_PER_S <const> = Const.BPM / 60 * 4
local BAR <const> = 12
-- chords: bass note and two pad notes
local CH <const> = {
	G = { 43, 59, 62 }, Em = { 40, 59, 64 }, C = { 48, 60, 64 }, D = { 50, 62, 66 }, Am = { 45, 60, 64 },
}

-- an oom-pah-pah waltz: bass on one, the pad chord on two and three
local function waltz(chords, padLen)
	local bass, pad = {}, {}
	for k, name in ipairs(chords) do
		local c, s = CH[name], (k - 1) * BAR + 1
		bass[#bass + 1] = { s, c[1], 3 }
		if padLen then
			pad[#pad + 1] = { s, c[2], padLen }; pad[#pad + 1] = { s, c[3], padLen }
		else
			for _, b in ipairs({ 5, 9 }) do
				pad[#pad + 1] = { s + b - 1, c[2], 3 }; pad[#pad + 1] = { s + b - 1, c[3], 3 }
			end
		end
	end
	return bass, pad
end

local function pattern(chords, lead, padLen, hat)
	local bass, pad = waltz(chords, padLen)
	return { len = #chords * BAR, bass = bass, pad = pad, lead = lead, hat = hat or {} }
end

local PATTERNS = {
	-- the title: a music-box tune over the waltz, lamps coming on one by one
	title = pattern({ "G", "Em", "C", "D", "G", "Em", "C", "G" }, {
		{ 1, 71, 4 }, { 5, 74, 4 }, { 9, 79, 4 }, { 13, 76, 8 }, { 21, 74, 4 },
		{ 25, 72, 4 }, { 29, 76, 4 }, { 33, 79, 4 }, { 37, 78, 8 }, { 45, 74, 4 },
		{ 49, 71, 4 }, { 53, 74, 4 }, { 57, 83, 4 }, { 61, 81, 6 }, { 67, 79, 2 }, { 69, 76, 4 },
		{ 73, 76, 4 }, { 77, 74, 4 }, { 81, 72, 4 }, { 85, 71, 10 },
	}, nil, { 1, 25, 49, 73 }),
	-- play: long and sparse, held chords, a phrase every few bars
	play = pattern({ "G", "G", "Em", "Em", "C", "C", "D", "D", "G", "G", "Em", "Am", "C", "D", "G", "G" }, {
		{ 13, 79, 4 }, { 17, 76, 4 }, { 21, 74, 8 },
		{ 61, 72, 4 }, { 65, 74, 4 }, { 69, 76, 8 },
		{ 109, 79, 4 }, { 113, 81, 4 }, { 117, 83, 8 },
		{ 157, 81, 4 }, { 161, 79, 4 }, { 165, 74, 4 }, { 169, 71, 10 },
	}, 10, { 1, 49, 97, 145 }),
	-- the ceremony: a short bright turn that loops softly under the stamp
	solved = pattern({ "G", "C", "D", "G" }, {
		{ 1, 74, 2 }, { 3, 79, 2 }, { 5, 83, 4 }, { 13, 84, 2 }, { 15, 83, 2 }, { 17, 79, 4 },
		{ 25, 81, 2 }, { 27, 83, 2 }, { 29, 86, 4 }, { 37, 91, 10 },
	}, nil, { 1, 13, 25, 37 }),
}

local seqs, current = {}, nil
Music.enabled = true

local function instrument(wave, a, d, s, r, vol, voices)
	local inst = snd.instrument.new()
	for _ = 1, voices or 1 do
		local syn = snd.synth.new(wave)
		syn:setADSR(a, d, s, r)
		syn:setVolume(vol)
		inst:addVoice(syn)
	end
	return inst
end

local function track(inst, notes, drum)
	local t = snd.track.new()
	t:setInstrument(inst)
	for _, n in ipairs(notes) do
		if drum then t:addNote(n, drum, 1, 1) else t:addNote(n[1], n[2], n[3], 1) end
	end
	return t
end

function Music.init()
	local bassI = instrument(snd.kWaveTriangle, 0.01, 0.3, 0.3, 0.25, 0.42)
	local leadI = instrument(snd.kWaveSine, 0.005, 0.35, 0.2, 0.35, 0.3)
	local hatI = instrument(snd.kWaveNoise, 0.001, 0.02, 0, 0.01, 0.05)
	for name, p in pairs(PATTERNS) do
		local s = snd.sequence.new()
		local padI = instrument(snd.kWaveSine, 0.05, 0.4, 0.4, 0.5, 0.12, 2) -- two voices: chords
		s:addTrack(track(bassI, p.bass))
		s:addTrack(track(padI, p.pad))
		s:addTrack(track(leadI, p.lead))
		s:addTrack(track(hatI, p.hat, 90))
		s:setTempo(STEPS_PER_S)
		s:setLoops(1, p.len, 0)
		seqs[name] = s
	end
end

function Music.play(name)
	if name == current or not seqs[name] then return end
	if current then seqs[current]:stop() end
	current = name
	if Music.enabled then seqs[name]:play() end
end

function Music.setEnabled(on)
	Music.enabled = on
	if current then
		if on then seqs[current]:play() else seqs[current]:stop() end
	end
end

function Music.current() return current end
Music.PATTERNS = PATTERNS
