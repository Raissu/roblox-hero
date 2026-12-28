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
	feedback: (Types.HitJudgement, number?, number) -> (),
	highlight: (number, boolean) -> (),
	report: (number, Types.HitJudgement | "Release", number) -> ()
)
	local cleanup = Cleanup.new()
	local down: { [number]: Enum.KeyCode } = {}
	local started = false
	local first = 1
	local lastHit = 0
	local window = Config.GoodMs / 1000
	local anchors: { [number]: number } = {}
	local holds: { [number]: Engine.Occurrence } = {}

	local function reset()
		first = 1
		lastHit = 0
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
			lastHit = 0
			feedback("Miss", nil, note.lane)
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
				lastHit = 0
				if started then
					Engine.finish(entry, "Missed", retire, entry.note.time + window + offsets.audioOffsetMs / 1000)
					feedback("Miss", nil, entry.note.lane)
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
		lastHit = closest.index
		anchors[lane] = closest.index
		local hit: Types.HitJudgement = if best * 1000 <= Config.PerfectMs + 0.001 then "Perfect" else "Good"
		if note.duration > 0 then
			closest.status = "Holding"
			holds[closest.index] = closest
		else
			Engine.finish(closest, "Hit", retire)
		end
		report(closest.index, hit, now)
		feedback(hit, (now - note.time) * 1000, lane)
	end

	local function highest(): number
		for lane = 5, 1, -1 do
			if down[lane] then return lane end
		end
		return 0
	end

	-- Apenas a próxima nota ligada pode ser resolvida por um pull-off.
	local function pullTarget(from: number, to: number): Engine.Occurrence?
		local previous = entries[lastHit]
		local target = entries[lastHit + 1]
		if previous and previous.note.lane == from and from > to and target
			and target.linked and target.status == "Pending" and target.note.lane == to then
			return target
		end
		return nil
	end

	local function preparingAnchor(lane: number, now: number): boolean
		if pullTarget(highest(), lane) then return true end
		-- A âncora pode chegar antes da primeira palhetada da sequência.
		for i = first, #entries do
			local entry = entries[i]
			if entry.note.time > now + window then break end
			if entry.status == "Pending" then
				local target = entries[i + 1]
				return entry.note.lane > lane and target ~= nil and target.linked
					and target.note.lane == lane
			end
		end
		return false
	end

	local function press(lane: number, now: number)
		local closest: Engine.Occurrence? = nil
		local best = math.huge
		for i = first, #entries do
			local entry = entries[i]
			if entry.note.time > now + window then break end
			if entry.status == "Pending" and entry.note.lane == lane then
				local delta = math.abs(entry.note.time - now)
				if delta < best then
					closest = entry
					best = delta
				end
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
		elseif not preparingAnchor(lane, now) then
			lastHit = 0
			report(0, "Miss", now)
			feedback("Miss", nil, lane)
		end
	end

	local function release(lane: number, allowPull: boolean)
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
			local target = if allowPull then pullTarget(lane, targetLane) else nil
			if target and not blocked and math.abs(target.note.time - now) <= window then
				hit(target, now)
			end
		end
	end

	cleanup:Add(Input.InputBegan:Connect(function(input, processed)
		local lane = lanes[input.KeyCode]
		if processed or not lane or down[lane] or Input:GetFocusedTextBox() then
			return
		end
		local clock = getTime()
		if not clock or clock < 0 then
			return
		end
		down[lane] = input.KeyCode
		highlight(lane, true)
		press(lane, advance(clock))
	end))
	cleanup:Add(Input.InputEnded:Connect(function(input, processed)
		local lane = lanes[input.KeyCode]
		if lane and down[lane] == input.KeyCode then
			release(lane, not processed and not Input:GetFocusedTextBox())
		end
	end))
	cleanup:Add(Input.WindowFocusReleased:Connect(function()
		lastHit = 0
		for lane in down do
			release(lane, false)
		end
	end))

	return table.freeze({
		Advance = advance,
		Reset = reset,
		Destroy = function()
			cleanup:Destroy()
		end,
	})
end

return table.freeze(InputJudge)
