"""Checks the criminal profile rules and that every game script parses:  python tests/test_profile.py
Needs a Lua 5.1 DLL. Set LUA_DLL, or it uses the one that comes with DaVinci Resolve. Skips if there is none."""
import ctypes
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GAME = ROOT / "game"
DLL = os.environ.get("LUA_DLL", r"C:\Program Files\Blackmagic Design\DaVinci Resolve\lua5.1.dll")
if not Path(DLL).exists():
    sys.exit("skipped: no Lua 5.1 DLL (set LUA_DLL)")

lua = ctypes.CDLL(DLL)
lua.luaL_newstate.restype = ctypes.c_void_p
lua.luaL_openlibs.argtypes = [ctypes.c_void_p]
lua.luaL_loadbuffer.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t, ctypes.c_char_p]
lua.lua_pcall.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int]
lua.lua_tolstring.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
lua.lua_tolstring.restype = ctypes.c_char_p
L = lua.luaL_newstate()
lua.luaL_openlibs(L)


def plain(source):
    """Luau to Lua 5.1, enough for these scripts. 'continue' becomes nothing, so do not run loops that use it."""
    source = re.sub(r"^(\s*)([\w.\[\]]+) ([-+*/])= (.+?)( --.*)?$", r"\1\2 = \2 \3 (\4)", source, flags=re.M)
    source = re.sub(r"^(\s*)continue\b", r"\1do end", source, flags=re.M)
    return re.sub(r"^(\s*for [\w, ]+ in )(.+) do$", r"\1__iter(\2) do", source, flags=re.M)


def check(code, name, run=True):
    data = code.encode()
    if lua.luaL_loadbuffer(L, data, len(data), ("@" + name).encode()) or (run and lua.lua_pcall(L, 0, 0, 0)):
        sys.exit(f"FAILED {lua.lua_tolstring(L, -1, None).decode()}")


files = sorted(GAME.glob("*.lua")) + sorted((ROOT / "roblox").glob("*.lua"))
for path in files:
    check(plain(path.read_text(encoding="utf-8")), path.name, run=False)


def module(name):
    return f"(function()\n{plain((GAME / name).read_text(encoding='utf-8'))}\nend)"


check(f"""
function __iter(t, ...) if type(t) == "table" then return pairs(t) end return t, ... end
math.clamp = function(x, a, b) return math.max(a, math.min(b, x)) end
script = {{ Parent = {{ WaitForChild = function(_, name) return name end }} }}
modules = {{}}
function require(name) return assert(modules[name], name) end
modules.PowerModeConfig = {module("PowerModeConfig.lua")}()
modules.PoliceConfig = {module("PoliceConfig.lua")}()
modules.ProfileRules = {module("ProfileRules.lua")}()
C, P, R = modules.PowerModeConfig, modules.PoliceConfig, modules.ProfileRules
function eq(got, want, what)
	if got ~= want then error(what .. ": got " .. tostring(got) .. ", want " .. tostring(want), 0) end
end
""", "setup")

