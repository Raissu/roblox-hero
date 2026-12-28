--!strict

local Shared = game:GetService("ReplicatedStorage").Shared
local Types = require(Shared.Types.RhythmTypes)
local Config = require(Shared.Config.RhythmConfig)
local Engine = require(script.Parent.Parent.Rhythm.NoteTrackEngine)
local T = require(script.Parent.DesignTokens)
local UI = require(script.Parent.Surface)

local Finish = require(script.Parent.HighwayFinish)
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
		strip.BackgroundTransparency = 0.40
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

type Pad = {
	body: Frame, cap: Frame, ring: Frame, aura: Frame, flare: Frame, key: TextLabel,
	held: boolean, sustaining: boolean, animating: boolean, pressed: number, impact: number,
}

local function receptors(track: Frame): { Pad }
	local pads: { Pad } = {}
	for lane, key in { "A", "S", "J", "K", "L" } do
		local x = center + (lane - 3) * pitch
		local color = T.Lanes[lane]
		local body = frame(track, "Key" .. key, x, line, 70, 66, T.Coal)
		body.AnchorPoint = middle
		body.BackgroundTransparency = 1
		local aura = disc(body, "Aura", color, 1.6, 1.6, 0.5)
		local ring = disc(body, "Impact", T.Chrome, 1, 1, 0.5)
		local flare = disc(body, "Ignition", color, 0.96, 1.5, 0.1)
		local flame = Instance.new("UIGradient")
		flame.Rotation = 90
		flame.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.32, 0.58),
			NumberSequenceKeypoint.new(0.72, 0.18), NumberSequenceKeypoint.new(1, 0),
		})
		flame.Parent = flare
		for _, side in { -1, 1 } do
			local ray = frame(flare, "Spark", 0, 0, 0, 0, color:Lerp(T.Chrome, 0.55))
			ray.Size = UDim2.fromScale(0.065, 0.58)
			ray.Position = UDim2.fromScale(0.47 + side * 0.28, if side < 0 then 0.01 else 0.09)
			ray.Rotation = side * 9
			flame:Clone().Parent = ray
		end
		aura.Visible, ring.Visible, flare.Visible = false, false, false
		disc(body, "Housing", T.Coal, 1.14, 1.14, 0.55)
		Finish.shade(disc(body, "Chrome", Color3.new(1, 1, 1), 1.09, 1.09, 0.52), true)
		disc(body, "Gasket", T.Graphite, 1, 1, 0.5)
		Finish.shade(disc(body, "Rim", color, 0.95, 0.95, 0.49), false)
		disc(body, "Socket", T.Coal, 0.77, 0.77, 0.49)
		local cap = disc(body, "Pad", T.Panel, 0.67, 0.67, 0.48)
		Finish.shade(cap, false)
		local text = UI.text(body, key, 0, 0, 0, 0, 21, T.Ivory, T.Display)
		text.Size = UDim2.fromScale(1, 1)
		text.TextXAlignment = Enum.TextXAlignment.Center
		pads[lane] = {
			body = body, cap = cap, ring = ring, aura = aura, flare = flare, key = text,
			held = false, sustaining = false, animating = false, pressed = 0, impact = 0,
		}
	end
	return pads
end

local function updatePads(pads: { Pad })
	local now = os.clock()
	for lane, pad in pads do
		if not pad.animating and not pad.sustaining then continue end
		local pulse = math.max(0, (pad.pressed - now) / 0.11)
		local flash = math.max(0, (pad.impact - now) / 0.18)
		local glow = if pad.sustaining then math.max(flash, 0.74 + 0.09 * math.sin(now * 19)) else flash
		local lit = pad.held or pulse > 0 or glow > 0
		pad.body.Size = UDim2.fromOffset(70 + 7 * pulse, 66 + 6 * pulse)
		pad.cap.BackgroundColor3 = if lit then T.Lanes[lane]:Lerp(T.Chrome, glow) else T.Panel
		pad.key.TextColor3 = if lit then T.Coal else T.Ivory
		if glow > 0 then
			pad.ring.Size = UDim2.fromScale(1.55 - 0.29 * glow, 1.55 - 0.29 * glow)
			pad.ring.BackgroundTransparency = 1 - glow
			pad.aura.BackgroundTransparency = 1 - 0.44 * glow
			pad.flare.BackgroundTransparency = 1 - glow
			pad.flare.Size = UDim2.fromScale(0.76 + glow * 0.28, 0.88 + glow)
		end
		pad.ring.Visible, pad.aura.Visible, pad.flare.Visible = glow > 0, glow > 0, glow > 0
		pad.animating = pulse > 0 or glow > 0
		pad.sustaining = false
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
			disc(head, "Shell", T.Coal, 1, 0.93, 0.53)
			local face = disc(head, "Face", T.Ivory, 0.93, 0.82, 0.46)
			Finish.shade(face, false)
			disc(head, "Inset", T.Graphite, 0.64, 0.49, 0.44)
			local inlay = disc(head, "Inlay", T.Chrome, 0.55, 0.35, 0.43)
			Finish.shade(inlay, false)
			disc(face, "Gloss", T.Chrome, 0.48, 0.06, 0.10).BackgroundTransparency = 0.55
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
		slot.inlay.BackgroundColor3 = if dead then T.Rule else color:Lerp(T.Chrome, if entry.linked then 1 else 0.68)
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
		slot.head.Size = UDim2.fromOffset(83 * size, 39 * size)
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
			if status == "Holding" then pads[entry.note.lane].sustaining = true end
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
		Impact = function(lane: number, hit: Types.HitJudgement)
			pads[lane].animating = true
			pads[lane].impact = if hit == "Miss" then 0 else os.clock() + 0.18
			pads[lane].ring.BackgroundColor3 = if hit == "Perfect" then T.Chrome else T.Lanes[lane]
		end,
		Destroy = function() track:Destroy() end,
	})
end

return table.freeze(HighwaySurface)
