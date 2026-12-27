--!strict

local Input = game:GetService("UserInputService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)
local Types = require(Shared.Types.LobbyTypes)
local T = require(script.Parent.Parent.DesignTokens)
local UI = require(script.Parent.Parent.Surface)

local DifficultyHUD = {}

function DifficultyHUD.new(canvas: Frame, remote: RemoteEvent)
	local cleanup = Cleanup.new()
	local panel = UI.frame(canvas, "Difficulty", 266, 354, 548, 158, T.Coal)
	cleanup:Add(panel)
	UI.finish(panel)
	local motion = UI.layer({ panel })
	UI.frame(panel, "Stripe", 0, 0, 548, 5, T.Rust)
	local title = UI.header(panel, "", 2, 10, 430, 38, 22)
	UI.text(panel, "ENTER   /   CONFIRMAR DESTAQUE", 18, 118, 455, 26, 14, T.Muted, T.Digits)
	local buttons: { TextButton } = {}
	local token = 0
	local preferred: Types.Difficulty = "Medium"

	local function choose(level: Types.Difficulty?)
		if motion.IsOpen() then
			motion.Hide()
			remote:FireServer(token, level)
		end
	end

	UI.button(panel, "VOLTAR", 438, 13, 94, 32, T.Steel, function() choose(nil) end)
	for i, level in Types.Levels do
		local button = UI.button(panel, tostring(i) .. "   /   " .. string.upper(level),
			16 + (i - 1) * 174, 56, 168, 54, T.Steel, function() choose(level) end)
		button.Name = level
		buttons[i] = button
	end
	local keys = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three }
	cleanup:Add(Input.InputBegan:Connect(function(input, processed)
		if processed or not motion.IsOpen() or Input:GetFocusedTextBox() then
			return
		end
		local i = table.find(keys, input.KeyCode)
		if i then
			choose(Types.Levels[i])
		elseif input.KeyCode == Enum.KeyCode.Return then
			choose(preferred)
		elseif input.KeyCode == Enum.KeyCode.Backspace then
			choose(nil)
		end
	end))
	cleanup:Add(remote.OnClientEvent:Connect(function(id: number, role: Types.Role, level: Types.Difficulty, expires: number)
		token, preferred = id, level
		title.Text = string.upper(Types.Labels[role]) .. "   /   DIFICULDADE"
		for i, button in buttons do
			local selected = Types.Levels[i] == level
			button.BackgroundColor3 = if selected then T.Safety else T.Steel
			button.TextColor3 = if selected then T.Coal else T.Ivory
		end
		motion.Show()
		task.delay(math.max(0, expires - workspace:GetServerTimeNow()), function()
			if token == id then
				motion.Hide()
			end
		end)
	end))
	return table.freeze({
		Close = function() motion.Hide() end,
		Destroy = function()
			token = 0
			motion.Destroy()
			cleanup:Destroy()
		end,
	})
end

return table.freeze(DifficultyHUD)
