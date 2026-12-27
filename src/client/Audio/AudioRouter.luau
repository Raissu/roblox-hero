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

	local function route(target: Instance)
		for _, fader in faders do
			local wire = Instance.new("Wire")
			wire.SourceInstance = fader
			wire.TargetInstance = target
			wire.Parent = output
		end
	end

	if role == "Audience" then
		local listener = Instance.new("AudioListener")
		listener.AudioInteractionGroup = "BloxHeroStage"
		local function attach()
			listener.Parent = Workspace.CurrentCamera
		end
		attach()
		cleanup:Add(listener)
		cleanup:Add(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(attach))
		local monitor = Instance.new("Wire")
		monitor.SourceInstance = listener
		monitor.TargetInstance = output
		monitor.Parent = output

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
			route(emitter)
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
		route(output)
	end

	return table.freeze({
		Destroy = function()
			cleanup:Destroy()
		end,
	})
end

return table.freeze(AudioRouter)
