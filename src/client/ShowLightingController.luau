--!strict

local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)
local Types = require(Shared.Types.LobbyTypes)
local Config = require(Shared.Config.ShowConfig)
local Catalog = require(Shared.SongCatalog)

local ShowLightingController = {}
type Fixture = {
	head: BasePart, lens: BasePart, beam: Beam, spot: SpotLight, target: Attachment,
	base: CFrame, rest: CFrame, tint: Color3, length: number, focus: Vector3,
	index: number, group: number, color: Color3?,
}

local function collect(arena: Instance, fixtures: { Fixture }): Vector3?
	local rig = arena:FindFirstChild("MovingHeads")
	local slots = arena:FindFirstChild("StageSlots")
	local center = slots and slots:FindFirstChild("Vocals")
	if not rig or not slots or not center or not center:IsA("BasePart") then return nil end
	local roles = { "Guitar", "Drums", "Bass" }
	for group, key in { "TopTruss", "FrontWash", "BackLight" } do
		local bank = rig:FindFirstChild(key)
		if not bank then continue end
		for _, model in bank:GetChildren() do
			if not model:IsA("Model") then continue end
			local index = tonumber(model.Name:sub(3))
			local head = model:FindFirstChild("Head")
			local lens = model:FindFirstChild("Lens")
			if not index or not head or not head:IsA("BasePart") or not lens or not lens:IsA("BasePart") then continue end
			local spot = lens:FindFirstChildOfClass("SpotLight")
			local beam = lens:FindFirstChildOfClass("Beam")
			local target = lens:FindFirstChild("Target")
			local column = if arena.Name == "EventArena" then math.ceil(index / 2) else index
			local anchor = slots:FindFirstChild(roles[column])
			if not spot or not beam or not target or not target:IsA("Attachment") or not anchor or not anchor:IsA("BasePart") then continue end
			local focus = if group == 2 and column == 2 then center.Position else anchor.Position
			table.insert(fixtures, {
				head = head, lens = lens, target = target, beam = beam, spot = spot,
				base = head.CFrame, rest = lens.CFrame, tint = lens.Color, length = (lens.Position - head.Position).Magnitude,
				focus = focus, group = group, index = index,
			})
		end
	end
	return center.Position
end

function ShowLightingController.new(arenaName: string, clock: Types.Clock)
	local cleanup = Cleanup.new()
	local fixtures: { Fixture } = {}
	local song = Catalog.ById[clock.song]
	local center: Vector3? = nil
	local palette, motion = "WACKEN_AMBER", "STATIC_FOCUS"
	local garage = arenaName ~= "EventArena"
	local nextFrame = 0
	local still = false
	local axis = CFrame.Angles(0, math.pi / 2, 0)

	cleanup:Add(RunService.Heartbeat:Connect(function()
		local now = workspace:GetServerTimeNow()
		if still or now < nextFrame then return end
		nextFrame = now + 1 / 30
		local origin = center
		if not origin then
			local arena = workspace:FindFirstChild(arenaName)
			if not arena then return end
			origin = collect(arena, fixtures)
			center = origin
		end
		if not origin then return end
		local time = math.max(0, now - clock.start)
		local tempo = Catalog.TempoAt(song, time)
		local beat = tempo.beat + (time - tempo.time) / tempo.period
		still = motion == "STATIC_FOCUS" and #fixtures > 0
		local colors = Config.Palettes[palette]
		for _, f in fixtures do
			local phase = f.group * 1.7 + f.index * 0.7
			local aim = f.focus
			local level = 1
			if motion == "SWEEP_CROWD" then
				local wave = 0.5 + 0.5 * math.sin(time * 0.56 + phase)
				local crowd = origin + Vector3.new(math.sin(time * 0.45 + phase) * (if garage then 18 else 32), 0, if garage then 16 else 39)
				aim = aim:Lerp(crowd, wave)
			elseif motion == "CHASE_BEAT" then
				level = 0.56 + 0.44 * math.cos((beat - f.index - f.group) * math.pi * 2 / 3)
				aim += Vector3.new(math.sin(time * 1.4 + phase) * (if garage then 2 else 5), 0, 0)
			end
			local tint = colors[if f.group == 2 then 2 else 1]
			if f.color ~= tint then
				f.color = tint
				f.spot.Color = tint
				f.beam.Color = ColorSequence.new(tint)
				f.spot.Enabled = true
				f.beam.Enabled = true
			end
			-- O cilindro e o SpotLight apontam ao longo do eixo X local.
			local cf = CFrame.lookAt(f.base.Position, aim) * axis
			f.head.CFrame = cf
			f.lens.CFrame = cf * CFrame.new(f.length, 0, 0)
			f.target.Position = Vector3.new((aim - f.lens.Position).Magnitude, 0, 0)
			f.lens.Color = f.tint:Lerp(tint, level)
			f.spot.Brightness = level * (if garage then 0.9 else 1.35)
		end
	end))
	return table.freeze({
		Update = function(show: Types.Show)
			if palette ~= show.palette or motion ~= show.motion then
				still = false
				palette, motion = show.palette, show.motion
			end
		end,
		Destroy = function()
			cleanup:Destroy()
			for _, f in fixtures do
				f.spot.Enabled, f.beam.Enabled = false, false
				f.head.CFrame, f.lens.CFrame = f.base, f.rest
				f.lens.Color = f.tint
			end
			table.clear(fixtures)
		end,
	})
end

return table.freeze(ShowLightingController)
