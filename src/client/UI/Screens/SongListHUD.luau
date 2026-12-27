--!strict

local Players = game:GetService("Players")
local Prompts = game:GetService("ProximityPromptService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)
local Catalog = require(Shared.SongCatalog)
local Types = require(Shared.Types.LobbyTypes)
local UI = require(script.Parent.Parent.Surface)
local T = require(script.Parent.Parent.DesignTokens)
local SongListHUD = {}

-- Compatibilidade com módulos importados antes dos campos de classificação.
local legacy: { [string]: string } = {
	["jet-pilot"] = "Metal", ["kokou-no-sousei"] = "Metal", sherpa = "Rock",
}
local function genre(song: Catalog.Song): string
	return song.genre or legacy[song.id] or "Sem gênero"
end

local function metadata(song: Catalog.Song): string
	local seconds = math.round(song.durationSeconds)
	return string.format("%.0f BPM   /   %d:%02d", 60 / song.tempo[1].period, seconds // 60, seconds % 60)
end

local function layout(parent: Instance, horizontal: boolean, gap: number)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 4)
	padding.PaddingTop = UDim.new(0, 4)
	padding.Parent = parent
	local flow = Instance.new("UIListLayout")
	flow.FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
	flow.SortOrder = Enum.SortOrder.LayoutOrder
	flow.Padding = UDim.new(0, gap)
	flow.Parent = parent
end

local function icon(row: TextButton, x: number, index: number)
	local tile = UI.frame(row, "Instrument", x, 24, 29, 29, T.Coal)
	local ink = T.Lanes[index]
	if index == 3 then
		UI.frame(tile, "Shell", 5, 13, 19, 11, ink)
		UI.frame(tile, "Hoop", 5, 15, 19, 2, T.Coal)
		for i = 0, 1 do
			UI.frame(tile, "Stick", 9 + i * 9, 3, 2, 10, ink).Rotation = i * 70 - 35
		end
	else
		local body = UI.frame(tile, "Body", 5, 13, if index == 1 then 13 else 10, 11, ink)
		body.Rotation = 45
		UI.frame(tile, "Neck", 16, 3, 3, 17, ink).Rotation = 45
		UI.frame(tile, "Head", 20, 4, 5, 5, ink).Rotation = 45
		UI.frame(tile, "Pickup", 9, 17, 3, 3, T.Coal)
	end
end

type Row = { button: TextButton, status: TextLabel, stars: TextLabel, points: TextLabel, stripe: Frame }
function SongListHUD.new(canvas: Frame, send: Types.Send)
	local cleanup = Cleanup.new()
	local current: Types.View? = nil
	local selected: Catalog.Song? = nil
	local recent: { string } = {}
	local best: { [string]: Types.Score } = {}
	local session = ""
	local filter = 1
	local confirm = false
	local root = UI.frame(canvas, "SongList", 0, 0, 1080, 620, T.Coal)
	cleanup:Add(root)
	local motion = UI.layer({ root })
	UI.finish(root)
	root.Active = true
	root.ZIndex = 3
	UI.frame(root, "Rail", 0, 0, 1080, 5, T.Safety)
	UI.header(root, "SONG LIST", 8, 13, 236, 48, 32)
	UI.text(root, "GARAGEM   /   CATÁLOGO", 247, 18, 410, 40, 16, T.Safety, T.Digits)
	local search = Instance.new("TextBox")
	local function close()
		if search:IsFocused() then search:ReleaseFocus() end
		motion.Hide()
		confirm = false
	end
	UI.button(root, "FECHAR", 932, 16, 126, 42, T.Rule, close)
	search.Name = "Search"
	search.PlaceholderText = "Buscar título ou artista"
	search.PlaceholderColor3 = T.Muted
	search.Text = ""
	search.Font = T.Label
	search.TextColor3 = T.Ivory
	search.TextSize = 17
	search.BackgroundColor3 = T.Steel
	search.BorderSizePixel = 0
	search.ClearTextOnFocus = false
	search.Position = UDim2.fromOffset(22, 77)
	search.Size = UDim2.fromOffset(408, 49)
	search.Parent = root
	UI.finish(search)
	local tabs = UI.frame(root, "Filters", 442, 73, 621, 57, T.Coal)
	layout(tabs, true, 6)
	local buttons: { TextButton } = {}
	local list = Instance.new("ScrollingFrame")
	list.Name = "Tracks"
	list.Position = UDim2.fromOffset(18, 169)
	list.Size = UDim2.fromOffset(676, 430)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.ScrollBarThickness = 5
	list.ScrollBarImageColor3 = T.Safety
	list.Parent = root
	layout(list, false, 6)
	UI.text(root, "FAIXA   /   ARTISTA", 37, 137, 224, 30, 14, T.Muted, T.Digits)
	UI.text(root, "ANDAMENTO", 286, 137, 140, 30, 14, T.Muted, T.Digits)
	UI.text(root, "YOUR BEST", 440, 137, 110, 30, 14, T.Muted, T.Digits)
	UI.text(root, "PISTAS", 565, 137, 106, 30, 14, T.Muted, T.Digits)
	local empty = UI.text(list, "Nenhuma faixa encontrada.", 0, 0, 600, 60, 18, T.Muted)
	local details = UI.frame(root, "Details", 710, 147, 348, 451, T.Steel)
	UI.finish(details)
	local style = UI.text(details, "", 17, 12, 314, 24, 14, T.Safety, T.Digits)
	local title = UI.text(details, "", 17, 38, 314, 37, 23, T.Ivory, T.Display)
	local artist = UI.text(details, "", 17, 76, 314, 25, 17, T.Ivory)
	local info = UI.text(details, "", 17, 105, 314, 27, 16, T.Muted, T.Digits)
	UI.frame(details, "Line", 17, 142, 314, 1, T.Rule)
	UI.text(details, "FORMAÇÃO ATUAL", 17, 151, 314, 26, 15, T.Safety, T.Display)
	local names: { [string]: TextLabel } = {}
	for i, role in Types.Roles do
		if role ~= "Audience" then
			local y = 180 + (i - 1) * 31
			UI.text(details, Types.Labels[role], 17, y, 144, 28, 14, T.Muted)
			local member = UI.text(details, "", 165, y, 166, 28, 15, T.Ivory)
			member.TextXAlignment = Enum.TextXAlignment.Right
			names[role] = member
		end
	end
	local hint = UI.text(details, "", 17, 341, 314, 32, 14, T.Muted)
	local action: TextButton
	action = UI.button(details, "Session", 17, 382, 314, 52, T.Safety, function()
		local view, song = current, selected
		if not view or not song then return end
		if view.clock and view.song == song.id then
			close()
		elseif view.clock and not confirm then
			confirm = true
			hint.Text = "A faixa atual será interrompida."
			action.Text = "CONFIRMAR TROCA"
		else
			send("Play", song.id)
			close()
		end
	end)
	local rows: { [string]: Row } = {}
	local function updateBest(row: Row, score: Types.Score)
		row.points.Text = tostring(score.points)
		local stars = math.floor(score.accuracy / 20)
		row.stars.Text = string.rep("★", stars) .. string.rep("☆", 5 - stars)
	end
	local function refresh()
		local view = current
		if not view or not motion.IsOpen() then return end
		local query = string.lower(search.Text)
		local first: Catalog.Song? = nil
		local order = math.huge
		for i, song in Catalog.Songs do
			local row = rows[song.id]
			local rank = table.find(recent, song.id)
			local tag = string.lower(genre(song))
			local instrumental = if song.instrumental ~= nil then song.instrumental else song.id == "sherpa"
			local matches = filter == 1 or (filter == 2 and rank ~= nil) or (filter == 3 and instrumental)
				or (filter == 4 and (tag:find("metal") ~= nil or tag:find("rock") ~= nil))
			row.button.Visible = matches and string.find(string.lower(song.title .. " " .. song.artist), query, 1, true) ~= nil
			row.button.LayoutOrder = if filter == 2 and rank then rank else i
			if row.button.Visible and row.button.LayoutOrder < order then
				first, order = song, row.button.LayoutOrder
			end
			row.status.Text = if view.clock and view.song == song.id then "AO VIVO" else ""
		end
		local pick = selected
		if not pick or not rows[pick.id].button.Visible then pick = first end
		selected = pick
		empty.Visible = first == nil
		details.Visible = pick ~= nil
		for i, tab in buttons do
			tab.BackgroundColor3 = if filter == i then T.Ivory else T.Steel
			tab.TextColor3 = if filter == i then T.Coal else T.Ivory
		end
		if not pick then return end
		for id, row in rows do
			row.stripe.Visible = id == pick.id
			row.button.BackgroundColor3 = if id == pick.id then T.Rule else T.Steel
		end
		style.Text = string.upper(genre(pick)) .. "   /   3 INSTRUMENTOS"
		title.Text, artist.Text, info.Text = pick.title, pick.artist, metadata(pick)
		for role, label in names do
			local name = view.seats[role]
			label.Text = if name then "@" .. name else "Vaga livre"
		end
		local live = view.clock ~= nil and view.song == pick.id
		local waiting = view.phase == "WaitingForBand"
		action.Interactable = not waiting
		action.BackgroundColor3 = if waiting then T.Muted else T.Safety
		action.Text = if waiting then "AGUARDANDO MÚSICOS" elseif live then "ENTRAR NA MÚSICA" elseif view.clock then "TROCAR FAIXA" else "INICIAR SESSÃO"
		hint.Text = if live or waiting then "Use E no instrumento para tocar." else "Guitarra   /   Baixo   /   Bateria"
		confirm = false
	end
	for i, name in { "TODAS", "RECENTES", "INSTRUMENTAL", "METAL / ROCK" } do
		local tab = UI.button(tabs, name, 0, 0, ({ 102, 134, 185, 172 })[i], 49, T.Steel, function()
			filter = i
			list.CanvasPosition = Vector2.zero
			refresh()
		end)
		tab.LayoutOrder = i
		buttons[i] = tab
	end
	for _, song in Catalog.Songs do
		local row = UI.button(list, "", 0, 0, 658, 78, T.Steel, function()
			selected = song
			refresh()
		end)
		row.Name = song.id
		local stripe = UI.frame(row, "Selected", 0, 0, 5, 78, T.Safety)
		UI.text(row, song.title, 15, 8, 235, 32, 19, T.Ivory, T.Display)
		UI.text(row, song.artist, 15, 40, 235, 26, 15, T.Muted)
		UI.text(row, metadata(song), 264, 11, 148, 26, 14, T.Ivory, T.Digits)
		for i = 1, 3 do icon(row, 543 + (i - 1) * 35, i) end
		rows[song.id] = {
			button = row, stripe = stripe,
			status = UI.text(row, "", 264, 40, 133, 25, 14, T.Lanes[1], T.Display),
			points = UI.text(row, "—", 418, 9, 110, 28, 17, T.Ivory, T.Digits),
			stars = UI.text(row, "", 418, 40, 110, 25, 15, T.Safety),
		}
	end
	local function open()
		if current and current.mode == "Garage" then
			motion.Show()
			refresh()
		end
	end
	cleanup:Add(search:GetPropertyChangedSignal("Text"):Connect(function()
		list.CanvasPosition = Vector2.zero
		refresh()
	end))
	cleanup:Add(Prompts.PromptTriggered:Connect(function(prompt, player)
		local arena = current and current.arena
		local model = arena and workspace:FindFirstChild(arena)
		if player == Players.LocalPlayer and model and prompt.Name == "SongList" and prompt:IsDescendantOf(model) then
			open()
		end
	end))
	local function record(board: Types.Board)
		local view = current
		if not view or not view.clock or view.clock.id ~= board.session or view.mode == "Soundcheck" then return end
		local score = board.scores[tostring(Players.LocalPlayer.UserId)]
		local prior = best[view.song]
		if score and score.attempts > 0 and (not prior or score.points > prior.points or (score.points == prior.points and score.accuracy ~= prior.accuracy)) then
			best[view.song] = score
			updateBest(rows[view.song], score)
		end
	end
	return table.freeze({
		Open = open, Close = close, Record = record,
		Update = function(view: Types.View)
			if view.board then record(view.board) end
			current = view
			if view.clock and session ~= view.clock.id and view.mode ~= "Soundcheck" then
				session = view.clock.id
				local index = table.find(recent, view.song)
				if index then table.remove(recent, index) end
				table.insert(recent, 1, view.song)
				if #recent > 10 then table.remove(recent) end
			end
			if view.mode ~= "Garage" then close() else refresh() end
		end,
		Destroy = function()
			motion.Destroy()
			cleanup:Destroy()
		end,
	})
end

return table.freeze(SongListHUD)
