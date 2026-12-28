--!strict

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config.RhythmConfig)
local Types = require(Shared.Types.RhythmTypes)

export type Occurrence = {
	index: number,
	note: Types.NoteEvent,
	linked: boolean,
	status: "Pending" | "Holding" | "Hit" | "Missed",
}
local NoteTrackEngine = {}

function NoteTrackEngine.new(chart: Types.ChartData, fretted: boolean, hopoDefined: boolean?): { Occurrence }
	local entries: { Occurrence } = {}
	for index, note in chart.notes do
		local previous = chart.notes[index - 1]
		local before = chart.notes[index - 2]
		local after = chart.notes[index + 1]
		-- Charts antigos não distinguem notas normais de ligados forçados.
		local linked = fretted and previous ~= nil and previous.lane ~= note.lane
			and previous.time < note.time and (not before or before.time ~= previous.time)
			and (not after or after.time ~= note.time)
			and (note.kind == "hopo" or (not hopoDefined and note.time - previous.time <= 0.17))
		entries[index] = { index = index, note = note, linked = linked, status = "Pending" }
	end
	return entries
end

function NoteTrackEngine.finish(entry: Occurrence, status: "Hit" | "Missed", retire: (number) -> ())
	entry.status = status
	retire(entry.index)
end

-- A distância no plano é linear no tempo. A divisão pela profundidade
-- mantém notas, sustenidos e barras de compasso no mesmo ponto de fuga.
local line = 468
local horizon = line / Config.ScrollSpeed
local depth = 1.85
NoteTrackEngine.Line = line
NoteTrackEngine.Horizon = horizon

function NoteTrackEngine.project(remaining: number): (number, number)
	local t = math.clamp(1 - remaining / horizon, 0, 1)
	local scale = 1 / (1 + depth * (1 - t))
	return line * t * scale, scale
end

return table.freeze(NoteTrackEngine)
