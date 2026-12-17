--!strict
--[[
	WeaponController (ModuleScript, StarterPlayerScripts.Client.Weapons.WeaponController)
	Auto-loaded. Everything the local player does with a weapon:

	  Input      Mouse1 fire · Mouse2 aim (hold) · R reload · 1/2/wheel switch · G grenade
	             F ability · H inspect.  Gamepad: R2 fire · L2 aim · X reload · Y switch
	             R1 grenade · L1 ability.
	  Prediction ammo, fire rate, spread bloom, recoil, tracers and impacts happen instantly
	             on the client; the server re-checks every shot (WeaponService) and its
	             WeaponState snapshot is the truth we reconcile to.
	  Shots      hitscan: client raycasts each pellet (pellet rays come from a seed so the
	             server can regenerate them) and sends hit CLAIMS; the server validates.
	             projectiles: client sends aim + seed, draws a predicted copy, server simulates.
	  Feel       ADS blend (FOV + sensitivity via CameraController), recoil as real aim change
	             with partial recovery, viewmodel sway/bob/kick, sprint-to-fire delay,
	             movement-state spread, weapon speed multipliers via MovementController.

	Public API:
		WeaponController:GetHudState() -> table      (CombatHudController reads this each frame)
		WeaponController:GetEquippedDef() -> WeaponDef?
		WeaponController:IsAiming() -> boolean
		WeaponController:GetAbilityCooldown() -> (remaining, total)
		WeaponController.Fired: Signal(def)
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)
local Signal = require(Shared.Util.Signal)
local CameraConfig = require(Shared.Config.CameraConfig)
local MovementConfig = require(Shared.Config.MovementConfig)
local CombatConfig = require(Shared.Weapons.CombatConfig)
local WeaponRegistry = require(Shared.Weapons.WeaponRegistry)
local WeaponTypes = require(Shared.Weapons.WeaponTypes)
local Ballistics = require(Shared.Weapons.Ballistics)
local WeaponSkins = require(Shared.Weapons.WeaponSkins)
local Abilities = require(Shared.Weapons.Abilities)
local Ultimates = require(Shared.Weapons.Ultimates)
local Melee = require(Shared.Weapons.Melee)
local SoundLibrary = require(Shared.Weapons.SoundLibrary)
local Viewmodel = require(script.Parent.Viewmodel)
local CombatFx = require(script.Parent.CombatFx)

type WeaponDef = WeaponTypes.WeaponDef

local localPlayer = Players.LocalPlayer

local WeaponController = {
	Priority = 50,
	Fired = Signal.new(),
}

-- ===== state =====
type SlotState = { id: string, mag: number, reserve: number, reloading: boolean }

local inventory: {
	equipped: string,
	weapons: { [string]: SlotState },
	grenades: number,
	grenadeId: string?,
	ability: string?,
	faction: string,
} =
	{
		equipped = "Primary",
		weapons = {},
		grenades = 0,
		grenadeId = nil,
		ability = nil,
		faction = "Immune",
	}
local pendingSnapshot: any = nil
local lastSnapshot: any = nil
local equipRequest: { slot: string, at: number }? = nil

local current: { slot: string, def: WeaponDef, vm: any }? = nil
local seq = 0
local nextShot = 0
local triggerHeld = false
local semiQueuedAt = -math.huge
local burstRemaining = 0
local adsHeld = false
local adsAlpha = 0
local sprintAlpha = 0
local rayParamsCharacter: Model? = nil -- character the cached ray filter was built for
local WALL_CHECK_DISTANCE = 2.6 -- studs from the camera; roughly the viewmodel's reach
local airFallSpeed = 0 -- deepest fall speed this airtime (viewmodel landing dip)
local wasAirborne = false
local bloom = 0
local equipStart = 0
local inspectStart: number? = nil
local meleeStart: number? = nil
local meleeReadyAt = 0
local meleeLockUntil = 0
local chargeStart: number? = nil
local lastShotTime = -math.huge
local lastSprintTime = -math.huge
local recoilDebt = 0
local reloadStart = 0
local reloadDuration = 0
local lastAimSent = false
local abilityReadyAt = 0
local mouseDelta = Vector2.zero
local nextThrow = 0

local remotes: { [string]: any } = {}
local camera: any = nil
local movement: any = nil

local function getSystem(name: string): any
	local ok, system = pcall(Loader.get, name)
	return if ok then system else nil
end

-- Player setting "AimSensitivity" (foundation SettingsController, 0.2..2, default 1).
local settingsSystem: any = nil
local function aimSensitivity(): number
	if not settingsSystem then
		settingsSystem = getSystem("SettingsController")
	end
	if settingsSystem and settingsSystem.Get then
		local ok, value = pcall(settingsSystem.Get, settingsSystem, "AimSensitivity")
		if ok and type(value) == "number" then
			return math.clamp(value, 0.05, 5)
		end
	end
	return 1
end

local function character(): Model?
	return localPlayer.Character
end

local function isAlive(): boolean
	local c = character()
	local h = c and c:FindFirstChildOfClass("Humanoid")
	return h ~= nil and h.Health > 0
end

local function slotState(): SlotState?
	return if current then inventory.weapons[current.slot] else nil
end

local function movementState(): any
	if movement then
		return movement:GetState()
	end
	return {
		Stance = "Stand",
		IsSprinting = false,
		IsSliding = false,
		IsAirborne = false,
		IsMantling = false,
		IsClimbing = false,
		IsDiving = false,
		Speed = 0,
		Lean = 0,
	}
end

local function lookCFrame(): CFrame
	if camera and camera.GetLookCFrame then
		return camera:GetLookCFrame()
	end
	return Workspace.CurrentCamera.CFrame
end

-- ===== equip / viewmodel =====

local function clearOverrides()
	if camera then
		camera:SetFovOverride("ADS", nil)
		camera:SetSensitivityMultiplier("ADS", nil)
	end
	if movement then
		movement:SetSprintBlocked("ADS", false)
		movement:SetSprintBlocked("Fire", false)
	end
end

local function destroyViewmodel()
	if current and current.vm then
		current.vm:Destroy()
	end
	current = nil
	adsAlpha = 0
	chargeStart = nil
	clearOverrides()
end

local function equip(slot: string, notifyServer: boolean)
	local s = inventory.weapons[slot]
	if not s then
		return
	end
	local def = WeaponRegistry.get(s.id)
	if not def then
		return
	end
	if current and current.slot == slot and current.def.id == def.id then
		return
	end
	destroyViewmodel()
	local skinId = localPlayer:GetAttribute(WeaponSkins.attribute(def.id))
	current = {
		slot = slot,
		def = def,
		vm = Viewmodel.new(def, inventory.faction, if type(skinId) == "string" then skinId else nil),
	}
	inventory.equipped = slot
	equipStart = os.clock()
	nextShot = math.max(nextShot, equipStart + def.handling.equipTime)
	bloom = 0
	burstRemaining = 0
	inspectStart = nil
	s.reloading = false
	SoundLibrary.play("Equip", nil)
	if notifyServer then
		equipRequest = { slot = slot, at = os.clock() }
		remotes.action:FireServer("equip", slot)
	end
end

local function applySnapshot(snapshot: any)
	inventory.weapons = snapshot.weapons
	inventory.grenades = snapshot.grenades
	inventory.grenadeId = snapshot.grenadeId
	inventory.ability = snapshot.ability
	inventory.faction = snapshot.faction
	local slot = snapshot.equipped
	-- A snapshot sent before the server saw our switch request must not flip us back.
	if
		equipRequest
		and os.clock() - equipRequest.at < 0.75
		and slot ~= equipRequest.slot
		and snapshot.weapons[equipRequest.slot]
	then
		slot = equipRequest.slot
	end
	if not current or current.slot ~= slot or current.def.id ~= snapshot.weapons[slot].id then
		equip(slot, false)
	end
	local s = slotState()
	if s and not s.reloading then
		reloadDuration = 0
	end
end

-- ===== spread / recoil =====

local function stanceKey(state: any): string
	if state.IsAirborne then
		return "Airborne"
	end
	return state.Stance or "Stand"
end

local function currentSpread(def: WeaponDef, state: any): number
	local base = def.spread.hip + (def.spread.ads - def.spread.hip) * adsAlpha
	local speedFrac = math.clamp(state.Speed / MovementConfig.WalkSpeed, 0, 1)
	local moving = def.spread.moving * speedFrac * (1 - adsAlpha * 0.6)
	local mult = (CombatConfig.MovementSpread :: any)[stanceKey(state)] or 1
	return math.min(base + bloom + moving, def.spread.max + def.spread.moving) * mult
end

local function applyRecoil(def: WeaponDef)
	local r = def.recoil
	local adsScale = 1 + (r.adsMultiplier - 1) * adsAlpha
	local state = movementState()
	local stance = if state.Stance == "Prone" then 0.6 elseif state.Stance == "Crouch" then 0.85 else 1
	local vertical = r.vertical * adsScale * stance * (0.9 + math.random() * 0.2)
	local horizontal = (math.random() * 2 - 1) * r.horizontal * adsScale * stance
	if camera then
		camera:AddRecoil(vertical, horizontal)
		camera:Kick(vertical * 0.35, horizontal * 0.3, horizontal * 0.6)
	end
	recoilDebt += vertical * 0.7
	if current then
		current.vm:Kick(r.kick, adsAlpha)
	end
end

-- ===== firing =====

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function refreshRayParams()
	local exclude: { Instance } = { CombatFx.folder, Workspace.CurrentCamera }
	local c = character()
	if c then
		table.insert(exclude, c)
	end
	local serverFx = Workspace:FindFirstChild("CombatFx")
	if serverFx then
		table.insert(exclude, serverFx)
	end
	rayParams.FilterDescendantsInstances = exclude
end

local function startReload()
	local s = slotState()
	if not current or not s or s.reloading or s.mag >= current.def.ammo.magazine or s.reserve <= 0 then
		return
	end
	local ammo = current.def.ammo
	s.reloading = true
	reloadStart = os.clock()
	reloadDuration = if ammo.shellReload
		then ammo.shellReload
		elseif s.mag == 0 then ammo.emptyReloadTime or ammo.reloadTime
		else ammo.reloadTime
	inspectStart = nil
	chargeStart = nil
	remotes.action:FireServer("reload")
	SoundLibrary.play(current.def.audio and current.def.audio.reload, nil)
end

local function canFire(now: number): boolean
	if not current or not isAlive() then
		return false
	end
	local s = slotState()
	if not s then
		return false
	end
	if s.reloading and not current.def.ammo.shellReload then
		return false
	end
	if now < nextShot or now < meleeLockUntil then
		return false
	end
	local state = movementState()
	if state.IsSprinting or state.IsMantling or state.IsClimbing or state.IsDiving then
		return false -- hands are busy (foundation: climbing / dive added)
	end
	local sprintOut = current.def.handling.sprintOutTime or CombatConfig.SprintToFireDelay
	if now - lastSprintTime < sprintOut then
		return false
	end
	return true
end

local function fireOnce(now: number)
	local cur = current
	local s = slotState()
	if not cur or not s then
		return
	end
	local def = cur.def
	if s.mag <= 0 then
		SoundLibrary.play("DryFire", nil)
		triggerHeld = triggerHeld and def.fire.mode == "Auto"
		burstRemaining = 0
		if s.reserve > 0 then
			startReload()
		end
		nextShot = now + 0.25
		return
	end
	if s.reloading then
		s.reloading = false -- shell reload interrupted by firing (server does the same)
	end

	local state = movementState()
	local spread = currentSpread(def, state)
	local look = lookCFrame()
	local origin = look.Position
	local aim = look.LookVector
	seq += 1
	local seed = math.random(1, 2 ^ 30)
	local muzzle = cur.vm:MuzzleCFrame()

	s.mag -= 1
	lastShotTime = now
	inspectStart = nil

	if def.kind == "Projectile" then
		local dir = Ballistics.pelletDirections(aim, spread, 1, seed)[1]
		local velocity = dir * (def.projectile :: any).speed
		remotes.fire:FireServer({ id = def.id, seq = seq, origin = origin, aim = aim, spread = spread, seed = seed })
		local fx = getSystem("CombatFxController")
		if fx then
			fx:PredictProjectile(seq, def.id, origin, velocity, muzzle.Position)
		end
	else
		refreshRayParams()
		local dirs = Ballistics.pelletDirections(aim, spread, def.damage.pellets, seed)
		local hits = {}
		local reach = def.damage.maxRange
		local endpoints, normals, flesh = {}, {}, {}
		for i, dir in dirs do
			local result = Workspace:Raycast(origin, dir * reach, rayParams)
			local endpoint = if result then result.Position else origin + dir * math.min(reach, 1000)
			endpoints[i] = endpoint
			normals[i] = if result then result.Normal else -dir
			flesh[i] = false
			if result then
				local hitCharacter = Ballistics.characterFromPart(result.Instance)
				if hitCharacter then
					table.insert(hits, { i = i, part = result.Instance, pos = result.Position })
					flesh[i] = true
				elseif Ballistics.objectKind(result.Instance) then
					table.insert(hits, { i = i, part = result.Instance, pos = result.Position })
				end
			end
		end
		CombatFx.shot(def.id, muzzle, endpoints, normals, flesh, seq)
		remotes.fire:FireServer({
			id = def.id,
			seq = seq,
			origin = origin,
			aim = aim,
			spread = spread,
			seed = seed,
			hits = hits,
		})
	end

	if def.kind == "Projectile" then
		CombatFx.muzzleFlash(muzzle, def.visual.glow, if def.category == "Cannon" then 1.6 else 1)
	end
	SoundLibrary.play(def.audio and def.audio.fire, nil)
	applyRecoil(def)
	bloom = math.min(bloom + def.spread.perShot, def.spread.max)

	local interval = WeaponRegistry.fireInterval(def)
	if def.fire.mode == "Burst" then
		burstRemaining -= 1
		if burstRemaining > 0 then
			nextShot = now + WeaponRegistry.burstInterval(def)
		else
			nextShot = now + interval
		end
	else
		nextShot = if now - nextShot < interval then nextShot + interval else now + interval
	end
	WeaponController.Fired:Fire(def)

	if s.mag <= 0 and s.reserve > 0 then
		task.delay(0.15, startReload)
	end
end

local function updateTrigger(now: number)
	if not current then
		return
	end
	local def = current.def
	local mode = def.fire.mode
	if mode == "Charge" then
		return -- handled on press/release
	end
	if mode == "Burst" then
		if burstRemaining > 0 and canFire(now) then
			fireOnce(now)
		end
		return
	end
	if mode == "Auto" then
		if triggerHeld and canFire(now) then
			fireOnce(now)
		end
		return
	end
	-- Semi: one shot per press, buffered briefly so early clicks still count
	if now - semiQueuedAt < 0.15 and canFire(now) then
		semiQueuedAt = -math.huge
		fireOnce(now)
	end
end

local function onTrigger(down: boolean)
	local now = os.clock()
	triggerHeld = down
	if not current then
		return
	end
	local def = current.def
	local state = movementState()
	if down and state.IsSprinting and movement then
		-- pressing fire while sprinting drops out of sprint (fires after the sprint-out delay)
		movement:SetSprintBlocked("Fire", true)
		task.delay(0.3, function()
			if not triggerHeld and movement then
				movement:SetSprintBlocked("Fire", false)
			end
		end)
	end
	if not down and movement then
		movement:SetSprintBlocked("Fire", false)
	end

	if def.fire.mode == "Charge" then
		local s = slotState()
		if down then
			if s and s.mag > 0 and not s.reloading and now >= nextShot then
				chargeStart = now
				remotes.action:FireServer("charge")
				SoundLibrary.play(def.audio and def.audio.charge, nil)
			elseif s and s.mag <= 0 then
				fireOnce(now) -- dry fire + auto reload
			end
		elseif chargeStart then
			local need = (def.fire.chargeTime or 0) * (def.fire.minCharge or 1)
			if now - chargeStart >= need and canFire(now) then
				fireOnce(now)
			else
				remotes.action:FireServer("cancel")
			end
			chargeStart = nil
		end
		return
	end
	if down then
		if def.fire.mode == "Burst" then
			if burstRemaining <= 0 then
				burstRemaining = def.fire.burstCount or 3
			end
		elseif def.fire.mode == "Semi" then
			semiQueuedAt = now
		end
	end
end

local function throwGrenade()
	local now = os.clock()
	if not isAlive() or inventory.grenades <= 0 or now < nextThrow then
		return
	end
	local look = lookCFrame()
	nextThrow = now + 0.8
	inventory.grenades -= 1
	remotes.throw:FireServer(look.Position, look.LookVector)
	if current then
		current.vm:Kick(0.3, 0)
	end
	if camera then
		camera:Kick(-2, 0, 2)
	end
end

local function useAbility()
	local id = inventory.ability
	if not id or not isAlive() then
		return
	end
	local def = Abilities[id]
	if not def or os.clock() < abilityReadyAt then
		return
	end
	remotes.ability:FireServer(id)
end

local function switchWeapon(direction: number?)
	if not isAlive() then
		return
	end
	local target = if inventory.equipped == "Primary" then "Secondary" else "Primary"
	if direction == 1 then
		target = "Primary"
	elseif direction == 2 then
		target = "Secondary"
	end
	if target ~= inventory.equipped then
		equip(target, true)
	end
end

-- Quick melee: server picks the target (MeleeService); the client animates and locks fire.
local function quickMelee()
	local now = os.clock()
	local def = Melee.forFaction(localPlayer:GetAttribute("Team"))
	if not def or not remotes.melee or not isAlive() or now < meleeReadyAt then
		return
	end
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	meleeReadyAt = now + def.cooldown
	meleeLockUntil = now + def.lockout
	meleeStart = now
	inspectStart = nil
	remotes.melee:FireServer(cam.CFrame.LookVector)
	if camera then
		camera:Kick(-1.2, 1.5, -3)
	end
end

-- ===== input =====

local function bindInput()
	local function handle(
		actionName: string,
		inputState: Enum.UserInputState,
		_input: InputObject
	): Enum.ContextActionResult
		local began = inputState == Enum.UserInputState.Begin
		local ended = inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel
		if actionName == "CW_Fire" then
			if began then
				onTrigger(true)
			elseif ended then
				onTrigger(false)
			end
		elseif actionName == "CW_Aim" then
			if began then
				adsHeld = true
			elseif ended then
				adsHeld = false
			end
		elseif began then
			if actionName == "CW_Reload" then
				startReload()
			elseif actionName == "CW_Primary" then
				switchWeapon(1)
			elseif actionName == "CW_Secondary" then
				switchWeapon(2)
			elseif actionName == "CW_Swap" then
				switchWeapon(nil)
			elseif actionName == "CW_Grenade" then
				throwGrenade()
			elseif actionName == "CW_Ability" then
				useAbility()
			elseif actionName == "CW_Ultimate" then
				-- server validates charge, life and faction; the HUD shows the meter
				if
					remotes.ultimate
					and ((localPlayer:GetAttribute("UltCharge") :: number?) or 0) >= Ultimates.Charge.Max
				then
					remotes.ultimate:FireServer()
				end
			elseif actionName == "CW_Melee" then
				quickMelee()
			elseif actionName == "CW_Inspect" then
				local s = slotState()
				if s and not s.reloading and adsAlpha < 0.05 then
					inspectStart = os.clock()
				end
			end
		end
		return Enum.ContextActionResult.Sink
	end
	ContextActionService:BindAction("CW_Fire", handle, false, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)
	ContextActionService:BindAction("CW_Aim", handle, false, Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonL2)
	ContextActionService:BindAction("CW_Reload", handle, false, Enum.KeyCode.R, Enum.KeyCode.ButtonX)
	ContextActionService:BindAction("CW_Primary", handle, false, Enum.KeyCode.One)
	ContextActionService:BindAction("CW_Secondary", handle, false, Enum.KeyCode.Two)
	ContextActionService:BindAction("CW_Swap", handle, false, Enum.KeyCode.ButtonY)
	ContextActionService:BindAction("CW_Grenade", handle, false, Enum.KeyCode.G, Enum.KeyCode.ButtonR1)
	ContextActionService:BindAction("CW_Ability", handle, false, Enum.KeyCode.F, Enum.KeyCode.ButtonL1)
	ContextActionService:BindAction("CW_Inspect", handle, false, Enum.KeyCode.H)
	ContextActionService:BindAction("CW_Ultimate", handle, false, Enum.KeyCode.X, Enum.KeyCode.DPadDown)
	ContextActionService:BindAction("CW_Melee", handle, false, Enum.KeyCode.T, Enum.KeyCode.ButtonR3)

	-- Touch: same handler through the foundation's TouchControlsController (reserved slots).
	local okTouch, touch = pcall(Loader.get, "TouchControlsController")
	if okTouch and touch then
		local function touchButton(name: string, label: string, action: string, hold: boolean)
			touch:AddButton(name, {
				Label = label,
				Slot = name,
				Hold = hold,
				Callback = function(began: boolean)
					handle(action, if began then Enum.UserInputState.Begin else Enum.UserInputState.End, nil :: any)
				end,
			})
		end
		touchButton("Fire", "FIRE", "CW_Fire", true)
		touchButton("Aim", "AIM", "CW_Aim", true)
		touchButton("Reload", "R", "CW_Reload", false)
		touchButton("Grenade", "G", "CW_Grenade", false)
		touchButton("Ability", "F", "CW_Ability", false)
		touchButton("Swap", "⇄", "CW_Swap", false)
		touchButton("Ultimate", "ULT", "CW_Ultimate", false)
		touchButton("Melee", "MELEE", "CW_Melee", false)
	end

	UserInputService.InputChanged:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			mouseDelta += Vector2.new(input.Delta.X, input.Delta.Y)
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
			switchWeapon(nil)
		end
	end)
