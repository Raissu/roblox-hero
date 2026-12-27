--!strict

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local AudioTypes = require(Shared.Types.AudioTypes)
local Cleanup = require(Shared.Util.Cleanup)
local DemoTrack = require(Shared.Config.DemoTrack)
local AudioRouter = require(script.Audio.AudioRouter)
local AudioScheduler = require(script.Audio.AudioScheduler)
local StemMixer = require(script.Audio.StemMixer)

local RhythmSessionController = require(script.Rhythm.RhythmSessionController)
local function startLab()
	local cleanup = Cleanup.new()
	local instrument: AudioTypes.Stem = "Guitar"
	local mixer = StemMixer.new(DemoTrack, instrument)
	local router = AudioRouter.new(mixer.Faders)
	local scheduler = AudioScheduler.new(mixer.Players, DemoTrack)
	local rhythm = RhythmSessionController.new(scheduler.GetTime, instrument, mixer.SetStemMissed)
	local role: AudioTypes.ListenerRole = "Musician"

	cleanup:Add(UserInputService.InputBegan:Connect(function(input, processed)
		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.F4 then
			role = if role == "Musician" then "Audience" else "Musician"
			rhythm.SetRole(role)
			router.SetRole(role)
			mixer.SetRole(role)
			print("[BloxHero] event=role value=" .. role)
		end
	end))

	script.Destroying:Once(function()
		cleanup:Destroy()
		rhythm.Destroy()
		scheduler.Destroy()
		router.Destroy()
		mixer.Destroy()
	end)
end

if RunService:IsStudio() then
	startLab()
end
print("[BloxHero] context=client event=initialized")
