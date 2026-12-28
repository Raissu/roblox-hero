--!strict

local Input = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config.ShowConfig)
local Types = require(Shared.Types.LobbyTypes)
local Cleanup = require(Shared.Util.Cleanup)
local UI = require(script.Parent.Parent.Surface)
local T = require(script.Parent.Parent.DesignTokens)
local EngineerHUD = {}

local function metal(item: GuiObject)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.08, Color3.new(0.83, 0.83, 0.83)),
		ColorSequenceKeypoint.new(0.54, Color3.new(0.69, 0.69, 0.69)),
		ColorSequenceKeypoint.new(0.56, Color3.new(0.62, 0.62, 0.62)),
		ColorSequenceKeypoint.new(0.97, Color3.new(0.48, 0.48, 0.48)),
		ColorSequenceKeypoint.new(1, Color3.new(0.72, 0.72, 0.72)),
	})
	gradient.Parent = item
end

local function key(parent: Frame, id: string, title: string, x: number, y: number, w: number,
	h: number, color: Color3, action: () -> ())
	local button = UI.button(parent, title, x, y, w, h, T.Panel, action)
	button.Name = id
	button.Font = T.Condensed
	button.TextSize = 16
	metal(button)
	local led = UI.frame(button, "LED", 5, 4, w - 10, 3, color)
	return function(on: boolean)
		button.BackgroundColor3 = if on then color else T.Panel
		button.TextColor3 = if on then T.Coal else T.Ivory
		led.BackgroundTransparency = if on then 0 else 0.62
	end
end

local function meter(strip: Frame, source: AudioAnalyzer)
	local segments: { Frame } = {}
	for i = 1, 16 do
		local tint = if i >= 15 then T.Lanes[2] elseif i >= 12 then T.Safety else T.Signal
		segments[i] = UI.frame(strip, "Segment", 75, 178 - i * 8, 9, 6, tint)
	end
	local previous = -1
	return function()
		local level = math.clamp(math.ceil(16 + 5 * math.log10(math.max(source.PeakLevel, 0.0001))), 0, 16)
		if previous == level then return end
		for i, segment in segments do
			segment.BackgroundTransparency = if i <= level then 0 else 0.87
		end
		previous = level
	end
end

