--!strict

local Players = game:GetService("Players")
local Prompts = game:GetService("ProximityPromptService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Catalog = require(Shared.SongCatalog)
local Cleanup = require(Shared.Util.Cleanup)
local Types = require(Shared.Types.LobbyTypes)
local Stage = require(script.Parent.StageService)
local StageGear = require(script.Parent.StageGearService)
local ArenaService = {}

local function resolve(name: string, cleanup: Cleanup.Cleanup): Model
	local existing = workspace:FindFirstChild(name)
	if existing and existing:IsA("Model") then
		return existing
	end
	local model = script.Parent.Parent:WaitForChild("Arenas"):WaitForChild(name):Clone() :: Model
	cleanup:Add(model)
	model.Parent = workspace
	return model
end

-- Builds do Rojo não trazem Lighting nem as nuvens do Terrain do Studio.
local function daylight(cleanup: Cleanup.Cleanup): () -> ()
	local light = game:GetService("Lighting")
	local time, latitude = light.ClockTime, light.GeographicLatitude
	local inside, outside = light.Ambient, light.OutdoorAmbient
	local brightness, exposure, softness = light.Brightness, light.ExposureCompensation, light.ShadowSoftness
	light.ClockTime = 15.65
	light.GeographicLatitude = 32
	light.Ambient = Color3.fromRGB(67, 62, 70)
	light.OutdoorAmbient = Color3.fromRGB(112, 112, 125)
	light.Brightness, light.ExposureCompensation, light.ShadowSoftness = 2.4, -0.06, 0.32

	if not light:FindFirstChildOfClass("Sky") then
		local sky = Instance.new("Sky")
		sky.SkyboxBk = "rbxassetid://6444884337"
		sky.SkyboxFt, sky.SkyboxLf, sky.SkyboxRt = sky.SkyboxBk, sky.SkyboxBk, sky.SkyboxBk
		sky.SkyboxUp = "rbxassetid://6412503613"
		sky.SkyboxDn = "rbxassetid://6444884785"
		sky.SunAngularSize = 11
		sky.Parent = light
		cleanup:Add(sky)
	end
	if not light:FindFirstChildOfClass("Atmosphere") then
		local air = Instance.new("Atmosphere")
		air.Color = Color3.fromRGB(214, 226, 241)
		air.Decay = Color3.fromRGB(240, 194, 152)
		air.Density, air.Offset, air.Haze, air.Glare = 0.327, 0.09, 1.72, 0.21
		air.Parent = light
		cleanup:Add(air)
	end
	if not workspace.Terrain:FindFirstChildOfClass("Clouds") then
		local clouds = Instance.new("Clouds")
		clouds.Cover, clouds.Density = 0.63, 0.55
		clouds.Color = Color3.fromRGB(255, 243, 227)
		clouds.Parent = workspace.Terrain
		cleanup:Add(clouds)
	end
	return function()
		light.ClockTime, light.GeographicLatitude = time, latitude
		light.Ambient, light.OutdoorAmbient = inside, outside
		light.Brightness, light.ExposureCompensation, light.ShadowSoftness = brightness, exposure, softness
	end
end

function ArenaService.new(memberships: { [Player]: Stage.Room }, seat: (Player, Types.Role, ProximityPrompt) -> ())
	local cleanup = Cleanup.new()
	local restoreLight = if not workspace:FindFirstChild("EventArena") then daylight(cleanup) else nil
	local event = resolve("EventArena", cleanup)
	local studio = resolve("GarageArena", cleanup)
	local screens = event:FindFirstChild("Screens")
	local function display(room: Stage.Room)
		if not screens then
			return
		end
		local status = if room.phase == "Playing" then "AO VIVO" elseif room.phase == "Voting" then "VOTAÇÃO"
			elseif room.phase == "Results" then "RESULTADO" elseif room.phase == "WaitingForBand" then "AGUARDANDO MÚSICOS" else "OPEN AIR"
		local title = if room.phase == "WaitingForBand" or room.phase == "Ready" or room.phase == "Voting" then "WACKEN HERO" else Catalog.ById[room.song].title
		local points = tostring(if room.board then room.board.total else 0) .. " PTS"
		for _, screen in screens:GetChildren() do
			local gui = screen:FindFirstChildOfClass("SurfaceGui")
			if gui then
				for _, label in gui:GetChildren() do
					if label:IsA("TextLabel") then
						local value = if label.Name == "Status" then status elseif label.Name == "Song" then title else points
						if label.Text ~= value then
							label.Text = value
						end
					end
				end
			end
		end
	end
	-- Uma sala nova nunca herda a intensidade de um efeito em andamento.
	local template = studio:Clone()
	cleanup:Add(template)
	local rooms: { [Stage.Room]: Model } = {}
	local assigned: { [Model]: boolean } = {}
	local characters: { [Player]: RBXScriptConnection } = {}
	local locked: { [Player]: BasePart } = {}
	local release: { [Player]: () -> () } = {}
	local function unlock(player: Player)
		local remove = release[player]
		if remove then
			remove()
			release[player] = nil
		end
		local part = locked[player]
		if part then
			part.Anchored = false
			locked[player] = nil
		end
	end
	local homes: { [Player]: CFrame } = {}
	local copies: { [number]: Model } = {}
	local originalMode = event.ModelStreamingMode
	local studioMode = studio.ModelStreamingMode
	event.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
	studio.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer

	local function allocate(room: Stage.Room): Model
		local current = rooms[room]
		if current then
			return current
		end
		local model = event
		if room.mode ~= "Event" then
			model = studio
			if assigned[studio] then
				local index = 1
				while copies[index] do
					index += 1
				end
				model = template:Clone()
				model.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
				model.Name = "GarageArena_" .. index
				model:PivotTo(studio:GetPivot() + Vector3.new(index * 256, 0, 0))
				model.Parent = workspace
				copies[index] = model
			end
		end
		rooms[room] = model
		assigned[model] = true
		return model
	end

	local function syncPrompts(room: Stage.Room, arena: Model)
		local slots = arena:FindFirstChild("StageSlots")
		if not slots then
			return
		end
		local occupied: { [string]: boolean } = {}
		for _, role in room.members do
			occupied[role] = true
		end
		for _, marker in slots:GetChildren() do
			local prompt = marker:FindFirstChildWhichIsA("ProximityPrompt", true)
			if prompt then
				prompt.Enabled = room.mode ~= "Soundcheck" and not occupied[marker.Name]
			end
		end
	end

	local function place(player: Player)
		local room = memberships[player]
		if not room then
			return
		end
		unlock(player)
		local arena = allocate(room)
		syncPrompts(room, arena)
		if not homes[player] then
			arena:AddPersistentPlayer(player)
		end
		local character = player.Character
		if not character or not character.PrimaryPart then
			return
		end
		local role = room.members[player]
		local slots = arena:FindFirstChild("StageSlots")
		local marker = slots and slots:FindFirstChild(if role == "Audience" then "AudienceSpawn" else role)
		if not marker or not marker:IsA("BasePart") then
			return
		end
		homes[player] = homes[player] or character:GetPivot()
		local destination = marker.CFrame
		if role == "Audience" then
			local index = math.abs(player.UserId) % 12
			destination *= CFrame.new((index % 4 - 1.5) * 4, 0, math.floor(index / 4) * 3)
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Sit = false
		end
		local lift = if humanoid and humanoid.HipHeight > 0 then humanoid.HipHeight + character.PrimaryPart.Size.Y / 2 else 3
		character:PivotTo(destination + Vector3.new(0, if role == "Audience" then 3.5 else lift, 0))
		character.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
		if role ~= "Audience" and not character.PrimaryPart.Anchored then
			character.PrimaryPart.Anchored = true
			locked[player] = character.PrimaryPart
		end
		if humanoid and room.mode ~= "Soundcheck" and (Types.Instrument(role) or role == "Vocals") then
			release[player] = StageGear.equip(arena, character, humanoid, marker, role)
		end
	end

	local function leave(room: Stage.Room, player: Player)
		unlock(player)
		local arena = rooms[room]
		if arena then
			arena:RemovePersistentPlayer(player)
			syncPrompts(room, arena)
			if not next(room.members) then
				rooms[room] = nil
				assigned[arena] = nil
				if arena ~= studio and arena ~= event then
					for index, copy in copies do
						if copy == arena then
							copies[index] = nil
							break
						end
					end
					arena:Destroy()
				end
			end
		end
		local home = homes[player]
		if home and player.Character and player.Parent == Players then
			player.Character:PivotTo(home)
		end
		homes[player] = nil
	end

	local function watch(player: Player)
		characters[player] = player.CharacterAdded:Connect(function(character)
			character:WaitForChild("HumanoidRootPart", 10)
			if player.Character == character and characters[player] then
				place(player)
			end
		end)
	end
	cleanup:Add(Players.PlayerAdded:Connect(watch))
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	cleanup:Add(Players.PlayerRemoving:Connect(function(player)
		local connection = characters[player]
		if connection then
			connection:Disconnect()
			characters[player] = nil
		end
	end))

	local function near(prompt: ProximityPrompt, player: Player): boolean
		local room = memberships[player]
		local arena = room and rooms[room]
		local slots = arena and arena:FindFirstChild("StageSlots")
		local marker = prompt:FindFirstAncestorWhichIsA("BasePart")
		local character = player.Character
		if not slots or not marker or marker.Parent ~= slots or not prompt.Enabled or not character then
			return false
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 or not room or room.members[player] ~= "Audience" then
			return false
		end
		local target = prompt.Parent
		if not target or not target:IsA("Attachment")
			or (character:GetPivot().Position - target.WorldPosition).Magnitude > prompt.MaxActivationDistance then
			return false
		end
		return true
	end

	cleanup:Add(Prompts.PromptTriggered:Connect(function(prompt, player)
		local marker = prompt:FindFirstAncestorWhichIsA("BasePart")
		if marker and near(prompt, player) then
			seat(player, marker.Name :: Types.Role, prompt)
		end
	end))

	return table.freeze({
		Near = near,
		Display = display,
		Place = place,
		Leave = leave,
		Get = function(room: Stage.Room): Model?
			return rooms[room]
		end,
		Destroy = function()
			if restoreLight then restoreLight() end
			for _, connection in characters do
				connection:Disconnect()
			end
			for player in release do
				unlock(player)
			end
			for player in locked do
				unlock(player)
			end
			table.clear(characters)
			for _, model in copies do
				model:Destroy()
			end
			table.clear(copies)
			table.clear(rooms)
			table.clear(assigned)
			table.clear(homes)
			event.ModelStreamingMode = originalMode
			studio.ModelStreamingMode = studioMode
			cleanup:Destroy()
		end,
	})
end

export type Service = typeof(ArenaService.new({}, function(_player: Player, _role: Types.Role, _prompt: ProximityPrompt) end))
return table.freeze(ArenaService)
