--!strict

local Players = game:GetService("Players")
local Prompts = game:GetService("ProximityPromptService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)
local Types = require(Shared.Types.LobbyTypes)
local Stage = require(script.Parent.StageService)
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

function ArenaService.new(memberships: { [Player]: Stage.Room }, seat: (Player, Types.Role) -> ())
	local cleanup = Cleanup.new()
	local fallback = not workspace:FindFirstChild("EventArena")
	local event = resolve("EventArena", cleanup)
	local studio = resolve("GarageArena", cleanup)
	local lighting = game:GetService("Lighting")
	local originalTime, originalAmbient = lighting.ClockTime, lighting.Ambient
	if fallback then
		lighting.ClockTime = 18.5
		lighting.Ambient = Color3.fromRGB(56, 53, 60)
	end
	-- Uma sala nova nunca herda a intensidade de um efeito em andamento.
	local template = studio:Clone()
	cleanup:Add(template)
	local rooms: { [Stage.Room]: Model } = {}
	local assigned: { [Model]: boolean } = {}
	local characters: { [Player]: RBXScriptConnection } = {}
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

	local function place(player: Player)
		local room = memberships[player]
		if not room then
			return
		end
		local arena = allocate(room)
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
		character:PivotTo(destination + Vector3.new(0, 3.5, 0))
		character.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
	end

	local function leave(room: Stage.Room, player: Player)
		local arena = rooms[room]
		if arena then
			arena:RemovePersistentPlayer(player)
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

	cleanup:Add(Prompts.PromptTriggered:Connect(function(prompt, player)
		local room = memberships[player]
		local arena = room and rooms[room]
		local slots = arena and arena:FindFirstChild("StageSlots")
		local marker = prompt:FindFirstAncestorWhichIsA("BasePart")
		local character = player.Character
		if not slots or not marker or marker.Parent ~= slots or not prompt.Enabled or not character then
			return
		end
		if (character:GetPivot().Position - marker.Position).Magnitude > prompt.MaxActivationDistance + 2 then
			return
		end
		local role = if marker.Name == "AudienceSpawn" then "Audience" else marker.Name
		seat(player, role :: Types.Role)
	end))

	return table.freeze({
		Place = place,
		Leave = leave,
		Get = function(room: Stage.Room): Model?
			return rooms[room]
		end,
		Destroy = function()
			if fallback then
				lighting.ClockTime = originalTime
				lighting.Ambient = originalAmbient
			end
			for _, connection in characters do
				connection:Disconnect()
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

export type Service = typeof(ArenaService.new({}, function(_player: Player, _role: Types.Role) end))
return table.freeze(ArenaService)
