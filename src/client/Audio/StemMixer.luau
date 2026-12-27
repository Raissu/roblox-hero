--!strict

local Shared = game:GetService("ReplicatedStorage").Shared
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local AudioTypes = require(Shared.Types.AudioTypes)
local Config = require(Shared.Config.AudioConfig)
local Cleanup = require(Shared.Util.Cleanup)

type Stem = AudioTypes.Stem
type Role = AudioTypes.ListenerRole
local stems: { Stem } = { "Guitar", "Bass", "Drums", "Vocals", "Backing" }
local fade = TweenInfo.new(Config.FadeSeconds, Enum.EasingStyle.Linear)
local StemMixer = {}

function StemMixer.new(track: AudioTypes.TrackConfig, instrument: Stem)
	local cleanup = Cleanup.new()
	local players: { AudioPlayer } = {}
	local faders: { [Stem]: AudioFader } = {}
	local tweens: { [Stem]: Tween } = {}
	local missed: { [Stem]: boolean } = {}
	local role: Role = "Musician"
	local preset = "BALANCED"
	local root = Instance.new("Folder")
	root.Name = "BloxHeroMixer"
	root.Parent = SoundService
	cleanup:Add(root)

	local assets: { [Stem]: string } = {
		Guitar = track.stems.Guitar,
		Bass = track.stems.Bass,
		Drums = track.stems.Drums,
		Vocals = track.stems.Vocals,
		Backing = track.stems.Backing,
	}
	for _, stem in stems do
		local player = Instance.new("AudioPlayer")
		player.Name = stem
		player.Asset = assets[stem]
		player.Volume = 1 / #stems
		player.Parent = root
		table.insert(players, player)

		local fader = Instance.new("AudioFader")
		fader.Name = stem .. "Gain"
		fader.Parent = root
		faders[stem] = fader

		local wire = Instance.new("Wire")
		wire.SourceInstance = player
		wire.TargetInstance = fader
		wire.Parent = player
	end

	local function update(stem: Stem)
		local gain = 1
		if missed[stem] then
			if role == "Audience" then
				gain = Config.MissGain.Audience
			elseif role == "Musician" and instrument == stem then
				gain = Config.MissGain.Own
			else
				gain = Config.MissGain.Others
			end
		end
		if role == "Audience" and preset ~= "BALANCED" then
			local focus = if preset == "GUITAR_SOLO" then "Guitar" else "Bass"
			local db = if stem == focus then 2.5 else -1
			gain *= 10 ^ (db / 20)
		end
		local previous = tweens[stem]
		if previous then
			previous:Cancel()
			previous:Destroy()
		end
		local tween = TweenService:Create(faders[stem], fade, { Volume = gain })
		tweens[stem] = tween
		tween:Play()
	end

	local mixer = {
		Players = table.freeze(players),
		Faders = table.freeze(faders),
	}

	function mixer.SetRole(nextRole: Role, nextInstrument: Stem)
		role = nextRole
		instrument = nextInstrument
		table.clear(missed)
		for _, stem in stems do
			update(stem)
		end
	end

	function mixer.SetPreset(name: string)
		if role == "Audience" and preset ~= name then
			preset = name
			for _, stem in stems do
				update(stem)
			end
		end
	end

	function mixer.SetStemMissed(stem: Stem, active: boolean)
		if (missed[stem] == true) == active then
			return
		end
		missed[stem] = if active then true else nil
		update(stem)
	end

	function mixer.Destroy()
		for _, tween in tweens do
			tween:Cancel()
			tween:Destroy()
		end
		table.clear(tweens)
		cleanup:Destroy()
	end

	return table.freeze(mixer)
end

return table.freeze(StemMixer)
