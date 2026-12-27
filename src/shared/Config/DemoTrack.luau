--!strict

local AudioTypes = require(script.Parent.Parent.Types.AudioTypes)

-- Sinais de teste independentes da Creator Store. Todos usam os primeiros 12 s.
local track: AudioTypes.TrackConfig = {
	id = "DemoTrack",
	title = "Soundcheck",
	durationSeconds = 12,
	chartOffsetSeconds = 0,
	stems = table.freeze({
		Guitar = "rbxassetid://9114245063", -- Electric Hum
		Bass = "rbxassetid://9119386571", -- Engine Idle
		Drums = "rbxassetid://9113138035", -- Applause Tight
		Vocals = "rbxassetid://9112766176", -- Crowd Cheer
		Backing = "rbxassetid://7127218501", -- Light Rain
	}),
}

return table.freeze(track)
