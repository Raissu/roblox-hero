--!strict

local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Types = require(Shared.Types.LobbyTypes)
local Cleanup = require(Shared.Util.Cleanup)
local UI = require(script.Parent.UI.Surface)
local T = require(script.Parent.UI.DesignTokens)

local ShowCameraController = {}
local fixed = false
local interval = 7

local function ease(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

local function position(slots: Instance, role: string): Vector3?
	local marker = slots:FindFirstChild(role)
	return if marker and marker:IsA("BasePart") then marker.Position else nil
end

function ShowCameraController.new(canvas: Frame, clock: Types.Clock, arena: string, role: Types.Role)
	local cleanup = Cleanup.new()
	local garage = arena ~= "EventArena"
	local camera = workspace.CurrentCamera
	local original = camera.CFrame
	local focus = camera.Focus
	local mode = camera.CameraType
	local fov = camera.FieldOfView
	local started = false
	local elapsed = 0
	local partner: string? = nil
	local roster: { [string]: string } = {}
	local button: TextButton
	button = UI.button(canvas, "Camera", 924, 61, 148, 35, T.Coal, function()
		fixed = not fixed
		button.Text = if fixed then "CAM: FIXA" else "CAM: SHOW"
	end)
	button.Text = if fixed then "CAM: FIXA" else "CAM: SHOW"
	local motion = UI.layer({ button })
	motion.Show()
	local function choose()
		partner = nil
		for _, key in { "Guitar", "Bass", "Drums", "Vocals" } do
			if key ~= role and roster[key] then
				partner = key
				break
			end
		end
	end
	-- Fixar pausa a trajetória local. Retomar continua do mesmo enquadramento.
	local function draw(dt: number)
		if workspace.CurrentCamera ~= camera or workspace:GetServerTimeNow() < clock.start then return end
		if started and fixed then return end
		local model = workspace:FindFirstChild(arena)
		local slots = model and model:FindFirstChild("StageSlots")
		if not slots then return end
		local center = position(slots, "Vocals")
		local own = position(slots, role)
		if not center or not own then return end
		if not started then
			original, focus = camera.CFrame, camera.Focus
			camera.CameraType = Enum.CameraType.Scriptable
			started = true
		end
		local before = math.floor(elapsed / interval)
		elapsed += math.min(dt, 0.05)
		local index = math.floor(elapsed / interval)
		if before ~= index and index % 4 == 1 then choose() end
		local other = if partner then position(slots, partner) else nil
		local function shot(i: number): (Vector3, Vector3)
			if i == 0 then
				return center + (if garage then Vector3.new(-4, 9, 16) else Vector3.new(-8, 13, 36)),
					center + Vector3.new(0, 3, -4)
			elseif i == 1 or i == 2 then
				local subject = if i == 1 then own else other or center
				local side = if subject.X < center.X then 1 else -1
				return subject + Vector3.new(side * 6, 5, if garage then 10 else 13),
					subject + Vector3.new(side * 4, 3, 0)
			end
			return center + (if garage then Vector3.new(3, 7, 25) else Vector3.new(13, 4, 48)),
				center + Vector3.new(0, if garage then 3 else 7, -5)
		end
		local from, look = shot(index % 4)
		local dest, target = shot((index + 1) % 4)
		-- Dois segundos de pan e cinco de transição por plano.
		local alpha = ease((elapsed % interval - 2) / (interval - 2))
		local pan = Vector3.new(math.sin(elapsed * 0.46) * 1.35, math.sin(elapsed * 0.32) * 0.38, 0)
		local eye = from:Lerp(dest, alpha) + pan
		local aim = look:Lerp(target, alpha)
		local blend = if fixed then 1 else ease(elapsed / 1.35)
		camera.CFrame = original:Lerp(CFrame.lookAt(eye, aim), blend)
		camera.Focus = focus:Lerp(CFrame.new(aim), blend)
		camera.FieldOfView = fov + (60 - fov) * blend
	end
	cleanup:Add(RunService.PreRender:Connect(draw))
	return table.freeze({
		Update = function(seats: { [string]: string }) roster = seats end,
		Destroy = function()
			cleanup:Destroy()
			motion.Close(function()
				motion.Destroy()
				button:Destroy()
			end)
			if started and workspace.CurrentCamera == camera then
				camera.CFrame, camera.Focus = original, focus
				camera.FieldOfView = fov
				camera.CameraType = mode
			end
			started = false
		end,
	})
end

return table.freeze(ShowCameraController)
