--!strict

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config.RhythmConfig)
local Types = require(Shared.Types.RhythmTypes)

-- Cada índice representa uma nota do chart e sua próxima ocorrência absoluta.
export type Occurrence = { index: number, note: Types.NoteEvent, time: number, holding: boolean }
local NoteTrackEngine = {}

function NoteTrackEngine.new(chart: Types.ChartData): { Occurrence }
	local entries: { Occurrence } = {}
	for index, note in chart.notes do
		table.insert(entries, { index = index, note = note, time = note.time, holding = false })
	end
	return entries
end

function NoteTrackEngine.position(entry: Occurrence, now: number, line: number, visualOffsetMs: number): number
	local visualTime = now - visualOffsetMs / 1000
	return line - (entry.time - visualTime) * Config.ScrollSpeed
end

return table.freeze(NoteTrackEngine)
