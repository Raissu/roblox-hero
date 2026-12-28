--!strict

local Workspace = game:GetService("Workspace")
local SoundService = game:GetService("SoundService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)
local Types = require(Shared.Types.LobbyTypes)
local AudioTypes = require(Shared.Types.AudioTypes)

local AudioRouter = {}

function AudioRouter.new(faders: { [AudioTypes.Stem]: AudioFader }, arenaName: string, role: AudioTypes.ListenerRole)
	local cleanup = Cleanup.new()
	local output = Instance.new("AudioDeviceOutput")
	output.Name = "WackenHeroOutput"
	output.Parent = SoundService
	cleanup:Add(output)

	local meters: { [string]: AudioAnalyzer } = {}
	local apply: (Types.Show) -> () = function() end
	local function wire(source: Instance, target: Instance)
		local link = Instance.new("Wire")
		link.SourceInstance = source
		link.TargetInstance = target
		link.Parent = output
	end

	-- O retorno dos músicos nunca atravessa o processamento do PA.
	if role == "Musician" then
		for _, fader in faders do wire(fader, output) end
	else
		local controls: { [string]: AudioFader } = {}
		local function meter(key: string, source: Instance)
			if role ~= "Engineer" then return end
			local analyzer = Instance.new("AudioAnalyzer")
			analyzer.Name = key .. "Peak"
			analyzer.SpectrumEnabled = false
			analyzer.Parent = output
			wire(source, analyzer)
			meters[key] = analyzer
		end
		local function control(key: string): AudioFader
			local fader = Instance.new("AudioFader")
			fader.Name = key
			fader.Parent = output
			controls[key] = fader
			return fader
		end
		local room = Instance.new("AudioReverb")
		room.Bypass = true
		room.WetLevel = -16
		room.DryLevel = 0
		room.DecayTime = 1.8
		room.Parent = output
		local bus = Instance.new("AudioCompressor")
		bus.Bypass = true
		bus.Threshold = -20
		bus.Ratio = 2
		bus.MakeupGain = 1.5
		bus.Parent = output
		for stem, fader in faders do
			local trim = control(stem)
			wire(fader, trim)
			meter(stem, trim)
			wire(trim, if stem == "Drums" or stem == "Bass" then bus else room)
		end
		wire(bus, room)
		local eq = Instance.new("AudioEqualizer")
		eq.Parent = output
		local master = control("Master")
		local limiter = Instance.new("AudioLimiter")
		limiter.MaxLevel = -1
		limiter.Parent = output
		wire(room, eq)
		wire(eq, master)
		wire(master, limiter)
		meter("Master", limiter)
		apply = function(show: Types.Show)
			local gains = show.gains
			for key, fader in controls do
				fader.Volume = 10 ^ (gains[key] / 20)
			end
			eq.LowGain, eq.MidGain, eq.HighGain = gains.Low, gains.Mid, gains.High
			room.Bypass, bus.Bypass = not show.reverb, not show.punch
		end
		if role == "Engineer" then
			-- Pré-escuta 2D da mesma mixagem, independente da câmera.
			wire(limiter, output)
		else
			local listener = Instance.new("AudioListener")
			listener.AudioInteractionGroup = "WackenHeroStage"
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
				wire(limiter, emitter)
			end
			cleanup:Add(Workspace.DescendantAdded:Connect(connectTower))
			local arena = Workspace:FindFirstChild(arenaName)
			local pa = arena and arena:FindFirstChild("PA")
			if pa then
				for _, tower in pa:GetChildren() do
					connectTower(tower)
				end
			end
		end
	end

	return table.freeze({
		Apply = apply,
		Meters = meters,
		Destroy = function()
			cleanup:Destroy()
		end,
	})
end

return table.freeze(AudioRouter)
