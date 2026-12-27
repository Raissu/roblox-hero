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
	feedback: (Types.HitJudgement, number?) -> (),
	highlight: (number, boolean) -> (),
	report: (number, Types.HitJudgement | "Release", number) -> ()
)
	local cleanup = Cleanup.new()
	local down: { [number]: Enum.KeyCode } = {}
	local started = false

	local function consume(entry: Engine.Occurrence)
		entry.holding = false
		entry.time = math.huge
	end

	local function reset()
		started = false
		for lane in down do
			highlight(lane, false)
		end
		table.clear(down)
		for _, entry in entries do
			entry.holding = false
			entry.time = entry.note.time
		end
	end

	local function advance(clock: number): number
		-- Positivo compensa entradas tardias. O offset visual não afeta a pontuação.
		local now = clock - offsets.audioOffsetMs / 1000
		if not started then
			for _, entry in entries do
				local elapsed = now - entry.note.time - Config.GoodMs / 1000
				entry.time = if elapsed > 0 then math.huge else entry.note.time
			end
			started = true
		end
		for _, entry in entries do
			if entry.holding then
				if now >= entry.time + entry.note.duration then
					report(entry.index, "Release", now)
					consume(entry)
				end
			elseif now > entry.time + Config.GoodMs / 1000 then
				feedback("Miss", nil)
				entry.time = math.huge
			end
		end
		return now
	end

	local function press(lane: number, now: number)
		local closest: Engine.Occurrence? = nil
		local best = math.huge
		for _, entry in entries do
			if entry.note.lane == lane and not entry.holding then
				local delta = math.abs(entry.time - now)
				if delta < best then
					closest = entry
					best = delta
				end
			end
		end
		if not closest or now < closest.time - Config.GoodMs / 1000 then
			report(0, "Miss", now)
			feedback("Miss", nil)
			return
		end
		local perfect = now >= closest.time - Config.PerfectMs / 1000 and now <= closest.time + Config.PerfectMs / 1000
		report(closest.index, if perfect then "Perfect" else "Good", now)
		feedback(if perfect then "Perfect" else "Good", (now - closest.time) * 1000)
		if closest.note.duration > 0 then
			closest.holding = true
		else
			consume(closest)
		end
	end

	local function release(lane: number)
		down[lane] = nil
		highlight(lane, false)
		local clock = getTime()
		if not clock then
			return
		end
		local now = advance(clock)
		for _, entry in entries do
			if entry.holding and entry.note.lane == lane then
				report(entry.index, "Release", now)
				if now < entry.time + entry.note.duration - Config.ReleaseGraceMs / 1000 then
					feedback("Miss", nil)
				end
				consume(entry)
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
