--!strict

local HttpService = game:GetService("HttpService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Types = require(Shared.Types.LobbyTypes)
local Catalog = require(Shared.Songs.Catalog)
local MusicClockService = {}

function MusicClockService.start(song: string): Types.Clock
	return table.freeze({
		id = HttpService:GenerateGUID(false),
		song = song,
		start = workspace:GetServerTimeNow() + 3,
		duration = Catalog.ById[song].durationSeconds,
	})
end

return table.freeze(MusicClockService)
