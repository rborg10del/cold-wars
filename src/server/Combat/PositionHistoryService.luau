--!strict
--[[
	PositionHistoryService (ModuleScript, ServerScriptService.Server.Combat.PositionHistoryService)
	Auto-loaded. Records every combat target's HumanoidRootPart CFrame ~30 times a second
	for the last second, so HitValidation can "rewind" a target to where the shooter saw it
	(lag compensation, "rewind-lite": we test the claim against each recent sample instead of
	reconstructing an exact client timestamp).

	API:
		PositionHistoryService:Samples(character, maxAge) -> { { t: number, cf: CFrame } }
			newest first, includes the live position as the first entry.
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Weapons.CombatConfig)
local CombatUtil = require(script.Parent.CombatUtil)

type Sample = { t: number, cf: CFrame }

local PositionHistoryService = { Priority = 20 }

local history: { [Model]: { Sample } } = setmetatable({}, { __mode = "k" }) :: any
local accumulator = 0

function PositionHistoryService:Start()
	local cfg = CombatConfig.Validation
	local maxSamples = math.ceil(cfg.HistoryDuration / cfg.HistoryInterval) + 1
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < cfg.HistoryInterval then
			return
		end
		accumulator = 0
		local now = os.clock()
		local alive: { [Model]: boolean } = {}
		for _, character in CombatUtil.targets() do
			local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				alive[character] = true
				local list = history[character]
				if not list then
					list = {}
					history[character] = list
				end
				table.insert(list, 1, { t = now, cf = root.CFrame })
				if #list > maxSamples then
					list[#list] = nil
				end
			end
		end
		for character in history do
			if not alive[character] then
				history[character] = nil
			end
		end
	end)
end

function PositionHistoryService:Samples(character: Model, maxAge: number): { Sample }
	local out: { Sample } = {}
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local now = os.clock()
	if root then
		table.insert(out, { t = now, cf = root.CFrame })
	end
	local list = history[character]
	if list then
		for _, s in list do
			if now - s.t > maxAge then
				break
			end
			table.insert(out, s)
		end
	end
	return out
end

return PositionHistoryService
