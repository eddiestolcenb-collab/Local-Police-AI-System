-- ServerScriptService/CopAI/Config (ModuleScript): settings for this game.
-- Wanted stars start and end chases here, so there is no chase timer, length or distance limit.
return {
	RouterUrl = "https://YOUR-ROUTER-ADDRESS", -- public address of the router
	SecretName = "COP_AI_KEY",                 -- Creator Dashboard > Secrets
	FlushSeconds = 0.75,
	MaxBatch = 100,
	MaxInFlight = 4,
	ReplyTimeout = 5,
	TacticEvery = 10,
	FirstTactic = 4,                           -- the opening shout is heard first
	SquadRadius = 150,
}
