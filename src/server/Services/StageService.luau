--!strict

local HttpService = game:GetService("HttpService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Types = require(Shared.Types.LobbyTypes)
local Catalog = require(Shared.SongCatalog)
local Net = require(Shared.Network.LobbyNet)
local Clock = require(script.Parent.MusicClockService)
local PlayerData = require(script.Parent.PlayerDataService)
local ScoreService = require(script.Parent.ScoreService)

export type Room = {
	booth: { player: Player, id: string, endsAt: number, ballots: { [number]: boolean } }?,
	blocked: { [number]: boolean },
	mode: Types.Mode, id: string, name: string, limit: number, code: string?, host: Player?,
	levels: { [Player]: Types.Difficulty },
	members: { [Player]: Types.Role }, votes: { [Player]: string },
	phase: Types.Phase, endsAt: number, song: string,
	show: Types.Show?, clock: Types.Clock?, scoring: typeof(ScoreService.new({} :: Types.Clock, {}, {}, false, function() end))?, board: Types.Board?,
}

local StageService = {}

function StageService.hasBand(room: Room): boolean
	for _, role in room.members do
		if Types.InBand(role) then
			return true
		end
	end
	return false
end

function StageService.new(mode: Types.Mode, id: string, name: string, limit: number): Room
	return {
		booth = nil, blocked = {}, mode = mode, id = id, name = name, limit = limit, levels = {}, members = {}, votes = {},
		song = if Catalog.Songs[1] then Catalog.Songs[1].id else "", phase = "WaitingForBand", endsAt = 0,
		show = nil, code = nil, host = nil, scoring = nil, board = nil, clock = nil,
	}
end

local function balanced(): Types.Show
	return {
		palette = "WACKEN_AMBER", motion = "STATIC_FOCUS", reverb = false, punch = false,
		gains = { Guitar = 0, Bass = 0, Drums = 0, Backing = 0, Master = 0, Low = 0, Mid = 0, High = 0 },
	}
end

function StageService.clearPoll(room: Room)
	local booth = room.booth
	if booth then
		booth.id = HttpService:GenerateGUID(false)
		booth.endsAt = 0
		table.clear(booth.ballots)
	end
end

function StageService.releaseEngineer(room: Room, player: Player)
	if room.booth and room.booth.player == player then
		room.booth = nil
		if room.show then room.show = balanced() end
	end
end

local function endRound(room: Room)
	StageService.clearPoll(room)
	table.clear(room.blocked)
end

function StageService.reset(room: Room)
	if room.clock then endRound(room) end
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
	if not room.clock then endRound(room) end
	StageService.reset(room)
	local clock = Clock.start(song)
	room.song = song
	room.clock = clock
	room.endsAt = clock.start + clock.duration + 0.5
	room.phase = "Playing"
	room.show = balanced()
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

type Counts = { [string]: number }

function StageService.tally(room: Room): (Counts, Counts, number)
	local band: Counts, support: Counts = {}, {}
	local members = 0
	for player, role in room.members do
		local eligible = Types.InBand(role)
		if eligible then members += 1 end
		local song = room.votes[player]
		if song then
			local counts = if eligible then band else support
			counts[song] = (counts[song] or 0) + 1
		end
	end
	return band, support, members // 2 + 1
end

-- Só a banda antecipa o início. O público desempata quando o tempo acaba.
local function resolve(room: Room, expired: boolean)
	local band, support, majority = StageService.tally(room)
	for id, count in band do
		if count >= majority then
			StageService.play(room, id)
			return
		end
	end
	if not expired then return end
	local tied: { string } = {}
	local best, extra = -1, -1
	for _, song in Catalog.Songs do
		local votes, cheers = band[song.id] or 0, support[song.id] or 0
		if votes > best or (votes == best and cheers > extra) then
			best, extra = votes, cheers
			table.clear(tied)
		end
		if votes == best and cheers == extra then table.insert(tied, song.id) end
	end
	StageService.play(room, tied[math.random(#tied)])
end

function StageService.vote(room: Room, player: Player, song: string, now: number): boolean
	if room.mode ~= "Event" or room.phase ~= "Voting" or now >= room.endsAt
		or not room.members[player] or not Catalog.ById[song] or room.votes[player] == song then
		return false
	end
	room.votes[player] = song
	resolve(room, false)
	return true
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
		endRound(room)
		local final = room.scoring.Snapshot(true)
		room.board = final
		if room.mode ~= "Soundcheck" then
			for player, role in room.members do
				if Types.Instrument(role) then PlayerData.finish(player, final) end
			end
		end
		room.scoring.Destroy()
		room.scoring = nil
		room.clock = nil
		room.show = nil
		room.phase = "Results"
		room.endsAt = now + 8
	elseif room.phase == "Voting" then
		resolve(room, true)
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

function StageService.formationChanged(room: Room)
	local now = workspace:GetServerTimeNow()
	if not StageService.step(room, now) and room.phase == "Voting" then
		resolve(room, false)
	end
end

function StageService.seat(room: Room, player: Player, role: Types.Role, level: Types.Difficulty?): boolean
	if not table.find(Types.Roles, role) or not room.members[player] then
		return false
	end
	if Types.Instrument(role) and (not level or not table.find(Types.Levels, level)) then
		return false
	end
	if role == "Engineer" and (room.mode == "Soundcheck" or room.blocked[player.UserId]) then return false end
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
	if room.members[player] ~= role then room.votes[player] = nil end
	if role == "Engineer" then
		room.booth = { player = player, id = HttpService:GenerateGUID(false), endsAt = 0, ballots = {} }
	elseif role == "Audience" then
		StageService.releaseEngineer(room, player)
	end
	room.levels[player] = level
	room.members[player] = role
	StageService.formationChanged(room)
	return true
end

return table.freeze(StageService)
