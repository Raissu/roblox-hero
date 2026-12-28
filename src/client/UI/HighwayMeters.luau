--!strict

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config.RhythmConfig)
local Lobby = require(Shared.Types.LobbyTypes)
local UI = require(script.Parent.Surface)
local Finish = require(script.Parent.HighwayFinish)
local T = require(script.Parent.DesignTokens)
local frame = UI.frame
local middle = Vector2.new(0.5, 0.5)
local Meters = {}

local function shell(parent: Frame, name: string, x: number, y: number, w: number, h: number,
	radius: number, chrome: boolean): Frame
	local item = frame(parent, name, x, y, w, h, if chrome then Color3.new(1, 1, 1) else T.Panel)
	Finish.edge(item, radius, T.Coal)
	Finish.shade(item, chrome)
	return item
end

local function rack(canvas: Frame, name: string, x: number, height: number)
	local y = 582 - height
	local shadow = frame(canvas, "Shadow", x - 2, y + 4, 176, height + 2, T.Coal)
	shadow.BackgroundTransparency = 0.18
	Finish.edge(shadow, 16, T.Coal)
	local rim = shell(canvas, name, x, y, 172, height, 14, true)
	local body = shell(rim, "Chassis", 4, 4, 164, height - 8, 11, false)
	for row = 6, height - 14, 4 do
		frame(body, "Brush", 6, row, 152, 1, T.Aluminum).BackgroundTransparency = 0.95
	end
	for _, dx in { 5, 151 } do
		for _, dy in { 5, height - 21 } do
			local bolt = shell(body, "Bolt", dx, dy, 8, 8, 4, true)
			frame(bolt, "Slot", 1, 3, 6, 2, T.Coal).Rotation = -35
		end
	end
	return body
end

local function tick(parent: Frame, x: number, y: number, radius: number, angle: number,
	width: number, height: number, color: Color3)
	local rad = math.rad(angle)
	local bar = frame(parent, "Tick", x + radius * math.sin(rad), y - radius * math.cos(rad), width, height, color)
	bar.AnchorPoint = middle
	bar.Rotation = angle
	return bar
end

local function dial(canvas: Frame)
	local body = rack(canvas, "RockMeter", 44, 148)
	local rim = shell(body, "Bezel", 10, 14, 144, 112, 32, true)
	local face = frame(rim, "Dial", 4, 4, 136, 104, T.Graphite)
	Finish.edge(face, 28, T.Coal)
	Finish.shade(face, false, -90)
	for i = -22, 22 do
		local angle = i * 3
		local color = if i < -7 then T.Lanes[2] elseif i > 7 then T.Lanes[1] else T.Safety
		tick(face, 68, 71, 57, angle, 3.7, 12, color)
		tick(face, 68, 71, 61, angle, 3.6, 2, T.Chrome).BackgroundTransparency = 0.63
		if i % 3 == 0 then
			tick(face, 68, 71, 46, angle, 2, if i % 9 == 0 then 9 else 5, T.Ivory)
		end
	end
	local needle = frame(face, "Needle", 68, 71, 2, 2, T.Coal)
	needle.AnchorPoint = middle
	frame(needle, "Shade", 1, -60, 4, 62, T.Coal)
	frame(needle, "Arm", -1, -61, 4, 62, T.Chrome)
	frame(needle, "Tip", 0, -61, 2, 14, T.Rust)
	local hub = shell(face, "Pivot", 59, 62, 18, 18, 9, true)
	shell(hub, "Cap", 4, 4, 10, 10, 5, false)
	local rock = UI.text(face, "ROCK", 0, 80, 136, 22, 17, T.Ivory, T.Display)
	rock.TextXAlignment = Enum.TextXAlignment.Center
	return needle
end

