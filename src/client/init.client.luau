--!strict

local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local AudioTypes = require(Shared.Types.AudioTypes)
local Types = require(Shared.Types.LobbyTypes)
local RhythmTypes = require(Shared.Types.RhythmTypes)
local Cleanup = require(Shared.Util.Cleanup)
local Catalog = require(Shared.SongCatalog)
local LobbyNet = require(Shared.Network.LobbyNet)
local AudioRouter = require(script.Audio.AudioRouter)
local AudioScheduler = require(script.Audio.AudioScheduler)
local ShowSFX = require(script.Audio.ShowSFXController)
local StemMixer = require(script.Audio.StemMixer)
local Rhythm = require(script.Rhythm.RhythmSessionController)
local DifficultyHUD = require(script.UI.Screens.DifficultyHUD)
local Feedback = require(script.UI.MusicianFeedbackHUD)
local Lighting = require(script.ShowLightingController)
local Camera = require(script.ShowCameraController)
local Menu = require(script.UI.Screens.ModeSelectHUD)
local Browser = require(script.UI.Screens.GarageBrowserHUD)
local SongList = require(script.UI.Screens.SongListHUD)
local Stage = require(script.UI.Screens.StageAndVoteHUD)
local UI = require(script.UI.Surface)
local T = require(script.UI.DesignTokens)

-- A distância limita a câmera padrão. Os planos Scriptable controlam o próprio CFrame.
local player = Players.LocalPlayer
local previousZoom = player.CameraMaxZoomDistance
player.CameraMaxZoomDistance = math.min(previousZoom, 18)

local net = LobbyNet.connect()
local cleanup = Cleanup.new()
local effects = ShowSFX.new()
local offsets: RhythmTypes.OffsetSettings = { audioOffsetMs = 0, visualOffsetMs = 0 }
local send: Types.Send = function(action, value, limit, private)
	net.Action:FireServer(action, value, limit, private)
end

local function routing(role: Types.Role): (AudioTypes.ListenerRole, AudioTypes.Instrument?)
	if role == "Engineer" or role == "Audience" then
		return if role == "Engineer" then "Engineer" else "Audience", nil
	end
	return "Musician", Types.Instrument(role)
end

local function perform(clock: Types.Clock, role: Types.Role, practice: boolean, arena: string, difficulty: Types.Difficulty)
	local song = Catalog.ById[clock.song]
	local listener, instrument = routing(role)
	local lights = Lighting.new(arena, clock)
	local mixer = StemMixer.new(song, instrument)
	local router = AudioRouter.new(mixer.Faders, arena, listener)
	mixer.SetRole(listener, instrument)
	local scheduler = AudioScheduler.new(mixer.Players, song, clock)
	local sequence = 0
	local function report(index: number, judgement: RhythmTypes.HitJudgement | "Release", time: number)
		sequence += 1
		local packet: Types.NoteHitReport = {
			difficulty = difficulty, session = clock.id, sequence = sequence, noteIndex = index,
			judgement = judgement, timestamp = clock.start + time + offsets.audioOffsetMs / 1000,
			audioOffsetMs = offsets.audioOffsetMs,
		}
		net.NoteHitReport:FireServer(packet)
	end
	local function localFeedback(stem: AudioTypes.Stem, missed: boolean)
		if missed then
			effects.Miss()
		end
		mixer.SetStemMissed(stem, missed)
	end
	local function startRhythm(active: AudioTypes.Instrument?)
		local function calibrate()
			net.Calibrate:FireServer(clock.id, offsets.audioOffsetMs, offsets.visualOffsetMs)
		end
		return if active then Rhythm.new(scheduler.GetTime, active, localFeedback, song, difficulty, offsets, report,
			if practice then calibrate else nil) else nil
	end
	local rhythm = startRhythm(instrument)
	-- A troca de posto mantém os players e o relógio da faixa.
	local function change(nextRole: Types.Role, nextLevel: Types.Difficulty)
		if role == nextRole and difficulty == nextLevel then
			return
		end
		if rhythm then
			rhythm.Destroy()
			rhythm = nil
		end
		router.Destroy()
		role, difficulty = nextRole, nextLevel
		listener, instrument = routing(role)
		router = AudioRouter.new(mixer.Faders, arena, listener)
		mixer.SetRole(listener, instrument)
		sequence = 0
		rhythm = startRhythm(instrument)
	end
	local function reconcile(board: Types.Board)
		if board.session ~= clock.id then
			return
		end
		local errors: { [AudioTypes.Stem]: boolean } = {}
		for id, score in board.scores do
			local session = rhythm
			if session ~= nil and id == tostring(Players.LocalPlayer.UserId) then
				session.Reconcile(score, board)
			elseif score.missed then
				local active = Types.Instrument(score.role)
				if active then
					errors[active] = true
				end
			end
		end
		for stem in mixer.Faders do
			if stem ~= instrument then
				mixer.SetStemMissed(stem, errors[stem] == true)
			end
		end
	end
	return {
		Id = clock.id, Change = change, Board = reconcile,
		Show = function(state: Types.Show)
			lights.Update(state)
			router.Apply(state)
		end,
		Meters = function() return router.Meters end,
		Destroy = function()
			if rhythm then
				rhythm.Destroy()
			end
			effects.Reset()
			lights.Destroy()
			scheduler.Destroy()
			router.Destroy()
			mixer.Destroy()
		end,
	}
