--!strict

local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)
local Lobby = require(Shared.Types.LobbyTypes)
local Types = require(Shared.Types.RhythmTypes)
local Catalog = require(Shared.SongCatalog)
local Finish = require(script.Parent.HighwayFinish)
local Meters = require(script.Parent.HighwayMeters)
local Config = require(Shared.Config.RhythmConfig)
local Engine = require(script.Parent.Parent.Rhythm.NoteTrackEngine)
local T = require(script.Parent.DesignTokens)

local HighwaySurface = require(script.Parent.HighwaySurface)
local UI = require(script.Parent.Surface)
local Motion = require(script.Parent.Components.UIAnimator)
local frame = UI.frame

local HighwayHUD = {}

local function label(parent: Instance, value: string, x: number, y: number, w: number, h: number,
	size: number, color: Color3, font: Enum.Font, centered: boolean?)
	local text = Instance.new("TextLabel")
	text.Name = value
	text.BackgroundTransparency = 1
	text.Text = value
	text.Position = UDim2.fromOffset(x, y)
	text.Size = UDim2.fromOffset(w, h)
	text.Font = font
	text.TextColor3 = color
	text.TextSize = size
	text.TextXAlignment = if centered then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
	text.Parent = parent
	return text
end

local function calibration(panel: Frame, cleanup: Cleanup.Cleanup, offsets: Types.OffsetSettings, changed: () -> ())
	local function row(y: number, title: string, key: "audioOffsetMs" | "visualOffsetMs")
		label(panel, title, 16, y, 200, 24, 14, T.Muted, T.Label)
		local value = label(panel, tostring(if key == "audioOffsetMs" then offsets.audioOffsetMs else offsets.visualOffsetMs) .. " ms", 62, y + 30, 110, 40, 19, T.Ivory, T.Digits, true)
		for index, direction in { -1, 1 } do
			local button = Instance.new("TextButton")
			button.Name = title .. (if direction > 0 then "Plus" else "Minus")
			button.Text = if direction > 0 then "+" else "−"
			button.BackgroundColor3 = T.Coal
			button.BorderSizePixel = 0
			button.TextColor3 = T.Safety
			button.TextSize = 25
			button.Font = T.Label
			button.Position = UDim2.fromOffset(16 + (index - 1) * 158, y + 30)
			button.Size = UDim2.fromOffset(44, 40)
			button.Parent = panel
			Motion.button(button)
			cleanup:Add(button.Activated:Connect(function()
				local current = if key == "audioOffsetMs" then offsets.audioOffsetMs else offsets.visualOffsetMs
				local nextValue = math.clamp(current + direction * Config.OffsetStepMs, -Config.MaxOffsetMs, Config.MaxOffsetMs)
				if key == "audioOffsetMs" then
					offsets.audioOffsetMs = nextValue
				else
					offsets.visualOffsetMs = nextValue
				end
				value.Text = string.format("%+d ms", nextValue)
				changed()
			end))
		end
	end
	row(58, "ÁUDIO", "audioOffsetMs")
	row(148, "VISUAL", "visualOffsetMs")
end

type Row = { body: Frame, role: TextLabel, name: TextLabel, value: TextLabel, bar: Frame }

local function bandPanel(canvas: Frame)
	local panel = frame(canvas, "Band", 8, 87, 307, 58, T.Coal)
	panel.Visible = false
	local size = Instance.new("UIScale")
	size.Scale = 0.86
	size.Parent = panel
	UI.finish(panel)
	panel.BackgroundTransparency = 0.29
	frame(panel, "Live", 12, 15, 8, 8, T.Rust)
	label(panel, "BANDA AO VIVO", 28, 7, 151, 24, 15, T.Ivory, T.Display)
	local total = label(panel, "000000", 179, 4, 116, 30, 21, T.Safety, T.Digits)
	total.TextXAlignment = Enum.TextXAlignment.Right
	frame(panel, "Rule", 12, 37, 283, 1, T.Rule)
	local rows: { Row } = {}
	local roles = { "Guitar", "Bass", "Drums", "Vocals" }
	local titles = { "GUITARRA", "BAIXO", "BATERIA", "VOZ" }
	for i, name in roles do
		local body = frame(panel, name, 12, 42, 283, 40, T.Coal)
		body.BackgroundTransparency = 1
		body.Visible = false
		local role = label(body, titles[i], 0, 1, 84, 23, 13, T.Muted, T.Label)
		local player = label(body, "", 85, 1, 122, 23, 15, T.Ivory, T.Label)
		player.TextTruncate = Enum.TextTruncate.AtEnd
		local value = label(body, "", 209, 1, 74, 23, 14, T.Safety, T.Digits)
		value.TextXAlignment = Enum.TextXAlignment.Right
		local rail = frame(body, "Meter", 0, 27, 283, 4, T.Rule)
		local bar = frame(rail, "Fill", 0, 0, 0, 4, T.Safety)
		rows[i] = { body = body, role = role, name = player, value = value, bar = bar }
	end
	local function update(board: Lobby.Board, instrument: string)
		total.Text = string.format("%06d", board.total)
		local count = 0
		for i, role in roles do
			local row = rows[i]
			local name = board.crew[role]
			local ratio = 1
			local value = "MIC"
			for _, score in board.scores do
				if score.role == role then
					name = score.name
					ratio = score.accuracy / 100
					value = string.format("%dx %3d%%", score.multiplier, score.accuracy)
					break
				end
			end
			row.body.Visible = name ~= nil and role ~= instrument
			if name and role ~= instrument then
				row.body.Position = UDim2.fromOffset(12, 42 + count * 39)
				row.name.Text = name
				row.value.Text = value
				row.bar.Size = UDim2.fromScale(ratio, 1)
				row.bar.BackgroundColor3 = if i > 3 then T.Muted elseif ratio < 0.5 then T.Rust else T.Safety
				count += 1
			end
		end
		panel.Visible = count > 0
		panel.Size = UDim2.fromOffset(307, 46 + count * 39)
	end
	return update
