--!strict

local T = require(script.Parent.DesignTokens)
local Cleanup = require(game:GetService("ReplicatedStorage").Shared.Util.Cleanup)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types.LobbyTypes)
export type Page = {
	Destroy: () -> (),
	Update: ((Types.View) -> ())?,
	Board: ((Types.Board) -> ())?,
}
local Surface = {}

function Surface.frame(parent: Instance, name: string, x: number, y: number, w: number, h: number, color: Color3): Frame
	local item = Instance.new("Frame")
	item.Name = name
	item.BorderSizePixel = 0
	item.BackgroundColor3 = color
	item.Position = UDim2.fromOffset(x, y)
	item.Size = UDim2.fromOffset(w, h)
	item.Parent = parent
	return item
end

function Surface.text(parent: Instance, value: string, x: number, y: number, w: number, h: number,
	size: number, color: Color3, font: Enum.Font?): TextLabel
	local item = Instance.new("TextLabel")
	item.Name = "Label"
	item.Text = value
	item.BackgroundTransparency = 1
	item.TextColor3 = color
	item.TextSize = size
	item.TextTruncate = Enum.TextTruncate.AtEnd
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.Font = font or T.Label
	item.Position = UDim2.fromOffset(x, y)
	item.Size = UDim2.fromOffset(w, h)
	item.Parent = parent
	return item
end

function Surface.button(parent: Instance, value: string, x: number, y: number, w: number, h: number,
	color: Color3, click: () -> ()): TextButton
	local button = Instance.new("TextButton")
	button.Name = value
	button.Text = value
	button.Font = T.Display
	button.TextSize = 16
	button.TextColor3 = if color == T.Safety or color == T.Ivory then T.Coal else T.Ivory
	button.BackgroundColor3 = color
	button.BorderSizePixel = 0
	button.Position = UDim2.fromOffset(x, y)
	button.Size = UDim2.fromOffset(w, h)
	button.Parent = parent
	-- A conexão pertence à instância e termina com a destruição da tela.
	button.Activated:Connect(function()
		click()
	end)
	return button
end

function Surface.new(overlay: boolean)
	local cleanup = Cleanup.new()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BloxHero"
	gui.DisplayOrder = 5
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	cleanup:Add(gui)
	local back = Surface.frame(gui, "Backdrop", 0, 0, 0, 0, T.Coal)
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundTransparency = if overlay then 1 else 0
	local canvas = Surface.frame(back, "Canvas", 0, 0, 1080, 620, T.Coal)
	canvas.BackgroundTransparency = 1
	canvas.AnchorPoint = Vector2.new(0.5, 0.5)
	canvas.Position = UDim2.fromScale(0.5, 0.5)
	local scale = Instance.new("UIScale")
	scale.Parent = canvas
	local function resize()
		scale.Scale = math.min(back.AbsoluteSize.X / 1120, back.AbsoluteSize.Y / 660)
	end
	cleanup:Add(back:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize))
	resize()
	return canvas, cleanup
end

return table.freeze(Surface)