# Expected numbers are typed from the design document, not read from the config.
check("""
for points, tier in pairs({ [0]=0, [99]=0, [100]=1, [249]=1, [250]=2, [499]=2, [500]=3, [799]=3, [800]=4, [1200]=4 }) do
	eq(R.tier(points), tier, "tier at " .. points)
end
for tier, row in pairs({
	[0] = { "Clean", 35, 1.6, 1, 24, nil, 1 }, [1] = { "Person of Interest", 33, 1.3, 1.05, 30, nil, 1 },
	[2] = { "Known Stunter", 32, 1, 1.2, 38, nil, 2 }, [3] = { "Repeat Offender", 30, 0.5, 1.3, 48, 45, 2 },
	[4] = { "Most Wanted", 29, 0.25, 1.45, 62, 70, 3 } }) do
	local t = C.TIERS[tier]
	for i, key in ipairs({ "name", "speeding", "look", "notice", "readStamp", "plateCheck", "stars" }) do
		eq(t[key], row[i], "tier " .. tier .. " " .. key)
	end
end
local n = 0
for id, row in pairs({ Wheelie = {6,5}, Speeding = {8,10}, OverCap = {10,15}, MissingStamp = {25,60}, ForgedStamp = {45,60},
	Escaped = {20,10}, Call911 = {15,20}, YardBreakIn = {40,60} }) do
	eq((R.count(id, 1, 0, nil, 100)), row[1], id)
	eq((R.count(id, 1, 0, 100, 100 + row[2] - 0.1)), nil, id .. " repeats early")
	eq((R.count(id, 1, 0, 100, 100 + row[2])), row[1], id .. " after its wait")
	n = n + 1
end
for _ in pairs(C.CRIMES) do n = n - 1 end
eq(n, 0, "number of crimes")
eq((R.count("Escaped", 3, 0, nil, 0)), 60, "3-star escape")
eq((R.count("ForgedStamp", 1, 1190, nil, 0)), 10, "cap at 1200")

local legal, fast = { stamp = "real", mode = 0 }, { stamp = "real", mode = 1 }
eq(R.fade(59, 0, legal, 20, true), nil, "quiet 59 s")
eq(R.fade(60, 1, legal, 20, true), nil, "wanted")
eq(R.fade(60, 0, legal, 20, false), 12, "legal ride")
eq(R.fade(60, 0, legal, 0, false), nil, "parked outside")
eq(R.fade(60, 0, legal, 0, true), 20, "garage")
eq(R.fade(60, 0, fast, 20, false), nil, "mode 1")
eq(R.fade(60, 0, { stamp = "forged", mode = 0 }, 20, false), nil, "forged")
eq(R.fade(60, 0, nil, 0, false), nil, "on foot")
for points, row in pairs({ [800] = {500,50000}, [1200] = {500,50000}, [500] = {250,20000}, [250] = {100,7500}, [100] = {0,2500}, [40] = {0,500} }) do
	local after, price = R.scrub(points)
	eq(after, row[1], "scrub from " .. points); eq(price, row[2], "price from " .. points)
end
eq(R.scrub(0), nil, "scrub at 0")

for tier, row in pairs({ [0] = {0,0,0,1}, [1] = {1,0,0,2}, [2] = {1,1,1,3}, [3] = {2,2,2,3}, [4] = {3,3,3,4} }) do
	for i, key in ipairs({ "cars", "motorcycles", "helicopters", "officers" }) do
		eq(P.PROFILE[tier][key], row[i], "backup " .. tier .. key)
	end
end
eq(P.FIRST_BACKUP, 1.5, "first backup"); eq(P.NEXT_BACKUP, 2.5, "next backup")
local y = C.BYSTANDER
eq(y.wheelieDegrees, 20, "b"); eq(y.mph, 45, "b"); eq(y.remember, 20, "b"); eq(y.dial, 3.5, "b"); eq(y.annoyedSeconds, 60, "b")

-- Section 4, every row at every tier
local START = { [0] = 1, 1, 2, 2, 3 }
local SPEED = { [0] = 35, 33, 32, 30, 29 }
local READ, PLATE = { [0] = 24, 30, 38, 48, 62 }, { [3] = 45, [4] = 70 }
local function case(what, tier, bike, seen, crime, stars, plate)
	bike.mode = bike.mode or 0
	seen.distance, seen.mph, seen.zone = seen.distance or 100, seen.mph or 0, seen.zone or "street"
	local c, s, p = R.decide(bike, seen, tier)
	what = "tier " .. tier .. " " .. what
	eq(c, crime, what); eq(s, stars, what .. " stars"); eq(p or false, plate or false, what .. " plate")
end
for tier = 0, 4 do
	local start, over, plus = START[tier], SPEED[tier] + 1, math.min(4, START[tier] + 1)
	local high = tier >= 3
	case("forged read", tier, { stamp = "forged" }, { distance = READ[tier] }, "ForgedStamp", plus)
	case("forged far", tier, { stamp = "forged" }, { distance = READ[tier] + 1 })
	case("forged speeding", tier, { stamp = "forged", ecu = true }, { mph = over }, "ForgedStamp", plus)
	case("forged stunt", tier, { stamp = "forged" }, { stunt = true }, "ForgedStamp", plus)
	case("forged mode", tier, { stamp = "forged", mode = 1 }, {}, "ForgedStamp", plus)
	case("no stamp, ecu", tier, { stamp = "none", ecu = true }, {}, "MissingStamp", start)
	case("no stamp, no ecu", tier, { stamp = "none" }, {}, "MissingStamp", high and 3 or start)
	case("real no ecu stunt", tier, { stamp = "real" }, { stunt = true, mph = over }, "Wheelie", start)
	case("real no ecu speed", tier, { stamp = "real" }, { mph = over }, "OverCap", start)
	case("real no ecu at the limit", tier, { stamp = "real" }, { mph = SPEED[tier] })
	case("real no ecu mode", tier, { stamp = "real", mode = 2 }, {}, "OverCap", start)
	case("real no ecu nothing", tier, { stamp = "real" }, { distance = 5 })
	case("legal stunt", tier, { stamp = "real", ecu = true }, { stunt = true }, high and "Wheelie" or nil, high and start or nil)
	case("legal speeding", tier, { stamp = "real", ecu = true }, { mph = over }, high and "Speeding" or nil, high and start or nil)
	case("legal close", tier, { stamp = "real", ecu = true }, { distance = PLATE[tier] or 5 }, nil, nil, high)
	case("legal far", tier, { stamp = "real", ecu = true }, { distance = (PLATE[tier] or 5) + 1 })
	local allow = ({ [0] = 15, 12, 9, 6, 3 })[tier]
	local sport = { stamp = "none", class = "sport" }
	case("sport street ok", tier, sport, { mph = 35 + allow })
	case("sport street", tier, sport, { mph = 36 + allow }, "Speeding", start)
	case("sport freeway ok", tier, sport, { mph = 65 + allow, zone = "highway" })
	case("sport freeway", tier, sport, { mph = 66 + allow, zone = "highway" }, "Speeding", start)
end
""", "rules")

