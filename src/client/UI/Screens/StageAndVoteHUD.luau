--!strict

local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Types = require(Shared.Types.LobbyTypes)
local Catalog = require(Shared.SongCatalog)
local T = require(script.Parent.Parent.DesignTokens)
local UI = require(script.Parent.Parent.Surface)

local Engineer = require(script.Parent.EngineerHUD)
local StageAndVoteHUD = {}

function StageAndVoteHUD.new(send: Types.Send, view: Types.View, catalog: () -> (), meters: { [string]: AudioAnalyzer }, trigger: (string, number?) -> ()): UI.Page
	local playing = view.phase == "Playing"
	local musician = playing and Types.Instrument(view.role) ~= nil
	local canvas, cleanup, close = UI.new(true)
	local engineer = if view.role == "Engineer" and view.desk
		then Engineer.new(canvas, view.show, view.desk, view.mode == "Garage", meters, trigger) else nil
	UI.button(canvas, "SAIR", 924, 12, 148, 40, T.Rust, function() send("Leave") end)
	if view.mode == "Garage" and not musician then
		UI.button(canvas, "CATÁLOGO", 553, 12, 166, 40, T.Steel, catalog)
	end
	if view.role ~= "Audience" and view.mode ~= "Soundcheck" then
		UI.button(canvas, "LIBERAR VAGA", 742, 12, 174, 40, T.Steel, function() send("Release") end)
	end
	local voting = view.phase == "Voting"
	local results = view.phase == "Results"
	local scoreLabel: TextLabel? = nil
	local subtitle: TextLabel? = nil
	local ballots: { [string]: TextButton } = {}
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
		elseif voting then
			local cell = math.max(290, math.floor(873 / #Catalog.Songs))
			local bar = UI.frame(canvas, "Setlist", 44, 548, 992, 58, T.Coal)
			UI.finish(bar)
			UI.text(bar, "VOTAR", 14, 8, 100, 42, 18, T.Safety, T.Display)
			local list = Instance.new("ScrollingFrame")
			list.Name = "Songs"
			list.BackgroundTransparency = 1
			list.BorderSizePixel = 0
			list.Position = UDim2.fromOffset(116, 0)
			list.Size = UDim2.fromOffset(873, 58)
			list.CanvasSize = UDim2.fromOffset(cell * #Catalog.Songs, 0)
			list.ScrollingDirection = Enum.ScrollingDirection.X
			list.ScrollBarThickness = 5
			list.ScrollBarImageColor3 = T.Safety
			list.Parent = bar
			for i, song in Catalog.Songs do
				local button = UI.button(list, "", (i - 1) * cell + 1, 6, cell - 7, 46, T.Steel, function()
						send("Vote", song.id)
					end)
				button.Name = song.id
				ballots[song.id] = button
			end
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
		if subtitle then
			local caption = if data.code then "CÓDIGO  " .. data.code else tostring(data.count) .. " NO LOCAL"
			subtitle.Text = caption .. "    /    " .. Types.Labels[data.role]
		end
		for id, button in ballots do
			local song = Catalog.ById[id]
			button.Text = tostring(data.votes[id] or 0) .. "  /  " .. song.title .. "   /   " .. song.artist
			button.BackgroundColor3 = if data.vote == id then T.Safety else T.Steel
			button.TextColor3 = if data.vote == id then T.Coal else T.Ivory
		end
		if engineer and data.show then engineer.Update(data.show) end
		if data.board then update(data.board) end
	end
	return {
		Update = refresh,
		Board = update,
		Show = if engineer then engineer.Update else nil,
		Destroy = function()
			if engineer then
				engineer.Destroy()
			end
			close()
		end,
	}
end

return table.freeze(StageAndVoteHUD)
