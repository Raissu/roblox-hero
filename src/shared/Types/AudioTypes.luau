--!strict

export type Stem = "Guitar" | "Bass" | "Drums" | "Vocals" | "Backing"
export type ListenerRole = "Musician" | "Audience" | "Engineer"

-- Cada campo contém uma URI de áudio do Roblox (rbxassetid://...).
export type StemAssets = {
	read Guitar: string,
	read Bass: string,
	read Drums: string,
	read Vocals: string,
	read Backing: string,
}

export type TrackConfig = {
	read id: string,
	read title: string,
	read durationSeconds: number,
	-- Instante do tempo zero do chart em relação ao início dos stems.
	read chartOffsetSeconds: number,
	read stems: StemAssets,
}

return table.freeze({})
