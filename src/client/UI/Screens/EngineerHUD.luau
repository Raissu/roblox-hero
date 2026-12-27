--!strict

local Shared = game:GetService("ReplicatedStorage").Shared
local RunService = game:GetService("RunService")
local Config = require(Shared.Config.ShowConfig)
local Types = require(Shared.Types.LobbyTypes)
local Cleanup = require(Shared.Util.Cleanup)
local UI = require(script.Parent.Parent.Surface)
local T = require(script.Parent.Parent.DesignTokens)

local EngineerHUD = {}

function EngineerHUD.new(canvas: Frame, clock: Types.Clock, show: Types.Show, desk: CFrame, garage: boolean, send: (string) -> ())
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
	local panel = UI.frame(canvas, "EngineerHUD", 108, 405, 864, 202, T.Coal)
	cleanup:Add(panel)
	UI.frame(panel, "Rail", 0, 0, 864, 5, T.Safety)
	UI.text(panel, "FOH   /   MESA DE SHOW", 18, 10, 320, 36, 20, T.Ivory, T.Display)
	local preset = UI.text(panel, "", 332, 10, 290, 36, 16, T.Safety, T.Digits)
	local points = UI.text(panel, "", 630, 10, 220, 36, 18, T.Ivory, T.Digits)
	local labels = { "PIROTECNIA", "JATOS CO₂", "STROBE", "MIX" }
	local controls: { [string]: TextButton } = {}
	local meters: { [string]: Frame } = {}
	local states: { [string]: TextLabel } = {}
	for i, action in { "PYRO_BURST", "CO2_BLAST", "STROBE_PULSE", "MIX_PRESET" } do
		local strip = UI.frame(panel, action, 16 + (i - 1) * 210, 53, 201, 133, T.Steel)
		local track = UI.frame(strip, "Track", 10, 11, 181, 8, T.Coal)
		meters[action] = UI.frame(track, "Level", 0, 0, 181, 8, T.Safety)
		for notch = 1, 11 do
			UI.frame(track, "Tick", notch * 15, 0, 3, 8, T.Steel)
		end
		states[action] = UI.text(strip, "", 10, 24, 185, 30, 15, T.Ivory, T.Digits)
		controls[action] = UI.button(strip, labels[i], 10, 61, 181, 61, T.Rust, function()
			send(action)
		end)
	end
	local current = show
	local function refresh()
		local now = workspace:GetServerTimeNow()
		for action, button in controls do
			local delay = math.max(clock.start, current.readyAt[action] or 0) - now
			local ready = delay <= 0 and now < clock.start + clock.duration
			button.Interactable = ready
			button.BackgroundColor3 = if ready then T.Rust else T.Coal
			states[action].Text = if ready then "PRONTO" else string.format("%.1f s", math.max(0, delay))
			meters[action].Size = UDim2.fromScale(math.clamp(1 - delay / Config.Cooldowns[action], 0, 1), 1)
		end
	end
	local function update(state: Types.Show)
		current = state
		points.Text = string.format("SHOW   %05d PTS", state.points)
		preset.Text = "PA   /   " .. state.preset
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
