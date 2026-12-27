--!strict

local cooldowns: { [string]: number } = {
	PYRO_BURST = 8,
	CO2_BLAST = 6,
	STROBE_PULSE = 5,
	REVERB = 0.5,
	PUNCH = 0.5,
	Guitar = 0.09, Bass = 0.09, Drums = 0.09, Backing = 0.09,
}

local palettes = table.freeze({
	WACKEN_AMBER = table.freeze({ Color3.fromHex("FFB447"), Color3.fromHex("FFE4A4") }),
	BLOOD_METAL = table.freeze({ Color3.fromHex("FF362C"), Color3.fromHex("FF8961") }),
	COLD_STEEL = table.freeze({ Color3.fromHex("78BBFF"), Color3.fromHex("D1E9FF") }),
	TOXIC_GREEN = table.freeze({ Color3.fromHex("80EB52"), Color3.fromHex("D7FA87") }),
}) :: { [string]: { Color3 } }

return table.freeze({
	Palettes = palettes,
	Colors = table.freeze({ "WACKEN_AMBER", "BLOOD_METAL", "COLD_STEEL", "TOXIC_GREEN" }),
	Motions = table.freeze({ "STATIC_FOCUS", "SWEEP_CROWD", "CHASE_BEAT" }),
	Cooldowns = table.freeze(cooldowns),
	Channels = table.freeze({ "Guitar", "Bass", "Drums", "Backing" }),
	MinDb = -3,
	MaxDb = 3.5,
})
