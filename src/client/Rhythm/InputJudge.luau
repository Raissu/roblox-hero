--!strict

local Input = game:GetService("UserInputService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Types = require(Shared.Types.RhythmTypes)
local Config = require(Shared.Config.RhythmConfig)
local Cleanup = require(Shared.Util.Cleanup)
local Engine = require(script.Parent.NoteTrackEngine)

local lanes = table.freeze({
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
	local window = Config.GoodMs / 1000
	local holds: { [number]: Engine.Occurrence } = {}

	local function reset()
		first = 1
		started = false
		table.clear(holds)
		for lane in down do
			highlight(lane, false)
		end
		table.clear(down)
		for _, entry in entries do
			retire(entry.index)
			entry.status = "Pending"
		end
	end

	local function endHold(entry: Engine.Occurrence, now: number)
		local note = entry.note
		local early = now < note.time + note.duration - Config.ReleaseGraceMs / 1000
		holds[note.lane] = nil
		Engine.finish(entry, if early then "Missed" else "Hit", retire)
		report(entry.index, "Release", now)
		if early then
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
				Engine.finish(entry, "Missed", retire)
				if started then
					feedback("Miss", nil, entry.note.lane)
				end
			end
			first += 1
		end
		started = true
		return now
	end

	local function press(lane: number, now: number)
		local closest: Engine.Occurrence? = nil
		local best = math.huge
		for i = first, #entries do
			local entry = entries[i]
			if entry.note.time > now + window then
				break
			end
			if entry.status == "Pending" and entry.note.lane == lane then
				local delta = math.abs(entry.note.time - now)
				if delta < best then
					closest = entry
					best = delta
				end
			end
		end
		if not closest then
			report(0, "Miss", now)
			feedback("Miss", nil, lane)
			return
		end
		local note = closest.note
		local hit: Types.HitJudgement = if best * 1000 <= Config.PerfectMs + 0.001 then "Perfect" else "Good"
		if note.duration > 0 then
			closest.status = "Holding"
			holds[lane] = closest
		else
			Engine.finish(closest, "Hit", retire)
		end
		report(closest.index, hit, now)
		feedback(hit, (now - note.time) * 1000, lane)
	end

	local function release(lane: number)
		down[lane] = nil
		highlight(lane, false)
		local clock = getTime()
		if clock then
			local now = advance(clock)
			local entry = holds[lane]
			if entry then
				endHold(entry, now)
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
	cleanup:Add(Input.InputEnded:Connect(function(input)
		local lane = lanes[input.KeyCode]
		if lane and down[lane] == input.KeyCode then
			release(lane)
		end
	end))
	cleanup:Add(Input.WindowFocusReleased:Connect(function()
		for lane in down do
			release(lane)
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
