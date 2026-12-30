--!strict

local Input = game:GetService("UserInputService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Types = require(Shared.Types.RhythmTypes)
local Config = require(Shared.Config.RhythmConfig)
local Cleanup = require(Shared.Util.Cleanup)
local Engine = require(script.Parent.NoteTrackEngine)

local lanes = table.freeze({
	[Enum.KeyCode.ButtonL1] = 1, [Enum.KeyCode.ButtonL2] = 2, [Enum.KeyCode.ButtonX] = 3,
	[Enum.KeyCode.ButtonR2] = 4, [Enum.KeyCode.ButtonR1] = 5,
	[Enum.KeyCode.A] = 1, [Enum.KeyCode.One] = 1,
	[Enum.KeyCode.S] = 2, [Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.J] = 3, [Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.K] = 4, [Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.L] = 5, [Enum.KeyCode.Five] = 5,
})

local InputJudge = {}

function InputJudge.new(
	entries: { Engine.Occurrence },
	getTime: () -> number?,
	offsets: Types.OffsetSettings,
	retire: (number) -> (),
	feedback: (Types.HitJudgement, number) -> (),
	highlight: (number, boolean) -> (),
	report: (number, Types.HitJudgement | "Release", number) -> ()
)
	local cleanup = Cleanup.new()
	local down: { [number]: Enum.KeyCode } = {}
	local started = false
	local first = 1
	local canPull = false
	local window = Config.GoodMs / 1000
	local anchors: { [number]: number } = {}
	local holds: { [number]: Engine.Occurrence } = {}

	local function reset()
		first = 1
		canPull = false
		started = false
		table.clear(holds)
		table.clear(anchors)
		for lane in down do
			highlight(lane, false)
		end
		table.clear(down)
		for _, entry in entries do
			retire(entry.index)
			entry.status = "Pending"
			entry.missedAt = nil
		end
	end

	local function endHold(entry: Engine.Occurrence, now: number)
		local note = entry.note
		local early = now < note.time + note.duration - Config.ReleaseGraceMs / 1000
		holds[entry.index] = nil
		Engine.finish(entry, if early then "Missed" else "Hit", retire)
		report(entry.index, "Release", now)
		if early then
			canPull = false
			feedback("Miss", note.lane)
		end
	end

	local function advance(clock: number): number
		local now = clock - offsets.audioOffsetMs / 1000
		for _, entry in holds do
			if now >= entry.note.time + entry.note.duration then
				endHold(entry, now)
			end
		end
		-- O chart é ordenado. Na entrada tardia, descarte o passado sem penalizar.
		while first <= #entries do
			local entry = entries[first]
			if now <= entry.note.time + window then
				break
			end
			if entry.status == "Pending" then
				canPull = false
				if started then
					Engine.finish(entry, "Missed", retire, entry.note.time + window + offsets.audioOffsetMs / 1000)
					feedback("Miss", entry.note.lane)
				else
					entry.status = "Skipped"
				end
			end
			first += 1
		end
		started = true
		return now
	end

	local function hit(closest: Engine.Occurrence, now: number)
		local note = closest.note
		local lane = note.lane
		local best = math.abs(note.time - now)
		canPull = closest.fretted and not closest.chord
		anchors[lane] = closest.index
		local hit: Types.HitJudgement = if best * 1000 <= Config.PerfectMs + 0.001 then "Perfect" else "Good"
		if note.duration > 0 then
			closest.status = "Holding"
			holds[closest.index] = closest
		else
			Engine.finish(closest, "Hit", retire)
		end
		report(closest.index, hit, now)
		feedback(hit, lane)
	end

	local function highest(): number
		for lane = 5, 1, -1 do
			if down[lane] then return lane end
		end
		return 0
	end

	-- A âncora pertence à mão, não a um índice do chart. Não pule notas pendentes.
	local function nextPending(): Engine.Occurrence?
		for i = first, #entries do
			if entries[i].status == "Pending" then return entries[i] end
		end
		return nil
	end

	local function pull(lane: number, now: number)
		if not canPull or lane == 0 then return end
		local target = nextPending()
		if not target or not target.linked or target.note.lane ~= lane
			or math.abs(target.note.time - now) > window then return end
		local previous = entries[target.index - 1]
		if previous.status == "Hit" or previous.status == "Holding" then
			hit(target, now)
		end
	end

	local function press(lane: number, now: number)
		local top = highest()
		local pending = nextPending()
		local closest: Engine.Occurrence? = nil
		local best = math.huge
		for i = first, #entries do
			local entry = entries[i]
			if entry.note.time > now + window then break end
			if entry.status == "Pending" and entry.note.lane == lane
				and (not entry.fretted or entry.chord or lane == top) then
				local delta = math.abs(entry.note.time - now)
				if delta < best then
					closest = entry
					best = delta
				end
			end
		end
		-- Uma âncora preparada sob uma casa mais alta não ataca uma nota futura.
		if pending and pending.fretted and (not closest or not closest.chord) then
			if lane < top then return end
			if pending.note.lane > lane and (not closest or pending.note.time >= now) then
				return
			end
		end
		if closest then
			hit(closest, now)
			local start = closest.slideStart
			if start then
				for i = start, #entries do
					local sibling = entries[i]
					if sibling.note.time ~= closest.note.time then break end
					local from = sibling.carryFrom
					if from and sibling.status == "Pending" and anchors[sibling.note.lane] == from then
						hit(sibling, now)
					end
				end
			end
		else
			canPull = false
			report(0, "Miss", now)
			feedback("Miss", lane)
		end
	end

	local function release(lane: number, allowPull: boolean)
		local wasHighest = highest() == lane
		down[lane] = nil
		anchors[lane] = nil
		highlight(lane, false)
		local clock = getTime()
		if clock then
			local now = advance(clock)
			local targetLane = highest()
			local blocked = false
			for _, entry in holds do
				if entry.note.lane == lane then
					endHold(entry, now)
				elseif entry.note.lane == targetLane then
					blocked = true
				end
			end
			if allowPull and wasHighest and not blocked then
				pull(targetLane, now)
			end
		end
	end

	local function keyDown(key: Enum.KeyCode, processed: boolean)
		local lane = lanes[key]
		if processed or not lane or down[lane] or Input:GetFocusedTextBox() then
			return
		end
		local clock = getTime()
		if not clock or clock < 0 then
			return
		end
		down[lane] = key
		highlight(lane, true)
		press(lane, advance(clock))
	end

	local function keyUp(key: Enum.KeyCode, processed: boolean)
		local lane = lanes[key]
		if lane and down[lane] == key then
			release(lane, not processed and not Input:GetFocusedTextBox())
		end
	end

	cleanup:Add(Input.InputBegan:Connect(function(input, processed)
		keyDown(input.KeyCode, processed)
	end))
	cleanup:Add(Input.InputEnded:Connect(function(input, processed)
		keyUp(input.KeyCode, processed)
	end))
	cleanup:Add(Input.WindowFocusReleased:Connect(function()
		canPull = false
		for lane in down do
			release(lane, false)
		end
	end))

	return table.freeze({
		KeyDown = keyDown,
		KeyUp = keyUp,
		Advance = advance,
		Reset = reset,
		Destroy = function()
			cleanup:Destroy()
		end,
	})
end

return table.freeze(InputJudge)
