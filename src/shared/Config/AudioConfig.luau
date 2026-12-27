--!strict

return table.freeze({
	-- Multiplicadores lineares aplicados ao ganho normal do stem afetado.
	MissGain = table.freeze({
		Own = 0.2,
		Others = 0.7,
		Audience = 0.8,
	}),
	FadeSeconds = 0.08,
})
