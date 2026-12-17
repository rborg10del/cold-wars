--[[
	Server boot simulation (Lune, EXPERIMENTAL, not part of the game).

	Runs the real server bootstrap (Main.server.luau → Remotes.createAll → Loader)
	outside Roblox with fake engine signals, adds one fake player, then drives
	the match loop. With "skip" it ends every timed phase each second, so the
	whole mode rotation (lobby → Invasion → Domination → … ) runs in ~2 minutes.
	Prints every Mode/Phase/Stage change and any warnings or errors.

	Usage:
		rojo build -o build/place.rbxl
		lune run tools/smoke/server_boot.luau build/place.rbxl 150 skip

	Known harness limits (NOT game bugs): BasePart.Position can't be read on
	Lune-created parts ("missing default value"), raycasts hit nothing,
	DataStores are off, bots can't scale their weapon models, physics doesn't run.
]]
local roblox = require("@lune/roblox")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local task = require("@lune/task")
local serde = require("@lune/serde")

local game = roblox.deserializePlace(fs.readFile(process.args[1]))
local Instance = roblox.Instance

-- Fake signals -------------------------------------------------------------
local Signal = {}
Signal.__index = Signal
function Signal.new(name) return setmetatable({ name = name, handlers = {} }, Signal) end
function Signal:Connect(fn)
	local entry = { fn = fn, connected = true }
	table.insert(self.handlers, entry)
	return { Connected = true, Disconnect = function() entry.connected = false end }
end
function Signal:Once(fn)
	local c; c = self:Connect(function(...) c.Disconnect(); fn(...) end)
	return c
end
function Signal:Fire(...)
	for _, h in self.handlers do
		if h.connected then task.spawn(h.fn, ...) end
	end
end
function Signal:Wait() local t = coroutine.running(); self:Once(function(...) task.spawn(t, ...) end); return coroutine.yield() end

local signals = setmetatable({}, { __mode = "k" })
local function sig(inst, name)
	signals[inst] = signals[inst] or {}
	local s = signals[inst][name]
	if not s then s = Signal.new(name); signals[inst][name] = s end
	return s
end
for _, ev in { "ChildAdded", "ChildRemoved", "DescendantAdded", "Destroying", "AncestryChanged", "AttributeChanged", "Changed",
	"OnServerEvent", "OnClientEvent", "DescendantRemoving", "PlayerRemoving2", "Activated", "MouseButton1Click", "Idled", "Died", "HealthChanged", "StateChanged", "Touched", "PlayerAdded", "PlayerRemoving",
	"CharacterAdded", "CharacterRemoving", "Heartbeat", "Stepped", "PreSimulation", "PostSimulation", "RenderStepped", "Ended", "Completed",
	"MapLoaded", "AnimationPlayed", "InputBegan", "InputEnded", "InputChanged" } do
	pcall(roblox.implementProperty, "Instance", ev, function(self) return sig(self, ev) end)
