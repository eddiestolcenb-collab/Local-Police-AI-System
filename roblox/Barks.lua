-- ServerScriptService/CopAI/Barks (ModuleScript): instant lines, no AI needed
local lines = {
	PURSUE = { "Stay on that bike!", "Suspect still moving, keep pushing.", "Pull over, rider!" },
	FLANK = { "Cutting around the side.", "I'll take the next turn.", "Boxing them in." },
	ROADBLOCK = { "Set up a block ahead!", "Close off that road.", "Barrier going up now." },
	FALL_BACK = { "Ease off, keep eyes on them.", "Too far, regrouping.", "Back off for now." },
	caught = { "Got you! Ride's over!", "Busted! Hands off the bars!" },
	escaped = { "You got lucky this time!", "We'll get you next time!" },
	chase_start = { "Stop right there, rider!", "Pull that bike over now!" },
	sped_past = { "Slow that bike down!", "Way too fast, rider!" },
	near_miss = { "Hey, watch it!", "You nearly hit me!" },
	sidewalk = { "Get off the sidewalk!", "This is for walking!" },
	no_stamp = { "Where's your stamp, rider?", "No stamp, no ride!" },
	forged_stamp = { "That stamp is a fake!", "Fake stamp! Pull over now!" },
	wheelie = { "Both wheels on the ground!", "This isn't a stunt show!" },
	most_wanted = { "It's you again!", "Aren't you that wanted rider?" },
	wrong_side = { "Wrong side of the road!", "You're going the wrong way!" },
	illegal_bike = { "That bike has no stamp!", "Is that thing allowed here?" },
	search_road = { "Lost visual. Watch that junction.", "One unit to the next crossing." },
	search_alley = { "Check the alleys!", "Sweep that alley." },
	search_garage = { "Check the garage and the workshop!", "Somebody look in the garage." },
	search_plaza = { "Look around the plaza.", "Check behind the plaza trees." },
	search_fuel = { "Helicopter is low on fuel, heading back.", "Air support is leaving. It's on you!" },
	trap_spikes = { "Spike strip is down!", "Spikes on the road ahead!" },
	trap_block = { "Roadblock is set!", "Cars across the road, close it up!" },
	habit_alley = { "This one loves alleys. Look there first!", "Same as last time, check the alleys!" },
	habit_garage = { "This one always hides in the garage!", "Try the garage, like last time." },
	habit_plaza = { "This one likes the plaza. Go!", "Back to the plaza, like last time." },
	bark = { "Hey, watch it!", "Slow down!", "Nice ride." },
	chat = { "Sorry, busy right now. Come back soon.", "Give me a moment, rider." },
}

return function(key)
	local list = lines[key] or lines.bark
	return list[math.random(#list)]
end