end

function HighwayHUD.new(entries: { Engine.Occurrence }, offsets: Types.OffsetSettings, instrument: string,
	trackId: string, difficulty: Types.Difficulty, calibrate: (() -> ())?)
	local cleanup = Cleanup.new()
	local gui = Instance.new("ScreenGui")
	gui.Name = "HighwayHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	cleanup:Add(gui)
	local canvas = frame(gui, "Console", 0, 0, 1000, 640, T.Coal)
	canvas.BackgroundTransparency = 1
	canvas.AnchorPoint = Vector2.new(0.5, 0.5)
	canvas.Position = UDim2.fromScale(0.5, 0.5)
	local scale = Instance.new("UIScale")
	scale.Parent = canvas
	local updateBand = bandPanel(canvas)
	local motion = Motion.layer({ canvas })
	local function resize()
		local size = gui.AbsoluteSize
		scale.Scale = math.min(size.X / 1030, size.Y / 660)
	end
	resize()
	cleanup:Add(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize))

	local song = Catalog.ById[trackId]
	local surface = HighwaySurface.new(canvas, entries, offsets, song.tempo, song.durationSeconds)
	local title = frame(canvas, "NowPlaying", 363, 9, 274, 63, T.Steel)
	Finish.edge(title, 7, T.Rule)
	Finish.shade(title, false)
	frame(title, "Edge", 36, 60, 202, 3, T.Rust)
	local songName = label(title, song.title, 10, 2, 254, 27, 21, T.Ivory, T.Display, true)
	songName.TextTruncate = Enum.TextTruncate.AtEnd
	label(title, string.upper(Lobby.Labels[instrument] .. "   /   " .. difficulty),
		6, 32, 262, 23, 14, T.Safety, T.Digits, true)

	local meters = Meters.new(canvas)
	if calibrate then
		local panel = frame(canvas, "Soundcheck", 755, 114, 234, 240, T.Steel)
		UI.finish(panel)
		frame(panel, "Stripe", 0, 0, 234, 5, T.Safety)
		UI.header(panel, "SOUNDCHECK", 0, 10, 234, 40, 23)
		calibration(panel, cleanup, offsets, calibrate)
	end

	local function feedback(hit: Types.HitJudgement, lane: number)
		meters.Feedback(if hit == "Miss" then -11 elseif hit == "Perfect" then 7 else 4)
		surface.Impact(lane, hit)
	end

	return table.freeze({
		Reset = function()
			surface.Reset()
			meters.Reset()
		end,
		Reconcile = function(score: Lobby.Score, board: Lobby.Board)
			meters.Reconcile(score)
			updateBand(board, instrument)
		end,
		Render = function(now: number)
			meters.Render()
			surface.Render(now)
		end,
		Retire = surface.Retire,
		Feedback = feedback,
		Highlight = surface.Highlight,
		SetVisible = function(visible: boolean)
			if visible then
				gui.Enabled = true
				motion.Show()
			else
				motion.Hide()
			end
		end,
		Destroy = function()
			gui.Name = "OutgoingHighway"
			motion.Close(function()
				motion.Destroy()
				surface.Destroy()
				cleanup:Destroy()
			end)
		end,
	})
end

return table.freeze(HighwayHUD)
