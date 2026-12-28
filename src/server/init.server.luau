--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types.LobbyTypes)
local Catalog = require(Shared.SongCatalog)
local Cleanup = require(Shared.Util.Cleanup)
local Net = require(Shared.Network.LobbyNet)
local RateLimiter = require(script.Security.RateLimiter)
local PlayerData = require(script.Services.PlayerDataService)
local Stage = require(script.Services.StageService)
local Arena = require(script.Services.ArenaService)
local ShowConfig = require(Shared.Config.ShowConfig)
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

local preferences: { [Player]: Types.Difficulty } = {}
local offers: { [Player]: { id: number, role: Types.Role, prompt: ProximityPrompt, expires: number } } = {}
local serial = 0
local dirty = false
local function assign(player: Player, role: Types.Role, level: Types.Difficulty?): boolean
	local room = memberships[player]
	if not room or room.mode == "Soundcheck" or not Stage.seat(room, player, role, level) then
		return false
	end
	dirty = true
	return true
end

local arenas: Arena.Service
local function seat(player: Player, role: Types.Role, level: Types.Difficulty?)
	if assign(player, role, level) then
		offers[player] = nil
		if level then
			preferences[player] = level
		end
		arenas.Place(player)
	else
		local room = memberships[player]
		local blocked = role == "Engineer" and room and room.blocked[player.UserId]
		net.Notice:FireClient(player, if blocked then "Cabine bloqueada até a próxima faixa." else "Vaga indisponível nesta rodada.")
	end
end
arenas = Arena.new(memberships, function(player, role, prompt)
	if not limiter.Allow(player, "Seat", 3, 3) then
		return
	end
	if Types.Instrument(role) then
		serial += 1
		local expires = workspace:GetServerTimeNow() + 15
		offers[player] = { id = serial, role = role, prompt = prompt, expires = expires }
		net.Difficulty:FireClient(player, serial, role, preferences[player] or "Medium", expires)
	else
		seat(player, role)
	end
end)

cleanup:Add(net.Difficulty.OnServerEvent:Connect(function(player: Player, id: number, level: Types.Difficulty?, ...: unknown)
	if not limiter.Allow(player, "Difficulty", 3, 3) or select("#", ...) ~= 0 then
		return
	end
	local offer = offers[player]
	if not offer or offer.id ~= id then
		return
	end
	offers[player] = nil
	if not level or type(level) ~= "string" or not table.find(Types.Levels, level) then
		return
	end
	if workspace:GetServerTimeNow() >= offer.expires or not arenas.Near(offer.prompt, player) then
		net.Notice:FireClient(player, "Aproxime-se de uma vaga livre e tente novamente.")
		return
	end
	seat(player, offer.role, level)
end))

local function send(player: Player, listings: { Types.Listing })
	local audio, video = PlayerData.settings(player)
	if not audio or not video then return end
	local joined = memberships[player]
	local room = joined or stage
	local seats: { [string]: string } = {}
	local audience = 0
	for member, role in room.members do
		if role == "Audience" then
			audience += 1
		else
			seats[role] = member.Name
		end
	end
	local model = joined and arenas.Get(room)
	local slots = model and model:FindFirstChild("StageSlots")
	local engineer = slots and slots:FindFirstChild("Engineer")
	local votes, support, majority = Stage.tally(room)
	local view: Types.View = {
		audioOffsetMs = audio, videoOffsetMs = video,
		booth = if joined and room.members[player] ~= "Engineer" then SoundTech.poll(room, player) else nil,
		seats = seats, difficulty = room.levels[player] or preferences[player] or "Medium",
		desk = if engineer and engineer:IsA("BasePart") then engineer.CFrame else nil,
		arena = if model then model.Name else nil,
		mode = if joined then room.mode else nil,
		name = room.name, phase = room.phase, song = room.song, endsAt = room.endsAt,
		role = room.members[player] or "Audience", audience = audience,
		votes = votes, support = support, majority = majority, vote = room.votes[player], host = room.host == player,
		code = room.code, count = Garage.count(room),
		clock = if joined then room.clock else nil,
		show = if joined then room.show else nil,
		board = if joined then room.board else nil,
		public = if joined then {} else listings,
	}
	net.State:FireClient(player, view)
end

local function leave(player: Player)
	offers[player] = nil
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
	if room.mode == "Soundcheck" then
		room.levels[player] = preferences[player] or "Medium"
	end
	room.members[player] = if room.mode == "Soundcheck" then "Guitar" else "Audience"
	arenas.Place(player)
	Stage.step(room, workspace:GetServerTimeNow())
	dirty = true
end

local function notice(player: Player, message: string)
	net.Notice:FireClient(player, message)
end

local function resolveBooth(room: Stage.Room, now: number)
	local booth = room.booth
	if not booth or booth.endsAt == 0 then return end
	if now >= booth.endsAt then
		Stage.clearPoll(room)
		dirty = true
		return
	end
	local target = booth.player
	local poll = SoundTech.poll(room, target)
	if poll and poll.yes >= poll.needed then
		room.blocked[target.UserId] = true
		seat(target, "Audience")
		notice(target, "A sala liberou a cabine. Você poderá voltar na próxima faixa.")
	end
