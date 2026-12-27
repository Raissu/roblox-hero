--!strict

local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)
local Types = require(Shared.Types.LobbyTypes)

local StageGearService = {}

local function weld(part: BasePart, anchor: BasePart)
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	local joint = Instance.new("WeldConstraint")
	joint.Part0 = anchor
	joint.Part1 = part
	joint.Parent = part
	part.Anchored = false
end

local function point(cleanup: Cleanup.Cleanup, part: BasePart, name: string, frame: CFrame): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.CFrame = part.CFrame:ToObjectSpace(frame)
	attachment.Parent = part
	cleanup:Add(attachment)
	return attachment
end

-- Duas quedas suaves e um trecho sobre o piso. Os pontos de contato
-- acompanham o palco de cada sala, inclusive nas cópias deslocadas.
local function connect(cleanup: Cleanup.Cleanup, body: BasePart, marker: BasePart, port: Attachment, jack: Vector3)
	local down = CFrame.Angles(0, 0, math.rad(-125))
	local out = point(cleanup, body, "P10Out", CFrame.new(jack) * down)
	local socket = port.WorldPosition
	local floor = marker.Position.Y + 0.14
	local direction = ((socket - jack) * Vector3.new(1, 0, 1)).Unit
	local function contact(pos: Vector3, distance: number): Attachment
		local side = if distance > 0 then -1.05 else 0
		local at = Vector3.new(pos.X + side, floor, pos.Z) + direction * distance
		return point(cleanup, marker, "CableFloor", CFrame.fromMatrix(at, direction, Vector3.yAxis))
	end
	local first, last = contact(jack, 2.1), contact(socket, -2.6)
	local function segment(a: Attachment, b: Attachment, start: number, finish: number)
		local beam = Instance.new("Beam")
		beam.Name = "P10"
		beam.Attachment0, beam.Attachment1 = a, b
		beam.Width0, beam.Width1 = 0.073, 0.073
		beam.CurveSize0, beam.CurveSize1 = start, finish
		beam.Segments = 14
		beam.FaceCamera = true
		beam.Color = ColorSequence.new(Color3.fromRGB(14, 13, 14))
		beam.Transparency = NumberSequence.new(0)
		beam.Parent = out
	end
	segment(out, first, math.max(0, jack.Y - floor) * 0.8, 1.25)
	segment(first, last, 0, 0)
	segment(last, port, 2, (socket.Y - floor) * 0.7)
end

local function pose(cleanup: Cleanup.Cleanup, character: Model, humanoid: Humanoid, root: BasePart, side: string, goal: Vector3): BasePart?
	local arm = character:FindFirstChild(side .. "UpperArm") or character:FindFirstChild(side .. " Arm")
	local hand = character:FindFirstChild(side .. "Hand") or arm
	if not arm or not hand or not arm:IsA("BasePart") or not hand:IsA("BasePart") then return nil end
	local target = point(cleanup, root, side .. "GripTarget", root.CFrame * CFrame.new(goal) * CFrame.Angles(math.rad(77), 0, 0))
	local control = Instance.new("IKControl")
	control.Name = side .. "StageGrip"
	control.Type = if hand == arm then Enum.IKControlType.Position else Enum.IKControlType.Transform
	control.ChainRoot = arm
	control.EndEffector = if hand == arm then point(cleanup, hand, "Palm", hand.CFrame * CFrame.new(0, -0.85, 0)) else hand
	control.Target = target
	control.SmoothTime = 0.08
	control.Priority = 5
	control.Parent = humanoid
	cleanup:Add(control)
	return hand
end

