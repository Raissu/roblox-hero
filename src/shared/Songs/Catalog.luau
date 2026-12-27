--!strict

local Demo = require(script.Parent.DemoChart)
local Types = require(script.Parent.Parent.Types.RhythmTypes)

export type Song = { read id: string, read title: string, read speed: number, read chart: Types.ChartData }

-- Três arranjos sobre os cinco canais de teste. A velocidade altera áudio e chart juntos.
local function arrange(id: string, title: string, speed: number, lanes: { number }): Song
	local notes: { Types.NoteEvent } = {}
	for _, note in Demo.notes do
		table.insert(notes, table.freeze({
			time = note.time / speed,
			duration = note.duration / speed,
			lane = lanes[note.lane],
			kind = note.kind,
		}))
	end
	local chart: Types.ChartData = table.freeze({
		trackId = id, duration = Demo.duration / speed, notes = table.freeze(notes),
	})
	return table.freeze({ id = id, title = title, speed = speed, chart = chart })
end

local songs = {
	arrange("forge", "FORNALHA", 1, { 1, 2, 3, 4, 5 }),
	arrange("steel", "AÇO FRIO", 0.8, { 5, 4, 3, 2, 1 }),
	arrange("rush", "ALTA TENSÃO", 1.2, { 3, 1, 5, 2, 4 }),
}
local byId: { [string]: Song } = {}
for _, song in songs do
	byId[song.id] = song
end

return table.freeze({ Songs = table.freeze(songs), ById = table.freeze(byId) })
