--!strict

local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)
local Lobby = require(Shared.Types.LobbyTypes)
local Types = require(Shared.Types.RhythmTypes)
local Catalog = require(Shared.SongCatalog)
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

local function calibration(panel: Frame, cleanup: Cleanup.Cleanup, offsets: Types.OffsetSettings)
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
			end))
		end
	end
	row(58, "ÁUDIO", "audioOffsetMs")
	row(148, "VISUAL", "visualOffsetMs")
end

type Row = { body: Frame, role: TextLabel, name: TextLabel, value: TextLabel, bar: Frame }

local function bandPanel(gui: ScreenGui)
	local panel = frame(gui, "Band", 18, 72, 307, 58, T.Coal)
	local size = Instance.new("UIScale")
	size.Parent = panel
	UI.finish(panel)
	panel.BackgroundTransparency = 0.08
	frame(panel, "Live", 12, 15, 8, 8, T.Rust)
	label(panel, "BANDA AO VIVO", 28, 7, 151, 24, 15, T.Ivory, T.Display)
	local total = label(panel, "000000", 179, 4, 116, 30, 21, T.Safety, T.Digits)
	total.TextXAlignment = Enum.TextXAlignment.Right
	frame(panel, "Rule", 12, 37, 283, 1, T.Rule)
	local rows: { Row } = {}
	local roles = { "Guitar", "Bass", "Drums", "Vocals", "Engineer" }
	local titles = { "GUITARRA", "BAIXO", "BATERIA", "VOZ", "TÉCNICA" }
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
			local value = if role == "Engineer" then "FOH" else "MIC"
			for _, score in board.scores do
				if score.role == role then
					name = score.name
					ratio = score.accuracy / 100
					value = string.format("%dx %3d%%", score.multiplier, score.accuracy)
					break
				end
			end
			row.body.Visible = name ~= nil
			if name then
				row.body.Position = UDim2.fromOffset(12, 42 + count * 39)
				row.role.TextColor3 = if role == instrument then T.Safety else T.Muted
				row.name.Text = name
				row.value.Text = value
				row.bar.Size = UDim2.fromScale(ratio, 1)
				row.bar.BackgroundColor3 = if i > 3 then T.Muted elseif ratio < 0.5 then T.Rust else T.Safety
				count += 1
			end
		end
		panel.Size = UDim2.fromOffset(307, 46 + count * 39)
	end
	return size, update, panel
end

