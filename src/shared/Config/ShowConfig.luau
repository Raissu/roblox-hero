--!strict

local cooldowns: { [string]: number } = {
	PYRO_BURST = 8,
	CO2_BLAST = 6,
	STROBE_PULSE = 5,
	REVERB = 0.5,
	PUNCH = 0.5,
	Guitar = 0.09, Bass = 0.09, Drums = 0.09, Backing = 0.09,
}

return table.freeze({
	Cooldowns = table.freeze(cooldowns),
	Channels = table.freeze({ "Guitar", "Bass", "Drums", "Backing" }),
	MinDb = -3,
	MaxDb = 3.5,
})
