--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)
local AudioTypes = require(Shared.Types.AudioTypes)
local Types = require(Shared.Types.RhythmTypes)
local Lobby = require(Shared.Types.LobbyTypes)
local Catalog = require(Shared.SongCatalog)
local Engine = require(script.Parent.NoteTrackEngine)
local InputJudge = require(script.Parent.InputJudge)
local HighwayHUD = require(script.Parent.Parent.UI.HighwayHUD)

local RhythmSessionController = {}

function RhythmSessionController.new(
	getTime: () -> number?,
	instrument: AudioTypes.Instrument,
	setMissed: (AudioTypes.Stem, boolean) -> (),
	song: Catalog.Song,
	difficulty: Types.Difficulty,
	offsets: Types.OffsetSettings,
	report: (number, Types.HitJudgement | "Release", number) -> (),
	practice: boolean
)
	local cleanup = Cleanup.new()
	local chart = Catalog.ChartFor(song, instrument, difficulty)
	local entries = Engine.new(chart, instrument ~= "Drums", song.hopoDefined)
	local hud = HighwayHUD.new(entries, offsets, instrument, chart.trackId, difficulty, practice)
	local running = false
	hud.SetVisible(false)

	local function feedback(hit: Types.HitJudgement, delta: number?, lane: number)
		setMissed(instrument, hit == "Miss")
		hud.Feedback(hit, delta, lane)
	end
	local judge = InputJudge.new(entries, getTime, offsets, hud.Retire, feedback, hud.Highlight, report)

	-- A e S também são comandos de movimento. Zere o deslocamento após os
	-- controles padrão sem consumir as entradas de teclado do instrumento.
	local movementBinding = "BloxHeroStageMovement"
	RunService:BindToRenderStep(movementBinding, Enum.RenderPriority.Input.Value + 1, function()
		local character = Players.LocalPlayer.Character
		if running and character then
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid:Move(Vector3.zero)
			end
		end
	end)

	cleanup:Add(RunService.PreRender:Connect(function()
		local now = getTime()
		if not now then
			if running then
				judge.Reset()
				setMissed(instrument, false)
				hud.SetVisible(false)
				running = false
			end
			return
		end
		if not running then
			hud.Reset()
			hud.SetVisible(true)
			running = true
		end
		debug.profilebegin("BloxHero.Highway")
		judge.Advance(now)
		hud.Render(now)
		debug.profileend()
	end))

	return table.freeze({
		Reconcile = function(score: Lobby.Score, board: Lobby.Board)
			hud.Reconcile(score, board)
		end,
		Destroy = function()
			RunService:UnbindFromRenderStep(movementBinding)
			cleanup:Destroy()
			judge.Destroy()
			hud.Destroy()
		end,
	})
end

return table.freeze(RhythmSessionController)
