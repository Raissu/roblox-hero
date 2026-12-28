--!strict

local Audio = require(script.Parent.Types.AudioTypes)
local Rhythm = require(script.Parent.Types.RhythmTypes)
type Levels = { read Easy: Rhythm.ChartData, read Medium: Rhythm.ChartData, read Expert: Rhythm.ChartData }
export type Song = Audio.TrackConfig & {
	read genre: string?, read instrumental: boolean?, read hopoDefined: boolean?,
	read charts: { read Guitar: Levels, read Bass: Levels, read Drums: Levels },
	read tempo: { Rhythm.Tempo },
}

local function finite(value: number): boolean
	return type(value) == "number" and math.abs(value) < math.huge
end

local function validateChart(song: Song, chart: Rhythm.ChartData)
	assert(chart.trackId == song.id and chart.duration == song.durationSeconds, "chart duration/id")
	assert(#chart.notes > 0, "empty chart")
	local previous, lane = -math.huge, 0
	for i = 1, #chart.notes do
		local note = chart.notes[i]
		assert(finite(note.time) and finite(note.duration) and note.duration >= 0
			and note.time + note.duration <= chart.duration + 1e-8, "note time")
		assert(finite(note.lane) and note.lane % 1 == 0 and note.lane >= 1 and note.lane <= 5, "lane")
		assert(note.time > previous or (note.time == previous and note.lane > lane), "unordered or duplicate note")
		assert(note.kind == "normal" or note.kind == "hopo", "kind")
		previous, lane = note.time, note.lane
	end
end

local readModule: (ModuleScript) -> unknown = require
local function loadSong(module: ModuleScript): Song
	local song = readModule(module) :: Song
	assert(type(song.id) == "string" and #song.id <= 128 and song.id:match("^[a-z0-9%-]+$"), "song id")
	assert(type(song.title) == "string" and song.title:match("%S")
		and type(song.artist) == "string" and song.artist:match("%S"), "title/artist")
	assert(song.genre == nil or type(song.genre) == "string", "genre")
	assert(song.hopoDefined == nil or type(song.hopoDefined) == "boolean", "hopoDefined")
	assert(song.instrumental == nil or type(song.instrumental) == "boolean", "instrumental")
	assert(finite(song.durationSeconds) and song.durationSeconds > 0 and song.looping == false, "duration/looping")
	for _, asset in { song.stems.Guitar, song.stems.Bass, song.stems.Drums, song.stems.Backing } do
		assert(type(asset) == "string" and asset:match("^rbxassetid://[1-9]%d*$"), "asset id")
	end
	assert(song.stems.Guitar and song.stems.Bass and song.stems.Drums and song.stems.Backing, "missing stem")
	assert(#song.tempo > 0, "empty tempo map")
	local previous = -math.huge
	for i = 1, #song.tempo do
		local point = song.tempo[i]
		assert(finite(point.time) and point.time > previous and finite(point.beat)
			and finite(point.period) and point.period > 0, "tempo map")
		previous = point.time
	end
	local function check(levels: Levels)
		validateChart(song, levels.Easy)
		validateChart(song, levels.Medium)
		validateChart(song, levels.Expert)
	end
	check(song.charts.Guitar)
	check(song.charts.Bass)
	check(song.charts.Drums)
	return song
end

local folder = script.Parent:FindFirstChild("Songs")
local songs: { Song } = {}
local byId: { [string]: Song } = {}
local duplicates: { [string]: boolean } = {}
if folder then
	for _, child in folder:GetChildren() do
		if not child:IsA("ModuleScript") then
			continue
		end
		local ok, song = pcall(loadSong, child)
		if not ok then
			warn("[WackenHero] context=catalog invalid=" .. child.Name .. " reason=" .. tostring(song))
		elseif byId[song.id] or duplicates[song.id] then
			-- Nenhum lado escolhe uma versão arbitrária de um ID ambíguo.
			duplicates[song.id] = true
			byId[song.id] = nil
			warn("[WackenHero] context=catalog duplicate=" .. song.id)
		else
			byId[song.id] = song
		end
	end
end
for _, song in byId do
	table.insert(songs, song)
end
local function key(value: string): string
	local normalized = value:lower():gsub("%s+", " "):match("^%s*(.-)%s*$")
	return normalized or ""
end

table.sort(songs, function(a: Song, b: Song)
	local artistA, artistB = key(a.artist), key(b.artist)
	if artistA ~= artistB then return artistA < artistB end
	local titleA, titleB = key(a.title), key(b.title)
	if titleA ~= titleB then return titleA < titleB end
	return a.id < b.id
end)

local function chartFor(song: Song, instrument: Audio.Instrument, difficulty: Rhythm.Difficulty): Rhythm.ChartData
	local levels = if instrument == "Guitar" then song.charts.Guitar
		elseif instrument == "Bass" then song.charts.Bass else song.charts.Drums
	if difficulty == "Easy" then
		return levels.Easy
	elseif difficulty == "Medium" then
		return levels.Medium
	end
	return levels.Expert
end

-- As mudanças podem cair entre duas batidas. Preserve a fase fracionária.
local function tempoAt(song: Song, time: number): Rhythm.Tempo
	local map = song.tempo
	local low, high = 1, #map
	while low < high do
		local mid = math.ceil((low + high) / 2)
		if map[mid].time <= time then
			low = mid
		else
			high = mid - 1
		end
	end
	return map[low]
end

return table.freeze({ Key = key, Songs = table.freeze(songs), ById = table.freeze(byId), ChartFor = chartFor, TempoAt = tempoAt })
