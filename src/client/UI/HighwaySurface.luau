--!strict

local Shared = game:GetService("ReplicatedStorage").Shared
local Types = require(Shared.Types.RhythmTypes)
local Config = require(Shared.Config.RhythmConfig)
local Engine = require(script.Parent.Parent.Rhythm.NoteTrackEngine)
local T = require(script.Parent.DesignTokens)
local UI = require(script.Parent.Surface)

local HighwaySurface = {}
local frame = UI.frame
local center, pitch = 320, 108
local line, horizon = Engine.Line, Engine.Horizon
local parked = UDim2.fromOffset(-2048, -2048)
local middle = Vector2.new(0.5, 0.5)

local function segment(bar: Frame, x1: number, y1: number, x2: number, y2: number, thickness: number)
	local dx, dy = x2 - x1, y2 - y1
	bar.AnchorPoint = middle
	bar.Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2)
	bar.Size = UDim2.fromOffset(thickness, math.sqrt(dx * dx + dy * dy))
	bar.Rotation = -math.deg(math.atan2(dx, dy))
end

local function disc(parent: Frame, name: string, color: Color3, w: number, h: number, y: number): Frame
	local item = frame(parent, name, 0, 0, 0, 0, color)
	item.AnchorPoint = middle
	item.Position = UDim2.fromScale(0.5, y)
	item.Size = UDim2.fromScale(w, h)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = item
	return item
end

local function road(canvas: Frame): Frame
	local track = frame(canvas, "Highway", 180, 72, 640, 562, T.Coal)
	track.BackgroundTransparency = 1
	track.ClipsDescendants = true
	local _, far = Engine.project(horizon)
	local half = pitch * 2.5
	-- As bordas são retas no plano projetado. A máscara estática deixa
	-- a câmera visível dos dois lados, sem desenhar o piso a cada quadro.
	for y = 0, line + 36 - 1, 4 do
		local w = half * (far + (1 - far) * (y + 2) / line)
		local strip = frame(track, "Deck", center - w, y, 2 * w, 4, T.Coal)
		strip.BackgroundTransparency = 0.29
	end
	for i = 0, 5 do
		local offset = (i - 2.5) * pitch
		local edge = i == 0 or i == 5
		local rail = frame(track, "Rail", 0, 0, 0, 0, if edge then T.Ivory else T.Muted)
		local finish = offset * (1 + 36 * (1 - far) / line)
		segment(rail, center + offset * far, 0, center + finish, line + 36, if edge then 4 else 2)
		rail.BackgroundTransparency = if edge then 0.12 else 0.56
		if edge then
			local gap = if i == 0 then -7 else 7
			local stripe = frame(track, "Trim", 0, 0, 0, 0, T.Rust)
			segment(stripe, center + offset * far + gap, 0, center + finish + gap, line + 36, 5)
		end
	end
	frame(track, "Strike", center - half, line - 2, half * 2, 4, T.Safety)
	return track
end

type Pad = { body: Frame, cap: Frame, ring: Frame, key: TextLabel, held: boolean, animating: boolean, pressed: number, impact: number }

local function receptors(track: Frame): { Pad }
	local pads: { Pad } = {}
	for lane, key in { "A", "S", "J", "K", "L" } do
		local x = center + (lane - 3) * pitch
		local body = frame(track, "Key" .. key, x, line, 70, 66, T.Coal)
		body.AnchorPoint = middle
		body.BackgroundTransparency = 1
		local ring = disc(body, "Impact", T.Ivory, 1, 1, 0.5)
		ring.Visible = false
		disc(body, "Housing", T.Coal, 1.10, 1.11, 0.54)
		disc(body, "Rim", T.Lanes[lane], 1, 1, 0.5)
		disc(body, "Gasket", T.Coal, 0.86, 0.86, 0.5)
		disc(body, "Bezel", T.Rule, 0.76, 0.76, 0.5)
		local cap = disc(body, "Pad", T.Steel, 0.68, 0.68, 0.51)
		local text = UI.text(body, key, 0, 0, 0, 0, 24, T.Ivory, T.Display)
		text.Size = UDim2.fromScale(1, 1)
		text.TextXAlignment = Enum.TextXAlignment.Center
		local badge = frame(track, "Binding", x - 17, line + 39, 34, 24, T.Coal)
		local number = UI.text(badge, tostring(lane), 0, 0, 34, 24, 15, T.Lanes[lane], T.Digits)
		number.TextXAlignment = Enum.TextXAlignment.Center
		pads[lane] = { body = body, cap = cap, ring = ring, key = text, held = false, animating = false, pressed = 0, impact = 0 }
	end
	return pads
