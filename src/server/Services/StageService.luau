--!strict

local Shared = game:GetService("ReplicatedStorage").Shared
local Types = require(Shared.Types.LobbyTypes)
local Catalog = require(Shared.SongCatalog)
local Net = require(Shared.Network.LobbyNet)
local Clock = require(script.Parent.MusicClockService)
local ScoreService = require(script.Parent.ScoreService)

export type Room = {
	mode: Types.Mode, id: string, name: string, limit: number, code: string?, host: Player?,
	levels: { [Player]: Types.Difficulty },
	members: { [Player]: Types.Role }, votes: { [Player]: string },
	phase: Types.Phase, endsAt: number, song: string,
	show: Types.Show?, clock: Types.Clock?, scoring: typeof(ScoreService.new({} :: Types.Clock, {}, {}, false, function() end))?, board: Types.Board?,
}

local StageService = {}

function StageService.hasBand(room: Room): boolean
	for _, role in room.members do
		if Types.Instrument(role) or role == "Vocals" then
			return true
		end
	end
	return false
end

function StageService.new(mode: Types.Mode, id: string, name: string, limit: number): Room
	return {
		mode = mode, id = id, name = name, limit = limit, levels = {}, members = {}, votes = {},
		song = if Catalog.Songs[1] then Catalog.Songs[1].id else "", phase = "WaitingForBand", endsAt = 0,
		show = nil, code = nil, host = nil, scoring = nil, board = nil, clock = nil,
	}
end

function StageService.reset(room: Room)
	if room.scoring then
		room.scoring.Destroy()
	end
	room.clock = nil
	room.board = nil
	room.show = nil
	room.scoring = nil
	room.phase = if StageService.hasBand(room) then "Ready" else "WaitingForBand"
	room.endsAt = 0
	table.clear(room.votes)
end

function StageService.play(room: Room, song: string)
	if not StageService.hasBand(room) then
		StageService.reset(room)
		return
	end
	StageService.reset(room)
	local clock = Clock.start(song)
	room.song = song
	room.clock = clock
	room.endsAt = clock.start + clock.duration + 0.5
	room.phase = "Playing"
	room.show = {
		palette = "WACKEN_AMBER", motion = "STATIC_FOCUS", reverb = false, punch = false,
		gains = { Guitar = 0, Bass = 0, Drums = 0, Backing = 0, Master = 0, Low = 0, Mid = 0, High = 0 },
	}
	local remote = Net.connect().Judgement
	local scoring = ScoreService.new(clock, room.members, room.levels, room.mode == "Soundcheck", function(musician, judgement)
		for viewer, role in room.members do
			if role == "Audience" or role == "Engineer" then
				remote:FireClient(viewer, clock.id, musician.UserId, judgement)
			end
		end
	end)
	room.scoring = scoring
	room.board = scoring.Snapshot(false)
end

function StageService.tally(room: Room): { [string]: number }
	local counts: { [string]: number } = {}
	for _, vote in room.votes do
		counts[vote] = (counts[vote] or 0) + 1
	end
	return counts
end

function StageService.step(room: Room, now: number): boolean
	if not StageService.hasBand(room) then
		if room.phase == "WaitingForBand" then return false end
		StageService.reset(room)
		return true
	end
	if room.phase == "WaitingForBand" then
		room.phase = "Ready"
		if room.mode == "Garage" or #Catalog.Songs == 0 then return true end
	end
	if #Catalog.Songs == 0 or now < room.endsAt then
		return false
	end
	if room.phase == "Playing" and room.scoring then
		room.board = room.scoring.Snapshot(true)
		room.scoring.Destroy()
		room.scoring = nil
		room.clock = nil
		room.show = nil
		room.phase = "Results"
		room.endsAt = now + 8
	elseif room.phase == "Voting" then
		local counts = StageService.tally(room)
		local winner = Catalog.Songs[1].id
		for _, song in Catalog.Songs do
			if (counts[song.id] or 0) > (counts[winner] or 0) then
				winner = song.id
			end
		end
		StageService.play(room, winner)
	elseif room.mode == "Event" then
		StageService.reset(room)
		room.phase = "Voting"
		room.endsAt = now + 20
	elseif room.mode == "Soundcheck" then
		StageService.play(room, room.song)
	elseif room.phase == "Results" then
		StageService.reset(room)
	else
		return false
	end
	return true
end

function StageService.seat(room: Room, player: Player, role: Types.Role, level: Types.Difficulty?): boolean
	if not table.find(Types.Roles, role) or not room.members[player] then
		return false
	end
	if Types.Instrument(role) and (not level or not table.find(Types.Levels, level)) then
		return false
	end
	if role ~= "Audience" then
		if room.members[player] ~= "Audience" then
			return false
		end
		for other, seat in room.members do
			if other ~= player and seat == role then
				return false
			end
		end
	end
	if room.scoring then
		if role == "Audience" then
			room.scoring.Retire(player)
		elseif level and Types.Instrument(role) then
			room.scoring.Join(player, role, level)
		end
	end
	room.levels[player] = level
	room.members[player] = role
	StageService.step(room, workspace:GetServerTimeNow())
	return true
end

return table.freeze(StageService)
