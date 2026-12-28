--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LobbyNet = {}

function LobbyNet.create(): Folder
	local folder = Instance.new("Folder")
	folder.Name = "LobbyNet"
	for _, name in { "Action", "State", "Notice", "NoteHitReport", "Board", "Show", "Difficulty", "Judgement", "Calibrate" } do
		local event = Instance.new("RemoteEvent")
		event.Name = name
		event.Parent = folder
	end
	return folder
end

function LobbyNet.connect(root: Folder?)
	local folder = root or ReplicatedStorage:WaitForChild("LobbyNet")
	return table.freeze({
		Calibrate = folder:WaitForChild("Calibrate") :: RemoteEvent,
		Action = folder:WaitForChild("Action") :: RemoteEvent,
		State = folder:WaitForChild("State") :: RemoteEvent,
		Notice = folder:WaitForChild("Notice") :: RemoteEvent,
		NoteHitReport = folder:WaitForChild("NoteHitReport") :: RemoteEvent,
		Difficulty = folder:WaitForChild("Difficulty") :: RemoteEvent,
		Judgement = folder:WaitForChild("Judgement") :: RemoteEvent,
		Show = folder:WaitForChild("Show") :: RemoteEvent,
		Board = folder:WaitForChild("Board") :: RemoteEvent,
	})
end

return table.freeze(LobbyNet)