local function stick(parent: Model, hand: BasePart, sign: number)
	local offset = if hand.Name:find("Arm") then -0.85 else 0
	local grip = hand.CFrame * CFrame.new(0, offset, 0) * CFrame.Angles(math.rad(24), 0, math.rad(sign * 12))
	for i, length in { 1.85, 0.14 } do
		local wood = Instance.new("Part")
		wood.Name = if i == 1 then "Drumstick" else "Tip"
		wood.Shape = if i == 1 then Enum.PartType.Cylinder else Enum.PartType.Ball
		wood.Size = Vector3.new(length, 0.105, 0.105)
		wood.Material = Enum.Material.Wood
		wood.Color = Color3.fromRGB(222, 175, 112)
		wood.CFrame = grip * CFrame.new(0, if i == 1 then -0.55 else -1.49, 0) * CFrame.Angles(0, 0, math.pi / 2)
		weld(wood, hand)
		wood.Parent = parent
	end
end

function StageGearService.equip(arena: Model, character: Model, humanoid: Humanoid, marker: BasePart, role: Types.Role): (() -> ())?
	local cleanup = Cleanup.new()
	local gear = arena:FindFirstChild("StageGear")
	local root = character:FindFirstChild("HumanoidRootPart")
	local source = gear and gear:FindFirstChild(role)
	if not gear or not source or not source:IsA("Model") or not root or not root:IsA("BasePart") then return nil end
	local equipped = Instance.new("Model")
	equipped.Name = "EquippedGear"
	equipped.Parent = character
	cleanup:Add(equipped)
	local stored: Model? = nil
	local scale = character:GetScale()
	if role == "Guitar" or role == "Bass" then
		local amp = gear:FindFirstChild(role .. "Amp")
		local port = amp and amp:FindFirstChild("P10In", true)
		local replica = source:Clone()
		replica:ScaleTo(replica:GetScale() * scale * 0.86)
		local frame = root.CFrame * CFrame.new(Vector3.new(-0.62, 0.25, -0.92) * scale)
			* CFrame.Angles(0, math.pi, 0) * CFrame.Angles(0, 0, math.rad(-68))
		replica:PivotTo(frame)
		for _, part in replica:GetDescendants() do
			if part:IsA("BasePart") then weld(part, root) end
		end
		replica.Parent = equipped
		stored = source
		source.Parent = nil
		local body = replica:FindFirstChildWhichIsA("BasePart", true)
		if port and port:IsA("Attachment") and body then
			connect(cleanup, body, marker, port, frame:PointToWorldSpace(Vector3.new(0.47, -1.75, 0.12) * scale))
		end
		pose(cleanup, character, humanoid, root, "Left", Vector3.new(-1.62, 0.66, -1.02) * scale)
		pose(cleanup, character, humanoid, root, "Right", Vector3.new(0.66, -0.28, -1.16) * scale)
	elseif role == "Drums" then
		local seat = source:FindFirstChildWhichIsA("Seat", true)
		if seat then
			character:PivotTo(seat.CFrame * CFrame.new(0, seat.Size.Y / 2 + scale * 1.36, 0))
		end
		humanoid.Sit = true
		cleanup:Add(humanoid:GetPropertyChangedSignal("Sit"):Connect(function()
			if humanoid.Health > 0 and not humanoid.Sit then humanoid.Sit = true end
		end))
		for _, sign in { -1, 1 } do
			local goal = Vector3.new(sign * 0.85, 0.42, -1.36) * scale
			local hand = pose(cleanup, character, humanoid, root, if sign < 0 then "Left" else "Right", goal)
			if hand then stick(equipped, hand, sign) end
		end
	elseif role == "Vocals" then
		pose(cleanup, character, humanoid, root, "Right", Vector3.new(0.08, 1.12, -1.34) * scale)
		pose(cleanup, character, humanoid, root, "Left", Vector3.new(-0.12, 0.25, -1.47) * scale)
	end
	local released = false
	return function()
		if released then return end
		released = true
		cleanup:Destroy()
		if stored then
			stored.Parent = gear
			stored = nil
		end
		if role == "Drums" and humanoid.Parent then humanoid.Sit = false end
	end
end

return table.freeze(StageGearService)