# The real CriminalProfileServer with stand-in Roblox objects, stopped before its endless loop.
check("""
now = 1000
os.clock = function() return now end
local function signal() return { Connect = function() end } end
changes = {}
player = { UserId = 1, Name = "Test", Parent = true, a = {} }
function player:GetAttribute(name) return self.a[name] end
function player:SetAttribute(name, value) self.a[name] = value; table.insert(changes, name) end
local services = {
	Players = { PlayerAdded = signal(), PlayerRemoving = signal(), GetPlayers = function() return { player } end },
	ReplicatedStorage = { WaitForChild = function(_, name)
		return name == "CrimeNote" and { FireClient = function() end } or { WaitForChild = function(_, n) return n end } end },
	RunService = { IsStudio = function() return true end }, DataStoreService = {},
}
game = { PlaceId = 0, GetService = function(_, name) return assert(services[name], name) end, BindToClose = function() end }
modules.Sight = { riding = function() end, bike = function() end }
task = { spawn = function(f, ...) return f(...) end, wait = function() error("STOP", 0) end }
""", "mocks")
check('function warn() end', "warn")
check(f"""
local ok, problem = pcall({module("CriminalProfileServer.server.lua")})
eq(problem, "STOP", "server start")
""" + """
local crime, a = _G.NCBLCrime, player.a
eq(a.ProfileTier, 0, "tier"); eq(a.ProfileLabel, "Clean", "label"); eq(a.CriminalPoints, 0, "points")
a.WantedStars = 2
changes = {}
eq(crime.report(player, "ForgedStamp"), 45, "forged")
eq(changes[#changes], "ProfileTier", "set last")
eq(a.JailOwed, 20, "jail owed"); eq(a.BikeInfamy, 45, "infamy"); eq(a.ForgeryCaught, 1, "counter")
now = now + 30
eq(crime.quiet(player), 30, "quiet")
eq(crime.report(player, "ForgedStamp"), 0, "repeat adds nothing")
eq(crime.quiet(player), 0, "repeat restarts quiet"); eq(a.ForgeryCaught, 1, "repeat not counted"); eq(a.JailOwed, 20, "repeat no jail")
now = now + 30 -- 60 s after the one that counted
eq(crime.report(player, "ForgedStamp"), 45, "counts again")
eq(crime.report(player, "Escaped", 3), 60, "escape"); eq(a.PursuitsEscaped, 1, "one escape")
eq(a.CriminalPoints, 150, "total"); eq(a.ProfileTier, 1, "tier 1")
eq(crime.report(player, "Nonsense"), 0, "unknown")
local after, price = crime.scrubQuote(player)
eq(after, 0, "quote"); eq(price, 2500, "quote price")
eq((crime.scrub(player)), false, "not while wanted")
a.WantedStars = 0
eq((crime.scrub(player)), true, "scrub"); eq(a.Cash, 0, "paid"); eq(a.CriminalPoints, 0, "clean")
eq((crime.scrub(player)), false, "nothing to pay")
crime.report(player, "YardBreakIn", 50)
eq(a.CriminalPoints, 400, "times stops at 10")
""", "server")
# The backup tactic in the game must pick the same moves as the rules the AI is trained on.
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "training"))
from chases import decide, distinct  # noqa: E402

director = (ROOT / "roblox" / "CopDirector.server.lua").read_text(encoding="utf-8")
rule = director[director.index("local function ruleTactic(s)"):director.index("local function setTactic(")]
cases = "".join("eq(ruleTactic({ %s }), %r, 'tactic %d')\n" % (", ".join(f"{k} = {v!r}" for k, v in s.items()), decide(s), i)
                for i, s in enumerate(distinct(3000, 42)))
check(rule.replace("local function", "function", 1) + cases, "ruleTactic")

print(f"all profile tests passed, {len(files)} scripts parse")
