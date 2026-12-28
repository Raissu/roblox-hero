--!strict

local T = require(script.Parent.DesignTokens)
local Finish = {}

local chrome = ColorSequence.new({
	ColorSequenceKeypoint.new(0, T.Chrome),
	ColorSequenceKeypoint.new(0.17, T.Metal),
	ColorSequenceKeypoint.new(0.33, T.Chrome),
	ColorSequenceKeypoint.new(0.51, T.Panel),
	ColorSequenceKeypoint.new(0.67, T.Steel),
	ColorSequenceKeypoint.new(0.93, T.Aluminum),
	ColorSequenceKeypoint.new(1, T.Rule),
})
local bevel = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(0.37, Color3.new(0.93, 0.93, 0.93)),
	ColorSequenceKeypoint.new(0.64, Color3.new(0.69, 0.69, 0.69)),
	ColorSequenceKeypoint.new(1, Color3.new(0.36, 0.36, 0.36)),
})

function Finish.shade(item: Frame, metal: boolean, angle: number?)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = angle or 90
	gradient.Color = if metal then chrome else bevel
	gradient.Parent = item
end

function Finish.edge(item: Frame, radius: number, color: Color3)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = item
	local rim = Instance.new("UIStroke")
	rim.Color = color
	rim.Thickness = 1
	rim.Parent = item
end

return table.freeze(Finish)
