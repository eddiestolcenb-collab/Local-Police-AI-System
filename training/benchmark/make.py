import re,sys
from pathlib import Path
B=Path(sys.argv[1]); new=Path(sys.argv[2])
def sc(c,n,src): return f'<Item class="{c}" referent="RT{n}"><Properties><string name="Name">{n}</string><ProtectedString name="Source"><![CDATA[{src}]]></ProtectedString></Properties></Item>'
def make(root,arm):
    d=(root/"game/EBikeChase.rbxlx").read_text(encoding="utf-8")
    def drop(name):  # scripts that need real players
        nonlocal d
        d,n=re.subn(r'<Item class="(?:Local)?Script" referent="R\d+"><Properties><string name="Name">%s</string><ProtectedString name="Source"><!\[CDATA\[.*?\]\]></ProtectedString></Properties></Item>\n'%name,'',d,flags=re.S); assert n or name=="TrafficStop",name
    for n in ("Riders","Jail","WitnessService","TrafficStop","Hud","BikeControls","CopRadio"): drop(n)
    def body(name,f):
        nonlocal d
        m=re.search(r'<string name="Name">%s</string><ProtectedString name="Source"><!\[CDATA\[(.*?)\]\]>'%name,d,flags=re.S); assert m,name
        s=f(m.group(1)); d=d[:m.start(1)]+s+d[m.end(1):]
    FP='require(game:GetService("ReplicatedStorage"):WaitForChild("FakePlayers"))'
    names=["CopDriver","Wanted","CriminalProfileServer","NCPDComplianceHook","GameHooks","CopDirector"]+(["Clues"] if arm!="old" else [])
    for n in names: body(n,lambda s: re.sub(r'(\w+):FireClient\(',r'require(game.ReplicatedStorage.FakePlayers).fire(\1, ',s.replace('game:GetService("Players")',FP)))
    body("Filter",lambda s:'return function(text) return text end')
    def cd(s):
        a='function CopDriver.look(position, range)'; assert a in s; i=s.index(a); s=s[:i]+s[i:].replace(a,'function CopDriver.look(position, range, only)',1).replace('for _, squad in squads do','for owner, squad in squads do\n		if only and owner ~= only then\n			continue\n		end',1)
        a='	model.Parent = folder\n'; assert s.count(a)==1; s=s.replace("Smart.SMART_UNITS[","(_G.smart(player) or Smart.SMART_UNITS)["); return s.replace(a,'	model:SetAttribute("For", player.UserId)\n	model.PrimaryPart.CollisionGroup = "K" .. player.UserId\n'+a)
    body("CopDriver",cd)
    def hook(s): 
        s,n=re.subn(r'(CopDriver\.look\(root\.Position, )(range|Police\.SIGHT \* Config\.TIERS\[tier\]\.notice)\)',r'\1\2, player)',s); assert n==1; return s
    body("NCPDComplianceHook",hook)
    body("PoliceConfig",lambda s:s.replace("MAX_UNITS = 60","MAX_UNITS = 200"))
    for holder,x in (("ReplicatedStorage",sc("ModuleScript","FakePlayers",(B/"fake.lua").read_text())),("ServerScriptService",sc("Script","Bench",(B/"robots.lua").read_text().replace("--ARM--",arm).replace("--KINDS--",KINDS).replace("--POINTS--",POINTS).replace("--SLIP--",sys.argv[6])))):
        t=f'<string name="Name">{holder}</string></Properties>'; i=d.index(t)+len(t); d=d[:i]+x+d[i:]
    (B/f"fix-{arm}.rbxlx").write_text(d,encoding="utf-8"); print(arm,len(d)//1024,"KB")
KINDS,POINTS=sys.argv[4],sys.argv[5]
make(new,sys.argv[3])
