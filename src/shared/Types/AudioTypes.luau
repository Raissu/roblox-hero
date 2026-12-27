--!strict

export type Stem = "Guitar" | "Bass" | "Drums" | "Vocals" | "Backing"
export type ListenerRole = "Musician" | "Audience" | "Engineer"

-- Cada campo contém uma URI de áudio do Roblox (rbxassetid://...).
export type StemAssets = {
	Guitar: string,
	Bass: string,
	Drums: string,
	Vocals: string,
	Backing: string,
}

export type TrackConfig = {
	id: string,
	title: string,
	durationSeconds: number,
	-- Instante do tempo zero do chart em relação ao início dos stems.
	chartOffsetSeconds: number,
	stems: StemAssets,
}

return table.freeze({})
