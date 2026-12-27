--!strict

local Shared = game:GetService("ReplicatedStorage").Shared
local Types = require(Shared.Types.LobbyTypes)
local Rhythm = require(Shared.Types.RhythmTypes)
local Config = require(Shared.Config.RhythmConfig)
local Catalog = require(Shared.SongCatalog)
local ScoreService = {}

type Performer = {
	player: Player, difficulty: Types.Difficulty, notes: { Rhythm.NoteEvent }, score: Types.Score, sequence: number, lastTime: number, offset: number?,
	claimed: { [number]: boolean }, holds: { [number]: number }, cursor: number,
}

function ScoreService.new(clock: Types.Clock, members: { [Player]: Types.Role }, levels: { [Player]: Types.Difficulty }, practice: boolean,
	feedback: (Player, Rhythm.HitJudgement) -> ())
	local function award(actor: Performer, points: number, held: boolean?)
		local score = actor.score
		-- Uma sustentação já exibiu seu acerto ao começar.
		if not held or points == 0 then
			feedback(actor.player, if points == 0 then "Miss" elseif points == 100 then "Perfect" else "Good")
		end
		score.attempts += 1
		score.missed = points == 0
		if score.missed then
			score.combo = 0
			score.multiplier = 1
		else
			score.combo += 1
			score.hits += 1
			score.multiplier = math.min(1 + math.floor(score.combo / Config.ComboStep), Config.MaxMultiplier)
			score.points += points * score.multiplier
		end
		score.accuracy = math.round(100 * score.hits / score.attempts)
	end

	local function validNumber(value: unknown): boolean
		return type(value) == "number" and value > -math.huge and value < math.huge
	end
	local song = Catalog.ById[clock.song]
	local performers: { [Player]: Performer } = {}
	local board: Types.Board = {
		session = clock.id, total = 0, mvp = "—", scores = {}, crew = {},
		show = { palette = "WACKEN_AMBER", motion = "STATIC_FOCUS",
			gains = { Guitar = 0, Bass = 0, Drums = 0, Backing = 0 }, reverb = false, punch = false, points = 0, readyAt = {} },
	}
	local claims: { [string]: { [number]: boolean } } = {}
	local function join(player: Player, role: Types.Role, difficulty: Types.Difficulty)
		local instrument = Types.Instrument(role)
		if not instrument then
			return
		end
		local notes = Catalog.ChartFor(song, instrument, difficulty).notes
		local key = tostring(player.UserId)
		local score: Types.Score = board.scores[key] or {
			role = role, name = player.DisplayName, points = 0, combo = 0, multiplier = 1,
			hits = 0, attempts = 0, accuracy = 0, missed = false,
		}
		score.role = role
		board.scores[key] = score
		local now = workspace:GetServerTimeNow()
		local cursor = 1
		-- Só entram na rodada as notas ainda abertas ao assumir o instrumento.
		while cursor <= #notes and notes[cursor].time + Config.GoodMs / 1000 < now - clock.start do
			cursor += 1
		end
		local chartKey = role .. "/" .. difficulty
		local claimed = claims[chartKey] or {}
		claims[chartKey] = claimed
		performers[player] = {
			player = player, difficulty = difficulty, notes = notes, score = score, sequence = 0,
			lastTime = now, claimed = claimed, holds = {}, cursor = cursor,
		}
	end
	for player, role in members do
		join(player, role, levels[player] or "Expert")
	end

	-- Eventos confiáveis chegam em ordem. Feche as janelas anteriores antes
	-- de creditar uma entrada nova, mesmo entre dois ticks do placar.
	local function expire(actor: Performer, elapsed: number)
		local notes = actor.notes
		while actor.cursor <= #notes do
			local index = actor.cursor
			if elapsed <= notes[index].time + Config.GoodMs / 1000 + 0.000001 then
				break
			end
			if not actor.claimed[index] then
				actor.claimed[index] = true
				award(actor, 0)
			end
			actor.cursor += 1
		end
	end

	local function report(player: Player, packet: Types.NoteHitReport): boolean
		local actor = performers[player]
		if not actor or type(packet) ~= "table" or packet.session ~= clock.id
			or packet.difficulty ~= actor.difficulty then
			return false
		end
		local index = packet.noteIndex
		local stamp = packet.timestamp
		local sequence = packet.sequence
		if not validNumber(index) or index % 1 ~= 0 or not validNumber(stamp)
			or not validNumber(sequence) or sequence % 1 ~= 0 or sequence <= actor.sequence
			or sequence > actor.sequence + 100 or stamp < actor.lastTime then
			return false
		end
		local offset = if packet.audioOffsetMs == nil then 0 else packet.audioOffsetMs
		if not validNumber(offset) or math.abs(offset) > Config.MaxOffsetMs or offset % Config.OffsetStepMs ~= 0
			or (not practice and actor.offset ~= nil and actor.offset ~= offset) then
			return false
		end
		local now = workspace:GetServerTimeNow()
		local elapsed = stamp - clock.start - offset / 1000
		local latency = math.clamp(player:GetNetworkPing() + 0.12, 0.15, 0.45)
		if now < clock.start or elapsed < 0 or elapsed > clock.duration
			or stamp > now + 0.04 or now - stamp > latency then
			return false
		end
		local note = actor.notes[index]
		if index == 0 and packet.judgement == "Miss" then
			expire(actor, elapsed)
			award(actor, 0)
		elseif not note then
			return false
		elseif packet.judgement == "Release" then
			local points = actor.holds[index]
			if not points or elapsed > note.time + note.duration + 0.1 then
				return false
			end
			expire(actor, elapsed)
			actor.holds[index] = nil
			local sustained = elapsed >= note.time + note.duration - Config.ReleaseGraceMs / 1000
			award(actor, if sustained then points else 0, true)
		else
			if index < actor.cursor or actor.claimed[index] or (packet.judgement ~= "Perfect" and packet.judgement ~= "Good") then
				return false
			end
			local delta = math.abs(elapsed - note.time) * 1000
			if delta > Config.GoodMs + 0.001 then
				return false
			end
			expire(actor, elapsed)
			actor.claimed[index] = true
			local points = if delta <= Config.PerfectMs + 0.001 then 100 else 50
			if note.duration > 0 then
				feedback(player, if points == 100 then "Perfect" else "Good")
				actor.holds[index] = points
				actor.score.missed = false
			else
				award(actor, points)
			end
		end
		actor.offset = offset
		actor.sequence = sequence
		actor.lastTime = stamp
		return true
	end

	local function snapshot(final: boolean): Types.Board
		local elapsed = workspace:GetServerTimeNow() - clock.start
		for _, actor in performers do
			local adjusted = elapsed - (actor.offset or Config.MaxOffsetMs) / 1000
			expire(actor, if final then math.huge else adjusted - 0.45)
			for index in actor.holds do
				local note = actor.notes[index]
				if final or adjusted > note.time + note.duration + 0.55 then
					actor.holds[index] = nil
					award(actor, 0)
				end
			end
		end
		table.clear(board.crew)
		for player, role in members do
			if role == "Engineer" or role == "Vocals" then
				board.crew[role] = player.DisplayName
			end
		end
		local best = 0
		board.total = 0
		for _, score in board.scores do
			board.total += score.points
			if score.points > best then
				board.mvp = score.name
				best = score.points
			end
		end
		return board
	end

	return table.freeze({
		Report = report,
		Join = join,
		Retire = function(player: Player)
			local actor = performers[player]
			if actor then
				for _ in actor.holds do
					award(actor, 0)
				end
				actor.score.missed = false
				-- Os pontos continuam no total e no MVP, mas a linha fica livre.
				actor.score.role = "Audience"
				actor.score.combo = 0
				actor.score.multiplier = 1
				performers[player] = nil
			end
		end,
		Snapshot = snapshot,
		Destroy = function()
			table.clear(performers)
			table.clear(claims)
		end,
	})
end

return table.freeze(ScoreService)
