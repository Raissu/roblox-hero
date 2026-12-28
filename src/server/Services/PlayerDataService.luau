--!strict

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config.RhythmConfig)
local Types = require(Shared.Types.LobbyTypes)
local PlayerDataService = {}

type Record = {
	TotalScore: number, ShowsPlayed: number, audioOffsetMs: number, videoOffsetMs: number,
	calibratedAt: number, receipts: { string },
}
type Batch = { id: string, points: number, shows: number, audio: number, video: number, stamp: number }
type Profile = {
	key: string, data: Record, points: number, shows: number, stamp: number,
	pending: Batch?, saving: boolean, loading: boolean, player: Player?, lastShow: string?,
}

local studio = RunService:IsStudio()
local profiles: { [number]: Profile } = {}
local store: DataStore? = nil
local closing = false
local function offset(value: unknown): boolean
	return type(value) == "number" and math.abs(value) <= Config.MaxOffsetMs and value % Config.OffsetStepMs == 0
end

local function counter(value: unknown): boolean
	return type(value) == "number" and value >= 0 and value < 2^53 and value % 1 == 0
end

local function decode(raw: unknown): Record
	if raw == nil then
		return { TotalScore = 0, ShowsPlayed = 0, audioOffsetMs = 0, videoOffsetMs = 0, calibratedAt = 0, receipts = {} }
	end
	local data = raw :: Record
	assert(type(raw) == "table" and counter(data.TotalScore) and counter(data.ShowsPlayed)
		and offset(data.audioOffsetMs) and offset(data.videoOffsetMs) and counter(data.calibratedAt)
		and type(data.receipts) == "table", "invalid profile")
	return data
end

local function display(profile: Profile)
	local player = profile.player
	if not player then return end
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		stats.Parent = player
	end
	local folder = assert(stats)
	local function set(name: string, value: number)
		local item = folder:FindFirstChild(name) or Instance.new("IntValue")
		if item:IsA("IntValue") then
			item.Name, item.Value, item.Parent = name, value, folder
		end
	end
	set("Pontos", profile.data.TotalScore + profile.points)
	set("Shows", profile.data.ShowsPlayed + profile.shows)
end

local function changed(profile: Profile): boolean
	return profile.shows > 0 or profile.stamp > 0
end

-- UpdateAsync pode confirmar uma gravação sem devolver a resposta. Repita o mesmo
-- lote até receber confirmação, sem somar de novo nem sobrescrever outro servidor.
local function write(profile: Profile, db: DataStore)
	local batch = profile.pending or {
		id = HttpService:GenerateGUID(false), points = profile.points, shows = profile.shows,
		audio = profile.data.audioOffsetMs, video = profile.data.videoOffsetMs, stamp = profile.stamp,
	}
	profile.pending = batch
	local saved = db:UpdateAsync(profile.key, function(raw)
		local data = decode(raw)
		if not table.find(data.receipts, batch.id) then
			data.TotalScore += batch.points
			data.ShowsPlayed += batch.shows
			if batch.stamp > data.calibratedAt then
				data.audioOffsetMs, data.videoOffsetMs = batch.audio, batch.video
				data.calibratedAt = batch.stamp
			end
			table.insert(data.receipts, batch.id)
			if #data.receipts > 16 then table.remove(data.receipts, 1) end
		end
		return data
	end)
	assert(saved ~= nil, "write cancelled")
	local data = decode(saved)
	if profile.stamp > batch.stamp then
		data.audioOffsetMs, data.videoOffsetMs = profile.data.audioOffsetMs, profile.data.videoOffsetMs
	else
		profile.stamp = 0
	end
	profile.data = data
	profile.points -= batch.points
	profile.shows -= batch.shows
	profile.pending = nil
	display(profile)
end

