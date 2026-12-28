--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)
local Types = require(Shared.Types.LobbyTypes)
local Rhythm = require(Shared.Types.RhythmTypes)
local T = require(script.Parent.DesignTokens)

local MusicianFeedbackHUD = {}
type Indicator = { gui: BillboardGui, label: TextLabel, start: number }
local lifetime = 0.45

function MusicianFeedbackHUD.new(remote: RemoteEvent)
	local cleanup = Cleanup.new()
	local root = Instance.new("Folder")
	root.Name = "MusicianFeedback"
	root.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	cleanup:Add(root)
	local active: { [number]: Indicator } = {}
	local session: string? = nil
	local roster: { [string]: string } = {}
	local function create(id: number): Indicator
		local gui = Instance.new("BillboardGui")
		gui.Name = tostring(id)
		gui.Size = UDim2.fromOffset(104, 25)
		gui.StudsOffsetWorldSpace = Vector3.new(0, 2.45, 0)
		gui.MaxDistance = 145
		gui.AlwaysOnTop = true
		gui.Enabled = false
		local label = Instance.new("TextLabel")
		label.Name = "Judgement"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.TextStrokeColor3 = T.Coal
		label.Font = T.Display
		label.TextSize = 16
		label.Parent = gui
		gui.Parent = root
		return { gui = gui, label = label, start = 0 }
	end
	local function seated(player: Player): boolean
		return roster.Guitar == player.Name or roster.Bass == player.Name or roster.Drums == player.Name
	end
	cleanup:Add(remote.OnClientEvent:Connect(function(key: string, id: number, hit: Rhythm.HitJudgement)
		if session ~= key then return end
		local player = Players:GetPlayerByUserId(id)
		local head = player and player.Character and player.Character:FindFirstChild("Head")
		if not player or not seated(player) or not head or not head:IsA("BasePart") then return end
		local item = active[id] or create(id)
		active[id] = item
		item.start = os.clock()
		item.gui.Adornee = head
		item.label.Text = if hit == "Perfect" then "PERFEITO" elseif hit == "Good" then "BOM" else "ERRO"
		item.label.TextColor3 = if hit == "Perfect" then T.Safety elseif hit == "Good" then T.Ivory else T.Rust
		item.label.TextTransparency = 0
		item.label.TextStrokeTransparency = 0.12
		item.gui.Enabled = true
	end))
	cleanup:Add(RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for _, item in active do
			if item.gui.Enabled then
				local fade = math.clamp((now - item.start) / lifetime, 0, 1) ^ 2
				item.label.TextTransparency = fade
				item.label.TextStrokeTransparency = 0.12 + 0.88 * fade
				item.gui.Enabled = fade < 1
			end
		end
	end))
	return table.freeze({
		Update = function(view: Types.View)
			local nextSession = if view.clock and (view.role == "Audience" or view.role == "Engineer") then view.clock.id else nil
			roster = view.seats
			for id, item in active do
				local player = Players:GetPlayerByUserId(id)
				if nextSession ~= session or not player or not seated(player) then
					item.gui:Destroy()
					active[id] = nil
				end
			end
			session = nextSession
		end,
		Destroy = function()
			cleanup:Destroy()
			table.clear(active)
		end,
	})
end

return table.freeze(MusicianFeedbackHUD)
