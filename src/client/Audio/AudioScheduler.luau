--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")
local Shared = game:GetService("ReplicatedStorage").Shared
local Lobby = require(Shared.Types.LobbyTypes)
local Catalog = require(Shared.Songs.Catalog)
local AudioTypes = require(Shared.Types.AudioTypes)
local Cleanup = require(Shared.Util.Cleanup)

local AudioScheduler = {}

function AudioScheduler.new(players: { AudioPlayer }, track: AudioTypes.TrackConfig, clock: Lobby.Clock)
	local cleanup = Cleanup.new()
	local actions: { [AudioPlayer]: number } = {}
	local pending = true
	local deadline = os.clock() + 20
	local speed = Catalog.ById[clock.song].speed
	local origin: number? = nil

	local function stop()
		origin = nil
		pending = false
		for _, player in players do
			local action = actions[player]
			if action then
				player:Cancel(action)
			end
			player:Stop()
		end
		table.clear(actions)
	end

	local function schedule()
		if not pending then
			return
		end
		for _, player in players do
			if not player.IsReady or player.TimeLength < track.durationSeconds then
				if os.clock() >= deadline then
					warn("[BloxHero] event=audio_unavailable stem=" .. player.Name .. " asset=" .. player.Asset)
					pending = false
				end
				return
			end
		end

		pending = false
		-- O relógio global já inclui o trânsito. O RTT só dimensiona a margem
		-- de preparação para inícios tardios ou muito próximos.
		local lead = math.clamp(Players.LocalPlayer:GetNetworkPing() / 2 + 0.1, 0.1, 0.5)
		local remaining = clock.start - Workspace:GetServerTimeNow()
		local delaySeconds = math.max(remaining, lead)
		local mixerStart = SoundService:GetMixerTime() + delaySeconds
		local position = delaySeconds - remaining
		if position >= clock.duration then
			return
		end

		origin = mixerStart - position - track.chartOffsetSeconds
		local region = NumberRange.new(0, track.durationSeconds)
		for _, player in players do
			player.PlaybackRegion = region
			player.PlaybackSpeed = speed
			player.Looping = false
			player.TimePosition = position * speed
			actions[player] = player:Play(mixerStart)
		end
		print(string.format("[BloxHero] event=scheduled track=%s position=%.3f delay=%.3f", clock.song, position, delaySeconds))
	end

	cleanup:Add(RunService.Heartbeat:Connect(schedule))

	return table.freeze({
		-- Tempo contínuo, incluindo a contagem inicial.
		GetTime = function(): number?
			local start = origin
			if not start then
				return nil
			end
			local elapsed = SoundService:GetMixerTime() - start
			if elapsed >= clock.duration then
				return nil
			end
			return elapsed
		end,
		Destroy = function()
			cleanup:Destroy()
			stop()
		end,
	})
end

return table.freeze(AudioScheduler)
