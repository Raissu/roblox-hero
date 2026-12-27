--!strict

local cooldowns: { [string]: number } = {
	PYRO_BURST = 8,
	CO2_BLAST = 6,
	STROBE_PULSE = 5,
	MIX_PRESET = 3,
}

return table.freeze({
	Cooldowns = table.freeze(cooldowns),
	Presets = table.freeze({ "BALANCED", "GUITAR_SOLO", "ARENA_BASS" }),
})
