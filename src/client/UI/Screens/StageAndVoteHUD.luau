--!strict

local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Types = require(Shared.Types.LobbyTypes)
local Catalog = require(Shared.Songs.Catalog)
local T = require(script.Parent.Parent.DesignTokens)
local UI = require(script.Parent.Parent.Surface)

local Engineer = require(script.Parent.EngineerHUD)
local StageAndVoteHUD = {}

function StageAndVoteHUD.new(send: Types.Send, view: Types.View, trigger: (string) -> (), viewingArena: boolean, onToggle: (boolean) -> ()): UI.Page
	local playing = view.phase == "Playing"
	local musician = playing and view.role ~= "Audience" and view.role ~= "Engineer"
	local canvas, cleanup = UI.new(playing)
	local engineer = if view.role == "Engineer" and view.clock and view.board and view.desk
		then Engineer.new(canvas, view.clock, view.board.show, view.desk, view.mode == "Garage", trigger) else nil
	UI.button(canvas, "SAIR", 924, 12, 148, 40, T.Rust, function() send("Leave") end)
	if musician and view.mode ~= "Soundcheck" then
		UI.button(canvas, "PLATEIA", 774, 12, 144, 40, T.Steel, function() send("Seat", "Audience") end)
	end
	if not musician then
		local header = UI.frame(canvas, "Header", 0, 12, 908, 84, T.Coal)
		UI.text(header, string.upper(view.name), 16, 6, 625, 44, 32, T.Ivory, T.Display)
		local caption = if view.code then "CÓDIGO   " .. view.code else tostring(view.count) .. " NO LOCAL"
		UI.text(header, caption .. "     /     " .. Types.Labels[view.role], 18, 48, 610, 28, 16, T.Safety, T.Digits)
		local timer = UI.text(header, "", 711, 12, 184, 58, 26, T.Ivory, T.Digits)
		if view.endsAt > 0 then
			local function tickTimer()
				timer.Text = string.format("%02d s", math.max(0, math.ceil(view.endsAt - workspace:GetServerTimeNow())))
			end
			tickTimer()
			cleanup:Add(RunService.Heartbeat:Connect(tickTimer))
		end
		if not playing and view.phase ~= "Results" then
			UI.text(canvas, "FORMAÇÃO", 0, 126, 425, 42, 24, T.Ivory, T.Display)
			for i, role in Types.Roles do
				local occupant = view.seats[role]
				local y = 184 + (i - 1) * 65
				local selected = role == view.role
				local label = if role == "Audience" then tostring(view.audience) else occupant or "LIVRE"
				local button = UI.button(canvas, string.upper(Types.Labels[role]), 0, y, 194, 54,
					if selected then T.Safety else T.Steel, function() send("Seat", role) end)
				button.Interactable = not selected and not occupant
				UI.text(canvas, label, 212, y, 234, 54, 17, if selected then T.Safety else T.Ivory, T.Digits)
			end
			local voting = view.phase == "Voting"
			local instruction = if voting then "VOTE NA PRÓXIMA FAIXA"
				elseif view.host then "ESCOLHA E INICIE" else "AGUARDANDO ANFITRIÃO"
			UI.text(canvas, instruction, 479, 126, 600, 42, 24, T.Ivory, T.Display)
			for i, song in Catalog.Songs do
				local y = 184 + (i - 1) * 128
				local body = UI.frame(canvas, song.id, 479, y, 601, 114, T.Steel)
				UI.frame(body, "Stripe", 0, 0, 7, 114, if view.vote == song.id then T.Safety else T.Rust)
				UI.text(body, song.title, 24, 15, 353, 46, 28, T.Ivory, T.Display)
				local detail = string.format("%d BPM   /   %.0f s", 120 * song.speed, song.chart.duration)
				if voting then
					detail ..= string.format("   /   %d votos", view.votes[song.id] or 0)
				end
				UI.text(body, detail, 26, 65, 350, 28, 15, T.Muted, T.Digits)
				if voting or view.host then
					local action = if not voting then "TOCAR" elseif view.vote == song.id then "SEU VOTO" else "VOTAR"
					UI.button(body, action, 395, 28, 182, 58, T.Safety, function()
						send(if voting then "Vote" else "Play", song.id)
					end)
				end
			end
		elseif playing and view.role == "Engineer" then
			UI.button(canvas, "PLATEIA", 924, 59, 148, 37, T.Steel, function() send("Seat", "Audience") end)
		end
	end

	local board = UI.frame(canvas, "Board", 0, if playing then 410 else 120, 524, if playing then 196 else 424, T.Coal)
	board.Visible = not engineer and not musician and (playing or view.phase == "Results")
	local title = if playing then Catalog.ById[view.song].title else "RESULTADO DA BANDA"
	UI.text(board, title, 14, 5, 340, 42, 21, T.Ivory, T.Display)
	local total = UI.text(board, "", 361, 5, 156, 42, 20, T.Safety, T.Digits)
	local rows: { TextLabel } = {}
	for i = 1, 4 do
		rows[i] = UI.text(board, "", 14, 50 + (i - 1) * (if playing then 32 else 62), 498, 32, 16, T.Ivory, T.Digits)
	end
	local summary = UI.text(board, "", 14, 323, 498, 52, 22, T.Safety, T.Display)
	if view.phase == "Results" then
		UI.text(canvas, Catalog.ById[view.song].title, 566, 157, 510, 80, 44, T.Ivory, T.Display)
		UI.text(canvas, "MVP DA APRESENTAÇÃO", 568, 267, 503, 34, 18, T.Safety)
		UI.text(canvas, if view.board then view.board.mvp else "—", 566, 308, 510, 80, 36, T.Ivory, T.Display)
	end
	local function update(data: Types.Board)
		if engineer then
			engineer.Update(data.show)
		end
		total.Text = tostring(data.total) .. " PTS"
		local index = 0
		for _, score in data.scores do
			index += 1
			rows[index].Text = string.format("%s  /  %s   %d pts  %d%%", Types.Labels[score.role], score.name, score.points, score.accuracy)
		end
		if not playing then
			summary.Text = if index == 0 then "Sem músicos nesta rodada" else "Pontos e precisão por músico"
		end
	end
	if view.board then
		update(view.board)
	end
	if not playing and view.phase ~= "Results" then
		local back = canvas.Parent :: Frame
		local toggle: TextButton
		local function display(hidden: boolean)
			back.BackgroundTransparency = if hidden then 1 else 0
			toggle.Text = if hidden then "VOLTAR" else "VER ARENA"
			for _, item in canvas:GetChildren() do
				if item:IsA("GuiObject") and item ~= toggle and item.Name ~= "SAIR" and item ~= board then
					item.Visible = not hidden
				end
			end
		end
		toggle = UI.button(canvas, "VER ARENA", 924, 64, 148, 37, T.Steel, function()
			viewingArena = not viewingArena
			display(viewingArena)
			onToggle(viewingArena)
		end)
		display(viewingArena)
	end
	return {
		Board = update,
		Destroy = function()
			if engineer then
				engineer.Destroy()
			end
			cleanup:Destroy()
		end,
	}
end

return table.freeze(StageAndVoteHUD)
