--!strict

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config.RhythmConfig)
local Types = require(Shared.Types.RhythmTypes)

export type Occurrence = {
	index: number,
	note: Types.NoteEvent,
	fretted: boolean,
	chord: boolean,
	linked: boolean,
	slideStart: number?,
	carryFrom: number?,
	missedAt: number?,
	status: "Pending" | "Holding" | "Hit" | "Missed" | "Skipped",
}
local NoteTrackEngine = {}

function NoteTrackEngine.new(chart: Types.ChartData, fretted: boolean, hopoDefined: boolean?): { Occurrence }
	local entries: { Occurrence } = {}
	local group, prior = 1, 1
	for index, note in chart.notes do
		local previous = chart.notes[index - 1]
		local before = chart.notes[index - 2]
		local after = chart.notes[index + 1]
		local chord = (previous ~= nil and previous.time == note.time)
			or (after ~= nil and after.time == note.time)
		-- Charts antigos não distinguem notas normais de ligados forçados.
		local linked = fretted and previous ~= nil and previous.lane ~= note.lane
			and previous.time < note.time and (not before or before.time ~= previous.time)
			and not chord
			and (note.kind == "hopo" or (not hopoDefined and note.time - previous.time <= 0.17))
		if previous and previous.time ~= note.time then
			prior, group = group, index
		end
		-- Só uma casa nova dispara a troca. As demais precisam vir do grupo anterior.
		local carryFrom: number? = nil
		local slideStart: number? = nil
		if fretted and group > 1 and chord then
			for i = prior, group - 1 do
				if chart.notes[i].lane == note.lane then carryFrom = i end
			end
			if not carryFrom then slideStart = group end
		end
		entries[index] = {
			index = index, note = note, linked = linked, status = "Pending",
			fretted = fretted, chord = chord,
			slideStart = slideStart, carryFrom = carryFrom, missedAt = nil,
		}
	end
	return entries
end

function NoteTrackEngine.finish(entry: Occurrence, status: "Hit" | "Missed", retire: (number) -> (), now: number?)
	if status == "Missed" and entry.status == "Pending" then entry.missedAt = now end
	entry.status = status
	if status == "Hit" then retire(entry.index) end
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
