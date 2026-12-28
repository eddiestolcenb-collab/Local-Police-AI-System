-- ServerScriptService/CopAI/AIClient (ModuleScript): batches events to the router
local HttpService = game:GetService("HttpService")
local Config = require(script.Parent.Config)

local hasKey, key = pcall(HttpService.GetSecret, HttpService, Config.SecretName)
if not hasKey then
	warn("CopAI: no secret called " .. Config.SecretName .. ", so cops use the built-in rules.")
end
local queue, waiting = {}, {}
local inFlight, nextId = 0, 0

local AIClient = { enabled = hasKey }

local function finish(id, result)
	local callback = waiting[id]
	if callback then
		waiting[id] = nil
		task.spawn(callback, result) -- result is nil when the AI did not answer
	end
end

-- kind: "tactic" | "squad" | "bark" | "chat"
function AIClient.request(kind, player, data, callback)
	if not hasKey then
		task.spawn(callback, nil)
		return
	end
	nextId += 1
	local id = tostring(nextId)
	waiting[id] = callback
	table.insert(queue, {
		id = id,
		player_id = player.UserId,
		kind = kind,
		state = data.state,
		text = data.text,
	})
	task.delay(Config.ReplyTimeout, finish, id, nil)
end

local function send(batch)
	inFlight += 1
	local ok, response = pcall(HttpService.RequestAsync, HttpService, {
		Url = Config.RouterUrl .. "/v1/batch",
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json", ["X-Game-Key"] = key },
		Body = HttpService:JSONEncode({ events = batch }),
	})
	inFlight -= 1

	local results = {}
	if ok and response.Success then
		local decoded, body = pcall(HttpService.JSONDecode, HttpService, response.Body)
		if decoded then
			for _, item in body.results do
				results[item.id] = item
			end
		end
	else
		warn("CopAI router unreachable:", ok and response.StatusCode or response)
	end
	for _, event in batch do
		local item = results[event.id]
		finish(event.id, item and item.source == "llm" and item.reply or nil)
	end
end

task.spawn(function()
	while true do
		task.wait(Config.FlushSeconds)
		if #queue > 0 and inFlight < Config.MaxInFlight then
			local batch = {}
			for _ = 1, math.min(#queue, Config.MaxBatch) do
				local event = table.remove(queue, 1)
				if waiting[event.id] then -- skip anything that already timed out
					table.insert(batch, event)
				end
			end
			if #batch > 0 then
				task.spawn(send, batch)
			end
		end
	end
end)

return AIClient
