--!strict

local Audio = require(script.Parent.AudioTypes)
export type Role = Audio.Instrument | "Vocals" | "Engineer" | "Audience"
export type Phase = "Voting" | "Playing" | "Results" | "Ready"
export type Mode = "Event" | "Garage" | "Soundcheck"
export type Clock = { read id: string, read song: string, read start: number, read duration: number }
export type NoteHitReport = {
	session: string, sequence: number, noteIndex: number, audioOffsetMs: number?,
	judgement: "Perfect" | "Good" | "Miss" | "Release", timestamp: number,
}
local Rhythm = require(script.Parent.RhythmTypes)
export type Score = Rhythm.ScoreSnapshot & {
	name: string, role: Role,
	hits: number, attempts: number, accuracy: number, missed: boolean,
}
export type Show = { preset: string, points: number, readyAt: { [string]: number } }
export type Board = { show: Show, session: string, scores: { [string]: Score }, total: number, mvp: string }
export type Listing = { id: string, name: string, count: number, limit: number, phase: Phase }
export type View = {
	desk: CFrame?,
	arena: string?, mode: Mode?, phase: Phase, name: string, role: Role, host: boolean, code: string?,
	votes: { [string]: number }, vote: string?,
	endsAt: number, song: string, clock: Clock?, board: Board?,
	public: { Listing }, audience: number, count: number,
}
export type Send = (action: string, value: string?, limit: number?, private: boolean?) -> ()

local function instrument(role: Role): Audio.Instrument?
	if role == "Guitar" or role == "Bass" or role == "Drums" then
		return role :: Audio.Instrument
	end
	return nil
end

local roles: { Role } = { "Guitar", "Bass", "Drums", "Vocals", "Engineer", "Audience" }
return table.freeze({
	Instrument = instrument,
	Roles = table.freeze(roles),
	Labels = table.freeze({
		Guitar = "Guitarra", Bass = "Baixo", Drums = "Bateria", Vocals = "Microfone ao vivo",
		Engineer = "Técnica", Audience = "Plateia",
	}) :: { [string]: string },
})
