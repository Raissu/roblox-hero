--!strict
-- Executar como ServerStorage.UnitTest.Cases.InputJudge_Test no Studio.
local rhythm = game:GetService("StarterPlayer").StarterPlayerScripts.Client.Rhythm
local Engine = require(rhythm.NoteTrackEngine)
local Judge = require(rhythm.InputJudge)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types.RhythmTypes)
local key = Enum.KeyCode
local keyboard = { key.A, key.S, key.J, key.K, key.L }
local pad = { key.ButtonL1, key.ButtonL2, key.ButtonX, key.ButtonR2, key.ButtonR1 }

type Context = {
	test: (string, () -> ()) -> (),
	expect: { equal: (unknown, unknown) -> () },
}

-- Cada passo dura 80 ms. Ação negativa solta a tecla. Zero no chart completa o acorde.
local function play(chart: { number }, actions: { { number } }, keys: { Enum.KeyCode }, drums: boolean?, spacing: number?): string
	local notes: { Types.NoteEvent } = {}
	for i, lane in chart do
		local previous = notes[i - 1]
		notes[i] = {
			time = if lane == 0 then previous.time else i * (spacing or 0.08),
			lane = if lane == 0 then previous.lane + 1 else math.abs(lane),
			duration = 0, kind = if lane > 0 then "hopo" else "normal",
		}
	end
	local entries = Engine.new({ notes = notes, duration = 10, trackId = "test" }, not drums, true)
	local now = 0
	local reports: { string } = {}
	local function ignore() end
	local judge = Judge.new(entries, function() return now end, { audioOffsetMs = 0, visualOffsetMs = 0 },
		ignore, ignore, ignore, function(index, judgement)
			table.insert(reports, if judgement == "Perfect" then tostring(index) else judgement)
		end)
	for i, step in actions do
		now = i * (spacing or 0.08)
		judge.Advance(now)
		for _, lane in step do
			if lane > 0 then judge.KeyDown(keys[lane], false)
			elseif lane < 0 then judge.KeyUp(keys[-lane], false) end
		end
	end
	judge.Destroy()
	return table.concat(reports, ",")
end

return function(t: Context)
	local devices: { [string]: { Enum.KeyCode } } = { teclado = keyboard, controle = pad }
	for device, keys in devices do
		-- Mantém o verde durante toda a sequência, inclusive antes do primeiro ataque.
		t.test(device .. " / retornos longos ao verde", function()
			t.expect.equal(play({3,4,5,1,3,1,4,1,5,1}, {
				{1,3}, {4,-3}, {5,-4}, {-5}, {3}, {-3}, {4}, {-4}, {5}, {-5},
			}, keys), "1,2,3,4,5,6,7,8,9,10")
		end)
		-- A cada soltura, vence a maior casa restante.
		t.test(device .. " / escada com quatro âncoras", function()
			t.expect.equal(play({5,4,3,2,1}, {{1,2,3,4,5},{-5},{-4},{-3},{-2}}, keys), "1,2,3,4,5")
		end)
		-- Uma tecla intermediária pode sair sem substituir o ataque anterior.
		t.test(device .. " / retorno em duas solturas", function()
			t.expect.equal(play({5,1}, {{1,3,5},{-5,-3}}, keys), "1,2")
		end)
	end
	-- A tecla mais alta impede um ataque prematuro na grave.
	t.test("grave preparada sob uma aguda", function()
		t.expect.equal(play({5,1}, {{5,1},{-5}}, keyboard), "1,2")
	end)
	-- Uma palhetada forçada requer novo ataque.
	t.test("strum não aceita pull-off", function()
		t.expect.equal(play({5,-1}, {{1,5},{-5}}, keyboard), "1")
		t.expect.equal(play({5,-1}, {{1,5},{-5,-1,1}}, keyboard), "1,2")
	end)
	-- Segurar todas as teclas não repete uma nota.
	t.test("repetição sem ataque", function()
		t.expect.equal(play({5,5}, {{1,2,3,4,5},{5,-2}}, keyboard), "1")
	end)
	-- As duas casas do acorde exigem ataques, mesmo em ordem inversa.
	t.test("acorde simultâneo", function()
		t.expect.equal(play({2,0}, {{3,2}}, keyboard), "2,1")
		t.expect.equal(play({2,0}, {{3,-3}}, keyboard), "2")
	end)
	-- A bateria mantém leitura independente das pistas.
	t.test("bateria sem ancoragem", function()
		t.expect.equal(play({5,1}, {{5},{1}}, keyboard, true), "1,2")
	end)
	-- Uma nova tecla carrega somente a casa comum ao acorde anterior.
	t.test("troca de acorde", function()
		t.expect.equal(play({1,0,2,0}, {{1,2},{},{-1,3}}, keyboard), "1,2,4,3")
	end)
	-- Não aceite a âncora se uma nota intermediária ainda está pendente.
	t.test("não pula nota", function()
		t.expect.equal(play({5,4,1}, {{1,5},{},{-5}}, keyboard), "1")
	end)
	-- Um erro de ataque quebra a cadeia mesmo se a âncora continuar ativa.
	t.test("overstrum interrompe ligado", function()
		t.expect.equal(play({4,1}, {{1,4,5,-5},{-4}}, keyboard), "1,Miss")
	end)
	-- Soltar antes da janela não agenda acerto futuro.
	t.test("soltura antecipada", function()
		t.expect.equal(play({5,1}, {{1,5,-5},{}}, keyboard, false, 0.15), "1")
	end)
end
