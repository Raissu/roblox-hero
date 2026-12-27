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

local HighwayHUD = {}
local line = 486
local width = 88
local height = 518

local function frame(parent: Instance, name: string, x: number, y: number, w: number, h: number, color: Color3)
	local item = Instance.new("Frame")
	item.Name = name
	item.BorderSizePixel = 0
	item.BackgroundColor3 = color
	item.Position = UDim2.fromOffset(x, y)
	item.Size = UDim2.fromOffset(w, h)
	item.Parent = parent
	return item
end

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
		local value = label(panel, "0 ms", 62, y + 30, 110, 40, 19, T.Ivory, T.Digits, true)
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

function HighwayHUD.new(entries: { Engine.Occurrence }, offsets: Types.OffsetSettings, instrument: string, trackId: string, difficulty: Types.Difficulty, practice: boolean)
	local cleanup = Cleanup.new()
	local gui = Instance.new("ScreenGui")
	gui.Name = "HighwayHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	cleanup:Add(gui)
	local background = frame(gui, "Backdrop", 0, 0, 0, 0, T.Coal)
	background.Size = UDim2.fromScale(1, 1)
	local canvas = frame(background, "Console", 0, 0, 1000, 640, T.Coal)
	canvas.AnchorPoint = Vector2.new(0.5, 0.5)
	canvas.Position = UDim2.fromScale(0.5, 0.5)
	local scale = Instance.new("UIScale")
	scale.Parent = canvas
	local function resize()
		local size = background.AbsoluteSize
		scale.Scale = math.min(size.X / 1030, size.Y / 660)
	end
	resize()
	cleanup:Add(background:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize))

	label(canvas, "BLOX", 10, 74, 230, 56, 60, T.Ivory, T.Display)
	label(canvas, "HERO", 10, 126, 230, 56, 60, T.Rust, T.Display)
	frame(canvas, "Rule", 12, 207, 228, 3, T.Ivory)
	label(canvas, "PONTOS", 12, 230, 220, 24, 14, T.Muted, T.Label)
	local points = label(canvas, "000000", 10, 254, 235, 58, 49, T.Ivory, T.Digits)
	label(canvas, "COMBO", 12, 343, 126, 24, 14, T.Muted, T.Label)
	local combo = label(canvas, "0", 10, 367, 132, 56, 44, T.Ivory, T.Display)
	local box = frame(canvas, "Multiplier", 150, 366, 90, 56, T.Safety)
	local multiplier = label(box, "1x", 0, 0, 90, 56, 34, T.Coal, T.Display, true)
	local judgement = label(canvas, "PRONTO", 10, 468, 245, 48, 36, T.Ivory, T.Display)
	local timing = label(canvas, "", 12, 516, 230, 27, 17, T.Muted, T.Digits)

	local panel = frame(canvas, "Soundcheck", 756, 200, 234, 240, T.Steel)
	frame(panel, "Stripe", 0, 0, 234, 5, T.Safety)
	local live: { [string]: TextLabel } = {}
	if practice then
		label(panel, "SOUNDCHECK", 16, 12, 206, 38, 23, T.Ivory, T.Display)
		calibration(panel, cleanup, offsets)
		label(canvas, "+ Áudio corrige toque tardio", 756, 458, 245, 24, 15, T.Muted, T.Label)
		label(canvas, "+ Visual atrasa as notas", 756, 484, 245, 24, 15, T.Muted, T.Label)
	else
		label(panel, "BANDA", 16, 12, 206, 38, 23, T.Ivory, T.Display)
		for i, role in { "Guitar", "Bass", "Drums" } do
			local y = 56 + (i - 1) * 42
			label(panel, Lobby.Labels[role], 16, y, 100, 38, 16, T.Muted, T.Label)
			live[role] = label(panel, "—", 126, y, 100, 38, 18, T.Ivory, T.Digits)
		end
	end
	label(canvas, string.upper(Lobby.Labels[instrument]), 756, 88, 230, 38, 29, T.Ivory, T.Display)
	local song = Catalog.ById[trackId]
	label(canvas, string.upper(difficulty) .. "  /  " .. song.title, 758, 130, 240, 25, 16, T.Muted, T.Digits)
	local band = label(canvas, "BANDA   /   0", 756, 567, 242, 32, 15, T.Ivory, T.Label)

	local highway = frame(canvas, "Highway", 280, 40, 440, height, T.Steel)
	highway.ClipsDescendants = true
	local keys: { Frame } = {}
	for lane, key in { "A", "S", "J", "K", "L" } do
		local x = (lane - 1) * width
		frame(highway, "Divider", x, 0, 2, height, T.Rule)
		local pad = frame(canvas, "Key" .. key, 281 + x, 558, width - 2, 54, T.Steel)
		label(pad, key, 6, 0, 46, 54, 27, T.Ivory, T.Display, true)
		label(pad, tostring(lane), 53, 0, 22, 54, 16, T.Ivory, T.Digits, true)
		table.insert(keys, pad)
	end
	frame(highway, "Strike", 0, line - 2, 440, 4, T.Safety)
	local horizon = (line + 9) / Config.ScrollSpeed
	local beats: { Frame } = {}
	local times: { number } = {}
	local shortest = math.huge
	for i, tempo in song.tempo do
		shortest = math.min(shortest, tempo.period)
		local following = song.tempo[i + 1]
		local limit = if following then following.beat else tempo.beat + (song.durationSeconds - tempo.time) / tempo.period
		for pulse = math.ceil(tempo.beat), math.ceil(limit) - 1 do
			table.insert(times, tempo.time + (pulse - tempo.beat) * tempo.period)
		end
	end
	for _ = 1, math.ceil(horizon / shortest) + 1 do
		table.insert(beats, frame(highway, "Beat", 0, 0, 440, 1, T.Rule))
	end

	-- Dimensione pela maior janela simultânea, incluindo sustenidos anteriores.
	local pool = frame(highway, "Notes", 0, 0, 440, line, T.Steel)
	pool.ClipsDescendants = true
	pool.BackgroundTransparency = 1
	local heads: { Frame } = {}
	local tails: { Frame } = {}
	local first = 1
	local span = horizon + 2 * Config.MaxOffsetMs / 1000
	for i, entry in entries do
		while entries[first].note.time + entries[first].note.duration < entry.time - span do
			first += 1
		end
		if i - first + 1 > #heads then
			local tail = frame(pool, "Hold", 0, 0, 20, 1, T.Safety)
			local head = frame(pool, "Note", 0, 0, 72, 18, T.Ivory)
			frame(head, "Notch", 5, 6, 62, 5, T.Coal)
			head.Visible, tail.Visible = false, false
			table.insert(heads, head)
			table.insert(tails, tail)
		end
	end

	local beatIndex = 1
	local cursor = 1
	local previous = -math.huge
	local function render(now: number)
		local visual = now - offsets.visualOffsetMs / 1000
		if visual < previous then
			beatIndex, cursor = 1, 1
		end
		previous = visual
		while times[beatIndex] and times[beatIndex] < visual do
			beatIndex += 1
		end
		for i, beat in beats do
			local time = times[beatIndex + i - 1]
			beat.Visible = time ~= nil and time <= visual + horizon
			if beat.Visible then
				beat.Position = UDim2.fromOffset(0, line - (time - visual) * Config.ScrollSpeed)
			end
		end
		for i, head in heads do
			head.Visible, tails[i].Visible = false, false
		end
		while entries[cursor] and entries[cursor].note.time + entries[cursor].note.duration < visual - span do
			cursor += 1
		end
		local used = 0
		for i = cursor, #entries do
			local entry = entries[i]
			if entry.note.time > visual + horizon then
				break
			end
			if entry.time == math.huge or (entry.time < visual and not entry.holding) then
				continue
			end
			used += 1
			local head, tail = heads[used], tails[used]
			local x = (entry.note.lane - 1) * width
			local y = Engine.position(entry, now, line, offsets.visualOffsetMs)
			local endY = y - entry.note.duration * Config.ScrollSpeed
			local bottom = if entry.holding then line else y
			if endY < bottom then
				tail.Position = UDim2.fromOffset(x + 34, endY)
				tail.Size = UDim2.fromOffset(20, bottom - endY)
				tail.Visible = true
			end
			if not entry.holding then
				head.BackgroundColor3 = if entry.note.kind == "hopo" then T.Safety else T.Ivory
				head.Position = UDim2.fromOffset(x + 8, y - 9)
				head.Visible = true
			end
		end
	end

	local function feedback(hit: Types.HitJudgement, delta: number?)
		judgement.Text = string.upper(hit)
		judgement.TextColor3 = if hit == "Miss" then T.Rust elseif hit == "Perfect" then T.Safety else T.Ivory
		timing.Text = if delta then string.format("%+.0f ms", delta) else ""
	end

	return table.freeze({
		Reset = function()
			points.Text = "000000"
			combo.Text = "0"
			multiplier.Text = "1x"
			judgement.Text = "PRONTO"
			judgement.TextColor3 = T.Ivory
			timing.Text = ""
		end,
		Reconcile = function(score: Lobby.Score, board: Lobby.Board)
			points.Text = string.format("%06d", score.points)
			combo.Text = tostring(score.combo)
			multiplier.Text = tostring(score.multiplier) .. "x"
			band.Text = string.format("BANDA  %d   /   %d%%", board.total, score.accuracy)
			for _, row in live do
				row.Text = "—"
			end
			for _, other in board.scores do
				local row = live[other.role]
				if row then
					row.Text = tostring(other.points)
				end
			end
		end,
		Render = render,
		Feedback = feedback,
		Highlight = function(lane: number, pressed: boolean)
			keys[lane].BackgroundColor3 = if pressed then T.Rust else T.Steel
		end,
		SetVisible = function(visible: boolean)
			gui.Enabled = visible
		end,
		Destroy = function()
			cleanup:Destroy()
		end,
	})
end

return table.freeze(HighwayHUD)
