"""Packs the map and scripts into EBikeChase.rbxlx:  python game/build.py"""
import base64
import random
import struct
from pathlib import Path
from xml.sax.saxutils import escape

HERE = Path(__file__).parent
AI = HERE.parent / "roblox"
MATERIAL = dict(plastic=272, neon=288, concrete=816, asphalt=1376, grass=1280, brick=848, metal=1088)
# Your own router address goes in router_url.txt, which is never uploaded.
url_file = HERE.parent / "router_url.txt"
ROUTER_URL = url_file.read_text().strip() if url_file.exists() else "https://YOUR-ROUTER-ADDRESS"
count = 0


def item(cls, name, props="", children=""):
    global count
    count += 1
    return (f'<Item class="{cls}" referent="R{count}"><Properties><string name="Name">{escape(name)}</string>'
            f'{props}</Properties>{children}</Item>\n')


def b(name, value):
    return f'<bool name="{name}">{str(value).lower()}</bool>'


def part(name, size, pos, color, material="plastic", solid=True, transparency=0, cls="Part", extra=""):
    """pos is the centre; color is (r, g, b)."""
    rgb = 0xFF000000 | color[0] << 16 | color[1] << 8 | color[2]
    vec = "".join(f"<{a}>{v}</{a}>" for a, v in zip("XYZ", size))
    cf = "".join(f"<{a}>{v}</{a}>" for a, v in zip(
        ("X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"),
        (*pos, 1, 0, 0, 0, 1, 0, 0, 0, 1)))
    return item(cls, name, b("Anchored", True) + b("CanCollide", solid) + b("CanQuery", solid)
                + f'<Vector3 name="size">{vec}</Vector3><CoordinateFrame name="CFrame">{cf}</CoordinateFrame>'
                + f'<Color3uint8 name="Color3uint8">{rgb}</Color3uint8>'
                + f'<token name="Material">{MATERIAL[material]}</token>'
                + f'<float name="Transparency">{transparency}</float>'
                + '<token name="TopSurface">0</token><token name="BottomSurface">0</token>' + extra)


def script(cls, name, path):
    source = path.read_text(encoding="utf-8")
    source = source.replace("https://YOUR-ROUTER-ADDRESS", ROUTER_URL)
    assert "]]>" not in source
    return item(cls, name, f'<ProtectedString name="Source"><![CDATA[{source}]]></ProtectedString>')


def attributes(**strings):
    """String attributes in Roblox's binary format."""
    data = struct.pack("<I", len(strings))
    for name, value in strings.items():
        for text in (name, value):
            raw = text.encode()
            data += (b"\x02" if text is value else b"") + struct.pack("<I", len(raw)) + raw
    return f'<BinaryString name="AttributesSerialize">{base64.b64encode(data).decode()}</BinaryString>'


def marker(name, size, pos, extra=""):
    """An invisible part that tells the scripts where something is."""
    return part(name, size, pos, (255, 0, 255), solid=False, transparency=1, extra=extra)


def folder(name, children):
    return item("Folder", name, children="".join(children))


# --- test map and its markers ---
random.seed(7)
nodes, roads, zones, paths = [], [], [], []
LINES = (-365, -240, -120, 0, 120, 240, 365)
ROAD, LANE, WALK = (58, 60, 66), (235, 205, 90), (150, 152, 156)
ground = [part("Ground", (840, 4, 840), (0, -2, 0), (92, 140, 84), "grass")]
for x in LINES:
    edge = abs(x) == 365
    width, centre = (50, 370 if x > 0 else -370) if edge else (30, x)
    ground.append(part("Road", (width, 0.2, 790), (centre, 0, 0), ROAD, "asphalt", solid=False))
    ground.append(part("Road", (790, 0.2, width), (0, -0.02, centre), ROAD, "asphalt", solid=False))
    kind = attributes(Zone="highway" if edge else "street")
    roads.append(marker("Road", (width, 1, 790), (centre, 0, 0), kind))
    roads.append(marker("Road", (790, 1, width), (0, 0, centre), kind))
    nodes += [marker("Node", (4, 1, 4), (x, 0, z)) for z in LINES]
    for i in range(6):  # lane lines, with gaps at the junctions
        mid, tall = -300 + 120 * i, 0.24
        ground.append(part("Line", (0.7, tall, 76), (centre, 0, mid), LANE, solid=False))
        ground.append(part("Line", (76, tall, 0.7), (mid, 0, centre), LANE, solid=False))
