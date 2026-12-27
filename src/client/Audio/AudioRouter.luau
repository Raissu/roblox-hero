--!strict

local Workspace = game:GetService("Workspace")
local SoundService = game:GetService("SoundService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)
local AudioTypes = require(Shared.Types.AudioTypes)

local AudioRouter = {}

local function stageSpeaker(cleanup: Cleanup.Cleanup): BasePart
	local existing = Workspace:FindFirstChild("StageSpeaker")
	if existing and existing:IsA("BasePart") then
		return existing
	end
	local speaker = Instance.new("Part")
	speaker.Name = "StageSpeaker"
	speaker.Size = Vector3.new(4, 6, 3)
	speaker.Anchored = true
	speaker.Color = Color3.fromRGB(36, 36, 36)
	local spawn = Workspace:FindFirstChildWhichIsA("SpawnLocation")
	speaker.Position = (if spawn then spawn.Position else Vector3.zero) + Vector3.new(0, 3, -16)
	speaker.Parent = Workspace
	cleanup:Add(speaker)
	return speaker
end

function AudioRouter.new(faders: { [AudioTypes.Stem]: AudioFader })
	local cleanup = Cleanup.new()
	local output = Instance.new("AudioDeviceOutput")
	output.Name = "BloxHeroOutput"
	output.Parent = SoundService
	cleanup:Add(output)

	-- Isola a caixa do listener padrão da câmera e do áudio de voz.
	local emitter = Instance.new("AudioEmitter")
	emitter.AudioInteractionGroup = "BloxHeroStage"
	emitter:SetDistanceAttenuation({ [0] = 1, [18] = 1, [80] = 0 })
	emitter.Parent = stageSpeaker(cleanup)
	cleanup:Add(emitter)
	local listener = Instance.new("AudioListener")
	listener.AudioInteractionGroup = emitter.AudioInteractionGroup
	local function attachListener()
		listener.Parent = Workspace.CurrentCamera
	end
	attachListener()
	cleanup:Add(listener)
	cleanup:Add(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(attachListener))

	local monitor = Instance.new("Wire")
	monitor.SourceInstance = listener
	monitor.TargetInstance = output
	monitor.Parent = output

	local routes: { Wire } = {}
	for _, fader in faders do
		local wire = Instance.new("Wire")
		wire.SourceInstance = fader
		wire.TargetInstance = output
		wire.Parent = output
		table.insert(routes, wire)
	end

	local function setRole(role: AudioTypes.ListenerRole)
		for _, wire in routes do
			wire.TargetInstance = if role == "Audience" then emitter else output
		end
	end

	return table.freeze({
		SetRole = setRole,
		Destroy = function()
			cleanup:Destroy()
		end,
	})
end

return table.freeze(AudioRouter)
