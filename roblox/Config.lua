-- ServerScriptService/CopAI/Config (ModuleScript)
return {
	RouterUrl = "https://YOUR-ROUTER-ADDRESS", -- public address of the router
	SecretName = "COP_AI_KEY",                     -- Creator Dashboard > Secrets
	FlushSeconds = 0.75,       -- 80 requests a minute at most
	MaxBatch = 100,
	MaxInFlight = 4,           -- batches waiting on the router at once
	ReplyTimeout = 5,          -- give up and use a canned bark after this
	ChaseEvery = 120,
	ChaseLength = 30,
	TacticEvery = 10,          -- must be longer than the router cooldown (4s); see README speeds
	LoseDistance = 400,        -- studs
	SquadRadius = 150,         -- riders this close share one coordinator call
}