local function flush(profile: Profile)
	if profile.saving or not changed(profile) then return end
	local db = store
	if not db then return end
	profile.saving = true
	for attempt = 1, 3 do
		local ok, err = pcall(write, profile, db)
		if ok and not changed(profile) then break end
		if not ok then
			warn("[WackenHero] context=data event=save_failed attempt=" .. attempt .. " reason=" .. tostring(err))
			if attempt < 3 then task.wait(attempt) end
		end
	end
	profile.saving = false
end

function PlayerDataService.load(player: Player)
	if closing or player.Parent ~= game:GetService("Players") then return end
	local id = player.UserId
	local profile: Profile
	if not profiles[id] then
		profile = {
			key = "player_" .. id, player = player, data = decode(nil), points = 0, shows = 0,
			stamp = 0, pending = nil, lastShow = nil, saving = false, loading = true,
		} :: Profile
		profiles[id] = profile
		local db = store
		if db then
			for attempt = 1, (if studio then 1 else 3) do
				local key = profile.key
				local ok, result = pcall(function() return decode(db:GetAsync(key)) end)
				if ok then
					profile.data = result
					break
				end
				warn("[WackenHero] context=data event=load_failed reason=" .. tostring(result))
				if studio then
					store = nil
					break
				end
				if attempt < 3 then task.wait(attempt) end
			end
		end
		profile.loading = false
	else
		profile = profiles[id]
		profile.player = player
	end
	if profile.player then
		display(profile)
	else
		profiles[id] = nil
	end
end

function PlayerDataService.settings(player: Player): (number?, number?)
	local profile = profiles[player.UserId]
	if not profile or profile.loading or profile.player ~= player then return nil, nil end
	return profile.data.audioOffsetMs, profile.data.videoOffsetMs
end

function PlayerDataService.calibrate(player: Player, audio: number, video: number)
	local profile = profiles[player.UserId]
	if not profile or profile.player ~= player or profile.loading or not offset(audio) or not offset(video) then return end
	if profile.data.audioOffsetMs == audio and profile.data.videoOffsetMs == video then return end
	profile.data.audioOffsetMs, profile.data.videoOffsetMs = audio, video
	profile.stamp = math.max(DateTime.now().UnixTimestampMillis, profile.stamp + 1, profile.data.calibratedAt + 1)
end

function PlayerDataService.finish(player: Player, board: Types.Board)
	local profile = profiles[player.UserId]
	local score = board.scores[tostring(player.UserId)]
	if not profile or profile.player ~= player or profile.loading or profile.lastShow == board.session
		or not score or not Types.Instrument(score.role) or score.hits < 1 then return end
	profile.lastShow = board.session
	profile.points += score.points
	profile.shows += 1
	display(profile)
end

function PlayerDataService.remove(player: Player)
	local id = player.UserId
	local profile = profiles[id]
	if not profile or profile.player ~= player then return end
	profile.player = nil
	if profile.loading then return end
	flush(profile)
	if not profile.player and store and not changed(profile) then profiles[id] = nil end
end

function PlayerDataService.Destroy()
	if closing then return end
	closing = true
	local pending = 0
	for _, profile in profiles do
		if not changed(profile) then continue end
		pending += 1
		task.spawn(function()
			while profile.saving do task.wait() end
			flush(profile)
			pending -= 1
		end)
	end
	local deadline = os.clock() + 25
	while pending > 0 and os.clock() < deadline do task.wait() end
end

function PlayerDataService.start()
	local ok, db = pcall(function()
		return DataStoreService:GetDataStore(if studio then "WackenHero_Studio_v1" else "WackenHero_v1")
	end)
	if ok then store = db else warn("[WackenHero] context=data event=memory_only reason=" .. tostring(db)) end
	game:BindToClose(PlayerDataService.Destroy)
	task.spawn(function()
		while not closing do
			task.wait(60)
			if closing then break end
			for id, profile in profiles do
				if not profile.player and store and not changed(profile) and not profile.loading then
					profiles[id] = nil
				elseif changed(profile) then
					task.spawn(flush, profile)
				end
			end
		end
	end)
end

return table.freeze(PlayerDataService)
