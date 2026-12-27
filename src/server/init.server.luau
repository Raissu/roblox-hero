--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types.LobbyTypes)
local Catalog = require(Shared.Songs.Catalog)
local Cleanup = require(Shared.Util.Cleanup)
local Net = require(Shared.Network.LobbyNet)
local RateLimiter = require(script.Security.RateLimiter)
local Stage = require(script.Services.StageService)
local Arena = require(script.Services.ArenaService)
local SoundTech = require(script.Services.SoundTechService)
local Garage = require(script.Services.GarageService)

local cleanup = Cleanup.new()
local limiter = RateLimiter.new()
local stage = Stage.new("Event", "event", "Palco principal", Players.MaxPlayers)
local garages = Garage.new()
local memberships: { [Player]: Stage.Room } = {}
local creating: { [Player]: {} } = {}
local root = Net.create()
local net = Net.connect(root)
cleanup:Add(root)

local dirty = false
local function assign(player: Player, role: Types.Role): boolean
	local room = memberships[player]
	if not room or room.mode == "Soundcheck" or not Stage.seat(room, player, role) then
		return false
	end
	dirty = true
	return true
end

local arenas: Arena.Service
local function seat(player: Player, role: Types.Role)
	if assign(player, role) then
		arenas.Place(player)
	else
		net.Notice:FireClient(player, "Vaga indisponível nesta rodada.")
	end
end
arenas = Arena.new(memberships, function(player, role)
	if limiter.Allow(player, "Seat", 3, 3) then
		seat(player, role)
	end
end)

local function send(player: Player, listings: { Types.Listing })
	local joined = memberships[player]
	local room = joined or stage
	local audience = 0
	local seats: { [string]: string } = {}
	for other, role in room.members do
		if role == "Audience" then
			audience += 1
		else
			seats[role] = other.DisplayName
		end
	end
	local model = joined and arenas.Get(room)
	local slots = model and model:FindFirstChild("StageSlots")
	local engineer = slots and slots:FindFirstChild("Engineer")
	local view: Types.View = {
		desk = if engineer and engineer:IsA("BasePart") then engineer.CFrame else nil,
		arena = if model then model.Name else nil,
		mode = if joined then room.mode else nil,
		name = room.name, phase = room.phase, song = room.song, endsAt = room.endsAt,
		role = room.members[player] or "Audience", seats = seats, audience = audience,
		votes = Stage.tally(room), vote = room.votes[player], host = room.host == player,
		code = room.code, count = Garage.count(room),
		clock = if joined then room.clock else nil,
		board = if joined then room.board else nil,
		public = if joined then {} else listings,
	}
	net.State:FireClient(player, view)
end

local function leave(player: Player)
	local room = memberships[player]
	if room then
		garages.Remove(room, player)
		arenas.Leave(room, player)
		memberships[player] = nil
		dirty = true
	end
end

local function join(player: Player, room: Stage.Room)
	memberships[player] = room
	room.members[player] = if room.mode == "Soundcheck" then "Guitar" else "Audience"
	arenas.Place(player)
	Stage.step(room, workspace:GetServerTimeNow())
	dirty = true
end

local function notice(player: Player, message: string)
	net.Notice:FireClient(player, message)
end

local allowed: { [string]: boolean } = {
	Sync = true, Event = true, Leave = true, Create = true, Join = true,
	Seat = true, Vote = true, Play = true, Soundcheck = true,
}

