--!strict

local Audio = require(script.Parent.Parent.Types.AudioTypes)
local Rhythm = require(script.Parent.Parent.Types.RhythmTypes)
local JetPilot = require(script.Parent.JetPilot)

export type Song = Audio.TrackConfig & {
	read charts: typeof(JetPilot.charts),
	read tempo: { Rhythm.Tempo },
}

local jet: Song = {
	id = JetPilot.id,
	title = "Jet Pilot",
	artist = "System Of A Down",
	durationSeconds = JetPilot.duration,
	looping = false,
	tempo = JetPilot.tempo,
	charts = JetPilot.charts,
	stems = table.freeze({
		Guitar = "rbxassetid://140704063511388",
		Bass = "rbxassetid://74276979360704",
		Drums = "rbxassetid://133184222252861",
		Backing = "rbxassetid://101973932132693",
	}),
}
local songs: { Song } = { table.freeze(jet) }
local byId: { [string]: Song } = {}
for _, song in songs do
	byId[song.id] = song
end

local function chartFor(song: Song, instrument: Audio.Instrument): Rhythm.ChartData
	if instrument == "Guitar" then
		return song.charts.Guitar
	elseif instrument == "Bass" then
		return song.charts.Bass
	end
	return song.charts.Drums
end

-- As mudanças podem cair entre duas batidas. Preserve a fase fracionária.
local function tempoAt(song: Song, time: number): Rhythm.Tempo
	local map = song.tempo
	local low, high = 1, #map
	while low < high do
		local mid = math.ceil((low + high) / 2)
		if map[mid].time <= time then
			low = mid
		else
			high = mid - 1
		end
	end
	return map[low]
end

return table.freeze({ Songs = table.freeze(songs), ById = table.freeze(byId), ChartFor = chartFor, TempoAt = tempoAt })
