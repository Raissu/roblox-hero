--!strict

local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local AudioTypes = require(Shared.Types.AudioTypes)
local Types = require(Shared.Types.LobbyTypes)
local RhythmTypes = require(Shared.Types.RhythmTypes)
local Cleanup = require(Shared.Util.Cleanup)
local DemoTrack = require(Shared.Config.DemoTrack)
local Catalog = require(Shared.Songs.Catalog)
local LobbyNet = require(Shared.Network.LobbyNet)
local AudioRouter = require(script.Audio.AudioRouter)
local AudioScheduler = require(script.Audio.AudioScheduler)
local StemMixer = require(script.Audio.StemMixer)
local Rhythm = require(script.Rhythm.RhythmSessionController)
local Menu = require(script.UI.Screens.ModeSelectHUD)
local Browser = require(script.UI.Screens.GarageBrowserHUD)
local Stage = require(script.UI.Screens.StageAndVoteHUD)
local UI = require(script.UI.Surface)
local T = require(script.UI.DesignTokens)

local net = LobbyNet.connect()
local cleanup = Cleanup.new()
local offsets: RhythmTypes.OffsetSettings = { audioOffsetMs = 0, visualOffsetMs = 0 }
local send: Types.Send = function(action, value, limit, private)
	net.Action:FireServer(action, value, limit, private)
end

local function perform(clock: Types.Clock, role: Types.Role, practice: boolean)
	local song = Catalog.ById[clock.song]
	local musician = role ~= "Engineer" and role ~= "Audience"
	local instrument: AudioTypes.Stem = if musician then role :: AudioTypes.Stem else "Backing"
	local listener: AudioTypes.ListenerRole = if musician then "Musician" elseif role == "Engineer" then "Engineer" else "Audience"
	local mixer = StemMixer.new(DemoTrack, instrument)
	local router = AudioRouter.new(mixer.Faders)
	router.SetRole(listener)
	mixer.SetRole(listener)
	local scheduler = AudioScheduler.new(mixer.Players, DemoTrack, clock)
	local sequence = 0
	local function report(index: number, judgement: RhythmTypes.HitJudgement | "Release", time: number)
		sequence += 1
		local packet: Types.NoteHitReport = {
			session = clock.id, sequence = sequence, noteIndex = index,
			judgement = judgement, timestamp = clock.start + time + offsets.audioOffsetMs / 1000,
			audioOffsetMs = offsets.audioOffsetMs,
		}
		net.NoteHitReport:FireServer(packet)
	end
	local rhythm = if musician then Rhythm.new(scheduler.GetTime, instrument, mixer.SetStemMissed, song.chart, offsets, report, practice) else nil
	local function reconcile(board: Types.Board)
		if board.session ~= clock.id then
			return
		end
		for id, score in board.scores do
			local session = rhythm
			if session ~= nil and id == tostring(Players.LocalPlayer.UserId) then
				session.Reconcile(score, board)
			else
				mixer.SetStemMissed(score.role :: AudioTypes.Stem, score.missed)
			end
		end
	end
	return {
		Id = clock.id, Role = role, Board = reconcile,
		Destroy = function()
			if rhythm then
				rhythm.Destroy()
			end
			scheduler.Destroy()
			router.Destroy()
			mixer.Destroy()
		end,
	}
end

local page: UI.Page? = nil
local performance: typeof(perform({} :: Types.Clock, "Audience", false))? = nil
local browsing = false
local pageName = ""
local current: Types.View? = nil

local function show(view: Types.View)
	current = view
	local clock = view.clock
	local playing = performance
	if playing and (not clock or playing.Id ~= clock.id or playing.Role ~= view.role) then
		playing.Destroy()
		performance = nil
	end
	if clock and not performance then
		performance = perform(clock, view.role, view.mode == "Soundcheck")
	end

	local name = if view.mode then "Room" elseif browsing then "Browser" else "Menu"
	local previous = page
	if previous and name == pageName and previous.Update then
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
		page = Stage.new(send, view)
	elseif browsing then
		page = Browser.new(send, navigate)
	else
		page = Menu.new(send, navigate)
	end
	local screen = page
	if screen and screen.Update then
		screen.Update(view)
	end
end

local notifications, notices = UI.new(true)
local gui = notifications:FindFirstAncestorOfClass("ScreenGui")
if gui then
	gui.Name = "BloxHeroNotices"
	gui.DisplayOrder = 10
end
local banner = UI.text(notifications, "", 200, 562, 680, 54, 18, T.Ivory)
banner.TextXAlignment = Enum.TextXAlignment.Center
banner.BackgroundColor3 = T.Rust
banner.BackgroundTransparency = 0
banner.Visible = false
local serial = 0
cleanup:Add(net.Notice.OnClientEvent:Connect(function(message: string)
	serial += 1
	local id = serial
	banner.Text = message
	banner.Visible = true
	task.delay(3, function()
		if serial == id then
			banner.Visible = false
		end
	end)
end))
cleanup:Add(net.State.OnClientEvent:Connect(show))
cleanup:Add(net.Board.OnClientEvent:Connect(function(board: Types.Board)
	local playing = performance
	if playing and playing.Id == board.session then
		playing.Board(board)
		local screen = page
		if screen and screen.Board then
			screen.Board(board)
		end
	end
end))
script.Destroying:Once(function()
	serial += 1
	cleanup:Destroy()
	notices:Destroy()
	if page then
		page.Destroy()
	end
	if performance then
		performance.Destroy()
	end
end)
net.Action:FireServer("Sync")
print("[BloxHero] context=client event=initialized")