cleanup:Add(net.Action.OnServerEvent:Connect(function(player: Player, action: string, value: string?, limit: number?, private: boolean?, ...: unknown)
	if not limiter.Allow(player, "Action", 8, 14) or type(action) ~= "string" or not allowed[action]
		or select("#", ...) ~= 0 or player.Parent ~= Players then
		return
	end
	if value ~= nil and (type(value) ~= "string" or #value > 128) then
		return
	end
	if action ~= "Create" and (limit ~= nil or private ~= nil) then
		return
	end
	if not limiter.Allow(player, action, if action == "Join" or action == "Create" then 0.5 else 3, 3) then
		return
	end
	local room = memberships[player]
	if action == "Sync" then
		send(player, garages.List())
	elseif action == "Leave" then
		creating[player] = nil
		leave(player)
		send(player, garages.List())
	elseif creating[player] then
		return
	elseif not room then
		if action == "Event" then
			join(player, stage)
		elseif action == "Soundcheck" then
			join(player, garages.Create(player, "Soundcheck", 1, true, true))
		elseif action == "Create" and value and type(private) == "boolean" and type(limit) == "number"
			and limit >= 2 and limit <= 12 and limit % 1 == 0 then
			local attempt = {}
			creating[player] = attempt
			local name = Garage.filter(player, value)
			if creating[player] ~= attempt or player.Parent ~= Players or memberships[player] then
				return
			end
			creating[player] = nil
			if not name then
				notice(player, "Nome indisponível. Tente outro ou deixe em branco.")
				return
			end
			join(player, garages.Create(player, name, limit, private, false))
		elseif action == "Join" and value then
			local target = garages.Find(value)
			if not target or Garage.count(target) >= target.limit then
				notice(player, "Sala lotada ou código inválido.")
				return
			end
			join(player, target)
		end
	elseif action == "Seat" and value and room.mode ~= "Soundcheck" then
		seat(player, value :: Types.Role)
	elseif action == "Vote" and value and Catalog.ById[value] and room.phase == "Voting"
		and workspace:GetServerTimeNow() < room.endsAt then
		room.votes[player] = value
		dirty = true
	elseif action == "Play" and value and Catalog.ById[value] and room.host == player and room.phase == "Ready" then
		Stage.play(room, value)
		dirty = true
	end
end))

cleanup:Add(net.Show.OnServerEvent:Connect(function(player: Player, session: string, action: string, ...: unknown)
	if not limiter.Allow(player, "Show", 3, 5) or select("#", ...) ~= 0
		or type(session) ~= "string" or type(action) ~= "string" or #action > 16 then
		return
	end
	local room = memberships[player]
	if room then
		local arena = arenas.Get(room)
		if arena then
			SoundTech.activate(room, arena, player, session, action)
		end
	end
end))

cleanup:Add(net.NoteHitReport.OnServerEvent:Connect(function(player: Player, packet: Types.NoteHitReport, ...: unknown)
	if not limiter.Allow(player, "NoteHitReport", 18, 24) or select("#", ...) ~= 0 then
		return
	end
	local room = memberships[player]
	if room and room.scoring and room.members[player] ~= "Audience" then
		room.scoring.Report(player, packet)
	end
end))

cleanup:Add(Players.PlayerRemoving:Connect(function(player)
	creating[player] = nil
	leave(player)
	limiter.Remove(player)
end))

local function update(room: Stage.Room, now: number)
	if Stage.step(room, now) then
		dirty = true
	elseif room.scoring then
		local board = room.scoring.Snapshot(false)
		for player in room.members do
			net.Board:FireClient(player, board)
		end
	end
end

local nextTick = 0
cleanup:Add(RunService.Heartbeat:Connect(function()
	local now = workspace:GetServerTimeNow()
	if now < nextTick then
		return
	end
	nextTick = now + 0.1
	update(stage, now)
	for _, room in garages.Rooms do
		update(room, now)
	end
	if dirty then
		dirty = false
		local listings = garages.List()
		for _, player in Players:GetPlayers() do
			send(player, listings)
		end
	end
end))

script.Destroying:Once(function()
	cleanup:Destroy()
	Stage.reset(stage)
	garages.Destroy()
	arenas.Destroy()
	limiter.Destroy()
	table.clear(memberships)
	table.clear(creating)
end)
root.Parent = ReplicatedStorage
print("[BloxHero] context=server event=initialized")