end

-- ===== per-frame =====

local function step(dt: number)
	local now = os.clock()
	if not current or not isAlive() then
		mouseDelta = Vector2.zero
		return
	end
	local def = current.def
	local s = slotState()
	local state = movementState()

	if state.IsSprinting then
		lastSprintTime = now
	end

	-- reconcile server truth once we stop spraying
	if pendingSnapshot and now - lastShotTime > 0.35 then
		applySnapshot(pendingSnapshot)
		pendingSnapshot = nil
		if not current then
			return
		end
	end

	-- ADS
	local reloadingFull = s ~= nil and s.reloading and not def.ammo.shellReload
	local wantAds = adsHeld and not state.IsSprinting and not state.IsMantling and not state.IsClimbing and not reloadingFull
	local adsRate = dt / math.max(def.handling.adsTime, 0.05)
	adsAlpha = math.clamp(adsAlpha + (if wantAds then adsRate else -adsRate * 1.3), 0, 1)
	sprintAlpha += ((if state.IsSprinting or state.IsSliding then 1 else 0) - sprintAlpha) * math.min(dt * 10, 1)
	if wantAds ~= lastAimSent then
		lastAimSent = wantAds
		remotes.action:FireServer("aim", wantAds)
	end
	if camera then
		if adsAlpha > 0.001 then
			local fov = CameraConfig.BaseFov + (def.ads.fov - CameraConfig.BaseFov) * adsAlpha
			camera:SetFovOverride("ADS", fov)
			-- zoom-matched sensitivity, scaled toward the player's AimSensitivity setting as ADS blends in
			local zoomMult = 1 + (def.ads.fov / CameraConfig.BaseFov - 1) * adsAlpha
			local aimSens = 1 + (aimSensitivity() - 1) * adsAlpha
			camera:SetSensitivityMultiplier("ADS", zoomMult * aimSens)
		else
			camera:SetFovOverride("ADS", nil)
			camera:SetSensitivityMultiplier("ADS", nil)
		end
		-- scope sway: slow figure-eight drift of real aim while scoped
		if def.ads.scoped and adsAlpha > 0.9 and (def.ads.sway or 0) > 0 then
			local amp = def.ads.sway :: number
			if state.Stance == "Crouch" then
				amp *= 0.6
			elseif state.Stance == "Prone" then
				amp *= 0.3
			end
			local t = now * 0.9
			camera:AddRecoil(math.cos(t * 2) * amp * 2 * 0.9 * dt, math.cos(t) * amp * 0.9 * dt)
		end
	end
	if movement then
		local speed = def.handling.moveSpeed + (def.handling.adsMoveSpeed - def.handling.moveSpeed) * adsAlpha
		movement:SetSpeedMultiplier("Weapon", speed)
		local c = character()
		local status = c and c:GetAttribute("StatusSpeedMultiplier")
		movement:SetSpeedMultiplier("Status", if type(status) == "number" and status < 1 then status else nil)
		movement:SetSprintBlocked("ADS", adsHeld)
	end

	-- bloom + recoil recovery
	if now - lastShotTime > 0.06 then
		bloom = math.max(0, bloom - def.spread.recovery * dt)
	end
	if recoilDebt > 0 and now - lastShotTime > 0.1 and camera then
		local recover = recoilDebt * math.min(1, def.recoil.recovery * dt * 0.5)
		recoilDebt -= recover
		camera:AddRecoil(-recover, 0)
	end

	-- reload completion is server-driven; locally we only animate it
	local reloadProgress: number? = nil
	if s and s.reloading and reloadDuration > 0 then
		local raw = (now - reloadStart) / reloadDuration
		reloadProgress = if def.ammo.shellReload then raw % 1 else math.min(raw, 1)
	end

	updateTrigger(now)

	-- viewmodel
	local inspect: number? = nil
	if inspectStart then
		inspect = (now - inspectStart) / 2.4
		if inspect >= 1 then
			inspectStart = nil
			inspect = nil
		end
	end
	local charge = if chargeStart
		then math.clamp((now - chargeStart) / math.max(def.fire.chargeTime or 1, 0.01), 0, 1)
		else 0
	local strafe = 0
	local c = character()
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local localVel = Workspace.CurrentCamera.CFrame:VectorToObjectSpace(root.AssemblyLinearVelocity)
		strafe = math.clamp(localVel.X / MovementConfig.SprintSpeed, -1, 1)
	end
	local firstPerson = camera == nil or camera:IsFirstPerson()
	-- wall retract: short ray from the camera; the gun pulls back instead of poking through walls
	local obstruct = 0
	if firstPerson then
		if rayParamsCharacter ~= c then
			rayParamsCharacter = c
			refreshRayParams()
		end
		local camCf = Workspace.CurrentCamera.CFrame
		local wall = Workspace:Raycast(camCf.Position, camCf.LookVector * WALL_CHECK_DISTANCE, rayParams)
		if wall then
			obstruct = math.clamp(1 - (wall.Distance - 0.6) / (WALL_CHECK_DISTANCE - 0.6), 0, 1)
		end
	end
	current.vm:SetVisible(firstPerson and not (def.ads.scoped and adsAlpha > 0.92))
	current.vm:Update(dt, Workspace.CurrentCamera.CFrame, {
		ads = adsAlpha,
		sprint = sprintAlpha,
		speed = math.clamp(state.Speed / MovementConfig.SprintSpeed, 0, 1),
		grounded = not state.IsAirborne,
		mouseDelta = mouseDelta,
		strafe = strafe,
		reload = reloadProgress,
		equip = math.clamp((now - equipStart) / math.max(def.handling.equipTime, 0.05), 0, 1),
		inspect = inspect,
		melee = if meleeStart and now - meleeStart < 0.4 then (now - meleeStart) / 0.4 else nil,
		charge = charge,
		stanceDrop = if state.Stance == "Prone" then 1 elseif state.Stance == "Crouch" then 0.5 else 0,
		slide = state.IsSliding,
		obstruct = obstruct,
		verticalSpeed = if root then root.AssemblyLinearVelocity.Y else 0,
	})
	-- landing: the deepest fall speed seen while airborne drives the viewmodel dip
	local verticalSpeed = if root then root.AssemblyLinearVelocity.Y else 0
	if state.IsAirborne then
		airFallSpeed = math.max(airFallSpeed, -verticalSpeed)
	elseif wasAirborne then
		current.vm:Land(airFallSpeed, adsAlpha)
		airFallSpeed = 0
	end
	wasAirborne = state.IsAirborne
	mouseDelta = Vector2.zero
