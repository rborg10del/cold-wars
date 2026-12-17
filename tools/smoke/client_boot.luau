--[[
	Client boot simulation (Lune, EXPERIMENTAL, not part of the game).

	Runs the real client bootstrap (Main.client.luau → Loader → every *Controller) outside
	Roblox with fake engine services and one fake local player, then plays a scripted
	match: character spawn, lobby, stage intro (flyover), stage, stage transition (breach
	cinematic), the next stage, Notify events, and the host-defeat cinematic. Prints every
	warning and every error raised inside a signal handler, then a summary.

	Usage:
		rojo build -o build/place.rbxl
		lune run tools/smoke/client_boot.luau build/place.rbxl

	Known harness limits (NOT game bugs): rendering, physics, raycasts and input don't run;
	GUI layout values are not computed; tweens complete instantly; sounds have no ids;
	Humanoid.FloorMaterial / BasePart.AssemblyMass can't be read (the movement render step
	stops on its first frame; the ragdoll step of the host-defeat cinematic errors); tables
	keyed by Instance can miss because Lune hands out fresh userdata per access.
	Expected result: every check "ok", failed=0, and only those limit errors.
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
local handlerErrors = 0
local seenErrors = {}
function Signal:Fire(...)
	for _, h in self.handlers do
		if h.connected then
			local args = table.pack(...)
			task.spawn(function()
				local ok, err = pcall(h.fn, table.unpack(args, 1, args.n))
				if not ok then
					handlerErrors += 1
					local text = tostring(err)
					if not seenErrors[text] then
						seenErrors[text] = true
						print("ERROR in", self.name, "handler:", text)
					end
				end
			end)
		end
	end
end
function Signal:Wait() local t = coroutine.running(); self:Once(function(...) task.spawn(t, ...) end); return coroutine.yield() end

local signals = setmetatable({}, { __mode = "k" })
-- Keyed by full name: Lune may hand out different userdata for the same instance.
local function sig(inst, name)
	local key = inst:GetFullName()
	signals[key] = signals[key] or {}
	local s = signals[key][name]
	if not s then s = Signal.new(name); signals[key][name] = s end
	return s
end
for _, ev in { "ChildAdded", "ChildRemoved", "DescendantAdded", "Destroying", "AncestryChanged", "AttributeChanged", "Changed",
	"OnServerEvent", "OnClientEvent", "DescendantRemoving", "PlayerRemoving2", "Activated", "MouseButton1Click", "Idled", "Died", "HealthChanged", "StateChanged", "Touched", "PlayerAdded", "PlayerRemoving",
	"CharacterAdded", "CharacterRemoving", "Heartbeat", "Stepped", "PreSimulation", "PostSimulation", "RenderStepped", "Ended", "Completed",
	"MapLoaded", "AnimationPlayed", "InputBegan", "InputEnded", "InputChanged", "PreRender", "PreAnimation", "TouchStarted", "TouchEnded", "TouchMoved", "LastInputTypeChanged", "WindowFocused", "WindowFocusReleased", "MouseButton1Down", "MouseButton1Up", "MouseEnter", "MouseLeave", "FocusLost", "Focused", "TextChanged", "Running", "Jumping", "FreeFalling", "Landed2" } do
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
local simulateServer = false
roblox.implementMethod("Instance", "IsServer", function() return simulateServer end)
roblox.implementMethod("Instance", "IsClient", function() return not simulateServer end)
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
-- Per-service property overrides (native properties Lune can't fake); filled in below.
local serviceOverrides = {}
local proxies = {}
local function proxy(name)
	local real = game:GetService(name)
	local overrides = serviceOverrides[name]
	if not overrides then return real end
	if proxies[name] then return proxies[name] end
	local p = setmetatable({}, {
		__index = function(_, k)
			local o = overrides[k]
			if o ~= nil then return o end
			local v = real[k]
			if type(v) == "function" then return function(_, ...) return v(real, ...) end end
			return v
		end,
		__newindex = function(_, k, v)
			if overrides[k] ~= nil then overrides[k] = v else real[k] = v end
		end,
	})
	proxies[name] = p
	return p
end
local gameShim = setmetatable({}, { __index = function(_, k)
	if k == "GetService" then
		return function(_, name)
			if name == "CollectionService" then return CS end
			return proxy(name)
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
local function errorsAsWarnings(...) print("WARN", ...) end


local DateTime = { now = function() return { UnixTimestamp = os.time(), UnixTimestampMillis = os.time() * 1000, FormatUniversalTime = function() return "" end, ToUniversalTime = function() return { Year = 2026, Month = 12, Day = 17 } end } end,
	fromUnixTimestamp = function(t) return { UnixTimestamp = t, ToUniversalTime = function() return { Year = 2026, Month = 12, Day = 17 } end, FormatUniversalTime = function() return "" end } end }
local userGameSettings = { MouseSensitivity = 1, RotationType = nil, GetPropertyChangedSignal = function() return Signal.new() end, Changed = Signal.new() }
function UserSettings() return { GetService = function() return userGameSettings end } end

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local camera = Instance.new("Camera")
camera.Name = "Camera"
camera.Parent = Workspace
pcall(function() camera.ViewportSize = roblox.Vector2.new(1280, 720) end)
pcall(roblox.implementProperty, "Workspace", "CurrentCamera", function() return camera end, function() end)
local player = Instance.new("Player")
player.Name = "Tester"
player.Parent = Players
serviceOverrides.Players = { LocalPlayer = player }
serviceOverrides.UserInputService = {
	TouchEnabled = false, GamepadEnabled = false, VREnabled = false, KeyboardEnabled = true, MouseEnabled = true,
	MouseBehavior = roblox.Enum.MouseBehavior.Default, MouseIconEnabled = true, MouseDeltaSensitivity = 1,
}
local playerGui = Instance.new("Folder")
playerGui.Name = "PlayerGui"
playerGui.Parent = player
local playerScripts = Instance.new("Folder")
playerScripts.Name = "PlayerScripts"
playerScripts.Parent = player
local playerModule = Instance.new("ModuleScript")
playerModule.Name = "PlayerModule"
playerModule.Source = "local c = { GetMoveVector = function() return Vector3.zero end, Enable = function() end, Disable = function() end }\nreturn { GetControls = function() return c end, GetCameras = function() return {} end }"
playerModule.Parent = playerScripts

local renderSteps = {}
roblox.implementMethod("RunService", "BindToRenderStep", function(_, name, _priority, fn) renderSteps[name] = fn end)
roblox.implementMethod("RunService", "UnbindFromRenderStep", function(_, name) renderSteps[name] = nil end)
roblox.implementMethod("ContextActionService", "BindAction", function() end)
roblox.implementMethod("ContextActionService", "BindActionAtPriority", function() end)
roblox.implementMethod("ContextActionService", "UnbindAction", function() end)
roblox.implementMethod("ContextActionService", "SetTitle", function() end)
roblox.implementMethod("ContextActionService", "GetButton", function() return nil end)
roblox.implementMethod("StarterGui", "SetCoreGuiEnabled", function() end)
roblox.implementMethod("StarterGui", "SetCore", function() end)
roblox.implementMethod("UserInputService", "GetLastInputType", function() return roblox.Enum.UserInputType.Keyboard end)
roblox.implementMethod("UserInputService", "IsKeyDown", function() return false end)
roblox.implementMethod("UserInputService", "IsMouseButtonPressed", function() return false end)
roblox.implementMethod("UserInputService", "GetMouseDelta", function() return roblox.Vector2.new(0, 0) end)
roblox.implementMethod("UserInputService", "GetConnectedGamepads", function() return {} end)
roblox.implementMethod("UserInputService", "GetNavigationGamepads", function() return {} end)
for _, m in { "Play", "Stop", "Pause", "Resume", "Emit", "Clear", "Cancel", "Fire", "AdjustSpeed", "Destroy2" } do
	pcall(roblox.implementMethod, "Instance", m, function() end)
end
roblox.implementMethod("Instance", "LoadAnimation", function() return { Play = function() end, Stop = function() end, AdjustSpeed = function() end, IsPlaying = false, Length = 1, Stopped = Signal.new(), Ended = Signal.new() } end)
roblox.implementMethod("Instance", "GetPlayingAnimationTracks", function() return {} end)
roblox.implementMethod("Instance", "WorldToViewportPoint", function(_, p) return roblox.Vector3.new(0, 0, 1), true end)
roblox.implementMethod("Instance", "WorldToScreenPoint", function(_, p) return roblox.Vector3.new(0, 0, 1), true end)
roblox.implementMethod("Instance", "ViewportPointToRay", function() return { Origin = roblox.Vector3.zero, Direction = -roblox.Vector3.zAxis } end)
roblox.implementMethod("Instance", "ScreenPointToRay", function() return { Origin = roblox.Vector3.zero, Direction = -roblox.Vector3.zAxis } end)
roblox.implementMethod("Instance", "GetMouse", function() return { Hit = roblox.CFrame.new(), X = 0, Y = 0, Icon = "" } end)
roblox.implementMethod("Instance", "GetTextSize", function() return roblox.Vector2.new(100, 20) end)
roblox.implementMethod("Instance", "GetGuiInset", function() return roblox.Vector2.new(0, 36), roblox.Vector2.new(0, 0) end)
roblox.implementMethod("Instance", "AddItem", function() end)
roblox.implementMethod("Instance", "SetPrimaryPartCFrame", function() end)
roblox.implementMethod("Instance", "GetBoundingBox", function() return roblox.CFrame.new(), roblox.Vector3.one end)
roblox.implementMethod("Instance", "GetExtentsSize", function() return roblox.Vector3.one end)
pcall(roblox.implementProperty, "GuiObject", "AbsoluteSize", function() return roblox.Vector2.new(1280, 720) end, function() end)
pcall(roblox.implementProperty, "GuiBase2d", "AbsoluteSize", function() return roblox.Vector2.new(1280, 720) end, function() end)
pcall(roblox.implementProperty, "GuiBase2d", "AbsolutePosition", function() return roblox.Vector2.new(0, 0) end, function() end)
pcall(roblox.implementProperty, "Camera", "ViewportSize", function() return roblox.Vector2.new(1280, 720) end, function() end)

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
		UserSettings = UserSettings, DateTime = DateTime,
		tick = os.clock, os = os, Font = roblox.Font, Faces = roblox.Faces, Axes = roblox.Axes,
	}, { __index = _G })
end


-- Lune parts only know Position once it has been written: mirror CFrame into it.
local function syncPositions()
	for _, d in Workspace:GetDescendants() do
		if d:IsA("BasePart") and not pcall(function() return d.Position end) then
			pcall(function() d.Position = d.CFrame.Position end)
		end
	end
end

-- Server side the client expects: remotes and the replicated Match folder.
-- Create every remote like the server would (Remotes.createAll is server-only).
simulateServer = true
local serverRemotes = luau.load(ReplicatedStorage.Shared.Net.Remotes.Source, { debugName = "Remotes(server)", environment = env(ReplicatedStorage.Shared.Net.Remotes) })()
serverRemotes.createAll()
simulateServer = false
local Remotes = load(ReplicatedStorage.Shared.Net.Remotes)
local match = Instance.new("Folder")
match.Name = "Match"
match.Parent = ReplicatedStorage
local function setAttr(inst, k, v)
	inst:SetAttribute(k, v)
	sig(inst, "Attr_" .. k):Fire()
	sig(inst, "AttributeChanged"):Fire(k)
end
setAttr(match, "Phase", "Lobby")
setAttr(match, "Mode", "Invasion")
setAttr(match, "PhaseEndsAt", 0)
local objectives = Instance.new("Folder")
objectives.Name = "Objectives"
objectives.Parent = match
setAttr(player, "Team", "Pathogen")
setAttr(player, "SettingsLoaded", true)

-- Map: build the lobby map module the way MapService does, so map-reading controllers find parts.
local mapFolder = Instance.new("Folder")
mapFolder.Name = "Map"
mapFolder.Parent = Workspace
local Maps = game:GetService("ServerScriptService").Server.Maps
local okMap, mapErr = pcall(function()
	load(Maps.VesselHub).build(mapFolder)
end)
mapFolder:SetAttribute("MapName", "VesselHub")
print("lobby map:", okMap, mapErr or "")

syncPositions()

-- Run the client bootstrap.
local main = game:GetService("StarterPlayer").StarterPlayerScripts.Client.Main
local ok, err = pcall(function()
	luau.load(main.Source, { debugName = "Main.client", environment = env(main) })()
end)
print("boot:", ok, err)


-- Frame driver (render step bindings + signals).
local frames = 0
task.spawn(function()
	while true do
		local dt = task.wait(1 / 30)
		frames += 1
		syncPositions()
		for name, fn in renderSteps do
			local okStep, stepErr = pcall(fn, dt)
			if not okStep then
				handlerErrors += 1
				print("ERROR in render step", name, stepErr)
				renderSteps[name] = nil
			end
		end
		for _, ev in { "PreRender", "RenderStepped", "Heartbeat", "PreSimulation" } do
			sig(RunService, ev):Fire(dt)
		end
		sig(RunService, "Stepped"):Fire(os.clock(), dt)
	end
end)

local function spawnCharacter()
	local model = Instance.new("Model")
	model.Name = player.Name
	local hum = Instance.new("Humanoid"); hum.Parent = model
	hum.RigType = roblox.Enum.HumanoidRigType.R15
	hum.MaxHealth = 100; hum.Health = 100
	hum:SetAttribute("BaseHipHeight", 2)
	hum.Jump = false
	hum.Sit = false
	hum.HipHeight = 2
	hum.WalkSpeed = 16
	local root = Instance.new("Part"); root.Name = "HumanoidRootPart"; root.CFrame = roblox.CFrame.new(0, 5, 170); root.Size = roblox.Vector3.new(2, 2, 1); root.Parent = model
	for _, n in { "Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm", "LeftHand", "RightHand", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot" } do
		local p = Instance.new("Part"); p.Name = n; p.CFrame = roblox.CFrame.new(0, 5, 170); p.Size = roblox.Vector3.new(1, 1, 1); p.Parent = model
	end
	-- R15 joints: Motor6D (classic) or AnimationConstraint (Avatar Joint Upgrade, RIG=aju).
	local JOINTS = {
		{ "Root", "HumanoidRootPart", "LowerTorso" }, { "Waist", "LowerTorso", "UpperTorso" },
		{ "Neck", "UpperTorso", "Head" }, { "LeftHip", "LowerTorso", "LeftUpperLeg" },
		{ "RightHip", "LowerTorso", "RightUpperLeg" }, { "LeftKnee", "LeftUpperLeg", "LeftLowerLeg" },
		{ "RightKnee", "RightUpperLeg", "RightLowerLeg" }, { "LeftAnkle", "LeftLowerLeg", "LeftFoot" },
		{ "RightAnkle", "RightLowerLeg", "RightFoot" }, { "LeftShoulder", "UpperTorso", "LeftUpperArm" },
		{ "RightShoulder", "UpperTorso", "RightUpperArm" }, { "LeftElbow", "LeftUpperArm", "LeftLowerArm" },
		{ "RightElbow", "RightUpperArm", "RightLowerArm" },
	}
	for _, j in JOINTS do
		local p0, p1 = model:FindFirstChild(j[2]), model:FindFirstChild(j[3])
		if process.env.RIG == "aju" then
			local a0 = Instance.new("Attachment"); a0.Name = j[1] .. "RigAttachment"; a0.Parent = p0
			local a1 = Instance.new("Attachment"); a1.Name = j[1] .. "RigAttachment"; a1.Parent = p1
			local c = Instance.new("AnimationConstraint"); c.Name = j[1]; c.Attachment0 = a0; c.Attachment1 = a1; c.Parent = p1
		else
			local m = Instance.new("Motor6D"); m.Name = j[1]; m.Part0 = p0; m.Part1 = p1
			m.C0 = roblox.CFrame.new(0, 0.5, 0); m:SetAttribute("BaseC0", m.C0); m.Parent = p1
		end
	end
	model.PrimaryPart = root
	model.Parent = Workspace
	syncPositions()
	player.Character = model
	sig(player, "CharacterAdded"):Fire(model)
	return model
end

local checks, failed = 0, 0
local function expect(label, condition)
	checks += 1
	if not condition then failed += 1 end
	print(if condition then "  ok  " else "  FAIL", label)
end

local function notify(kind, payload)
	sig(Remotes.event("Notify"), "OnClientEvent"):Fire(kind, payload)
end
local function phase(name, duration)
	setAttr(match, "PhaseEndsAt", if duration then os.clock() + duration else 0)
	setAttr(match, "Phase", name)
	print("PHASE", name)
end

local Loader = load(ReplicatedStorage.Shared.Util.Loader)
task.wait(1)
spawnCharacter()
task.wait(1)
for _, name in { "CameraController", "MovementController", "HudController", "TransitionController", "SettingsController", "WeaponController" } do
	expect(`{name} loaded`, pcall(Loader.get, name))
end
expect("HUD built in PlayerGui", #playerGui:GetChildren() > 3)
print("  title active:", Loader.get("TitleController"):IsActive(), "cinematics setting:", Loader.get("SettingsController"):Get("StageCinematics"))
-- Stage 1
mapFolder:SetAttribute("Focus", roblox.Vector3.new(0, 0, 70))
setAttr(match, "StageTitle", "STAGE 1 — THE SKIN")
setAttr(match, "StageSubtitle", "Breach the epidermis")
phase("StageIntro", 3)
spawnCharacter()
notify("StageStart", { Index = 1, Count = 3, Title = "STAGE 1 — THE SKIN", Subtitle = "Breach the epidermis" })
task.wait(3.5)
phase("Stage", 60)
do
	-- The procedural pose must actually move the joints (idle sway at least).
	local function jointValue(name)
		local character = player.Character
		for _, d in character:GetDescendants() do
			if d.Name == name and (d:IsA("Motor6D") or d:IsA("AnimationConstraint")) then
				return if d:IsA("Motor6D") then d.C0 else d.Transform
			end
		end
		return nil
	end
	local before = jointValue("Waist")
	task.wait(0.8)
	local after = jointValue("Waist")
	expect(`pose layer drives the joints ({process.env.RIG or "motor6d"} rig)`, before ~= nil and after ~= nil and before ~= after)
end
notify("ObjectiveCaptured", { Index = 1, Name = "Hair Follicle", Kind = "Capture" })
task.wait(1)
notify("StageWon", { Index = 1, Title = "STAGE 1 — THE SKIN", NextTitle = "STAGE 2 — THE NOSE", NextSubtitle = "Push through", NextMap = "NostrilStage" })
phase("StageTransition", 4)
task.wait(1.5)
expect("breach tunnel scene built during StageTransition", Workspace:FindFirstChild("BreachScene") ~= nil)
expect("breach overlay shown", playerGui:FindFirstChild("BreachCinematic") ~= nil)
task.wait(3)
expect("breach scene cleaned up after the flash", Workspace:FindFirstChild("BreachScene") == nil)
phase("StageIntro", 3)
spawnCharacter()
task.wait(0.6)
expect("intro flyover overlay shown on StageIntro", playerGui:FindFirstChild("StageFlyover") ~= nil)
task.wait(2.9)
expect("flyover finished (camera back to the player)", not Loader.get("TransitionController"):IsPlaying())
phase("Stage", 60)
task.wait(1)
notify("MatchEnd", { Winner = "Pathogen", Reason = "The host has fallen", Cinematic = true })
phase("End", 8)
task.wait(2)
expect("host-defeat cinematic playing", Loader.get("CinematicController"):IsPlaying())
task.wait(8)
phase("Lobby", 20)
task.wait(1)

local controllers = 0
for _, d in game:GetService("StarterPlayer").StarterPlayerScripts.Client:GetDescendants() do
	if d:IsA("ModuleScript") and string.sub(d.Name, -10) == "Controller" then controllers += 1 end
end
print(`SUMMARY frames={frames} controllers={controllers} handlerErrors={handlerErrors} checks={checks} failed={failed}`)
process.exit(0)