end

local function updatePads(pads: { Pad })
	local now = os.clock()
	for lane, pad in pads do
		if not pad.animating then
			continue
		end
		local pulse = math.max(0, (pad.pressed - now) / 0.11)
		local glow = (pad.impact - now) / 0.16
		local lit = pad.held or pulse > 0 or glow > 0
		pad.body.Size = UDim2.fromOffset(70 + 8 * pulse, 66 + 7 * pulse)
		pad.cap.BackgroundColor3 = if lit then T.Lanes[lane] else T.Steel
		pad.key.TextColor3 = if lit then T.Coal else T.Ivory
		if glow > 0 then
			pad.ring.Size = UDim2.fromScale(1.65 - 0.43 * glow, 1.65 - 0.43 * glow)
			pad.ring.BackgroundTransparency = 1 - glow
		end
		pad.ring.Visible = glow > 0
		pad.animating = pulse > 0 or glow > 0
	end
end

local deadSeconds = 0.12
type Slot = {
	head: Frame, face: Frame, inlay: Frame, tail: Frame, core: Frame, halo: Frame,
	owner: number, status: string,
}

local function park(item: Frame)
	item.Visible = false
	item.Position = parked
end

local function recycle(slot: Slot)
	park(slot.head)
	park(slot.tail)
	slot.owner = 0
end

local function makePool(track: Frame, trails: Frame, entries: { Engine.Occurrence }): { Slot }
	local pool = frame(track, "Notes", 0, 0, 640, line + 16, T.Coal)
	pool.BackgroundTransparency = 1
	pool.ClipsDescendants = true
	local slots: { Slot } = {}
	local first = 1
	local span = horizon + deadSeconds + (Config.GoodMs + 2 * Config.MaxOffsetMs) / 1000
	for i, entry in entries do
		while entries[first].note.time + entries[first].note.duration < entry.note.time - span do
			first += 1
		end
		if i - first + 1 > #slots then
			local tail = frame(trails, "Hold", 0, 0, 0, 0, T.Safety)
			local halo = frame(tail, "Halo", 0, 0, 0, 0, T.Ivory)
			halo.Size = UDim2.fromScale(1.65, 1)
			halo.Position = UDim2.fromScale(-0.325, 0)
			halo.BackgroundTransparency = 0.78
			local core = frame(tail, "Core", 0, 0, 0, 0, T.Ivory)
			core.Size = UDim2.fromScale(0.32, 1)
			core.Position = UDim2.fromScale(0.34, 0)
			local head = frame(pool, "Note", 0, 0, 0, 0, T.Coal)
			head.AnchorPoint = middle
			head.BackgroundTransparency = 1
			disc(head, "Shell", T.Coal, 1, 1, 0.5)
			local face = disc(head, "Face", T.Ivory, 0.92, 0.76, 0.47)
			disc(head, "Inset", T.Coal, 0.68, 0.38, 0.45)
			local inlay = disc(head, "Inlay", T.Ivory, 0.52, 0.17, 0.42)
			local slot = {
				head = head, face = face, inlay = inlay, tail = tail,
				core = core, halo = halo, owner = 0, status = "",
			}
			recycle(slot)
			table.insert(slots, slot)
		end
	end
	return slots
end

local function draw(slot: Slot, entry: Engine.Occurrence, remaining: number, deadProgress: number)
	local note = entry.note
	local dx = (note.lane - 3) * pitch
	local held = entry.status == "Holding"
	local dead = entry.status == "Missed"
	local y, scale = Engine.project(if held or dead then 0 else remaining)
	local x = center + dx * scale
	if slot.owner ~= entry.index or slot.status ~= entry.status then
		if slot.owner ~= entry.index and slot.owner ~= 0 then recycle(slot) end
		slot.owner, slot.status = entry.index, entry.status
		local color = if dead then T.DeadNote else T.Lanes[note.lane]
		slot.face.BackgroundColor3 = color
		slot.inlay.BackgroundColor3 = if dead then T.Rule else T.Ivory
		slot.tail.BackgroundColor3 = if held then color:Lerp(T.Ivory, 0.25) else color
		slot.tail.BackgroundTransparency = if dead then 0.38 elseif held then 0 else 0.16
		slot.halo.BackgroundColor3 = color
		slot.core.Visible, slot.halo.Visible = held, held
	end
	if note.duration > 0 then
		local fy, fs = Engine.project(remaining + note.duration)
		if fy < y then
			local top = math.min(y, math.max(3, fy))
			segment(slot.tail, center + dx * fs, top, x, y, (if held then 11 else 8) * (scale + fs))
			slot.tail.Visible = true
		else
			park(slot.tail)
		end
	end
	if held or (dead and deadProgress >= 1) then
		if slot.head.Visible then park(slot.head) end
	else
		local size = scale * (1 - deadProgress)
		slot.head.Size = UDim2.fromOffset(88 * size, 34 * size)
		slot.head.Position = UDim2.fromOffset(x, y + 14 * deadProgress)
		slot.head.Visible = true
	end
