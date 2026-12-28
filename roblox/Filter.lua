-- ServerScriptService/CopAI/Filter (ModuleScript)
local TextService = game:GetService("TextService")

-- Returns the filtered text for this player, or nil if filtering failed.
-- Never show unfiltered AI text.
return function(text, player)
	local ok, filtered = pcall(function()
		local result = TextService:FilterStringAsync(text, player.UserId)
		return result:GetNonChatStringForUserAsync(player.UserId)
	end)
	if ok then
		return filtered
	end
	return nil
end