end

local page: UI.Page? = nil
local performance: typeof(perform({} :: Types.Clock, "Audience", false, "", "Medium"))? = nil
local browsing = false
local pageName = ""
local current: Types.View? = nil

local notifications, notices = UI.new(true, true)
local feedback = Feedback.new(net.Judgement)
local camera: typeof(Camera.new(notifications, {} :: Types.Clock, "", "Guitar"))? = nil
local songs = SongList.new(notifications, send)
local function show(view: Types.View)
	if not current or not view.mode then
		offsets.audioOffsetMs = view.audioOffsetMs
		offsets.visualOffsetMs = view.videoOffsetMs
	end
	feedback.Update(view)
	local prior = current
	if camera and (not view.clock or not prior or not prior.clock or prior.clock.id ~= view.clock.id or prior.role ~= view.role) then
		camera.Destroy()
		camera = nil
	end
	songs.Update(view)
	current = view
	local clock = view.clock
	local playing = performance
	if playing and (not clock or playing.Id ~= clock.id) then
		playing.Destroy()
		performance = nil
	end
	if playing and clock and playing.Id == clock.id then
		playing.Change(view.role, view.difficulty)
	elseif clock and view.arena and not performance then
		performance = perform(clock, view.role, view.mode == "Soundcheck", view.arena, view.difficulty)
	end

	if performance and view.show then performance.Show(view.show) end
	if camera then camera.Update(view.seats) end
	local name = if view.mode then "Room" elseif browsing then "Browser" else "Menu"
	local previous = page
	local sameRoom = prior and prior.role == view.role and prior.phase == view.phase
		and prior.arena == view.arena and (not clock or (prior.clock and prior.clock.id == clock.id))
	if previous and name == pageName and previous.Update and (name ~= "Room" or sameRoom) then
		previous.Update(view)
		return
	end
	if previous then
		previous.Destroy()
	end
	pageName = name
	local function navigate()
		browsing = not browsing
		if current then
			show(current)
		end
	end
	if name == "Room" then
		page = Stage.new(send, view, songs.Open, if performance then performance.Meters() else {}, function(action, db)
			if clock then
				net.Show:FireServer(clock.id, action, db)
			end
		end)
	elseif browsing then
		page = Browser.new(send, navigate)
	else
		page = Menu.new(send, navigate)
	end
	if clock and view.arena and Types.Instrument(view.role) and view.mode ~= "Soundcheck" then
		local active = Camera.new(notifications, clock, view.arena, view.role)
		camera = active
		active.Update(view.seats)
	end
	local screen = page
	if screen and screen.Update then
		screen.Update(view)
	end
end

local gui = notifications:FindFirstAncestorOfClass("ScreenGui")
if gui then
	gui.Name = "WackenHeroNotices"
	gui.DisplayOrder = 10
end
local banner = UI.text(notifications, "", 200, 562, 680, 54, 18, T.Ivory)
banner.TextXAlignment = Enum.TextXAlignment.Center
banner.BackgroundColor3 = T.Rust
banner.BackgroundTransparency = 0
UI.finish(banner)
local noticeMotion = UI.layer({ banner })
banner.ZIndex = 4
local serial = 0
cleanup:Add(net.Notice.OnClientEvent:Connect(function(message: string)
	serial += 1
	local id = serial
	banner.Text = message
	noticeMotion.Show()
	task.delay(3, function()
		if serial == id then
			noticeMotion.Hide()
		end
	end)
end))
cleanup:Add(net.Difficulty.OnClientEvent:Connect(songs.Close))
local picker = DifficultyHUD.new(notifications, net.Difficulty)
cleanup:Add(net.State.OnClientEvent:Connect(function(view: Types.View)
	if not view.mode or view.role ~= "Audience" or (current and current.arena ~= view.arena) then
		picker.Close()
	end
	show(view)
end))
cleanup:Add(net.Show.OnClientEvent:Connect(function(session: string, state: Types.Show)
	local playing = performance
	if playing and playing.Id == session then
		playing.Show(state)
		local screen = page
		if screen and screen.Show then screen.Show(state) end
	end
end))
cleanup:Add(net.Board.OnClientEvent:Connect(function(board: Types.Board)
	local playing = performance
	if playing and playing.Id == board.session then
		playing.Board(board)
		songs.Record(board)
		local screen = page
		if screen and screen.Board then
			screen.Board(board)
		end
	end
end))
script.Destroying:Once(function()
	player.CameraMaxZoomDistance = previousZoom
	serial += 1
	cleanup:Destroy()
	effects.Destroy()
	picker.Destroy()
	if camera then camera.Destroy() end
	feedback.Destroy()
	songs.Destroy()
	noticeMotion.Destroy()
	notices:Destroy()
	if page then
		page.Destroy()
	end
	if performance then
		performance.Destroy()
	end
end)
net.Action:FireServer("Sync")
print("[WackenHero] context=client event=initialized")
