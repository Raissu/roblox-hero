--!strict

local TweenService = game:GetService("TweenService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config.ShowConfig)
local Catalog = require(Shared.SongCatalog)
local Stage = require(script.Parent.StageService)
local SoundTechService = {}

local function flash(light: Light, brightness: number, seconds: number)
	local resting = light.Brightness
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
	local board = room.board
	local palette = Config.Palettes[action] ~= nil
	local motion = table.find(Config.Motions, action) ~= nil
	local key = if palette then "palette" elseif motion then "motion" else action
	local cooldown = if palette or motion then 0.65 else Config.Cooldowns[action]
	if room.phase ~= "Playing" or room.members[player] ~= "Engineer" or not clock
		or clock.id ~= session or not board or not cooldown then
		return false
	end
	local now = workspace:GetServerTimeNow()
	local elapsed = now - clock.start
	local show = board.show
	if elapsed < 0 or elapsed >= clock.duration or now < (show.readyAt[key] or 0) then
		return false
	end
	if table.find(Config.Channels, action) then
		if type(db) ~= "number" or db < Config.MinDb or db > Config.MaxDb or db * 2 % 1 ~= 0 then
			return false
		end
		show.gains[action] = db
		show.readyAt[action] = now + cooldown
		return true
	elseif db ~= nil then
		return false
	elseif palette or motion then
		if palette then
			show.palette = action
		else
			show.motion = action
		end
		show.readyAt[key] = now + cooldown
		return true
	elseif action == "REVERB" or action == "PUNCH" then
		if action == "REVERB" then
			show.reverb = not show.reverb
		else
			show.punch = not show.punch
		end
		show.readyAt[action] = now + cooldown
		return true
	end
	local devices = arena:FindFirstChild("ShowFX")
	if not devices then
		return false
	end
	show.readyAt[action] = now + cooldown
	trigger(devices, action)
	-- Um comando no pulso vale o dobro. A pontuação técnica é independente da banda.
	local tempo = Catalog.TempoAt(Catalog.ById[clock.song], elapsed)
	local beats = tempo.beat + (elapsed - tempo.time) / tempo.period
	show.points += if math.abs(beats - math.round(beats)) <= 0.16 then 100 else 50
	return true
end

return table.freeze(SoundTechService)
