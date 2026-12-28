--!strict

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
	Effects = table.freeze({ "PYRO_BURST", "CO2_BLAST", "STROBE_PULSE" }),
	Channels = table.freeze({ "Guitar", "Bass", "Drums", "Backing", "Master", "Low", "Mid", "High" }),
	MinDb = -12,
	MaxDb = 12,
})
