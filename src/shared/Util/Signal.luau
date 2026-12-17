--!strict
--[[
	Signal (ModuleScript, ReplicatedStorage.Shared.Util.Signal)
	Minimal in-process event used for system-to-system notifications
	(e.g. TeamService.TeamChanged). Handlers run in their own threads.
]]

local Signal = {}
Signal.__index = Signal

export type Connection = { Disconnect: (self: Connection) -> (), Connected: boolean }
export type Signal = typeof(setmetatable({} :: { _handlers: { [any]: (...any) -> () } }, Signal))

function Signal.new(): Signal
	return setmetatable({ _handlers = {} }, Signal)
end

function Signal.Connect(self: Signal, handler: (...any) -> ()): Connection
	local key = {}
	self._handlers[key] = handler
	local connection = { Connected = true }
	function connection.Disconnect(conn: any)
		conn.Connected = false
		self._handlers[key] = nil
	end
	return connection :: any
end

function Signal.Fire(self: Signal, ...: any)
	for _, handler in self._handlers do
		task.spawn(handler, ...)
	end
end

function Signal.Wait(self: Signal): ...any
	local thread = coroutine.running()
	local connection
	connection = self:Connect(function(...)
		connection:Disconnect()
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

return Signal
