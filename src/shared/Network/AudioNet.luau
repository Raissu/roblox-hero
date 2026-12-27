--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

export type State = {
	trackId: string,
	serverStartTime: number,
	duration: number,
	isPlaying: boolean,
	looping: boolean,
	revision: number,
}

local AudioNet = {}

-- O único pedido aceito é RequestSyncState sem argumentos.
-- A resposta usa o mesmo snapshot versionado dos broadcasts.
function AudioNet.create()
	local folder = Instance.new("Folder")
	folder.Name = "AudioNet"
	for _, name in { "RequestSyncState", "StartTrack", "StopTrack" } do
		local event = Instance.new("RemoteEvent")
		event.Name = name
		event.Parent = folder
	end
	return folder
end

function AudioNet.connect()
	local folder = ReplicatedStorage:WaitForChild("AudioNet")
	return table.freeze({
		RequestSyncState = folder:WaitForChild("RequestSyncState") :: RemoteEvent,
		StartTrack = folder:WaitForChild("StartTrack") :: RemoteEvent,
		StopTrack = folder:WaitForChild("StopTrack") :: RemoteEvent,
	})
end

return table.freeze(AudioNet)
