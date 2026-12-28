--!strict

export type Difficulty = "Easy" | "Medium" | "Expert"
export type Tempo = { read time: number, read beat: number, read period: number }

export type NoteEvent = {
	read time: number,
	read lane: number,
	read duration: number,
	read kind: "normal" | "hopo",
}

export type ChartData = {
	read trackId: string,
	read duration: number,
	read notes: { NoteEvent },
}

export type HitJudgement = "Perfect" | "Good" | "Miss"
export type OffsetSettings = { audioOffsetMs: number, visualOffsetMs: number }
export type ScoreSnapshot = { points: number, combo: number, multiplier: number }

return table.freeze({})