end

-- ===== public API =====

function WeaponController:GetEquippedDef(): WeaponDef?
	return if current then current.def else nil
end

function WeaponController:IsAiming(): boolean
	return adsAlpha > 0.5
end

function WeaponController:GetAbilityCooldown(): (number, number)
	local def = inventory.ability and Abilities[inventory.ability]
	local total = if def then def.cooldown else 1
	return math.max(0, abilityReadyAt - os.clock()), total
end

function WeaponController:SetAbilityReadyAt(t: number)
	abilityReadyAt = t
end

function WeaponController:GetHudState(): any
	local cur = current
	local s = slotState()
	if not cur or not s or not isAlive() then
		return nil
	end
	local def = cur.def
	local state = movementState()
	local grenadeDef = inventory.grenadeId and WeaponRegistry.get(inventory.grenadeId)
	local abilityDef = inventory.ability and Abilities[inventory.ability]
	local now = os.clock()
	return {
		faction = inventory.faction,
		weaponName = def.displayName,
		category = def.category,
		mag = s.mag,
		magSize = def.ammo.magazine,
		reserve = s.reserve,
		reloading = s.reloading,
		reloadProgress = if s.reloading and reloadDuration > 0
			then math.clamp((now - reloadStart) / reloadDuration, 0, 1)
			else nil,
		grenades = inventory.grenades,
		grenadeName = if grenadeDef then grenadeDef.displayName else "",
		abilityName = if abilityDef then abilityDef.displayName else "",
		abilityRemaining = math.max(0, abilityReadyAt - now),
		abilityCooldown = if abilityDef then abilityDef.cooldown else 1,
		spread = currentSpread(def, state),
		fov = Workspace.CurrentCamera.FieldOfView,
		ads = adsAlpha,
		scoped = def.ads.scoped == true and adsAlpha > 0.92,
		sprinting = state.IsSprinting or sprintAlpha > 0.5,
		charge = if chargeStart
			then math.clamp((now - chargeStart) / math.max(def.fire.chargeTime or 1, 0.01), 0, 1)
			else nil,
		glow = def.visual.glow,
		fireMode = def.fire.mode,
	}
