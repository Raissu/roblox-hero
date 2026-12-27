--!strict

local Shared = script.Parent.Parent
local Types = require(Shared.Types.RhythmTypes)
local track = require(Shared.Config.DemoTrack)
local notes: { Types.NoteEvent } = {}

-- Seis compassos em 4/4 a 120 BPM. Tempos em segundos a partir do loop.
local function note(time: number, lane: number, duration: number?, kind: "hopo"?)
	assert(lane >= 1 and lane <= 5 and lane % 1 == 0)
	assert(time + (duration or 0) < track.durationSeconds)
	local event: Types.NoteEvent = {
		time = time,
		lane = lane,
		duration = duration or 0,
		kind = kind or "normal",
	}
	table.insert(notes, table.freeze(event))
end

note(0.5, 1)
note(1, 2)
note(1.5, 3)

note(2, 4)
note(2.5, 5)
note(3, 2)
note(3, 4)
note(3.5, 3)

note(4, 1, 1.5)
note(4.5, 4)
note(5, 5)
note(5.5, 3)

note(6, 2)
note(6.25, 3, nil, "hopo")
note(6.5, 4, nil, "hopo")
note(7, 1)
note(7, 5)
note(7.5, 3)

note(8, 2, 1)
note(8, 4, 1)
note(9.25, 5)
note(9.5, 4, nil, "hopo")
note(9.75, 3, nil, "hopo")

note(10, 1)
note(10, 3)
note(10.5, 2)
note(11, 4, 0.5)

local chart: Types.ChartData = {
	trackId = track.id,
	duration = track.durationSeconds,
	notes = table.freeze(notes),
}

return table.freeze(chart)
