--!strict

local Workspace = game:GetService("Workspace")
local SoundService = game:GetService("SoundService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)
local AudioTypes = require(Shared.Types.AudioTypes)

local AudioRouter = {}

function AudioRouter.new(faders: { [AudioTypes.Stem]: AudioFader }, arenaName: string, role: AudioTypes.ListenerRole)
	local cleanup = Cleanup.new()
	local output = Instance.new("AudioDeviceOutput")
	output.Name = "BloxHeroOutput"
	output.Parent = SoundService
	cleanup:Add(output)

	local reverb: AudioReverb? = nil
	local punch: AudioCompressor? = nil
	local function wire(source: Instance, target: Instance)
		local link = Instance.new("Wire")
		link.SourceInstance = source
		link.TargetInstance = target
		link.Parent = output
	end

	if role == "Audience" then
		local room = Instance.new("AudioReverb")
		room.Bypass = true
		room.WetLevel = -16
		room.DryLevel = 0
		room.DecayTime = 1.8
		room.Parent = output
		reverb = room
		local bus = Instance.new("AudioCompressor")
		bus.Bypass = true
		bus.Threshold = -20
		bus.Ratio = 2
		bus.MakeupGain = 1.5
		bus.Parent = output
		punch = bus
		for stem, fader in faders do
			wire(fader, if stem == "Drums" or stem == "Bass" then bus else room)
		end
		wire(bus, room)
		local listener = Instance.new("AudioListener")
		listener.AudioInteractionGroup = "BloxHeroStage"
		local function attach()
			listener.Parent = Workspace.CurrentCamera
		end
		attach()
		cleanup:Add(listener)
		cleanup:Add(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(attach))
		wire(listener, output)

		-- A arena persistente pode chegar depois do snapshot da sessão.
		local connected: { [Instance]: boolean } = {}
		local function connectTower(part: Instance)
			local pa = part.Parent
			local arena = pa and pa.Parent
			if connected[part] or not part:IsA("BasePart") or not pa or pa.Name ~= "PA"
				or not arena or arena.Name ~= arenaName or arena.Parent ~= Workspace then
				return
			end
			connected[part] = true
			local emitter = Instance.new("AudioEmitter")
			emitter.AudioInteractionGroup = listener.AudioInteractionGroup
			emitter:SetDistanceAttenuation({ [0] = 0.5, [65] = 0.5, [155] = 0 })
			emitter.Parent = part
			cleanup:Add(emitter)
			wire(room, emitter)
		end
		cleanup:Add(Workspace.DescendantAdded:Connect(connectTower))
		local arena = Workspace:FindFirstChild(arenaName)
		local pa = arena and arena:FindFirstChild("PA")
		if pa then
			for _, tower in pa:GetChildren() do
				connectTower(tower)
			end
		end
	else
		for _, fader in faders do
			wire(fader, output)
		end
	end

	return table.freeze({
		SetFX = function(arena: boolean, compression: boolean)
			if reverb then
				reverb.Bypass = not arena
			end
			if punch then
				punch.Bypass = not compression
			end
		end,
		Destroy = function()
			cleanup:Destroy()
		end,
	})
end

return table.freeze(AudioRouter)
