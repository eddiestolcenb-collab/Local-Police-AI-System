# Design: smarter cops

Asked for by the owner on 28 December 2026: cops like the newest open-world games, plus what only AI can do.
Works on any map through `Workspace.Markers`. All numbers are in `game/SmartConfig.lua`.

## 0. Chases that end
- Cops who stay right beside you box you in: a meter fills, your bike slows a little, and at 100% you are stopped. Shake them off and it drains.
- Cop speed partly follows your bike's speed, so every bike has a chance and a faster one helps.
- After 20 seconds cops either tire or push harder. At 1 star they usually tire, at 4 they usually push.
- Helicopters see over buildings but run out of fuel after 30 seconds.
- Numbers are in `game/PoliceConfig.lua`, results in `training/benchmark/`.

## 1. Clues and disguises (game rules, no AI)
- Police only know what someone saw: bike colour, outfit and which way the rider went. Witnesses who call 911 give colour and direction.
- Once out of sight, cops must recognise the rider. Each changed clue cuts how far away they can do that, and speeds up the escape.
- Repaint at the workshop, change outfit in the garage. Allowed while wanted, but not while a cop can see you.
- The place you escaped from stays hot for a while. A cop there who recognises you starts the chase again.

## 2. Smart dispatcher (a small AI, trained on simulated chases)
- When cops lose the rider, a small neural network scores every junction and hiding place by how likely the rider is there.
- Each unit gets a different place, picked for what it can see from there. Places already checked count for less.
- It learns each rider's habits: which kind of place they hide in, which way they turn and where they hid before.
- In a chase it also picks the junction for roadblocks and cut-offs. The cop AI still picks the overall move, as the owner's picks taught it.
- It runs inside Roblox: no router, key or graphics card. `training/dispatcher/` has the training.

Other ways considered: teaching the 0.6B language model (needs the router and a rented machine, and slower), or hand-written
search rules (cannot weigh habits, distance, time and direction together).

## 3. Cops that talk (Roblox's own text AI)
- At 1 or 2 stars, being caught starts a traffic stop instead of jail. Most Wanted riders are always arrested.
- Tap an answer or type one. The AI judges tone and honesty and writes the cop's reply. Game rules then pick a warning, a fine or arrest,
  so nobody can trick the AI into a free pass. Tapped answers need no AI, so stops always work.
- The AI answers with one word (ADMITS, EXCUSE, DENIES, INSULT, OTHER) and a reply. Word checks back it up: together 28 of 28 test
  answers right, the AI alone 26, words alone 20. The word checks were partly written with these answers in view.
- Roblox refused more than about 30 AI requests a minute in Studio, so the game stops at 25 and then uses word checks and written replies.
- Two answers per stop, 25 seconds. Riding off adds a star.
- Roblox rules followed: short talks only, no AI memory between visits (that would make the game 18+), every text filtered,
  and the cop is marked as AI. The owner must say "yes, limited AI interactions" in the Maturity & Compliance questionnaire.

## 4. Traps and street features
- **Spike strips** from 2 stars, **roadblocks** with police cars from 3. Always at least 80 studs ahead, with an 11 stud gap, and the radio
  warns you. A flat tire lasts 6 seconds, or until a garage or workshop. Spikes only hurt wanted riders.
- **Scaffolds:** ride under one while wanted and its load drops, stopping cops for 5 seconds. It is ready again after 45.
- **Badges:** three are hidden in alleys and plazas. Each takes one star off.
- **Speed cameras:** over 40 mph costs $75. If you are hiding and not disguised, the picture tells cops where you are.
- **Undercover cops:** every fourth parked cop looks like a rider and is missing from the radar. Their lights come on when a chase is close.
- **Radar:** red cops, blue parked cops, white traps, orange scaffolds, yellow badges, purple cameras. You are the dot in the middle.
