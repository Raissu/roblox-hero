--!strict

local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Types = require(Shared.Types.LobbyTypes)
local Catalog = require(Shared.SongCatalog)
local T = require(script.Parent.Parent.DesignTokens)
local UI = require(script.Parent.Parent.Surface)

local Cleanup = require(Shared.Util.Cleanup)
local Engineer = require(script.Parent.EngineerHUD)
local StageAndVoteHUD = {}

local function boothVote(canvas: Frame, cleanup: Cleanup.Cleanup, send: Types.Send)
	local poll: Types.Booth? = nil
	local function submit(action: string)
		local current = poll
		if current then send(action, current.id) end
	end
	local root = UI.frame(canvas, "BoothControl", 798, 106, 274, 112, T.Coal)
	root.BackgroundTransparency = 1
	local motion = UI.layer({ root })
	local open = UI.button(root, "VOTAR SAÍDA DO TÉCNICO", 26, 0, 248, 32, T.Steel, function()
		submit("OpenBoothVote")
	end)
	open.TextSize = 13
	local panel = UI.frame(root, "BoothVote", 0, 0, 274, 112, T.Coal)
	UI.finish(panel)
	UI.text(panel, "Remover da cabine?", 12, 3, 250, 20, 14, T.Ivory, T.Display)
	local engineer = UI.text(panel, "", 12, 23, 250, 20, 14, T.Ivory, T.Digits)
	local count = UI.text(panel, "", 12, 43, 250, 21, 14, T.Safety, T.Digits)
	local yes = UI.button(panel, "SIM", 12, 68, 121, 35, T.Safety, function() submit("BoothYes") end)
	local no = UI.button(panel, "NÃO", 141, 68, 121, 35, T.Steel, function() submit("BoothNo") end)
	local last = -1
	local function tickTimer()
		local current = poll
		if not current or current.endsAt == 0 then return end
		local left = math.max(0, math.ceil(current.endsAt - workspace:GetServerTimeNow()))
		if left == last then return end
		last = left
		count.Text = string.format("%d/%d SIM   /   %02d s", current.yes, current.needed, left)
		if left == 0 then motion.Hide() end
	end
	cleanup:Add(RunService.Heartbeat:Connect(tickTimer))
	return function(view: Types.View)
		local current = view.booth
		poll = current
		if not current then
			motion.Hide()
			return
		end
		open.Visible = current.endsAt == 0
		panel.Visible = not open.Visible
		motion.Show()
		if open.Visible then return end
		engineer.Text = "@" .. view.seats.Engineer
		yes.Interactable, no.Interactable = current.vote == nil, current.vote == nil
		yes.Text = if current.vote == true then "VOTEI SIM" else "SIM"
		no.Text = if current.vote == false then "VOTEI NÃO" else "NÃO"
		yes.BackgroundColor3 = if current.vote == false then T.Steel else T.Safety
		yes.TextColor3 = if current.vote == false then T.Muted else T.Coal
		no.BackgroundColor3 = if current.vote == false then T.Ivory else T.Steel
		no.TextColor3 = if current.vote == false then T.Coal else T.Ivory
		last = -1
		tickTimer()
	end, motion.Destroy
end