for side in (-12, 12):
    for i in range(6):
        ground.append(part("BikeLane", (3.6, 0.22, 88), (side, 0, -300 + 120 * i), (60, 140, 100), solid=False))
        zones.append(marker("BikeLane", (3.6, 1, 88), (side, 0, -300 + 120 * i), attributes(Zone="bike_lane")))

PALETTE = [(176, 92, 74), (198, 178, 148), (110, 124, 146), (150, 110, 90), (90, 104, 118), (205, 196, 182)]
buildings, chargers = [], []


def building(x, z, w, d):
    h, color = random.randint(24, 72), random.choice(PALETTE)
    buildings.append(part("Building", (w, h, d), (x, h / 2, z), color, random.choice(["brick", "concrete"])))
    for y in range(9, h - 3, 10):  # window bands
        ground.append(part("Windows", (w + 0.4, 3, d + 0.4), (x, y, z), (255, 226, 160) if random.random() < 0.4
                           else (52, 68, 92), solid=False))


for bi in range(6):
    for bj in range(6):
        x, z = -300 + 120 * bi, -300 + 120 * bj
        plaza = (bi, bj) == (2, 3)
        ground.append(part("Plaza" if plaza else "Sidewalk", (90, 0.3 if plaza else 0.26, 90), (x, 0, z),
                           (196, 178, 150) if plaza else WALK, "concrete", solid=False))
        zones.append(marker("Block", (90, 1, 90), (x, 0, z), attributes(Zone="plaza" if plaza else "sidewalk")))
        if not plaza:
            paths.append(folder(f"Block{bi}{bj}", [marker(str(n + 1), (2, 1, 2), (x + cx, 0, z + cz)) for n, (cx, cz)
                                                   in enumerate(((-41, -41), (41, -41), (41, 41), (-41, 41)))]))
        if plaza:
            for sx, sz in ((-32, 32), (32, 32), (-32, -32), (32, -32)):
                buildings.append(part("Trunk", (2, 8, 2), (x + sx, 4, z + sz), (104, 76, 52)))
                ground.append(part("Leaves", (11, 8, 11), (x + sx, 11, z + sz), (74, 130, 66), "grass", solid=False))
        elif (bi * 2 + bj) % 3 == 0:
            building(x, z, 74, 74)
        elif (bi + bj) % 2:
            building(x - 22, z, 30, 74); building(x + 22, z, 30, 74)  # alley between them
            zones.append(marker("Alley", (14, 1, 74), (x, 0, z), attributes(Zone="alley")))
        else:
            building(x, z - 22, 74, 30); building(x, z + 22, 74, 30)
            zones.append(marker("Alley", (74, 1, 14), (x, 0, z), attributes(Zone="alley")))

for x, z in ((-60, 92), (-370, -370), (370, 370), (370, -370), (-370, 370)):
    chargers.append(part("Charger", (12, 0.4, 12), (x, 0, z), (0, 230, 150), "neon", solid=False))
walls = [part("Wall", s, p, (255, 255, 255), transparency=1) for s, p in (
    ((4, 80, 808), (402, 40, 0)), ((4, 80, 808), (-402, 40, 0)), ((808, 80, 4), (0, 40, 402)), ((808, 80, 4), (0, 40, -402)))]
spawn = part("Spawn", (36, 0.4, 24), (-60, 0, 60), (225, 225, 230), cls="SpawnLocation", solid=True,
             extra=b("Neutral", True) + '<int name="Duration">0</int>')

# Parked cops look down the road. Offsets keep them on the sidewalk corners.
patrols = [marker("Patrol", (3, 1, 6), (x, 0, z)) for x, z in (
    (139, 139), (-139, -139), (139, -139), (-139, 139), (19, -221), (-19, 221), (221, 19), (-221, -19))]
