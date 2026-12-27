--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")
local Shared = game:GetService("ReplicatedStorage").Shared
local AudioNet = require(Shared.Network.AudioNet)
local AudioTypes = require(Shared.Types.AudioTypes)
local Cleanup = require(Shared.Util.Cleanup)

local AudioScheduler = {}

function AudioScheduler.new(players: { AudioPlayer }, track: AudioTypes.TrackConfig)
	local cleanup = Cleanup.new()
	local actions: { [AudioPlayer]: number } = {}
	local revision = -1
	local pending: AudioNet.State? = nil
	local deadline = 0
	local looping = false
	local origin: number? = nil

	local function stop()
		origin = nil
		pending = nil
		for _, player in players do
			local action = actions[player]
			if action then
				player:Cancel(action)
			end
			player:Stop()
		end
		table.clear(actions)
	end

	local function apply(state: AudioNet.State)
		if state.revision <= revision then
			return
		end
		revision = state.revision
		stop()
		if state.isPlaying and state.trackId == track.id and state.duration == track.durationSeconds then
			pending = state
			deadline = os.clock() + 20
		end
	end

	local function schedule()
		local state = pending
		if not state then
			return
		end
		for _, player in players do
			if not player.IsReady or player.TimeLength < state.duration then
				if os.clock() >= deadline then
					warn("[BloxHero] event=audio_unavailable stem=" .. player.Name .. " asset=" .. player.Asset)
					pending = nil
				end
				return
			end
		end

		pending = nil
		-- O relógio global já inclui o trânsito. O RTT só dimensiona a margem
		-- de preparação para inícios tardios ou muito próximos.
		local lead = math.clamp(Players.LocalPlayer:GetNetworkPing() / 2 + 0.1, 0.1, 0.5)
		local remaining = state.serverStartTime - Workspace:GetServerTimeNow()
		local delaySeconds = math.max(remaining, lead)
		local mixerStart = SoundService:GetMixerTime() + delaySeconds
		local position = delaySeconds - remaining
		looping = state.looping
		if looping then
			position %= state.duration
		elseif position >= state.duration then
			return
		end

		origin = mixerStart - position - track.chartOffsetSeconds
		local region = NumberRange.new(0, state.duration)
		for _, player in players do
			player.PlaybackRegion = region
			player.LoopRegion = region
			player.Looping = looping
			player.TimePosition = position
			actions[player] = player:Play(mixerStart)
		end
		print(string.format("[BloxHero] event=scheduled track=%s position=%.3f delay=%.3f", track.id, position, delaySeconds))
	end

	local function reportDrift()
		local positions: { number } = {}
		for _, player in players do
			if not player.IsPlaying then
				warn("[BloxHero] event=drift_unavailable stem=" .. player.Name)
				return
			end
			table.insert(positions, player.TimePosition)
		end
		local maximum = 0
		for index, position in positions do
			for other = index + 1, #positions do
				local delta = math.abs(position - positions[other])
				if looping then
					delta %= track.durationSeconds
					delta = math.min(delta, track.durationSeconds - delta)
				end
				maximum = math.max(maximum, delta)
			end
		end
		print(string.format("[BloxHero] event=drift stems=%d maxMs=%.3f", #positions, maximum * 1000))
	end

	local net = AudioNet.connect()
	cleanup:Add(net.StartTrack.OnClientEvent:Connect(apply))
	cleanup:Add(net.StopTrack.OnClientEvent:Connect(apply))
	cleanup:Add(RunService.Heartbeat:Connect(schedule))
	net.RequestSyncState:FireServer()

	return table.freeze({
		ReportDrift = reportDrift,
		-- Tempo contínuo, inclusive na virada do loop e na contagem inicial.
		GetTime = function(): number?
			local start = origin
			if not start then
				return nil
			end
			local elapsed = SoundService:GetMixerTime() - start
			if not looping and elapsed >= track.durationSeconds then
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
