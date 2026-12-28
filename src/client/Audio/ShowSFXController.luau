--!strict

local SoundService = game:GetService("SoundService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)

local ShowSFXController = {}

function ShowSFXController.new()
	local cleanup = Cleanup.new()
	local output = Instance.new("AudioDeviceOutput")
	output.Name = "ShowSFX"
	output.Parent = SoundService
	cleanup:Add(output)
	local pick = Instance.new("AudioPlayer")
	pick.Name = "Miss"
	pick.Asset = "rbxassetid://79788454194236"
	pick.Volume = 0.38
	pick.PlaybackSpeed = 0.72
	pick.Parent = output
	local wire = Instance.new("Wire")
	wire.SourceInstance = pick
	wire.TargetInstance = output
	wire.Parent = pick
	local lastMiss = -math.huge

	return table.freeze({
		Miss = function()
			local now = os.clock()
			if now - lastMiss >= 0.12 then
				lastMiss = now
				pick.TimePosition = 0
				pick:Play()
			end
		end,
		Reset = function() pick:Stop() end,
		Destroy = function()
			cleanup:Destroy()
		end,
	})
end

return table.freeze(ShowSFXController)