end

local allowed: { [string]: boolean } = {
	OpenBoothVote = true, BoothYes = true, BoothNo = true,
	Sync = true, Event = true, Leave = true, Create = true, Join = true,
	Release = true, Vote = true, Play = true, Soundcheck = true,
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
	if not PlayerData.settings(player) then return end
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
		if #Catalog.Songs == 0 and action == "Soundcheck" then
			notice(player, "Nenhuma faixa disponível para calibração.")
		elseif action == "Event" then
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
	elseif action == "Release" and value == nil and room.members[player] ~= "Audience" and room.mode ~= "Soundcheck" then
		seat(player, "Audience")
	elseif value and (action == "OpenBoothVote" or action == "BoothYes" or action == "BoothNo") then
		local booth = room.booth
		if not booth or booth.player == player or booth.id ~= value then return end
		if action == "OpenBoothVote" then
			if booth.endsAt ~= 0 then return end
			if not limiter.Allow(player, "BoothCooldown", 1 / 60, 1) then
				notice(player, "Aguarde 60 s entre votações para liberar a cabine.")
				return
			end
		end
		local now = workspace:GetServerTimeNow()
		if SoundTech.vote(room, player, value, action, now) then
			dirty = true
			resolveBooth(room, now)
		end
	elseif action == "Vote" and value then
		if Stage.vote(room, player, value, workspace:GetServerTimeNow()) then dirty = true end
	elseif action == "Play" and value and Catalog.ById[value] and room.mode == "Garage" then
		if not Stage.hasBand(room) then
			notice(player, "Aguardando músicos. Assuma um instrumento ou o microfone.")
			return
		end
		if room.clock then
			if room.song == value then
				return
			end
			if workspace:GetServerTimeNow() < room.clock.start + 10 then
				notice(player, "Aguarde 10 segundos de reprodução para trocar a faixa.")
				return
			end
		end
		Stage.play(room, value)
		dirty = true
	end
end))

cleanup:Add(net.Calibrate.OnServerEvent:Connect(function(player: Player, session: string, audio: number, video: number, ...: unknown)
	local room = memberships[player]
	if not limiter.Allow(player, "Calibrate", 15, 25) or select("#", ...) ~= 0 or not room
		or room.mode ~= "Soundcheck" or not room.clock or room.clock.id ~= session then return end
	PlayerData.calibrate(player, audio, video)
end))

cleanup:Add(net.Show.OnServerEvent:Connect(function(player: Player, session: string, action: string, db: number?, ...: unknown)
	if not limiter.Allow(player, "Show", 120, 128) or select("#", ...) ~= 0
		or type(session) ~= "string" or type(action) ~= "string" or #action > 16 or #session > 128
		or (db ~= nil and type(db) ~= "number") then
		return
	end
	local room = memberships[player]
	if not room or room.members[player] ~= "Engineer" then return end
	local effect = table.find(ShowConfig.Effects, action) ~= nil
	if effect and not limiter.Allow(player, "ShowFX", 12, 16) then return end
	local arena = arenas.Get(room)
	if arena and SoundTech.activate(room, arena, player, session, action, db) and not effect then
		for member in room.members do
			net.Show:FireClient(member, session, room.show)
		end
	end
end))

cleanup:Add(net.NoteHitReport.OnServerEvent:Connect(function(player: Player, packet: Types.NoteHitReport, ...: unknown)
	-- Um acorde sustentado envia um ataque e uma liberação por nota, inclusive nas trocas.
	if not limiter.Allow(player, "NoteHitReport", 48, 60) or select("#", ...) ~= 0 then
		return
	end
	local room = memberships[player]
	if room and room.scoring and Types.Instrument(room.members[player]) and type(packet) == "table"
		and (room.mode == "Soundcheck" or packet.audioOffsetMs == PlayerData.settings(player)) then
		room.scoring.Report(player, packet)
	end
end))

PlayerData.start()
local function loadPlayer(player: Player)
	PlayerData.load(player)
	dirty = true
end
cleanup:Add(Players.PlayerAdded:Connect(loadPlayer))
for _, player in Players:GetPlayers() do task.spawn(loadPlayer, player) end

cleanup:Add(Players.PlayerRemoving:Connect(function(player)
	creating[player] = nil
	leave(player)
	preferences[player] = nil
	limiter.Remove(player)
	PlayerData.remove(player)
end))

local function update(room: Stage.Room, now: number)
	resolveBooth(room, now)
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
	arenas.Display(stage)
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
	PlayerData.Destroy()
	table.clear(memberships)
	table.clear(creating)
	table.clear(offers)
	table.clear(preferences)
end)
root.Parent = ReplicatedStorage
print("[WackenHero] context=server event=initialized")
