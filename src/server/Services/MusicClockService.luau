--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local AudioNet = require(Shared.Network.AudioNet)
local Cleanup = require(Shared.Util.Cleanup)
local DemoTrack = require(Shared.Config.DemoTrack)

local MusicClockService = {}

function MusicClockService.new()
	local cleanup = Cleanup.new()
	local folder = AudioNet.create()
	cleanup:Add(folder)
	local request = folder:WaitForChild("RequestSyncState") :: RemoteEvent
	local start = folder:WaitForChild("StartTrack") :: RemoteEvent
	local stop = folder:WaitForChild("StopTrack") :: RemoteEvent
	local lastRequest: { [Player]: number } = {}
	local destroyed = false
	local state: AudioNet.State = table.freeze({
		trackId = DemoTrack.id,
		serverStartTime = 0,
		duration = DemoTrack.durationSeconds,
		isPlaying = false,
		looping = false,
		revision = 0,
	})

	cleanup:Add(request.OnServerEvent:Connect(function(player: Player, ...: unknown)
		if select("#", ...) ~= 0 or player.Parent ~= Players then
			return
		end
		local now = Workspace:GetServerTimeNow()
		if now - (lastRequest[player] or 0) < 0.5 then
			return
		end
		lastRequest[player] = now
		local event = if state.isPlaying then start else stop
		event:FireClient(player, state)
	end))
	cleanup:Add(Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end))
	folder.Parent = ReplicatedStorage

	local service = {}

	local function publish(playing: boolean)
		state = table.freeze({
			trackId = DemoTrack.id,
			serverStartTime = if playing then Workspace:GetServerTimeNow() + 3 else state.serverStartTime,
			duration = DemoTrack.durationSeconds,
			isPlaying = playing,
			looping = playing,
			revision = state.revision + 1,
		})
		local event = if playing then start else stop
		event:FireAllClients(state)
	end

	function service.StartDemoLoop()
		if RunService:IsStudio() and not destroyed and not state.isPlaying then
			publish(true)
		end
	end

	function service.StopTrack()
		if not destroyed and state.isPlaying then
			publish(false)
		end
	end

	function service.Destroy()
		service.StopTrack()
		destroyed = true
		cleanup:Destroy()
		table.clear(lastRequest)
	end

	return table.freeze(service)
end

return table.freeze(MusicClockService)
