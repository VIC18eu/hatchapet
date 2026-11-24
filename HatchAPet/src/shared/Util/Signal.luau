--[[
	Minimal synchronous signal for in-process events between modules.
	Listeners are called in connection order; a failing listener is reported
	without stopping the others.
]]

export type Connection = { disconnect: (self: Connection) -> () }

local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ _listeners = {} }, Signal)
end

function Signal:connect(listener: (...any) -> ()): Connection
	local entry = { listener = listener, isConnected = true }
	table.insert(self._listeners, entry)

	local listeners = self._listeners
	return {
		disconnect = function()
			entry.isConnected = false
			local index = table.find(listeners, entry)
			if index then
				table.remove(listeners, index)
			end
		end,
	}
end

function Signal:fire(...: any)
	-- Snapshot so listeners may disconnect while firing.
	for _, entry in table.clone(self._listeners) do
		if entry.isConnected then
			local isOk, failure = pcall(entry.listener, ...)
			if not isOk then
				warn(`[Signal] listener failed: {failure}\n{debug.traceback()}`)
			end
		end
	end
end

return Signal