local function stripControls(parent: Frame, cleanup: Cleanup.Cleanup, channel: string, label: string,
	index: number, send: (string, number?) -> ())
	local eq = index > 5
	local tint = if eq then T.Lanes[4] elseif channel == "Master" then T.Safety else T.Signal
	local x = 12 + (index - 1) * 98 + (if eq then 12 else 0)
	local strip = UI.frame(parent, channel, x, 33, 92, 222, T.Panel)
	UI.finish(strip)
	metal(strip)
	local display = UI.frame(strip, "LCD", 5, 5, 82, 40, T.Coal)
	local title = UI.text(display, label, 0, 0, 82, 19, 15, T.Ivory, T.Condensed)
	title.TextXAlignment = Enum.TextXAlignment.Center
	local value = UI.text(display, "", 0, 19, 82, 20, 14, tint, T.Digits)
	value.TextXAlignment = Enum.TextXAlignment.Center
	local track = UI.frame(strip, "Track", 4, 48, 67, 133, T.Coal)
	local rail = UI.frame(track, "Slot", 31, 4, 5, 125, T.Steel)
	metal(rail)
	for j = 0, 12 do
		local y = 6 + j * 10
		local ink = if j == 6 then tint else T.Rule
		UI.frame(track, "Tick", 4, y, if j % 3 == 0 then 16 else 9, 1, ink)
		UI.frame(track, "Tick", if j % 3 == 0 then 47 else 54, y, if j % 3 == 0 then 16 else 9, 1, ink)
	end
	local cap = UI.frame(track, "Cap", 12, 55, 43, 22, if index == 5 then T.Safety else T.Aluminum)
	UI.finish(cap)
	metal(cap)
	for _, y in { 4, 7, 14, 17 } do UI.frame(cap, "Grip", 6, y, 31, 1, T.Rule) end
	UI.frame(cap, "Index", 0, 10, 43, 2, T.Coal)
	if eq then
		UI.frame(strip, "EQ", 76, 50, 5, 128, T.Rule)
		UI.frame(strip, "Zero", 74, 114, 9, 2, tint)
	end
	local db = 0
	local drag: InputObject? = nil
	local function draw(nextDb: number)
		db = nextDb
		cap.Position = UDim2.fromOffset(12, 55 - db * 5)
		value.Text = string.format("%+.1f dB", db)
	end
	local function set(nextDb: number)
		nextDb = math.clamp(nextDb, Config.MinDb, Config.MaxDb)
		if nextDb ~= db then
			draw(nextDb)
			send(channel, nextDb)
		end
	end
	local function move(y: number)
		if not parent.Visible or track.AbsoluteSize.Y <= 0 then return end
		local pos = (y - track.AbsolutePosition.Y) / track.AbsoluteSize.Y
		set(math.round((66 - pos * 133) / 2.5) / 2)
	end
	track.Active = true
	cleanup:Add(track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			drag = input
			move(input.Position.Y)
		end
	end))
	cleanup:Add(Input.InputChanged:Connect(function(input)
		if drag and (input == drag or (drag.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement)) then
			move(input.Position.Y)
		end
	end))
	cleanup:Add(Input.InputEnded:Connect(function(input)
		if input == drag or (drag and drag.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseButton1) then drag = nil end
	end))
	cleanup:Add(Input.WindowFocusReleased:Connect(function() drag = nil end))
	for j, delta in { -0.5, 0.5 } do
		local button = UI.button(strip, if j == 1 then "−" else "+", 5 + (j - 1) * 43, 186, 39, 30,
			T.Panel, function() set(db + delta) end)
		metal(button)
	end
	return function(level: number)
		if not drag then draw(level) end
	end
end

