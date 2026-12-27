--!strict

local Shared = game:GetService("ReplicatedStorage").Shared
local RunService = game:GetService("RunService")
local Config = require(Shared.Config.ShowConfig)
local Types = require(Shared.Types.LobbyTypes)
local Cleanup = require(Shared.Util.Cleanup)
local UI = require(script.Parent.Parent.Surface)
local T = require(script.Parent.Parent.DesignTokens)

local EngineerHUD = {}

function EngineerHUD.new(canvas: Frame, clock: Types.Clock, show: Types.Show, desk: CFrame, garage: boolean, send: (string, number?) -> ())
	local cleanup = Cleanup.new()
	local camera = workspace.CurrentCamera
	local previous = camera.CameraType
	local previousFrame = camera.CFrame
	local previousFocus = camera.Focus
	local previousFov = camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = if garage then 54 else 52
	camera.CFrame = desk * CFrame.new(0, if garage then 6 else 7, -2)
		* CFrame.Angles(math.rad(if garage then -3 else 5), 0, 0)
	camera.Focus = camera.CFrame * CFrame.new(0, 0, if garage then -30 else -68)
	local panel = UI.frame(canvas, "EngineerHUD", 66, 335, 948, 270, T.Coal)
	UI.finish(panel)
	UI.frame(panel, "Rail", 0, 0, 948, 4, T.Safety)
	UI.header(panel, "FOH   /   MIX DAS CAIXAS", 0, 7, 320, 34, 18)
	UI.text(panel, "FX   /   SALA", 480, 9, 195, 32, 16, T.Muted, T.Digits)
	local points = UI.text(panel, "", 690, 9, 242, 32, 17, T.Safety, T.Digits)
	points.TextXAlignment = Enum.TextXAlignment.Right
	local dmx = UI.frame(panel, "DMX", 0, -62, 948, 58, T.Coal)
	UI.finish(dmx)
	UI.text(dmx, "DMX", 14, 8, 58, 42, 17, T.Safety, T.Display)
	local selectors: { [string]: TextButton } = {}
	local function selectMode(key: string, title: string, x: number, width: number)
		local button = UI.button(dmx, title, x, 9, width, 40, T.Steel, function() send(key) end)
		button.Name = key
		button.TextSize = 14
		selectors[key] = button
	end
	local colors = { "ÂMBAR", "SANGUE", "AÇO", "TÓXICO" }
	for i, key in Config.Colors do
		local x = 74 + (i - 1) * 107
		selectMode(key, colors[i], x, 101)
		UI.frame(dmx, "Swatch", x, 46, 101, 3, Config.Palettes[key][1])
	end
	local modes = { "FOCO FIXO", "VARREDURA", "PULSO" }
	for i, key in Config.Motions do
		selectMode(key, modes[i], 521 + (i - 1) * 139, 133)
	end
	local current = show
	local faders: { [string]: (number) -> () } = {}
	local labels = { "GUITARRA", "BAIXO", "BATERIA", "BASE" }
	for i, channel in Config.Channels do
		local strip = UI.frame(panel, channel, 14 + (i - 1) * 114, 46, 108, 210, T.Steel)
		UI.finish(strip)
		local title = UI.text(strip, labels[i], 0, 4, 108, 24, 14, T.Ivory, T.Display)
		title.TextXAlignment = Enum.TextXAlignment.Center
		local value = UI.text(strip, "", 0, 28, 108, 24, 16, T.Lanes[1], T.Digits)
		value.TextXAlignment = Enum.TextXAlignment.Center
		local function set(db: number)
			if db >= Config.MinDb and db <= Config.MaxDb then
				send(channel, db)
			end
		end
		local rail = UI.frame(strip, "Rail", 14, 61, 80, 98, T.Coal)
		for j = 0, 13 do
			local db = Config.MaxDb - j / 2
			local step = UI.button(rail, "", 0, 7 * j, 80, 7, T.Coal, function() set(db) end)
			step.Name = "Step" .. j
			UI.frame(step, "Mark", 9, 3, 62, 1, if db == 0 then T.Safety else T.Rule)
		end
		local cap = UI.frame(rail, "Cap", 12, 0, 56, 10, T.Ivory)
		UI.frame(cap, "Index", 0, 4, 56, 2, T.Rust)
		for j, delta in { -0.5, 0.5 } do
			UI.button(strip, if delta < 0 then "−" else "+", 6 + (j - 1) * 50, 168, 46, 36, T.Rule, function()
				set(current.gains[channel] + delta)
			end)
		end
		faders[channel] = function(db: number)
			cap.Position = UDim2.fromOffset(12, (Config.MaxDb - db) * 14 - 2)
			value.Text = string.format("%+.1f dB", db)
		end
	end

	local switches: { [string]: TextButton } = {}
	for i, key in { "REVERB", "PUNCH" } do
		local button = UI.button(panel, key, 480 + (i - 1) * 230, 46, 222, 50, T.Steel, function()
			send(key)
		end)
		switches[key] = button
	end
	local controls: { [string]: TextButton } = {}
	local meters: { [string]: Frame } = {}
	local states: { [string]: TextLabel } = {}
	local feedback: { [string]: number } = {}
	local names = { "PIROTECNIA", "JATOS CO2", "STROBE" }
	for i, key in { "PYRO_BURST", "CO2_BLAST", "STROBE_PULSE" } do
		local strip = UI.frame(panel, key, 480 + (i - 1) * 153, 108, 146, 148, T.Steel)
		UI.finish(strip)
		local track = UI.frame(strip, "Track", 9, 12, 128, 7, T.Coal)
		meters[key] = UI.frame(track, "Level", 0, 0, 128, 7, T.Safety)
		states[key] = UI.text(strip, "", 10, 27, 126, 30, 15, T.Ivory, T.Digits)
		controls[key] = UI.button(strip, names[i], 8, 65, 130, 75, T.Rust, function()
			feedback[key] = workspace:GetServerTimeNow() + 0.18
			send(key)
		end)
	end
	local function refresh()
		local now = workspace:GetServerTimeNow()
		panel.Interactable = now >= clock.start and now < clock.start + clock.duration
		for key, button in switches do
			button.Interactable = now >= (current.readyAt[key] or 0)
		end
		for key, button in controls do
			local delay = math.max(clock.start, current.readyAt[key] or 0) - now
			local firing = now < (feedback[key] or 0)
			local ready = delay <= 0 and not firing
			button.Interactable = ready
			button.BackgroundColor3 = if firing then T.Safety elseif ready then T.Rust else T.Coal
			button.TextColor3 = if firing then T.Coal else T.Ivory
			states[key].Text = if firing then "DISPARO" elseif ready then "PRONTO" else string.format("%.1f s", delay)
			meters[key].Size = UDim2.fromScale(math.clamp(1 - delay / Config.Cooldowns[key], 0, 1), 1)
		end
	end
	local function update(state: Types.Show)
		current = state
		for key, button in selectors do
			local selected = key == state.palette or key == state.motion
			button.BackgroundColor3 = if selected then T.Ivory else T.Steel
			button.TextColor3 = if selected then T.Coal else T.Ivory
			local group = if Config.Palettes[key] then "palette" else "motion"
			button.Interactable = not selected and workspace:GetServerTimeNow() >= (state.readyAt[group] or 0)
		end
		points.Text = string.format("SHOW   %05d PTS", state.points)
		for channel, draw in faders do
			draw(state.gains[channel])
		end
		for key, button in switches do
			local on = if key == "REVERB" then state.reverb else state.punch
			button.Text = (if key == "REVERB" then "REVERB ARENA" else "PUNCH") .. (if on then "   /   ON" else "   /   OFF")
			button.BackgroundColor3 = if on then T.Safety else T.Steel
			button.TextColor3 = if on then T.Coal else T.Ivory
		end
	end
	update(show)
	refresh()
	cleanup:Add(RunService.Heartbeat:Connect(refresh))
	return table.freeze({
		Update = update,
		Destroy = function()
			cleanup:Destroy()
			if camera == workspace.CurrentCamera then
				camera.CameraType = previous
				camera.FieldOfView = previousFov
				camera.CFrame = previousFrame
				camera.Focus = previousFocus
			end
		end,
	})
end

return table.freeze(EngineerHUD)
