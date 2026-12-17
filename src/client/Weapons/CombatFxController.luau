--!strict
--[[
	CombatFxController (ModuleScript, StarterPlayerScripts.Client.Weapons.CombatFxController)
	Auto-loaded. Draws what OTHER players do and everything the server simulates:
	  * ShotFx       tracers + impacts + muzzle flash from another player's weapon world model
	  * ProjectileFx cosmetic copies of server projectiles (same Ballistics integration),
	                 explosions, lingering zones
	  * Revealed     outlines characters whose RevealedTo attribute names the local team

	API (used by WeaponController for client-side prediction):
		CombatFxController:PredictProjectile(seq, weaponId, origin, velocity, visualOrigin)
			Spawns the local player's own projectile immediately; the matching server
			"spawn" event (same seq) adopts it instead of drawing a second copy.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)
local Ballistics = require(Shared.Weapons.Ballistics)
local WeaponRegistry = require(Shared.Weapons.WeaponRegistry)
local Ultimates = require(Shared.Weapons.Ultimates)
local Melee = require(Shared.Weapons.Melee)
local GrenadeWarning = require(script.Parent.GrenadeWarning)
local SoundLibrary = require(Shared.Weapons.SoundLibrary)
local CombatFx = require(script.Parent.CombatFx)

local localPlayer = Players.LocalPlayer

local CombatFxController = { Priority = 60 }

type Visual = {
	part: BasePart,
	state: Ballistics.ProjectileState,
	visualOffset: Vector3, -- shrinks to zero so a muzzle-spawned visual merges onto the true path
	dieAt: number,
	stuck: boolean,
	danger: { radius: number, explodesAt: number, fuse: number }?, -- thrown grenades (GrenadeWarning)
}

local visuals: { [number]: Visual } = {} -- by server id
local predicted: { [number]: Visual } = {} -- by local seq

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

local function refreshParams()
	local exclude: { Instance } = { CombatFx.folder }
	local camera = Workspace.CurrentCamera
	if camera then
		table.insert(exclude, camera)
	end
	if localPlayer.Character then
		table.insert(exclude, localPlayer.Character)
	end
	params.FilterDescendantsInstances = exclude
end

local function newVisual(
	weaponId: string,
	origin: Vector3,
	velocity: Vector3,
	child: boolean?,
	visualOrigin: Vector3?
): Visual?
	local def = WeaponRegistry.get(weaponId)
	if not def or not def.projectile then
		return nil
	end
	local spec = def.projectile
	local part = CombatFx.projectile(weaponId, child)
	part.CFrame = CFrame.new(visualOrigin or origin)
	return (
		{
			part = part,
			state = {
				position = origin,
				velocity = velocity,
				gravityScale = spec.gravityScale,
				radius = if child then 0.3 else spec.radius,
				bouncesLeft = if child then 3 else spec.bounces or 0,
				bounceDamping = spec.bounceDamping or 0.45,
				explodeOnImpact = if child then false else spec.explodeOnImpact ~= false,
				age = 0,
			},
			visualOffset = (visualOrigin or origin) - origin,
			dieAt = os.clock() + (spec.lifetime or 6) + 1,
			stuck = false,
			danger = if def.kind == "Throwable"
					and not child
					and spec.explosion
					and spec.fuse
				then { radius = spec.explosion.radius, explodesAt = os.clock() + spec.fuse, fuse = spec.fuse }
				else nil,
		} :: any
	) :: Visual
end

local function removeVisual(v: Visual?)
	if v then
		v.part:Destroy()
	end
end

function CombatFxController:PredictProjectile(
	seq: number,
	weaponId: string,
	origin: Vector3,
	velocity: Vector3,
	visualOrigin: Vector3
)
	local v = newVisual(weaponId, origin, velocity, false, visualOrigin)
	if v then
		predicted[seq] = v
		-- drop the prediction if the server never confirms it (rejected shot)
		task.delay(1.5, function()
			if predicted[seq] == v then
				predicted[seq] = nil
				removeVisual(v)
			end
		end)
	end
end

-- shooter is a Player, or a bot Model (BotService)
local function muzzleOf(shooter: Instance?): Attachment?
	local character: Instance? = nil
	if shooter and shooter:IsA("Player") then
		character = shooter.Character
	elseif shooter and shooter:IsA("Model") then
		character = shooter
	end
	local model = character and character:FindFirstChild("WeaponWorldModel")
	local handle = model and model:FindFirstChild("Handle")
	return handle and handle:FindFirstChild("Muzzle") :: Attachment?
end

-- Per-shooter round counter so "tracer every Nth round" weapons stay consistent per gun.
local roundCounts: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local function roundCounter(shooter: any): number
	local n = (roundCounts[shooter] or 0) + 1
	roundCounts[shooter] = n
	return n
end

local function onShotFx(shooter: Instance, weaponId: string, origin: Vector3, endpoints: { Vector3 })
	if shooter == localPlayer then
		return
	end
	local def = WeaponRegistry.get(weaponId)
	if not def then
		return
	end
	local muzzle = muzzleOf(shooter)
	local from = if muzzle then muzzle.WorldPosition else origin
	-- far-away fights: skip the per-pellet effects entirely (the sound/flash still plays when near)
	local nearShooter = CombatFx.near(from, 600)
	local nearImpact = CombatFx.near(endpoints[1] or from, 600)
	if not nearShooter and not nearImpact then
		return
	end
	local muzzleCf = if muzzle
		then muzzle.WorldCFrame
		else CFrame.lookAt(origin, endpoints[1] or origin + Vector3.zAxis)
	if muzzle then
		SoundLibrary.play(def.audio and def.audio.fire, muzzle.Parent)
	end
	CombatFx.shot(weaponId, muzzleCf, endpoints, nil, nil, roundCounter(shooter))
end

local function onProjectileFx(action: string, data: any)
	if action == "spawn" then
		if data.owner == localPlayer and data.seq and predicted[data.seq] then
			visuals[data.id] = predicted[data.seq]
			predicted[data.seq] = nil
			return
		end
		local origin = data.origin
		local visualOrigin = nil
		if not data.child then
			local muzzle = muzzleOf(data.owner)
			visualOrigin = if muzzle then muzzle.WorldPosition else nil
			local def = WeaponRegistry.get(data.weaponId)
			if muzzle and def then
				CombatFx.muzzleFlash(muzzle.WorldCFrame, def.visual.glow, 1.5)
				SoundLibrary.play(def.audio and def.audio.fire, muzzle.Parent)
			end
		end
		local v = newVisual(data.weaponId, origin, data.velocity, data.child, visualOrigin)
		if v then
			visuals[data.id] = v
		end
	elseif action == "explode" then
		local v = visuals[data.id]
		visuals[data.id] = nil
		removeVisual(v)
		CombatFx.explosionFor(data.weaponId, data.position, data.radius, data.child)
		local def = WeaponRegistry.get(data.weaponId)
		local anchor = Instance.new("Attachment")
		anchor.WorldPosition = data.position
		anchor.Parent = Workspace.Terrain
		SoundLibrary.play(def and def.audio and def.audio.explode or "Explosion", anchor)
		task.delay(4, function()
			anchor:Destroy()
		end)
		-- camera shake scaled by distance
		local ok, camera = pcall(Loader.get, "CameraController")
		if ok and camera and camera.Kick then
			local eye = Workspace.CurrentCamera.CFrame.Position
			local dist = (eye - data.position).Magnitude
			local strength = math.clamp(1 - dist / (data.radius * 4), 0, 1) * (if data.child then 0.4 else 1)
			if strength > 0 then
				camera:Kick(
					(math.random() - 0.3) * 4 * strength,
					(math.random() - 0.5) * 3 * strength,
					(math.random() - 0.5) * 4 * strength
				)
			end
		end
	elseif action == "end" then
		local v = visuals[data.id]
		visuals[data.id] = nil
		removeVisual(v)
	elseif action == "zone" then
		CombatFx.zone(data)
	end
end

local function stepVisual(v: Visual, dt: number): boolean
	if os.clock() > v.dieAt then
		return false
	end
	if not v.stuck then
		local result = Ballistics.stepProjectile(v.state, dt, params)
		if result.hit then
			v.stuck = true -- wait for the server's explode event
		end
	end
	v.visualOffset *= math.exp(-dt * 12)
	v.part.CFrame = CFrame.new(v.state.position + v.visualOffset)
	return true
end

-- ===== reveal outlines (Opsonized / traps) =====
local highlights: { [Model]: Highlight } = {}

local function updateReveal(character: Model)
	local myTeam = localPlayer:GetAttribute("Team")
	local revealed = character:GetAttribute("RevealedTo")
	local should = revealed ~= nil and revealed == myTeam and character ~= localPlayer.Character
	local existing = highlights[character]
	if should and not existing then
		local h = Instance.new("Highlight")
		h.Name = "RevealHighlight"
		h.FillTransparency = 0.8
		h.OutlineColor = Color3.fromRGB(255, 70, 70)
		h.FillColor = Color3.fromRGB(255, 70, 70)
		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		h.Adornee = character
		h.Parent = CombatFx.folder
		highlights[character] = h
	elseif not should and existing then
		existing:Destroy()
		highlights[character] = nil
	end
end

-- Self-buff glow (Mutated / Boosted) is visible to everyone: it is the counterplay cue.
local glows: { [Model]: Highlight } = {}
local GLOW_STATUSES = { "Status_Mutated", "Status_Boosted" }

local function updateGlow(character: Model)
	local color: Color3? = nil
	if character:GetAttribute("Status_Mutated") then
		color = Color3.fromRGB(255, 80, 200)
	elseif character:GetAttribute("Status_Boosted") then
		color = Color3.fromRGB(255, 220, 90)
	end
	local existing = glows[character]
	if color and not existing then
		local h = Instance.new("Highlight")
		h.Name = "StatusGlow"
		h.FillColor = color
		h.OutlineColor = color
		h.FillTransparency = 0.7
		h.OutlineTransparency = 0.3
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Adornee = character
		h.Parent = CombatFx.folder
		glows[character] = h
	elseif color and existing then
		existing.FillColor = color
		existing.OutlineColor = color
	elseif not color and existing then
		existing:Destroy()
		glows[character] = nil
	end
end

-- Hit reaction (brief red flash) and team-specific death burst, visible to everyone.
-- Roblox renders at most 31 Highlights, so flashes are capped and only for nearby targets.
local activeFlashes = 0
local MAX_FLASHES = 6
local function flash(character: Model)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if activeFlashes >= MAX_FLASHES or not root or not CombatFx.near(root.Position, 200) then
		return
	end
	activeFlashes += 1
	local h = Instance.new("Highlight")
	h.FillColor = Color3.fromRGB(255, 60, 60)
	h.FillTransparency = 0.55
	h.OutlineTransparency = 1
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Adornee = character
	h.Parent = CombatFx.folder
	task.delay(0.08, function()
		h:Destroy()
		activeFlashes -= 1
	end)
end

local function watchHealth(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	local last = humanoid.Health
	humanoid.HealthChanged:Connect(function(health)
		if health < last - 0.5 and health > 0 and character ~= localPlayer.Character then
			flash(character)
		end
		last = health
	end)
	humanoid.Died:Once(function()
		CombatFx.elimination(character, character:GetAttribute("Team") :: string?)
	end)
end

-- Cannon charge glow on the third-person weapon.
local function watchCharging(character: Model)
	character:GetAttributeChangedSignal("Charging"):Connect(function()
		local model = character:FindFirstChild("WeaponWorldModel")
		local handle = model and model:FindFirstChild("Handle")
		if not handle then
			return
		end
		local light = handle:FindFirstChild("ChargeLight") :: PointLight?
		if character:GetAttribute("Charging") then
			if not light then
				local def = WeaponRegistry.get(character:GetAttribute("EquippedWeapon"))
				local l = Instance.new("PointLight")
				l.Name = "ChargeLight"
				l.Color = if def then def.visual.glow else Color3.new(1, 1, 1)
				l.Range = 12
				l.Brightness = 4
				l.Parent = handle
			end
		elseif light then
			light:Destroy()
		end
	end)
end

local function watchCharacter(character: Model)
	task.spawn(watchHealth, character)
	watchCharging(character)
	for _, attr in GLOW_STATUSES do
		character:GetAttributeChangedSignal(attr):Connect(function()
			updateGlow(character)
		end)
	end
	character:GetAttributeChangedSignal("RevealedTo"):Connect(function()
		updateReveal(character)
	end)
	character.AncestryChanged:Connect(function()
		if not character.Parent and highlights[character] then
			highlights[character]:Destroy()
			highlights[character] = nil
		end
		if not character.Parent and glows[character] then
			glows[character]:Destroy()
			glows[character] = nil
		end
	end)
	updateReveal(character)
end

function CombatFxController:Start()
	Remotes.unreliable(Remotes.Names.ShotFx).OnClientEvent:Connect(onShotFx)
	Remotes.event(Remotes.Names.ProjectileFx).OnClientEvent:Connect(onProjectileFx)
	Remotes.event(Remotes.Names.UltimateUse).OnClientEvent:Connect(function(ultId: any, position: any)
		if typeof(position) ~= "Vector3" then
			return
		end
		for _, ult in Ultimates.ByFaction do
			if ult.id == ultId then
				CombatFx.ultimate(position, ult.radius, ult.color, ult.accent)
				SoundLibrary.play("Explosion", nil)
			end
		end
	end)

	Remotes.event(Remotes.Names.MeleeAttack).OnClientEvent:Connect(function(attacker: any, meleeId: any, hit: any)
		local def = if type(meleeId) == "string" then Melee.ById[meleeId] else nil
		if not def or typeof(attacker) ~= "Instance" or not attacker:IsA("Model") then
			return
		end
		CombatFx.melee(attacker, if typeof(hit) == "Vector3" then hit else nil, def.color, def.accent)
		local root = attacker:FindFirstChild("HumanoidRootPart")
		if root then
			SoundLibrary.play(if typeof(hit) == "Vector3" then "MeleeHit" else "MeleeSwing", root)
		end
	end)

	local dangers: { GrenadeWarning.Danger } = {}
	local warningShown = false
	RunService.RenderStepped:Connect(function(dt)
		if next(visuals) == nil and next(predicted) == nil then
			if warningShown then
				warningShown = false
				GrenadeWarning.update({})
			end
			return
		end
		refreshParams()
		for id, v in visuals do
			if not stepVisual(v, dt) then
				visuals[id] = nil
				removeVisual(v)
			end
		end
		for seq, v in predicted do
			if not stepVisual(v, dt) then
				predicted[seq] = nil
				removeVisual(v)
			end
		end
		table.clear(dangers)
		for _, group in { visuals, predicted } do
			for _, v in group do
				local d = v.danger
				if d then
					table.insert(dangers, {
						position = v.part.Position,
						radius = d.radius,
						explodesAt = d.explodesAt,
						fuse = d.fuse,
					})
				end
			end
		end
		if #dangers > 0 or warningShown then
			warningShown = #dangers > 0
			GrenadeWarning.update(dangers)
		end
	end)

	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(watchCharacter)
		if player.Character then
			watchCharacter(player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	local npcs = Workspace:WaitForChild("CombatNPCs", 10)
	if npcs then
		npcs.ChildAdded:Connect(function(c)
			if c:IsA("Model") then
				watchCharacter(c)
			end
		end)
		for _, c in npcs:GetChildren() do
			if c:IsA("Model") then
				watchCharacter(c)
			end
		end
	end
end

return CombatFxController
