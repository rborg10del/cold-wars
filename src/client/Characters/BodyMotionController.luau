--!strict
--[[
	BodyMotionController (ModuleScript, StarterPlayerScripts.Client.Characters.BodyMotionController)
	Auto-loaded. Animates the faction bodies' flagella, pili arms and pseudopods: every
	Motor6D tagged "CW_Wiggle" (built by Server/Characters/BodyKit.wiggleChain) gets a
	travelling sine wave written into .Transform each frame. Client-only and cosmetic;
	R15 joints are never touched (the foundation pose layer owns those).

	Attributes on each motor: Amp (radians), Freq (Hz), Phase (radians), Axis ("Y"|"X").
	Motors farther than MAX_DISTANCE from the camera are skipped (and left still).
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BodyMotionController = { Priority = 120 }

local MAX_DISTANCE = 160
local TAG = "CW_Wiggle"

type Entry = { motor: Motor6D, amp: number, freq: number, phase: number, axisX: boolean }

local entries: { [Motor6D]: Entry } = {}

local function add(inst: Instance)
	if not inst:IsA("Motor6D") then
		return
	end
	local function num(name: string, default: number): number
		local v = inst:GetAttribute(name)
		return if type(v) == "number" then v else default
	end
	entries[inst] = {
		motor = inst,
		amp = num("Amp", 0.35),
		freq = num("Freq", 3),
		phase = num("Phase", 0),
		axisX = inst:GetAttribute("Axis") == "X",
	}
end

local function remove(inst: Instance)
	entries[inst :: any] = nil
end

function BodyMotionController:Start()
	for _, inst in CollectionService:GetTagged(TAG) do
		add(inst)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(remove)

	RunService.RenderStepped:Connect(function()
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local camPos = camera.CFrame.Position
		local t = os.clock()
		for motor, e in entries do
			local part = motor.Part1
			if not part or not motor.Parent then
				entries[motor] = nil
				continue
			end
			if (part.Position - camPos).Magnitude > MAX_DISTANCE then
				continue
			end
			local a = math.sin(t * e.freq * math.pi * 2 - e.phase) * e.amp
			motor.Transform = if e.axisX then CFrame.Angles(a, 0, 0) else CFrame.Angles(0, a, a * 0.3)
		end
	end)
end

return BodyMotionController
