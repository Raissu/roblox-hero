--!strict

export type Instrument = "Guitar" | "Bass" | "Drums"
export type Stem = Instrument | "Backing"
export type ListenerRole = "Musician" | "Audience" | "Engineer"

-- Cada campo contém uma URI de áudio do Roblox (rbxassetid://...).
export type StemAssets = {
	read Guitar: string,
	read Bass: string,
	read Drums: string,
	read Backing: string,
}

export type TrackConfig = {
	read id: string,
	read title: string,
	read durationSeconds: number,
	read artist: string,
	read looping: boolean,
	read stems: StemAssets,
}

return table.freeze({})
