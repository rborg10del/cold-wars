--!strict
--[[
	Loader (ModuleScript, ReplicatedStorage.Shared.Util.Loader)

	Shared lifecycle loader used by both bootstraps.
	Finds every ModuleScript (searched recursively) under the given folders whose
	name ends with one of the given suffixes ("Service" on the server, "Controller"
	on the client), requires them, then:
	  1. calls :Init() on each (sorted by optional numeric `Priority`, lower first)
	     -- Init must not yield and must not call other systems' methods that rely on Init.
	  2. calls :Start() on each in its own thread.
	Any system can reach another via Loader.get(name) after Init has started.
]]

export type System = {
	Priority: number?,
	Init: ((self: any) -> ())?,
	Start: ((self: any) -> ())?,
	[any]: any,
}

local Loader = {}

local registry: { [string]: System } = {}

local function endsWithAny(name: string, suffixes: { string }): boolean
	for _, suffix in suffixes do
		if string.sub(name, -#suffix) == suffix then
			return true
		end
	end
	return false
end

function Loader.get(name: string): System
	local system = registry[name]
	assert(system, `[Loader] system '{name}' is not loaded`)
	return system
end

function Loader.load(folders: { Instance }, suffixes: { string })
	local modules: { { name: string, system: System } } = {}

	for _, folder in folders do
		for _, descendant in folder:GetDescendants() do
			if descendant:IsA("ModuleScript") and endsWithAny(descendant.Name, suffixes) then
				local ok, result = pcall(require, descendant)
				if not ok then
					warn(`[Loader] failed to require {descendant:GetFullName()}: {result}`)
				elseif type(result) ~= "table" then
					warn(`[Loader] {descendant:GetFullName()} did not return a table`)
				else
					if registry[descendant.Name] then
						warn(`[Loader] duplicate system name '{descendant.Name}', skipping {descendant:GetFullName()}`)
					else
						registry[descendant.Name] = result
						table.insert(modules, { name = descendant.Name, system = result })
					end
				end
			end
		end
	end

	table.sort(modules, function(a, b)
		local pa = a.system.Priority or 100
		local pb = b.system.Priority or 100
		if pa == pb then
			return a.name < b.name
		end
		return pa < pb
	end)

	for _, entry in modules do
		local init = entry.system.Init
		if init then
			local ok, err = pcall(init :: any, entry.system)
			if not ok then
				warn(`[Loader] {entry.name}:Init failed: {err}`)
			end
		end
	end

	for _, entry in modules do
		local start = entry.system.Start
		if start then
			task.spawn(function()
				local ok, err = pcall(start :: any, entry.system)
				if not ok then
					warn(`[Loader] {entry.name}:Start failed: {err}`)
				end
			end)
		end
	end
end

return Loader
