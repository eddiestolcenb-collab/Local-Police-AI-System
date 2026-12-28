-- Stand-in players, so many robot riders can use the real game scripts at once
local F = { list = {} }
local function signal() return { Connect = function() return {} end } end
F.PlayerAdded, F.PlayerRemoving = { Connect = function(_, f) table.insert(F.joined, f) return {} end }, signal()
F.joined = {}
function F:GetPlayers() return table.clone(F.list) end
function F.fire() end
local P = {} P.__index = P
function P:GetAttribute(n) return self.attributes[n] end
function P:SetAttribute(n, v) self.attributes[n] = v end
function P:GetAttributeChangedSignal() return signal() end
function P:LoadCharacter() end
function F.new(id) local p = setmetatable({ UserId = id, Name = "Robot" .. id, Parent = true, attributes = {} }, P) table.insert(F.list, p) for _, f in F.joined do task.spawn(f, p) end return p end
return F
