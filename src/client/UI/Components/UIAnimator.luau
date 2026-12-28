--!strict

local TweenService = game:GetService("TweenService")
local Cleanup = require(game:GetService("ReplicatedStorage").Shared.Util.Cleanup)
local T = require(script.Parent.Parent.DesignTokens)
local Motion = T.Motion
local UIAnimator = {}
local active: { [Instance]: Tween } = {}

local function cancel(target: Instance)
	local tween = active[target]
	if tween then
		active[target] = nil
		tween:Cancel()
		tween:Destroy()
	end
end

local function play(target: Instance, info: TweenInfo, goals: { [string]: number | Color3 | UDim2 }, done: (() -> ())?)
	cancel(target)
	local tween = TweenService:Create(target, info, goals)
	active[target] = tween
	tween.Completed:Once(function(state)
		if active[target] ~= tween then return end
		active[target] = nil
		tween:Destroy()
		if state == Enum.PlaybackState.Completed and done then done() end
	end)
	tween:Play()
end

function UIAnimator.backdrop(back: Frame, open: boolean)
	back.Destroying:Once(function() cancel(back) end)
	play(back, TweenInfo.new(if open then Motion.Enter else Motion.Exit, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = if open then 0 else 1 })
end

-- A textura existe apenas durante o movimento. As raízes precisam ser irmãs.
function UIAnimator.layer(items: { GuiObject })
	local parent = assert(items[1].Parent)
	local group: CanvasGroup? = nil
	local shown, disposed = false, false
	local exit: (() -> ())? = nil
	for _, item in items do
		assert(item.Parent == parent)
		item.Visible = false
	end
	local function release()
		local layer = group
		if layer then
			group = nil
			cancel(layer)
			for _, item in items do
				if item.Parent == layer then
					item.Visible = shown
					item.Parent = parent
				end
			end
			layer:Destroy()
		end
	end
	local function move(open: boolean, delay: number?)
		if disposed or shown == open then return end
		shown = open
		local layer = group or Instance.new("CanvasGroup")
		if not group then
			group = layer
			layer.Name = "Transition"
			layer.BackgroundTransparency = 1
			layer.GroupTransparency = if open then 1 else 0
			layer.Size = UDim2.fromScale(1, 1)
			layer.Position = UDim2.fromOffset(0, if open then Motion.Lift else 0)
			layer.ZIndex = items[1].ZIndex
			layer.Destroying:Once(function() cancel(layer) end)
			layer.Parent = parent
			for _, item in items do
				item.Parent = layer
				item.Visible = true
			end
		end
		layer.Interactable = open
		local info = TweenInfo.new(if open then Motion.Enter else Motion.Exit,
			if open then Enum.EasingStyle.Quint else Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delay or 0)
		play(layer, info, {
			GroupTransparency = if open then 0 else 1,
			Position = UDim2.fromOffset(0, if open then 0 else Motion.Lift),
		}, function()
			release()
			if not shown and exit then
				local callback = exit
				exit = nil
				callback()
			end
		end)
	end
	return table.freeze({
		IsOpen = function() return shown end,
		Show = function(delay: number?)
			if not exit then move(true, delay) end
		end,
		Hide = function() move(false) end,
		Close = function(done: () -> ())
			if disposed or exit then return end
			if shown or group then
				exit = done
				move(false)
			else
				done()
			end
		end,
		Destroy = function()
			disposed = true
			shown = false
			exit = nil
			release()
		end,
	})
end

function UIAnimator.finish(item: GuiObject): UIStroke
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, T.Radius)
	corner.Parent = item
	local rim = Instance.new("UIStroke")
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Color = T.Metal
	rim.Transparency = T.EdgeAlpha
	rim.Thickness = 1
	rim.Parent = item
	return rim
end

local response = TweenInfo.new(Motion.Press, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
function UIAnimator.button(button: TextButton, card: Frame?)
	local cleanup = Cleanup.new()
	local rim = UIAnimator.finish(card or button)
	local hover, pressed = false, false
	button.AutoButtonColor = false
	local function paint()
		play(rim, response, {
			Color = if pressed then T.Safety elseif hover then T.Ivory else T.Metal,
			Transparency = if pressed then 0 elseif hover then 0.18 else T.EdgeAlpha,
			Thickness = if pressed then 2 else 1,
		})
	end
	local function enter()
		hover = true
		paint()
	end
	local function leave()
		hover, pressed = false, false
		paint()
	end
	cleanup:Add(button.MouseEnter:Connect(enter))
	cleanup:Add(button.MouseLeave:Connect(leave))
	cleanup:Add(button.SelectionGained:Connect(enter))
	cleanup:Add(button.SelectionLost:Connect(leave))
	cleanup:Add(button.MouseButton1Down:Connect(function()
		pressed = true
		paint()
	end))
	cleanup:Add(button.MouseButton1Up:Connect(function()
		pressed = false
		paint()
	end))
	cleanup:Add(button.Activated:Connect(function()
		rim.Thickness = 2
		rim.Color = T.Safety
		rim.Transparency = 0
		pressed = false
		paint()
	end))
	cleanup:Add(button.Destroying:Connect(function()
		cancel(rim)
		cleanup:Destroy()
	end))
end

return table.freeze(UIAnimator)
