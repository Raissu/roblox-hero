--!strict

local UI = require(script.Parent.Parent.Surface)
local T = require(script.Parent.Parent.DesignTokens)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types.LobbyTypes)

local GarageBrowserHUD = {}

local function field(parent: Frame, name: string, hint: string, x: number, y: number, width: number)
	local input = Instance.new("TextBox")
	input.Name = name
	input.BackgroundColor3 = T.Coal
	input.TextColor3 = T.Ivory
	input.PlaceholderColor3 = T.Muted
	input.PlaceholderText = hint
	input.Font = T.Digits
	input.TextSize = 18
	input.Text = ""
	input.ClearTextOnFocus = false
	input.BorderSizePixel = 0
	input.Size = UDim2.fromOffset(width, 52)
	input.Position = UDim2.fromOffset(x, y)
	input.Parent = parent
	return input
end

function GarageBrowserHUD.new(send: Types.Send, back: () -> ()): UI.Page
	local canvas, cleanup = UI.new(false)
	UI.text(canvas, "GARAGENS", 0, 28, 720, 70, 52, T.Ivory, T.Display)
	UI.button(canvas, "VOLTAR", 928, 42, 152, 48, T.Steel, back)
	UI.text(canvas, "SALAS PÚBLICAS", 0, 126, 470, 34, 17, T.Safety)
	local list = Instance.new("ScrollingFrame")
	list.Name = "Rooms"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 5
	list.Position = UDim2.fromOffset(0, 174)
	list.Size = UDim2.fromOffset(705, 405)
	list.Parent = canvas
	local side = UI.frame(canvas, "Invite", 740, 172, 340, 212, T.Steel)
	UI.text(side, "CONVITE PRIVADO", 20, 16, 299, 36, 21, T.Ivory, T.Display)
	local code = field(side, "Code", "Código de 6 caracteres", 20, 64, 300)
	UI.button(side, "ENTRAR COM CÓDIGO", 20, 136, 300, 54, T.Ivory, function()
		send("Join", (code.Text:gsub("%s", "")):upper())
	end)

	local modal = UI.frame(canvas, "Create", 0, 0, 1080, 620, T.Coal)
	modal.ZIndex = 5
	modal.Active = true
	modal.Visible = false
	UI.button(canvas, "+   CRIAR GARAGEM", 740, 412, 340, 66, T.Safety, function()
		modal.Visible = true
	end)
	local form = UI.frame(modal, "Form", 260, 70, 560, 452, T.Steel)
	UI.frame(form, "Stripe", 0, 0, 560, 7, T.Safety)
	UI.text(form, "NOVA GARAGEM", 28, 28, 470, 52, 34, T.Ivory, T.Display)
	local name = field(form, "NameInput", "Nome da sala (opcional)", 28, 102, 504)
	local private = false
	local limit = 6
	local privacy: TextButton
	privacy = UI.button(form, "PÚBLICA", 28, 180, 504, 50, T.Ivory, function()
		private = not private
		privacy.Text = if private then "PRIVADA   /   COM CÓDIGO" else "PÚBLICA"
		privacy.BackgroundColor3 = if private then T.Safety else T.Ivory
	end)
	UI.text(form, "VAGAS", 28, 262, 180, 48, 19, T.Ivory)
	local total = UI.text(form, tostring(limit), 412, 262, 54, 48, 23, T.Ivory, T.Digits)
	for i, delta in { -1, 1 } do
		UI.button(form, if delta == 1 then "+" else "−", 334 + (i - 1) * 144, 262, 54, 48, T.Coal, function()
			limit = math.clamp(limit + delta, 2, 12)
			total.Text = tostring(limit)
		end)
	end
	UI.button(form, "CANCELAR", 28, 356, 190, 60, T.Coal, function() modal.Visible = false end)
	UI.button(form, "CRIAR SALA", 234, 356, 298, 60, T.Safety, function()
		send("Create", name.Text, limit, private)
	end)

	local function update(view: Types.View)
		list:ClearAllChildren()
		list.CanvasSize = UDim2.fromOffset(0, #view.public * 83)
		if #view.public == 0 then
			UI.text(list, "Nenhuma sala aberta. Crie a primeira garagem.", 0, 0, 678, 72, 20, T.Muted)
		end
		for i, room in view.public do
			local row = UI.frame(list, "Room", 0, (i - 1) * 83, 690, 74, T.Steel)
			UI.text(row, room.name, 15, 0, 370, 74, 21, T.Ivory)
			UI.text(row, string.format("%d / %d", room.count, room.limit), 390, 0, 110, 74, 18, T.Muted, T.Digits)
			if room.count < room.limit then
				UI.button(row, "ENTRAR", 528, 12, 150, 50, T.Safety, function() send("Join", room.id) end)
			else
				UI.text(row, "LOTADA", 544, 0, 140, 74, 16, T.Muted)
			end
		end
	end
	return { Update = update, Destroy = function() cleanup:Destroy() end }
end

return table.freeze(GarageBrowserHUD)
