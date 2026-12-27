--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Cleanup = require(Shared.Util.Cleanup)
local AudioTypes = require(Shared.Types.AudioTypes)
local Types = require(Shared.Types.RhythmTypes)
local Chart = require(Shared.Songs.DemoChart)
local Engine = require(script.Parent.NoteTrackEngine)
local InputJudge = require(script.Parent.InputJudge)
local HighwayHUD = require(script.Parent.Parent.UI.HighwayHUD)

local RhythmSessionController = {}

function RhythmSessionController.new(
	getTime: () -> number?,
	instrument: AudioTypes.Stem,
	setMissed: (AudioTypes.Stem, boolean) -> ()
)
	local cleanup = Cleanup.new()
	local offsets: Types.OffsetSettings = { audioOffsetMs = 0, visualOffsetMs = 0 }
	local entries = Engine.new(Chart)
	local hud = HighwayHUD.new(entries, offsets)
	local active = true
	local running = false
	hud.SetVisible(false)

	local function clock(): number?
		return if active then getTime() else nil
	end

	-- Prévia local da sessão individual, sem recompensas ou gravação de recordes.
	local function feedback(hit: Types.HitJudgement, score: Types.ScoreSnapshot, delta: number?)
		setMissed(instrument, hit == "Miss")
		hud.Feedback(hit, score, delta)
	end
	local judge = InputJudge.new(entries, Chart.duration, clock, offsets, feedback, hud.Highlight)

	-- A e S também são comandos de movimento. Zere o deslocamento após os
	-- controles padrão sem consumir as entradas de teclado do instrumento.
	local movementBinding = "BloxHeroStageMovement"
	RunService:BindToRenderStep(movementBinding, Enum.RenderPriority.Input.Value + 1, function()
		local character = Players.LocalPlayer.Character
		if active and running and character then
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid:Move(Vector3.zero)
			end
		end
	end)

	cleanup:Add(RunService.PreRender:Connect(function()
		local now = clock()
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
		judge.Advance(now)
		hud.Render(now)
	end))

	return table.freeze({
		SetRole = function(role: AudioTypes.ListenerRole)
			active = role == "Musician"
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