function EngineerHUD.new(canvas: Frame, show: Types.Show?, desk: CFrame, garage: boolean,
	meters: { [string]: AudioAnalyzer }, send: (string, number?) -> ())
	local cleanup = Cleanup.new()
	local camera = workspace.CurrentCamera
	local previous, frame, focus, fov = camera.CameraType, camera.CFrame, camera.Focus, camera.FieldOfView
	local modes = UI.frame(canvas, "Views", 8, 82, 390, 43, T.Steel)
	UI.finish(modes)
	metal(modes)
	local mixer = UI.frame(canvas, "EngineerHUD", 10, 286, 1060, 266, T.Panel)
	UI.finish(mixer)
	metal(mixer)
	local motion = UI.layer({ mixer })
	local tabs: { (boolean) -> () } = {}
	local function switch(mode: number)
		local eye: Vector3, target: Vector3, angle: number
		if mode == 1 then
			eye, target, angle = Vector3.new(0, 7.3, -1), Vector3.new(0, 2.6, -2.2), 64
		elseif mode == 2 then
			eye = if garage then Vector3.new(0, 6, -10) else Vector3.new(0, 9, -30)
			target = if garage then Vector3.new(0, 3, -32) else Vector3.new(0, 7, -69)
			angle = if garage then 58 else 55
		else
			eye = Vector3.new(0, 5.5, -0.85)
			target = Vector3.new(0, 1.5, -15)
			angle = 66
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = angle
		camera.CFrame = desk * CFrame.lookAt(eye, target)
		camera.Focus = desk * CFrame.new(target)
		for i, paint in tabs do paint(i == mode) end
		if show and mode ~= 2 then motion.Show() else motion.Hide() end
	end
	for i, title in { "MESA", "SHOW", "MESA + SHOW" } do
		tabs[i] = key(modes, title, title, 5 + (i - 1) * 128, 4, 124, 35, T.Safety, function() switch(i) end)
	end
	switch(3)
	local lights: { [string]: (boolean) -> () } = {}
	local draws: { [string]: (number) -> () } = {}
	local function update(state: Types.Show)
		for name, draw in draws do draw(state.gains[name]) end
		for name, paint in lights do
			paint(name == state.palette or name == state.motion
				or (name == "REVERB" and state.reverb) or (name == "PUNCH" and state.punch))
		end
	end
	if show then
		local dmx = UI.frame(canvas, "DMX", 10, 558, 1060, 55, T.Steel)
		UI.finish(dmx)
		metal(dmx)
		UI.text(dmx, "DMX", 10, 5, 42, 45, 16, T.Safety, T.Digits)
		local function selector(name: string, label: string, x: number, y: number, width: number, tint: Color3, parent: Frame)
			lights[name] = key(parent, name, label, x, y, width, 41, tint, function() send(name) end)
		end
		local colors = { "ÂMBAR", "SANGUE", "AÇO", "TÓXICO" }
		for i, name in Config.Colors do
			selector(name, colors[i], 58 + (i - 1) * 91, 7, 85, Config.Palettes[name][1], dmx)
		end
		local moves = { "FOCO", "VARREDURA", "PULSO" }
		for i, name in Config.Motions do
			selector(name, moves[i], 432 + (i - 1) * 105, 7, 99, T.Ivory, dmx)
		end
		local fx = { "PYRO", "CO2", "STROBE" }
		for i, name in Config.Effects do
			key(dmx, name, fx[i], 757 + (i - 1) * 99, 7, 93, 41, T.Safety, function() send(name) end)(false)
		end
		for y = 2, 264, 4 do
			local brush = UI.frame(mixer, "Grain", 0, y, 1060, 1, T.Aluminum)
			brush.BackgroundTransparency = 0.95
		end
		UI.text(mixer, "FOH   /   01 — 04     •     CANAIS", 16, 3, 380, 27, 15, T.Ivory, T.Digits)
		UI.text(mixer, "MAIN", 429, 3, 68, 27, 15, T.Safety, T.Digits)
		UI.text(mixer, "EQ   /   3 BANDAS", 526, 3, 260, 27, 15, T.Lanes[4], T.Digits)
		local names = { "GUITARRA", "BAIXO", "BATERIA", "BASE", "MASTER", "GRAVES", "MÉDIOS", "AGUDOS" }
		local refresh: { () -> () } = {}
		for i, channel in Config.Channels do
			draws[channel] = stripControls(mixer, cleanup, channel, names[i], i, send)
			local source = meters[channel]
			if source then table.insert(refresh, meter(mixer:FindFirstChild(channel) :: Frame, source)) end
		end
		local rack = UI.frame(mixer, "Rack", 818, 12, 230, 243, T.Steel)
		UI.finish(rack)
		metal(rack)
		UI.text(rack, "PA   /   PROCESSAMENTO", 12, 6, 209, 26, 15, T.Ivory, T.Digits)
		selector("REVERB", "REVERB   /   ARENA", 12, 39, 206, T.Safety, rack)
		selector("PUNCH", "PUNCH   /   COMP", 12, 88, 206, T.Signal, rack)
		local display = UI.frame(rack, "Status", 12, 143, 206, 87, T.Coal)
		UI.text(display, "MONITOR   /   2D", 11, 6, 185, 23, 15, T.Signal, T.Digits)
		UI.text(display, "LIMITER   −1 dB", 11, 31, 185, 23, 15, T.Safety, T.Digits)
		UI.text(display, "TRIM    ±12 dB", 11, 56, 185, 23, 15, T.Metal, T.Digits)
		cleanup:Add(RunService.Heartbeat:Connect(function()
			if motion.IsOpen() then
				for _, draw in refresh do draw() end
			end
		end))
		update(show)
	end
	local closed = false
	return table.freeze({
		Update = update,
		Destroy = function()
			if closed then return end
			closed = true
			cleanup:Destroy()
			motion.Destroy()
			if camera == workspace.CurrentCamera then
				camera.CameraType, camera.FieldOfView = previous, fov
				camera.CFrame, camera.Focus = frame, focus
			end
		end,
	})
end

return table.freeze(EngineerHUD)