function HighwayHUD.new(entries: { Engine.Occurrence }, offsets: Types.OffsetSettings, instrument: string,
	trackId: string, difficulty: Types.Difficulty, practice: boolean)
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
	local bandScale, updateBand, band = bandPanel(gui)
	local motion = Motion.layer({ canvas, band })
	local function resize()
		local size = gui.AbsoluteSize
		scale.Scale = math.min(size.X / 1030, size.Y / 660)
		bandScale.Scale = scale.Scale
	end
	resize()
	cleanup:Add(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize))

	local song = Catalog.ById[trackId]
	local surface = HighwaySurface.new(canvas, entries, offsets, song.tempo, song.durationSeconds)
	local title = frame(canvas, "NowPlaying", 363, 9, 274, 63, T.Coal)
	UI.finish(title)
	frame(title, "Edge", 0, 60, 274, 3, T.Rust)
	local songName = label(title, song.title, 10, 2, 254, 27, 21, T.Ivory, T.Display, true)
	songName.TextTruncate = Enum.TextTruncate.AtEnd
	label(title, string.upper(Lobby.Labels[instrument] .. "   /   " .. difficulty),
		6, 32, 262, 23, 14, T.Safety, T.Digits, true)

	local function round(item: Frame)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = item
	end
	local function rack(name: string, x: number, y: number, h: number): Frame
		local body = frame(canvas, name, x, y, 172, h, T.Steel)
		UI.finish(body)
		for _, dx in { 5, 159 } do
			for _, dy in { 5, h - 13 } do
				local bolt = frame(body, "Bolt", dx, dy, 8, 8, T.Muted)
				round(bolt)
				frame(bolt, "Slot", 1, 3, 6, 2, T.Coal).Rotation = -35
			end
		end
		return body
	end
	local meter = rack("Combo", 31, 488, 98)
	frame(meter, "Stripe", 0, 0, 172, 4, T.Safety)
	local combo = label(meter, "0", 6, 8, 90, 48, 39, T.Ivory, T.Display, true)
	combo.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 39
	limit.Parent = combo
	label(meter, "COMBO", 6, 60, 90, 22, 14, T.Muted, T.Label, true)
	local box = frame(meter, "Multiplier", 99, 14, 60, 60, T.Safety)
	round(box)
	local multiplier = label(box, "1x", 0, 0, 60, 60, 30, T.Coal, T.Display, true)
	local progress = frame(meter, "Next", 17, 86, 138, 4, T.Rule)
	local fill = frame(progress, "Fill", 0, 0, 0, 4, T.Safety)

	local dial = rack("RockMeter", 31, 354, 127)
	local face = frame(dial, "Scale", 15, 14, 142, 81, T.Ivory)
	for i = -12, 12 do
		local angle = i * 5
		local rad = math.rad(angle)
		local tick = frame(face, "Tick", 71 + 62 * math.sin(rad), 74 - 62 * math.cos(rad),
			4, if i % 3 == 0 then 13 else 8, if i < -4 then T.Rust elseif i > 4 then T.MeterGreen else T.Safety)
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Rotation = angle
	end
	local needle = frame(face, "Needle", 71, 74, 2, 2, T.Coal)
	needle.AnchorPoint = Vector2.new(0.5, 0.5)
	frame(needle, "Arm", 0, -64, 2, 64, T.Coal)
	round(frame(face, "Hub", 65, 68, 12, 12, T.Coal))
	label(dial, "ROCK METER", 16, 97, 140, 26, 14, T.Ivory, T.Display, true)
	local target, last = 0, os.clock()
	local stats = rack("Score", 797, 488, 98)
	local display = frame(stats, "Display", 14, 12, 144, 43, T.Coal)
	local points = label(display, "0000000", 0, 0, 144, 43, 30, T.Lanes[1], T.Digits, true)
	local accuracy = label(stats, "PRECISÃO   —", 14, 56, 144, 28, 15, T.Muted, T.Label, true)
	local result = frame(canvas, "Judgement", 778, 396, 191, 82, T.Coal)
	result.Visible = false
	UI.finish(result)
	local judgement = label(result, "", 0, 2, 191, 44, 30, T.Ivory, T.Display, true)
	local timing = label(result, "", 0, 47, 191, 26, 16, T.Muted, T.Digits, true)
	local hideAt = 0
	if practice then
		local panel = frame(canvas, "Soundcheck", 755, 114, 234, 240, T.Steel)
		UI.finish(panel)
		frame(panel, "Stripe", 0, 0, 234, 5, T.Safety)
		UI.header(panel, "SOUNDCHECK", 0, 10, 234, 40, 23)
		calibration(panel, cleanup, offsets)
	end

	local function feedback(hit: Types.HitJudgement, delta: number?, lane: number)
		target = math.clamp(target + (if hit == "Miss" then -11 elseif hit == "Perfect" then 7 else 4), -60, 60)
		if hit ~= "Miss" then
			surface.Impact(lane, hit == "Perfect")
		end
		judgement.Text = string.upper(hit)
		judgement.TextColor3 = if hit == "Miss" then T.Lanes[2] elseif hit == "Perfect" then T.Safety else T.Ivory
		timing.Text = if delta then string.format("%+.0f ms", delta) else "PISTA   /   " .. tostring(lane)
		hideAt = os.clock() + 0.48
		result.Visible = true
	end

	return table.freeze({
		Reset = function()
			result.Visible = false
			points.Text = "0000000"
			target, needle.Rotation = 0, 0
			combo.Text = "0"
			multiplier.Text = "1x"
			fill.Size = UDim2.fromScale(0, 1)
		end,
		Reconcile = function(score: Lobby.Score, board: Lobby.Board)
			points.Text = string.format("%07d", score.points)
			combo.Text = tostring(score.combo)
			multiplier.Text = tostring(score.multiplier) .. "x"
			local ratio = if score.multiplier >= Config.MaxMultiplier then 1 else (score.combo % Config.ComboStep) / Config.ComboStep
			fill.Size = UDim2.fromScale(ratio, 1)
			accuracy.Text = string.format("PRECISÃO   %d%%", score.accuracy)
			updateBand(board, instrument)
		end,
		Render = function(now: number)
			if result.Visible and os.clock() >= hideAt then
				result.Visible = false
			end
			local stamp = os.clock()
			local delta = target - needle.Rotation
			if delta ~= 0 then
				needle.Rotation = if math.abs(delta) < 0.05 then target else target - delta * math.exp(-15 * (stamp - last))
			end
			last = stamp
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
