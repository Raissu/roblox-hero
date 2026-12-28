--!strict

local Motion = require(script.Parent.Components.UIAnimator)
local T = require(script.Parent.DesignTokens)
local Cleanup = require(game:GetService("ReplicatedStorage").Shared.Util.Cleanup)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types.LobbyTypes)
export type Page = {
	Destroy: () -> (),
	Update: ((Types.View) -> ())?,
	Show: ((Types.Show) -> ())?,
	Board: ((Types.Board) -> ())?,
}
local Surface = { finish = Motion.finish, layer = Motion.layer }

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

function Surface.header(parent: Instance, title: string, x: number, y: number, width: number, height: number, size: number)
	local label = Surface.text(parent, title, x, y, width, height, size, T.Ivory, T.Display)
	local inset = Instance.new("UIPadding")
	inset.PaddingLeft = UDim.new(0, 16)
	inset.PaddingRight = UDim.new(0, 12)
	inset.PaddingTop = UDim.new(0, 2)
	inset.Parent = label
	return label
end

function Surface.button(parent: Instance, value: string, x: number, y: number, w: number, h: number,
	color: Color3, click: () -> (), card: Frame?): TextButton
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
	button.TextTruncate = Enum.TextTruncate.AtEnd
	button.Parent = parent
	if h >= 24 then Motion.button(button, card) end
	-- A conexão pertence à instância e termina com a destruição da tela.
	button.Activated:Connect(function()
		click()
	end)
	return button
end

local nextPage, menuUntil = 0, 0
function Surface.new(overlay: boolean, persistent: boolean?)
	local cleanup = Cleanup.new()
	local gui = Instance.new("ScreenGui")
	gui.Name = "WackenHero"
	gui.DisplayOrder = 5
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	cleanup:Add(gui)
	local back = Surface.frame(gui, "Backdrop", 0, 0, 0, 0, T.Coal)
	back.Size = UDim2.fromScale(1, 1)
	-- Na troca entre páginas do menu, a base opaca da página nova fica
	-- atrás da anterior. A saída não revela o mapa entre as duas telas.
	back.BackgroundTransparency = if overlay or os.clock() >= menuUntil then 1 else 0
	if not overlay and back.BackgroundTransparency == 1 then Motion.backdrop(back, true) end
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
	local motion = if not persistent then Motion.layer({ canvas }) else nil
	if motion then motion.Show(math.max(0, nextPage - os.clock())) end
	local closing = false
	local function close()
		if closing then return end
		closing = true
		gui.Name = "Outgoing"
		gui.DisplayOrder = 6
		back.Interactable = false
		local layer = motion
		if layer then
			nextPage = os.clock() + T.Motion.Exit
			if not overlay then
				menuUntil = nextPage
				Motion.backdrop(back, false)
			end
			layer.Close(function()
				layer.Destroy()
				cleanup:Destroy()
			end)
		else
			cleanup:Destroy()
		end
	end
	return canvas, cleanup, close
end

return table.freeze(Surface)
