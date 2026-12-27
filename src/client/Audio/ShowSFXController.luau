--!strict

local SoundService = game:GetService("SoundService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)
local Types = require(Shared.Types.LobbyTypes)

local ShowSFXController = {}

function ShowSFXController.new()
	local cleanup = Cleanup.new()
	local output = Instance.new("AudioDeviceOutput")
	output.Name = "ShowSFX"
	output.Parent = SoundService
	cleanup:Add(output)
	local function sample(name: string, id: string, volume: number): AudioPlayer
		local player = Instance.new("AudioPlayer")
		player.Name = name
		player.Asset = "rbxassetid://" .. id
		player.Volume = volume
		player.Parent = output
		local wire = Instance.new("Wire")
		wire.SourceInstance = player
		wire.TargetInstance = output
		wire.Parent = player
		return player
	end

	local pick = sample("Miss", "79788454194236", 0.38)
	pick.PlaybackSpeed = 0.72
	local applause = sample("Applause", "113430121081082", 0.18)
	local cheers = sample("Cheers", "95419260268767", 0.17)
	local lastMiss = 0
	local session = ""
	local peak = 1
	local finished = false
	local function play(player: AudioPlayer)
		player.TimePosition = 0
		player:Play()
	end

	local function reset()
		session = ""
		peak = 1
		finished = false
		pick:Stop()
		applause:Stop()
		cheers:Stop()
	end

	local function react(board: Types.Board, results: boolean)
		if board.session ~= session then
			reset()
			session = board.session
		end
		if finished then
			return
		end
		if results then
			finished = true
			if next(board.scores) then
				play(applause)
				play(cheers)
			end
			return
		end
		local best = 1
		for _, score in board.scores do
			best = math.max(best, score.multiplier)
		end
		if peak < 3 and best >= 3 then
			play(applause)
		end
		if peak < 4 and best >= 4 then
			play(cheers)
		end
		peak = best
	end

	return table.freeze({
		Miss = function()
			local now = os.clock()
			if now - lastMiss >= 0.12 then
				lastMiss = now
				play(pick)
			end
		end,
		React = react,
		Reset = reset,
		Destroy = function()
			cleanup:Destroy()
		end,
	})
end

return table.freeze(ShowSFXController)
