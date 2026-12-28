--!strict

return table.freeze({
	Panel = Color3.fromHex("424447"),
	Aluminum = Color3.fromHex("C4C6C3"),
	DeadNote = Color3.fromHex("77797B"),
	Signal = Color3.fromHex("88EBA2"),
	Condensed = Enum.Font.RobotoCondensed,
	Metal = Color3.fromHex("A49F94"),
	Radius = 5,
	EdgeAlpha = 0.66,
	Motion = table.freeze({ Enter = 0.24, Exit = 0.18, Press = 0.18, Lift = 10 }),
	Coal = Color3.fromHex("111111"),
	Steel = Color3.fromHex("242424"),
	Ivory = Color3.fromHex("E8E1D2"),
	Rust = Color3.fromHex("C73326"),
	Safety = Color3.fromHex("F1B735"),
	MeterGreen = Color3.fromHex("187343"),
	Muted = Color3.fromHex("ADA99E"),
	Rule = Color3.fromHex("494844"),
	Lanes = table.freeze({
		Color3.fromHex("56D895"), Color3.fromHex("FF6053"), Color3.fromHex("FFD14A"),
		Color3.fromHex("61BFFF"), Color3.fromHex("FF953D"),
	}),
	Display = Enum.Font.GothamBlack,
	Label = Enum.Font.GothamBold,
	Digits = Enum.Font.RobotoMono,
})