function StageAndVoteHUD.new(send: Types.Send, view: Types.View, catalog: () -> (), meters: { [string]: AudioAnalyzer }, trigger: (string, number?) -> ()): UI.Page
	local playing = view.phase == "Playing"
	local musician = playing and Types.Instrument(view.role) ~= nil
	local canvas, cleanup, close = UI.new(true)
	local updateBooth, destroyBooth = boothVote(canvas, cleanup, send)
	local engineer = if view.role == "Engineer" and view.desk
		then Engineer.new(canvas, view.show, view.desk, view.mode == "Garage", meters, trigger) else nil
	UI.button(canvas, "SAIR", 924, 12, 148, 40, T.Rust, function() send("Leave") end)
	local voting = view.mode == "Event" and view.phase == "Voting"
	if voting or (view.mode == "Garage" and not musician) then
		UI.button(canvas, if voting then "VOTAR" else "CATÁLOGO", 535, 12, 190, 40, T.Steel, catalog)
	end
	if view.role ~= "Audience" and view.mode ~= "Soundcheck" then
		UI.button(canvas, "LIBERAR VAGA", 742, 12, 174, 40, T.Steel, function() send("Release") end)
	end
	local results = view.phase == "Results"
	local scoreLabel: TextLabel? = nil
	local subtitle: TextLabel? = nil
	if not musician then
		local header = UI.frame(canvas, "Header", 8, 12, 505, 62, T.Coal)
		UI.finish(header)
		UI.frame(header, "Stripe", 0, 0, 5, 62, T.Rust)
		UI.header(header, if view.phase == "WaitingForBand" then "AGUARDANDO MÚSICOS" else string.upper(view.name), 0, 1, 403, 30, 20)
		subtitle = UI.text(header, "", 16, 32, 380, 24, 15, T.Safety, T.Digits)
		if view.role == "Vocals" then
			-- A voz espacial padrão do avatar mantém as permissões e o mute do Roblox.
			local singer = game:GetService("Players").LocalPlayer
			local strip = UI.frame(canvas, "LiveMic", 8, 78, 505, 34, T.Coal)
			UI.finish(strip)
			local status = UI.text(strip, "", 16, 0, 480, 34, 15, T.Ivory, T.Digits)
			local function updateMic()
				local input = singer:FindFirstChildOfClass("AudioDeviceInput")
				if not input then
					status.Text = "VOZ INDISPONÍVEL  /  VERIFIQUE O CHAT DE VOZ"
				elseif input.Muted or not input.Active then
					status.Text = "MICROFONE OFF  /  ATIVE NO ROBLOX"
				else
					status.Text = "MICROFONE ON  /  VOZ POR PROXIMIDADE"
				end
			end
			updateMic()
			cleanup:Add(RunService.Heartbeat:Connect(updateMic))
		end
		local timer = UI.text(header, "", 409, 12, 90, 38, 21, T.Ivory, T.Digits)
		if view.endsAt > 0 then
			local function tickTimer()
				timer.Text = string.format("%02d s", math.max(0, math.ceil(view.endsAt - workspace:GetServerTimeNow())))
			end
			tickTimer()
			cleanup:Add(RunService.Heartbeat:Connect(tickTimer))
		end
		if #Catalog.Songs == 0 then
			UI.text(header, "SEM FAIXAS", 395, 18, 106, 24, 14, T.Safety)
		elseif (playing and not engineer) or results then
			local panel = UI.frame(canvas, "Board", 8, 535, 505, 70, T.Coal)
			UI.finish(panel)
			UI.text(panel, Catalog.ById[view.song].title, 14, 4, 316, 32, 20, T.Ivory, T.Display)
			scoreLabel = UI.text(panel, "", 339, 4, 162, 32, 19, T.Safety, T.Digits)
			local detail = if results and view.board then "MVP   /   " .. view.board.mvp
				elseif view.role == "Vocals" then Catalog.ById[view.song].artist
				else "APROXIME-SE DE UMA VAGA E PRESSIONE E"
			UI.text(panel, detail, 14, 36, 484, 28, 15, T.Ivory, T.Digits)
		end
	end
	local function update(data: Types.Board)
		if scoreLabel then
			scoreLabel.Text = tostring(data.total) .. " PTS"
		end
	end
	local function refresh(data: Types.View)
		updateBooth(data)
		if subtitle then
			local caption = if data.code then "CÓDIGO  " .. data.code else tostring(data.count) .. " NO LOCAL"
			subtitle.Text = if voting then string.format("VOTAÇÃO   /   %d NA BANDA PARA INICIAR", data.majority)
				else caption .. "    /    " .. Types.Labels[data.role]
		end
		if engineer and data.show then engineer.Update(data.show) end
		if data.board then update(data.board) end
	end
	return {
		Update = refresh,
		Board = update,
		Show = if engineer then engineer.Update else nil,
		Destroy = function()
			destroyBooth()
			if engineer then
				engineer.Destroy()
			end
			close()
		end,
	}
end

return table.freeze(StageAndVoteHUD)
