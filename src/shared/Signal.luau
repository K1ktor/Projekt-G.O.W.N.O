--!strict
-- Minimalny Signal (Connect / Fire / Once / Wait)
local Signal = {}
Signal.__index = Signal

export type Connection = { Disconnect: (self: Connection) -> () }

function Signal.new()
	return setmetatable({ _handlers = {} :: { [number]: (...any) -> () }, _nextId = 0 }, Signal)
end

function Signal:Connect(fn: (...any) -> ())
	self._nextId += 1
	local id = self._nextId
	self._handlers[id] = fn
	local handlers = self._handlers
	return {
		Disconnect = function()
			handlers[id] = nil
		end,
	}
end

function Signal:Fire(...: any)
	for _, fn in self._handlers do
		task.spawn(fn, ...)
	end
end

function Signal:Once(fn: (...any) -> ())
	local conn
	conn = self:Connect(function(...)
		conn.Disconnect()
		fn(...)
	end)
	return conn
end

function Signal:Wait(): ...any
	local thread = coroutine.running()
	self:Once(function(...)
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

return Signal
