"""Runs the game's plain Lua modules outside Roblox, for the tests. Needs a Lua 5.1 DLL: set LUA_DLL, or it uses DaVinci Resolve's."""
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
function eq(got, want, what)
	if got ~= want then error(what .. ": got " .. tostring(got) .. ", want " .. tostring(want), 0) end
end
""", "setup")