end
local invokes = {}
roblox.implementProperty("RemoteFunction", "OnServerInvoke", function(self) return invokes[self] end, function(self, v) invokes[self] = v end)
roblox.implementProperty("RemoteFunction", "OnClientInvoke", function(self) return invokes[self] end, function(self, v) invokes[self] = v end)
roblox.implementMethod("Instance", "GetAttributeChangedSignal", function(self, a) return sig(self, "Attr_" .. a) end)
roblox.implementMethod("Instance", "GetPropertyChangedSignal", function(self, p) return sig(self, "Prop_" .. p) end)
roblox.implementMethod("Instance", "WaitForChild", function(self, name, timeout)
	local deadline = os.clock() + (timeout or 5)
	while os.clock() < deadline do
		local c = self:FindFirstChild(name)
		if c then return c end
		task.wait(0.05)
	end
	if not timeout then print("INFINITE YIELD RISK: WaitForChild", self:GetFullName(), name) end
	return nil
end)
roblox.implementMethod("Instance", "FireAllClients", function() end)
roblox.implementMethod("Instance", "FireClient", function() end)
roblox.implementMethod("Instance", "FireServer", function() end)
roblox.implementMethod("Instance", "BindToClose", function() end)
roblox.implementMethod("Instance", "GetPlayers", function(self) return self:GetChildren() end)
roblox.implementMethod("Instance", "IsStudio", function() return true end)
roblox.implementMethod("Instance", "IsServer", function() return true end)
roblox.implementMethod("Instance", "IsClient", function() return false end)
roblox.implementMethod("Instance", "GetServerTimeNow", function() return os.clock() end)
roblox.implementMethod("Instance", "GetDataStore", function() error("DataStores unavailable (harness)") end)
roblox.implementMethod("Instance", "JSONEncode", function(_, v) return serde.encode("json", v) end)
roblox.implementMethod("Instance", "JSONDecode", function(_, v) return serde.decode("json", v) end)
roblox.implementMethod("Instance", "Raycast", function() return nil end)
roblox.implementMethod("Instance", "Spherecast", function() return nil end)
roblox.implementMethod("Instance", "Blockcast", function() return nil end)
roblox.implementMethod("Instance", "GetPartBoundsInRadius", function() return {} end)
roblox.implementMethod("Instance", "GetPartBoundsInBox", function() return {} end)
roblox.implementMethod("Instance", "SetNetworkOwner", function() end)
roblox.implementMethod("Instance", "MoveTo", function() end)
roblox.implementMethod("Instance", "Move", function() end)
roblox.implementMethod("Instance", "TakeDamage", function(self, d) self.Health -= d end)
roblox.implementMethod("Instance", "SetStateEnabled", function() end)
roblox.implementMethod("Instance", "ChangeState", function() end)
roblox.implementMethod("Instance", "GetState", function() return roblox.Enum.HumanoidStateType.Running end)
roblox.implementMethod("Instance", "ApplyDescription", function() end)
roblox.implementMethod("Instance", "Create", function() return { Play = function() end, Cancel = function() end, Completed = Signal.new() } end)
roblox.implementMethod("Instance", "BreakJoints", function() end)
roblox.implementMethod("CollectionService", "AddTag", function(self, inst, t) end)
roblox.implementMethod("CollectionService", "RemoveTag", function(self, inst, t) end)
roblox.implementMethod("CollectionService", "HasTag", function(self, inst, t) return false end)
roblox.implementMethod("Players", "CreateHumanoidModelFromDescription", function()
	local model = Instance.new("Model")
	local hum = Instance.new("Humanoid"); hum.Parent = model
	hum.RigType = roblox.Enum.HumanoidRigType.R15
	hum.MaxHealth = 100; hum.Health = 100
	local root = Instance.new("Part"); root.Name = "HumanoidRootPart"; root.CFrame = roblox.CFrame.new(0, 5, 0); root.Size = roblox.Vector3.new(2, 2, 1); root.Parent = model
	for _, n in { "Head", "UpperTorso", "LowerTorso" } do local p = Instance.new("Part"); p.Name = n; p.CFrame = roblox.CFrame.new(0, 5, 0); p.Size = roblox.Vector3.new(1, 1, 1); p.Parent = model end
	model.PrimaryPart = root
	return model
end)
roblox.implementMethod("CollectionService", "GetTagged", function() return {} end)
roblox.implementMethod("CollectionService", "GetInstanceAddedSignal", function(self, t) return sig(self, "Tag+" .. t) end)
roblox.implementMethod("CollectionService", "GetInstanceRemovedSignal", function(self, t) return sig(self, "Tag-" .. t) end)
roblox.implementMethod("Instance", "LoadCharacterWithHumanoidDescriptionAsync", function(player)
	local model = Instance.new("Model")
	model.Name = player.Name
	local hum = Instance.new("Humanoid"); hum.Parent = model
	hum.RigType = roblox.Enum.HumanoidRigType.R15
	hum.MaxHealth = 100; hum.Health = 100
	local root = Instance.new("Part"); root.Name = "HumanoidRootPart"; root.CFrame = roblox.CFrame.new(0, 5, 0); root.Size = roblox.Vector3.new(2, 2, 1); root.Parent = model
	for _, n in { "Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "RightUpperArm", "LeftLowerLeg", "RightLowerLeg", "LeftUpperLeg", "RightUpperLeg", "LeftLowerArm", "RightLowerArm", "LeftHand", "RightHand", "LeftFoot", "RightFoot" } do
		local p = Instance.new("Part"); p.Name = n; p.CFrame = roblox.CFrame.new(0, 5, 0); p.Size = roblox.Vector3.new(1, 1, 1); p.Parent = model
	end
	model.PrimaryPart = root
	model.Parent = game:GetService("Workspace")
	player.Character = model
	sig(player, "CharacterAdded"):Fire(model)
end)

local CS = { AddTag = function() end, RemoveTag = function() end, HasTag = function() return false end, GetTagged = function() return {} end,
	GetInstanceAddedSignal = function() return Signal.new() end, GetInstanceRemovedSignal = function() return Signal.new() end, GetTags = function() return {} end }
local gameShim = setmetatable({}, { __index = function(_, k)
	if k == "GetService" then
		return function(_, name)
			if name == "CollectionService" then return CS end
			return game:GetService(name)
		end
	end
	local v = game[k]
	if type(v) == "function" then return function(_, ...) return v(game, ...) end end
	return v
end })
pcall(roblox.implementProperty, "BasePart", "Position", function(self) return self.CFrame.Position end, function(self, v) self.CFrame = roblox.CFrame.new(v) end)
roblox.implementMethod("Players", "GetPlayerFromCharacter", function(self, model)
	for _, p in self:GetChildren() do if p.Character == model then return p end end
	return nil
end)
roblox.implementMethod("Instance", "ScaleTo", function() end)
roblox.implementMethod("Instance", "GetScale", function() return 1 end)
roblox.implementMethod("Instance", "PivotTo", function(self, cf) end)
roblox.implementMethod("Instance", "GetPivot", function(self) return roblox.CFrame.new() end)
-- Terrain (TerrainKit stages): Lune has no voxel engine, so writes are dropped.
for _, m in { "Clear", "WriteVoxels", "SetMaterialColor", "FillBlock", "FillBall" } do
	roblox.implementMethod("Terrain", m, function() end)
end
roblox.implementMethod("Terrain", "GetMaterialColor", function() return roblox.Color3.new(1, 1, 1) end)
local mathShim = setmetatable({ noise = function(x, y, z) return math.sin(x * 1.7 + (y or 0) * 2.3 + (z or 0) * 0.9) * 0.4 end }, { __index = math })
local function errorsAsWarnings(...) print("WARN", ...) end

local cache = {}
local env
local function load(module)
	local key = module:GetFullName()
	if cache[key] ~= nil then return cache[key] end
	local fn, err = luau.load(module.Source, { debugName = module:GetFullName(), environment = env(module) })
	local result = fn()
	cache[key] = result
	return result
end
local Random = { new = function(seed)
	local state = (seed or 1) % 2147483648
	local function nxt() state = (state * 1103515245 + 12345) % 2147483648; return state / 2147483648 end
	return { NextNumber = function(_, a, b) a = a or 0; b = b or 1; return a + (b - a) * nxt() end,
		NextInteger = function(_, a, b) return math.floor(a + (b - a + 1) * nxt()) end }
end }
function env(module)
	return setmetatable({
		script = module, game = gameShim, workspace = game:GetService("Workspace"), Instance = Instance,
		Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, CFrame = roblox.CFrame, Color3 = roblox.Color3,
		NumberRange = roblox.NumberRange, NumberSequence = roblox.NumberSequence, NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		ColorSequence = roblox.ColorSequence, ColorSequenceKeypoint = roblox.ColorSequenceKeypoint, UDim2 = roblox.UDim2, UDim = roblox.UDim,
		Enum = roblox.Enum, BrickColor = roblox.BrickColor, TweenInfo = { new = function() return {} end },
		Random = Random, RaycastParams = { new = function() return {} end }, OverlapParams = { new = function() return {} end },
		PhysicalProperties = { new = function() return nil end }, Ray = { new = function() return {} end },
		require = function(m) return load(m) end, typeof = typeof, task = task, warn = errorsAsWarnings,
		tick = os.clock, os = os, math = mathShim, Region3 = roblox.Region3, Font = roblox.Font, Faces = roblox.Faces, Axes = roblox.Axes,
	}, { __index = _G })
end

-- Run the server bootstrap.
local main = game:GetService("ServerScriptService").Server.Main
local ok, err = pcall(function()
	luau.load(main.Source, { debugName = "Main", environment = env(main) })()
end)
print("boot:", ok, err)

-- Heartbeat driver.
local RunService = game:GetService("RunService")
task.spawn(function()
	while true do
		local dt = task.wait(1 / 30)
		sig(RunService, "Heartbeat"):Fire(dt)
		sig(RunService, "PreSimulation"):Fire(dt)
		sig(RunService, "Stepped"):Fire(os.clock(), dt)
	end
end)

-- A player joins.
task.wait(0.5)
local Players = game:GetService("Players")
local player = Instance.new("Player")
player.Name = "Tester"
player.Parent = Players
sig(Players, "PlayerAdded"):Fire(player)

local LoaderMod = load(game:GetService("ReplicatedStorage").Shared.Util.Loader)
local matchFolder = game:GetService("ReplicatedStorage"):WaitForChild("Match")
-- Lobby vote pads: switch the next mode to one with a map vote and look for the pads.
task.wait(1)
pcall(function() LoaderMod.get("MatchService"):SetNextMode("Domination") end)
task.wait(0.5)
do
	local map = game:GetService("Workspace"):FindFirstChild("Map")
	local area = map and map:FindFirstChild("VoteArea")
	local count = 0
	if area then for _, c in area:GetChildren() do if c.Name == "VotePad" then count += 1 end end end
	print("LOBBY VOTE pads:", count, "options:", matchFolder:GetAttribute("VoteOptions"))
	local lobby = game:GetService("Workspace"):FindFirstChild("Lobby")
	local deployArea = lobby and lobby:FindFirstChild("DeployArea")
	local joins = 0
	if deployArea then for _, c in deployArea:GetChildren() do if c.Name == "DeployPad" then joins += 1 end end end
	print("LOBBY JOIN pads:", joins, "persistent lobby:", lobby ~= nil, "Deployed:", player:GetAttribute("Deployed"))
end
local lastKey = ""
local deadline = os.clock() + (tonumber(process.args[2]) or 8)
while os.clock() < deadline do
	task.wait(1)
	local key = `{matchFolder:GetAttribute("Mode")}/{matchFolder:GetAttribute("Phase")}/{matchFolder:GetAttribute("StageId")}`
	if key ~= lastKey then print("STATE", key, "winner=", matchFolder:GetAttribute("Winner")); lastKey = key end
	if process.args[3] == "skip" then pcall(function() LoaderMod.get("MatchService"):SkipPhase() end) end
end
local match = game:GetService("ReplicatedStorage"):FindFirstChild("Match")
if match then
	print("Match attributes:")
	for k, v in match:GetAttributes() do print("  ", k, v) end
end
print("map children:", #(game:GetService("Workspace"):FindFirstChild("Map") or Instance.new("Folder")):GetChildren())
process.exit(0)
