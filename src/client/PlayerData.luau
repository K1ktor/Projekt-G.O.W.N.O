-- The one place on the client that receives DataUpdate. The server sends the whole PlayerSnapshot once and then only
-- the fields that changed (Shared/SnapshotPatch); here they are put together, so everybody else always gets a
-- complete snapshot.
--   PlayerData.Current                    newest snapshot or nil
--   PlayerData.Changed(snapshot, changed) changed = { [field] = true }, nil = anything may have changed
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Signal = require(Shared:WaitForChild("Signal"))
local SnapshotPatch = require(Shared:WaitForChild("SnapshotPatch"))

local PlayerData = { Current = nil :: any, Changed = Signal.new() }

function PlayerData.Set(snapshot: any, changed: { [string]: boolean }?)
	PlayerData.Current = snapshot
	PlayerData.Changed:Fire(snapshot, changed)
end

task.spawn(function()
	Remotes.Event("DataUpdate").OnClientEvent:Connect(function(data: any, gone: any)
		if type(data) ~= "table" then
			return
		end
		if type(gone) ~= "table" then
			PlayerData.Set(data)
		elseif PlayerData.Current then
			local changed = {}
			for k in data do
				changed[k] = true
			end
			for _, k in gone do
				changed[k] = true
			end
			PlayerData.Set(SnapshotPatch.Merge(PlayerData.Current, data, gone), changed)
		end
		-- a patch without anything to put it on can't happen: the first DataUpdate is always whole
	end)
end)

-- safety net for the start, if the first DataUpdate is late (data still loading on the server)
task.spawn(function()
	local fn = Remotes.Function("GetSnapshot")
	for _ = 1, 30 do
		if PlayerData.Current then
			return
		end
		local ok, s = pcall(function()
			return fn:InvokeServer()
		end)
		if ok and type(s) == "table" then
			if not PlayerData.Current then
				PlayerData.Set(s)
			end
			return
		end
		task.wait(1)
	end
end)

return PlayerData
