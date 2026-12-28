-- ServerScriptService/CopAI/Barks (ModuleScript): instant lines, no AI needed
local lines = {
	PURSUE = { "Stay on that bike!", "Suspect still moving, keep pushing.", "Pull over, rider!" },
	FLANK = { "Cutting around the side.", "I'll take the next turn.", "Boxing them in." },
	ROADBLOCK = { "Set up a block ahead!", "Close off that road.", "Barrier going up now." },
	FALL_BACK = { "Ease off, keep eyes on them.", "Too far, regrouping.", "Back off for now." },
	caught = { "Got you! Ride's over!", "Busted! Hands off the bars!" },
	escaped = { "You got lucky this time!", "We'll get you next time!" },
	bark = { "Hey, watch it!", "Slow down!", "Nice ride." },
	chat = { "Sorry, busy right now. Come back soon.", "Give me a moment, rider." },
}

return function(key)
	local list = lines[key] or lines.bark
	return list[math.random(#list)]
end
