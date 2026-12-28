--!strict

local TweenService = game:GetService("TweenService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config.ShowConfig)
local Stage = require(script.Parent.StageService)
local SoundTechService = {}

local function flash(light: Light, brightness: number, seconds: number)
	local resting = light:GetAttribute("RestBrightness") or light.Brightness
	light:SetAttribute("RestBrightness", resting)
	light.Brightness = brightness
	local fade = TweenService:Create(light, TweenInfo.new(seconds), { Brightness = resting })
	fade.Completed:Once(function()
		fade:Destroy()
	end)
	fade:Play()
end

local function trigger(devices: Instance, action: string)
	for _, device in devices:GetDescendants() do
		if device:IsA("ParticleEmitter") and device.Name == action then
			device:Emit(if action == "CO2_BLAST" then 34 else 42)
		elseif action == "PYRO_BURST" and device.Name == "Flame" and device:IsA("PointLight") then
			flash(device, 12, 0.65)
		elseif action == "STROBE_PULSE" and device.Name == "Pulse" and device:IsA("SpotLight") then
			flash(device, 28, 0.32)
		end
	end
end

function SoundTechService.activate(room: Stage.Room, arena: Model, player: Player, session: string, action: string, db: number?): boolean
	local clock = room.clock
	local show = room.show
	if room.phase ~= "Playing" or room.members[player] ~= "Engineer" or not clock
		or clock.id ~= session or not show or workspace:GetServerTimeNow() >= clock.start + clock.duration then
		return false
	end
	if table.find(Config.Channels, action) then
		if type(db) ~= "number" or db < Config.MinDb or db > Config.MaxDb or db * 2 % 1 ~= 0 then
			return false
		end
		show.gains[action] = db
	elseif db ~= nil then
		return false
	elseif Config.Palettes[action] then
		show.palette = action
	elseif table.find(Config.Motions, action) then
		show.motion = action
	elseif action == "REVERB" then
		show.reverb = not show.reverb
	elseif action == "PUNCH" then
		show.punch = not show.punch
	elseif table.find(Config.Effects, action) then
		local devices = arena:FindFirstChild("ShowFX")
		if not devices then return false end
		trigger(devices, action)
	else
		return false
	end
	return true
end

return table.freeze(SoundTechService)
