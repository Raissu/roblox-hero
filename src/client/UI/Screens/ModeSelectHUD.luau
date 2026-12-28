--!strict

local T = require(script.Parent.Parent.DesignTokens)
local UI = require(script.Parent.Parent.Surface)
local Shared = game:GetService("ReplicatedStorage").Shared
local Catalog = require(Shared.SongCatalog)
local Types = require(Shared.Types.LobbyTypes)
local ModeSelectHUD = {}

-- Serigrafia do palco: treliças, refletores e torres laterais.
local function festival(card: Frame)
	local art = UI.frame(card, "Festival", 0, 0, 520, 198, T.Rust)
	UI.finish(art)
	art.ClipsDescendants = true
	for i = 0, 9 do
		local beam = UI.frame(art, "Beam", 84 + i * 39, 10, 6, 202, T.Ivory)
		beam.Rotation = (4.5 - i) * 9
		beam.BackgroundTransparency = 0.66
	end
	for _, x in { 42, 438 } do
		UI.frame(art, "Tower", x, 52, 40, 146, T.Coal)
		for i = 1, 5 do
			UI.frame(art, "Cabinet", x + 4, 53 + i * 22, 32, 16, T.Steel)
		end
	end
	UI.frame(art, "Truss", 38, 40, 444, 21, T.Coal)
	for i = 0, 17 do
		UI.frame(art, "Lamp", 49 + 24 * i, 52, 14, 5, T.Safety)
	end
	UI.frame(art, "Banner", 174, 58, 172, 104, T.Coal)
	UI.text(art, "WH", 174, 59, 172, 95, 70, T.Ivory, T.Display).TextXAlignment = Enum.TextXAlignment.Center
	for i = 0, 51 do
		UI.frame(art, "Crowd", i * 10, 170 + math.sin(i * 7) * 6, 11, 42, T.Coal)
	end
end

local function garage(card: Frame)
	local art = UI.frame(card, "Garage", 0, 0, 520, 198, T.Safety)
	UI.finish(art)
	for i = 1, 12 do
		UI.frame(art, "Shutter", 0, 15 * i, 520, 2, T.Coal).BackgroundTransparency = 0.72
	end
	for _, x in { 60, 270 } do
		UI.frame(art, "Amp", x, 69, 190, 129, T.Coal)
		UI.frame(art, "Panel", x + 9, 79, 172, 24, T.Ivory)
		for i = 0, 6 do
			UI.frame(art, "Dial", x + 18 + i * 18, 86, 8, 10, T.Coal)
		end
		UI.frame(art, "Power", x + 155, 86, 16, 10, T.Rust)
		for i = 0, 8 do
			UI.frame(art, "Grille", x + 9, 113 + 9 * i, 172, 6, T.Rule)
		end
	end
	UI.frame(art, "Head", 290, 27, 150, 42, T.Coal)
	UI.text(art, "WACKEN HERO", 293, 28, 144, 38, 15, T.Ivory, T.Display).TextXAlignment = Enum.TextXAlignment.Center
end

function ModeSelectHUD.new(send: Types.Send, browse: () -> ()): UI.Page
	local canvas, _, close = UI.new(false)
	UI.text(canvas, "WACKEN", 0, 12, 241, 76, 56, T.Ivory, T.Display)
	UI.text(canvas, "HERO", 244, 12, 190, 76, 56, T.Rust, T.Display)
	UI.frame(canvas, "Separator", 0, 96, 1080, 1, T.Rule)
	UI.frame(canvas, "Signal", 0, 95, 52, 3, T.Safety)
	UI.button(canvas, "SOUNDCHECK", 881, 29, 199, 46, T.Steel, function() send("Soundcheck") end)
	local function card(x: number, name: string, title: string, accent: Color3, click: () -> ())
		local body = UI.frame(canvas, name, x, 118, 520, 460, T.Steel)
		UI.text(body, title, 24, 214, 401, 26, 16, if x == 0 then T.Lanes[2] else accent)
		UI.text(body, if x == 0 then "01" else "02", 471, 214, 36, 26, 16, T.Muted, T.Digits)
		UI.text(body, name, 21, 243, 485, 73, 58, T.Ivory, T.Display)
		local status = UI.text(body, "", 25, 319, 470, 30, 16, T.Ivory, T.Digits)
		local action = UI.button(body, if x == 0 then "ENTRAR NO EVENTO     →" else "EXPLORAR GARAGENS     →",
			24, 378, 472, 58, accent, click)
		local cover = UI.button(body, "", 0, 0, 520, 372, T.Steel, click, body)
		cover.BackgroundTransparency = 1
		cover.ZIndex = action.ZIndex + 1
		return body, status
	end
	local stage, eventText = card(0, "EVENTO", "PALCO PRINCIPAL", T.Rust, function() send("Event") end)
	local room, roomText = card(560, "GARAGEM", "SESSÕES & ENSAIO", T.Safety, browse)
	festival(stage)
	garage(room)
	return {
		Update = function(view: Types.View)
			local status = if view.phase == "Playing" then Catalog.ById[view.song].title
				elseif view.phase == "WaitingForBand" then "AGUARDANDO MÚSICOS"
				elseif view.phase == "Voting" then "VOTAÇÃO" elseif view.phase == "Results" then "RESULTADOS" else "ENTRADA LIVRE"
			eventText.Text = string.format("%s   /   %d na plateia", status, view.audience)
			roomText.Text = string.format("%d salas públicas   /   Convite privado", #view.public)
		end,
		Destroy = close,
	}
end

return table.freeze(ModeSelectHUD)