end

-- ===== lifecycle =====

function WeaponController:Start()
	-- Remotes are fetched in Start (they may still be replicating; Init must not yield).
	remotes.action = Remotes.event(Remotes.Names.WeaponAction)
	remotes.fire = Remotes.event(Remotes.Names.WeaponFire)
	remotes.throw = Remotes.event(Remotes.Names.WeaponThrow)
	remotes.ability = Remotes.event(Remotes.Names.AbilityUse)
	remotes.ultimate = Remotes.event(Remotes.Names.UltimateUse)
	remotes.melee = Remotes.event(Remotes.Names.MeleeAttack)
	camera = getSystem("CameraController")
	movement = getSystem("MovementController")

	-- Skin changed for the weapon in hand: rebuild the viewmodel with the new finish.
	localPlayer.AttributeChanged:Connect(function(name)
		if current and name == WeaponSkins.attribute(current.def.id) then
			local slot = current.slot
			destroyViewmodel()
			equip(slot, false)
		end
	end)

	Remotes.event(Remotes.Names.WeaponState).OnClientEvent:Connect(function(snapshot)
		lastSnapshot = snapshot
		if os.clock() - lastShotTime < 0.35 and current and snapshot.equipped == current.slot then
			pendingSnapshot = snapshot
		else
			pendingSnapshot = nil
			applySnapshot(snapshot)
		end
	end)
	Remotes.event(Remotes.Names.CombatFeedback).OnClientEvent:Connect(function(kind, data)
		if kind == "damaged" and type(data) == "table" and camera and type(data.amount) == "number" then
			-- aim punch / flinch, smaller while aiming so snipers can still contest
			local punch = math.clamp(data.amount / 25, 0.2, 2) * (1 - adsAlpha * 0.5)
			camera:Kick(
				punch * (0.6 + math.random() * 0.6),
				(math.random() - 0.5) * punch,
				(math.random() - 0.5) * punch * 1.5
			)
		end
		if kind == "ability" and type(data) == "table" and type(data.readyIn) == "number" then
			abilityReadyAt = os.clock() + data.readyIn
			if data.used then
				SoundLibrary.play(if inventory.faction == "Pathogen" then "AbilityPathogen" else "AbilityImmune", nil)
				if camera then
					camera:Kick(-1.5, 0, 0)
				end
			end
		end
	end)

	local function onCharacter(c: Model)
		destroyViewmodel()
		recoilDebt = 0
		bloom = 0
		adsHeld = false
		triggerHeld = false
		abilityReadyAt = 0
		lastAimSent = false
		pendingSnapshot = nil
		-- The server's snapshot for this life can arrive before CharacterAdded fires here;
		-- rebuild from the latest one (a newer snapshot simply overwrites it).
		if lastSnapshot then
			applySnapshot(lastSnapshot)
		end
		local humanoid = c:WaitForChild("Humanoid", 10) :: Humanoid?
		if humanoid then
			humanoid.Died:Once(function()
				destroyViewmodel()
			end)
		end
	end
	localPlayer.CharacterAdded:Connect(onCharacter)
	if localPlayer.Character then
		task.spawn(onCharacter, localPlayer.Character)
	end

	bindInput()
	RunService:BindToRenderStep("ColdWarsWeapons", Enum.RenderPriority.Camera.Value + 2, step)
end

return WeaponController