-- Sete segmentos por dígito, inclusive o sétimo dígito para placares acima de 999999.
local masks = { 63, 6, 91, 79, 102, 109, 125, 7, 127, 111 }
local function display(body: Frame)
	local bezel = shell(body, "Display", 12, 14, 140, 44, 6, true)
	local glass = frame(bezel, "Glass", 3, 3, 134, 38, T.Glass)
	Finish.edge(glass, 4, T.Coal)
	Finish.shade(glass, false, -90)
	local digits: { { Frame } } = {}
	local cells: { Frame } = {}
	for i = 1, 7 do
		local cell = frame(glass, "Digit", 0, 5, 15, 28, T.Glass)
		cell.BackgroundTransparency = 1
		cells[i] = cell
		local bars: { Frame } = {}
		for j, point in { {2, 0}, {12, 2}, {12, 15}, {2, 25}, {0, 15}, {0, 2}, {2, 12} } do
			local horiz = point[1] == 2
			bars[j] = frame(cell, "LED", point[1], point[2], if horiz then 11 else 3, if horiz then 3 else 10, T.Signal)
		end
		digits[i] = bars
	end
	local previous = -1
	return function(points: number)
		if points == previous then return end
		previous = points
		local wide = points >= 1000000
		for i, bars in digits do
			cells[i].Visible = wide or i <= 6
			cells[i].Position = UDim2.fromOffset((if wide then 114 else 109) - (i - 1) * (if wide then 18 else 20), 5)
			local mask = masks[points % 10 + 1]
			for j, bar in bars do
				bar.BackgroundTransparency = if bit32.btest(mask, 2 ^ (j - 1)) then 0 else 0.92
			end
			points = math.floor(points / 10)
		end
	end
end

function Meters.new(canvas: Frame)
	for _, x in { 200, 763 } do
		shell(canvas, "Coupling", x, 514, 37, 35, 5, true)
		shell(canvas, "Joint", x, 521, 37, 21, 3, false)
	end
	local needle = dial(canvas)
	local body = rack(canvas, "Score", 784, 216)
	local points = display(body)
	local rim = shell(body, "Multiplier", 25, 65, 114, 114, 57, true)
	local dialFace = frame(rim, "Recess", 5, 5, 104, 104, T.Coal)
	Finish.edge(dialFace, 52, T.Graphite)
	local segments: { Frame } = {}
	for i = 1, 30 do
		segments[i] = tick(dialFace, 52, 52, 46, -145 + (i - 1) * 10, 6, 9, T.Rule)
	end
	local cap = shell(dialFace, "Knob", 14, 14, 76, 76, 38, true)
	local center = shell(cap, "Center", 3, 3, 70, 70, 35, false)
	local mult = UI.text(center, "1x", 0, 0, 70, 70, 34, T.Ivory, T.Display)
	mult.TextXAlignment = Enum.TextXAlignment.Center
	local lamp = frame(body, "FullCombo", 59, 180, 46, 22, T.Glass)
	Finish.edge(lamp, 5, T.Coal)
	Finish.shade(lamp, false)
	local fc = UI.text(lamp, "FC", 0, 0, 46, 22, 16, T.Coal, T.Display)
	fc.TextXAlignment = Enum.TextXAlignment.Center

	local target, last = 0, os.clock()
	local broken = false
	local function fullCombo(on: boolean)
		lamp.BackgroundColor3 = if on then T.Signal else T.Graphite
		fc.TextColor3 = if on then T.Coal else T.Muted
	end
	local lastCombo, lastMultiplier = -1, 0
	local function ring(combo: number, multiplier: number)
		if lastCombo == combo and lastMultiplier == multiplier then return end
		lastCombo, lastMultiplier = combo, multiplier
		mult.Text = tostring(multiplier) .. "x"
		local maxed = multiplier >= Config.MaxMultiplier
		local progress = if maxed then 1 else (combo % Config.ComboStep) / Config.ComboStep
		for i, segment in segments do
			segment.BackgroundColor3 = if i > progress * #segments then T.Rule elseif maxed then T.Signal else T.Safety
		end
	end
	local function reset()
		target, needle.Rotation, last = 0, 0, os.clock()
		points(0)
		ring(0, 1)
		fullCombo(not broken)
	end
	reset()
	return table.freeze({
		Reset = reset,
		Reconcile = function(score: Lobby.Score)
			points(score.points)
			ring(score.combo, score.multiplier)
			if score.hits < score.attempts then broken = true end
			fullCombo(not broken)
		end,
		Feedback = function(change: number)
			target = math.clamp(target + change, -64, 64)
			if change < 0 then
				broken = true
				fullCombo(false)
			end
		end,
		Render = function()
			local now = os.clock()
			local delta = target - needle.Rotation
			if delta ~= 0 then
				needle.Rotation = if math.abs(delta) < 0.05 then target else target - delta * math.exp(-15 * (now - last))
			end
			last = now
		end,
	})
end

return table.freeze(Meters)
