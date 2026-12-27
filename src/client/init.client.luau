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

-- Laboratório da Fase 1. A sessão real definirá o instrumento e o papel.
local function startLab()
	local cleanup = Cleanup.new()
	local mixer = StemMixer.new(DemoTrack, "Guitar")
	local router = AudioRouter.new(mixer.Faders)
	local scheduler = AudioScheduler.new(mixer.Players, DemoTrack)
	local role: AudioTypes.ListenerRole = "Musician"

	cleanup:Add(UserInputService.InputBegan:Connect(function(input, processed)
		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.One then
			role = if role == "Musician" then "Audience" else "Musician"
			router.SetRole(role)
			mixer.SetRole(role)
			print("[BloxHero] event=role value=" .. role)
		elseif key == Enum.KeyCode.Two or key == Enum.KeyCode.Three then
			local missed = key == Enum.KeyCode.Two
			mixer.SetMiss("Guitar", missed)
			print("[BloxHero] event=guitar missed=" .. tostring(missed))
		elseif key == Enum.KeyCode.Four then
			scheduler.ReportDrift()
		end
	end))

	script.Destroying:Once(function()
		cleanup:Destroy()
		scheduler.Destroy()
		router.Destroy()
		mixer.Destroy()
	end)
end

if RunService:IsStudio() then
	startLab()
end
print("[BloxHero] context=client event=initialized")