garage = part("Garage", (16, 0.4, 18), (-94, 0, 60), (70, 90, 130), "concrete", solid=False)
workshop = part("Workshop", (16, 0.4, 18), (-26, 0, 60), (150, 90, 40), "concrete", solid=False)
breakers = [marker("Breaker", (30, 1, 4), (x, 0, z)) for x, z in ((-120, 180), (120, -180), (240, 60), (-240, -60))]
breakers += [marker("Breaker", (50, 1, 4), (x, 0, z)) for x, z in ((370, -180), (-370, 180))]
cameras = [marker("Camera", (1, 1, 1), (x, 0, z)) for x, z in ((18, 80), (-18, -80), (258, -100), (-258, 100), (344, 40), (-344, -40))]
JX, JZ = 700, 0  # the jail stands on its own, far from the roads
yard = part("Yard", (70, 2, 70), (JX, -1, JZ), (120, 122, 128), "concrete")
chores = [part("Laundry", (4, 4, 4), (JX + dx, 2, JZ + dz), (170, 140, 90)) for dx, dz in ((-28, -28), (28, -28), (28, 28), (-28, 28))]
jail_walls = [part("JailWall", s, (JX + dx, 12, JZ + dz), (150, 152, 156), "concrete") for s, dx, dz in (
    ((2, 26, 74), 36, 0), ((2, 26, 74), -36, 0), ((74, 26, 2), 0, 36), ((74, 26, 2), 0, -36))]

city = folder("City", [folder("Buildings", buildings), folder("Scenery", ground), folder("Walls", walls + jail_walls), spawn])
markers = folder("Markers", [
    folder("RoadNodes", nodes), folder("Roads", roads), folder("Zones", zones), folder("PatrolPoints", patrols),
    folder("WalkPaths", paths), folder("Chargers", chargers), folder("Garages", [garage]), folder("Workshops", [workshop]),
    folder("Breakers", breakers), folder("Cameras", cameras),
    folder("Jail", [yard, folder("Chores", chores)])])

ai = [script("ModuleScript", n, AI / f"{n}.lua") for n in ("Barks", "Filter", "AIClient")]
ai += [script("ModuleScript", n, HERE / f"{n}.lua") for n in ("Config", "GameHooks")]
ai.append(script("Script", "CopDirector", AI / "CopDirector.server.lua"))
ride = [script("ModuleScript", n, HERE / f"{n}.lua") for n in (
    "Markers", "Sight", "BikeFactory", "DispatcherBrain", "Dispatcher", "CopDriver", "Clues", "Wanted")]
ride += [script("Script", n, HERE / f"{n}.server.lua") for n in (
    "CriminalProfileServer", "NCPDComplianceHook", "WitnessService", "Riders", "Jail", "TrafficStop", "Traps", "Street")]
settings = [script("ModuleScript", n, HERE / f"{n}.lua") for n in (
    "PowerModeConfig", "PoliceConfig", "ProfileRules", "SmartConfig", "ClueRules", "StopRules")]
remotes = [item("RemoteEvent", n) for n in ("CopRadio", "GameMessage", "ResetBike", "BikeAction", "CrimeNote", "TownTalk", "TrafficStop")]

doc = ('<roblox version="4">\n' + item("Workspace", "Workspace", b("StreamingEnabled", False), city + markers)
       + item("Lighting", "Lighting", '<string name="TimeOfDay">17:10:00</string><float name="Brightness">2.5</float>'
              + b("GlobalShadows", True))
       + item("HttpService", "HttpService", b("HttpEnabled", True))
       + item("ReplicatedStorage", "ReplicatedStorage", children=folder("StealthRides", settings) + "".join(remotes))
       + item("ServerScriptService", "ServerScriptService", children=folder("CopAI", ai) + folder("StealthRides", ride))
       + item("StarterPlayer", "StarterPlayer", children=item("StarterPlayerScripts", "StarterPlayerScripts", children=
              script("LocalScript", "BikeControls", HERE / "BikeControls.client.lua")
              + script("LocalScript", "TrafficStop", HERE / "TrafficStop.client.lua")
              + script("LocalScript", "Hud", HERE / "Hud.client.lua")
              + script("LocalScript", "CopRadio", AI / "CopRadio.client.lua")))
       + "</roblox>\n")
out = HERE / "EBikeChase.rbxlx"
out.write_text(doc, encoding="utf-8")
print(f"{out.name}: {count} items, {len(doc) // 1024} KB")