end

function HighwaySurface.new(canvas: Frame, entries: { Engine.Occurrence }, offsets: Types.OffsetSettings,
	tempoMap: { Types.Tempo }, duration: number)
	local track = road(canvas)
	local beats: { Frame } = {}
	local times: { number } = {}
	local shortest = math.huge
	for i, tempo in tempoMap do
		shortest = math.min(shortest, tempo.period)
		local following = tempoMap[i + 1]
		local limit = if following then following.beat else tempo.beat + (duration - tempo.time) / tempo.period
		for pulse = math.ceil(tempo.beat), math.ceil(limit) - 1 do
			table.insert(times, tempo.time + (pulse - tempo.beat) * tempo.period)
		end
	end
	for _ = 1, math.ceil(horizon / shortest) + 1 do
		local bar = frame(track, "Beat", 0, 0, 0, 1, T.Muted)
		bar.BackgroundTransparency = 0.62
		table.insert(beats, bar)
	end
	-- Caudas sob os receptores, cabeças à frente. As letras ficam legíveis durante o hold.
	local trails = frame(track, "Trails", 0, 0, 640, line, T.Coal)
	trails.BackgroundTransparency = 1
	trails.ClipsDescendants = true
	local pads = receptors(track)
	local slots = makePool(track, trails, entries)
	local beatIndex, cursor = 1, 1
	local previous = -math.huge

	-- Índices consecutivos recebem posições estáveis num anel dimensionado
	-- pela janela máxima. Uma retirada atrasada nunca libera a nota seguinte.
	local function retire(index: number)
		local slot = slots[1 + (index - 1) % #slots]
		if slot.owner == index then
			recycle(slot)
		end
	end

	local function render(now: number)
		local visual = now - offsets.visualOffsetMs / 1000
		if visual < previous then
			beatIndex, cursor = 1, 1
			for _, slot in slots do
				recycle(slot)
			end
		end
		previous = visual
		while times[beatIndex] and times[beatIndex] < visual do
			beatIndex += 1
		end
		for i, beat in beats do
			local time = times[beatIndex + i - 1]
			if time and time <= visual + horizon then
				local y, scale = Engine.project(time - visual)
				beat.Position = UDim2.fromOffset(center - pitch * 2.5 * scale, y)
				beat.Size = UDim2.fromOffset(pitch * 5 * scale, 1)
				beat.Visible = true
			else
				beat.Visible = false
			end
		end
		local audio = now - offsets.audioOffsetMs / 1000
		for i = cursor, #entries do
			local entry = entries[i]
			local remaining = entry.note.time - visual
			if remaining > horizon then break end
			local status = entry.status
			local deadProgress = 0
			if status == "Missed" then
				local stamp = entry.missedAt
				deadProgress = if stamp then math.clamp((now - stamp) / deadSeconds, 0, 1) else 1
			end
			-- Depois do ataque, a cauda segue o mesmo relógio que valida a soltura.
			if status == "Holding" or status == "Missed" then remaining = entry.note.time - audio end
			if status == "Pending" or status == "Holding"
				or (status == "Missed" and (deadProgress < 1 or remaining + entry.note.duration > 0)) then
				draw(slots[1 + (i - 1) % #slots], entry, remaining, deadProgress)
			else
				retire(i)
				if i == cursor then cursor += 1 end
			end
		end
		updatePads(pads)
	end

	return table.freeze({
		Reset = function()
			beatIndex, cursor, previous = 1, 1, -math.huge
			for _, slot in slots do recycle(slot) end
			for _, pad in pads do
				pad.held, pad.animating, pad.pressed, pad.impact = false, true, 0, 0
			end
		end,
		Render = render,
		Retire = retire,
		Highlight = function(lane: number, pressed: boolean)
			pads[lane].animating = true
			pads[lane].held = pressed
			if pressed then
				pads[lane].pressed = os.clock() + 0.11
			end
		end,
		Impact = function(lane: number, perfect: boolean)
			pads[lane].animating = true
			pads[lane].impact = os.clock() + 0.16
			pads[lane].ring.BackgroundColor3 = if perfect then T.Ivory else T.Lanes[lane]
		end,
		Destroy = function() track:Destroy() end,
	})
end

return table.freeze(HighwaySurface)
