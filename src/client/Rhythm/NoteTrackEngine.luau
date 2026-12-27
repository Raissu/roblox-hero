--!strict

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config.RhythmConfig)
local Types = require(Shared.Types.RhythmTypes)

export type Occurrence = {
	index: number,
	note: Types.NoteEvent,
	status: "Pending" | "Holding" | "Hit" | "Missed",
}
local NoteTrackEngine = {}

function NoteTrackEngine.new(chart: Types.ChartData): { Occurrence }
	local entries: { Occurrence } = {}
	for index, note in chart.notes do
		entries[index] = { index = index, note = note, status = "Pending" }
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
